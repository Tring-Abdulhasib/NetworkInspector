// Synthesises the film's audio from nothing: a water layer (band-passed pink noise that babbles, plus
// sparse droplets), a slow warm pad in D major with a home-made reverb, two soft celesta-like notes and
// three very quiet UI ticks. Writes 48 kHz stereo WAVs to out/audio/ and copies the mix to public/audio/.
//
//   node scripts/make-audio.mjs
//
// The mix is set to about -20 LUFS integrated, measured with ffmpeg's ebur128 filter.
import {execFileSync} from 'node:child_process';
import {copyFileSync, mkdirSync, writeFileSync} from 'node:fs';
import {dirname, join} from 'node:path';
import {fileURLToPath} from 'node:url';
import timing from '../src/timing.json' with {type: 'json'};

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const outDir = join(root, 'out', 'audio');
const publicDir = join(root, 'public', 'audio');
mkdirSync(outDir, {recursive: true});
mkdirSync(publicDir, {recursive: true});
const FFMPEG = process.env.FFMPEG ?? '/opt/homebrew/bin/ffmpeg';

const SR = 48000;
const FPS = timing.fps;
const DURATION = timing.total / FPS; // 90 s
const N = Math.round(DURATION * SR);
const sec = (frame) => frame / FPS;
const TAU = Math.PI * 2;

// ---------- small DSP kit ----------

function rng(seed) {
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

/** Smooth random movement in [-1, 1] at about `rate` Hz (cosine-interpolated value noise). */
function smoothRandom(rate, seed) {
  const r = rng(seed);
  const knots = Array.from({length: Math.ceil(DURATION * rate) + 4}, () => r() * 2 - 1);
  return (t) => {
    const x = t * rate;
    const i = Math.floor(x);
    const f = x - i;
    const w = (1 - Math.cos(Math.PI * f)) / 2;
    return knots[i] * (1 - w) + knots[i + 1] * w;
  };
}

class Biquad {
  constructor(type, freq, q = 0.7071) {
    this.type = type;
    this.x1 = this.x2 = this.y1 = this.y2 = 0;
    this.set(freq, q);
  }
  set(freq, q = this.q) {
    this.q = q;
    const w = (TAU * freq) / SR;
    const cos = Math.cos(w);
    const alpha = Math.sin(w) / (2 * q);
    let b0, b1, b2;
    if (this.type === 'lowpass') {
      b0 = (1 - cos) / 2;
      b1 = 1 - cos;
      b2 = (1 - cos) / 2;
    } else if (this.type === 'highpass') {
      b0 = (1 + cos) / 2;
      b1 = -(1 + cos);
      b2 = (1 + cos) / 2;
    } else {
      // Band-pass with 0 dB peak gain.
      b0 = alpha;
      b1 = 0;
      b2 = -alpha;
    }
    const a0 = 1 + alpha;
    this.b0 = b0 / a0;
    this.b1 = b1 / a0;
    this.b2 = b2 / a0;
    this.a1 = (-2 * cos) / a0;
    this.a2 = (1 - alpha) / a0;
  }
  run(x) {
    const y = this.b0 * x + this.b1 * this.x1 + this.b2 * this.x2 - this.a1 * this.y1 - this.a2 * this.y2;
    this.x2 = this.x1;
    this.x1 = x;
    this.y2 = this.y1;
    this.y1 = y;
    return y;
  }
}

/** Pink noise (Paul Kellet's filter) from a seeded white source. */
function pinkNoise(seed) {
  const r = rng(seed);
  let b0 = 0, b1 = 0, b2 = 0, b3 = 0, b4 = 0, b5 = 0, b6 = 0;
  return () => {
    const white = r() * 2 - 1;
    b0 = 0.99886 * b0 + white * 0.0555179;
    b1 = 0.99332 * b1 + white * 0.0750759;
    b2 = 0.969 * b2 + white * 0.153852;
    b3 = 0.8665 * b3 + white * 0.3104856;
    b4 = 0.55 * b4 + white * 0.5329522;
    b5 = -0.7616 * b5 - white * 0.016898;
    const out = b0 + b1 + b2 + b3 + b4 + b5 + b6 + white * 0.5362;
    b6 = white * 0.115926;
    return out * 0.11;
  };
}

/** Piecewise-linear automation through [time s, value] points. */
function envelope(points) {
  return (t) => {
    if (t <= points[0][0]) return points[0][1];
    for (let i = 1; i < points.length; i++) {
      if (t <= points[i][0]) {
        const [t0, v0] = points[i - 1];
        const [t1, v1] = points[i];
        const f = (t - t0) / (t1 - t0);
        return v0 + (v1 - v0) * f;
      }
    }
    return points[points.length - 1][1];
  };
}

const db = (v) => Math.pow(10, v / 20);
const noteHz = (midi) => 440 * Math.pow(2, (midi - 69) / 12);
const M = {A1: 33, D2: 38, E2: 40, G2: 43, A2: 45, B2: 47, D3: 50, E3: 52, Fs3: 54, G3: 55, A3: 57, B3: 59, Cs4: 61, D4: 62, E4: 64, Fs4: 66, A4: 69, B4: 71, A5: 81, D6: 86};

function rms(buf, from, to) {
  let s = 0;
  const a = Math.floor(from * SR);
  const b = Math.floor(to * SR);
  for (let i = a; i < b; i++) s += buf[i] * buf[i];
  return Math.sqrt(s / (b - a));
}

/** A small Schroeder reverb: four damped combs and two all-passes per channel. */
function reverb(input, {seconds = 1.0, damp = 0.35, offset = 0} = {}) {
  const combs = [1557, 1617, 1491, 1422].map((d) => d + offset);
  const allpasses = [225 + offset, 556 + offset];
  const fb = Math.pow(0.001, (combs.reduce((a, b) => a + b) / combs.length / SR) / seconds);
  const out = new Float32Array(input.length);
  const cb = combs.map((d) => ({buf: new Float32Array(d), i: 0, lp: 0}));
  const ab = allpasses.map((d) => ({buf: new Float32Array(d), i: 0}));
  for (let n = 0; n < input.length; n++) {
    const x = input[n];
    let s = 0;
    for (const c of cb) {
      const y = c.buf[c.i];
      c.lp = y * (1 - damp) + c.lp * damp;
      c.buf[c.i] = x + c.lp * fb;
      c.i = (c.i + 1) % c.buf.length;
      s += y;
    }
    s *= 0.25;
    for (const a of ab) {
      const b = a.buf[a.i];
      const y = -s * 0.5 + b;
      a.buf[a.i] = s + b * 0.5;
      a.i = (a.i + 1) % a.buf.length;
      s = y;
    }
    out[n] = s;
  }
  return out;
}

// ---------- water ----------

function makeWater() {
  const L = new Float32Array(N);
  const R = new Float32Array(N);
  const bands = [
    {f: 360, q: 1.1, g: 0.9},
    {f: 650, q: 1.3, g: 1.0},
    {f: 1150, q: 1.5, g: 0.8},
    {f: 1900, q: 1.7, g: 0.55},
    {f: 2700, q: 1.8, g: 0.35},
  ];
  for (const [ch, out, seedBase] of [
    [0, L, 100],
    [1, R, 200],
  ]) {
    const bed = pinkNoise(seedBase + 1);
    const hp1 = new Biquad('highpass', 300);
    const hp2 = new Biquad('highpass', 300);
    const lp1 = new Biquad('lowpass', 3000);
    const lp2 = new Biquad('lowpass', 3000);
    const slow = smoothRandom(0.22, seedBase + 2);
    const slower = smoothRandom(0.1, seedBase + 3);
    const voices = bands.map((b, i) => ({
      ...b,
      noise: pinkNoise(seedBase + 10 + i),
      filter: new Biquad('bandpass', b.f, b.q),
      level: smoothRandom(0.12 + 0.07 * i, seedBase + 20 + i),
      burble: smoothRandom(3.5 + 1.3 * i, seedBase + 30 + i),
      drift: smoothRandom(0.35 + 0.1 * i, seedBase + 40 + i),
    }));
    for (let n = 0; n < N; n++) {
      const t = n / SR;
      if (n % 64 === 0) {
        for (const v of voices) v.filter.set(v.f * (1 + 0.12 * v.drift(t)), v.q);
      }
      let x = lp2.run(lp1.run(hp2.run(hp1.run(bed())))) * 0.55;
      for (const v of voices) {
        const lvl = 0.55 + 0.45 * v.level(t);
        const bub = 0.6 + 0.4 * v.burble(t);
        x += v.filter.run(v.noise()) * v.g * lvl * bub * 1.6;
      }
      out[n] = x * (0.78 + 0.16 * slow(t) + 0.06 * slower(t));
    }
    void ch;
  }
  // Droplets: one every 4–8 s, never on a beat; a short sine blip that rises a little in pitch.
  const r = rng(777);
  const drops = [];
  for (let t = 2.6; t < DURATION - 4; t += 4 + r() * 4) drops.push(t);
  const dropL = new Float32Array(N);
  const dropR = new Float32Array(N);
  for (const t0 of drops) {
    const f0 = 1200 + r() * 1300;
    const decay = 0.045 + r() * 0.04;
    const pan = (r() * 2 - 1) * 0.55;
    const amp = 0.55 + r() * 0.35;
    const start = Math.floor(t0 * SR);
    const len = Math.floor(0.4 * SR);
    let phase = 0;
    for (let i = 0; i < len && start + i < N; i++) {
      const tt = i / SR;
      const f = f0 * (1 + 0.45 * (1 - Math.exp(-tt / 0.02)));
      phase += (TAU * f) / SR;
      const env = Math.min(1, tt / 0.0025) * Math.exp(-tt / decay);
      const s = (Math.sin(phase) + 0.18 * Math.sin(phase * 2.01)) * env * amp;
      dropL[start + i] += s * Math.sqrt((1 - pan) / 2);
      dropR[start + i] += s * Math.sqrt((1 + pan) / 2);
    }
  }
  const wetL = reverb(dropL, {seconds: 0.9, offset: 0});
  const wetR = reverb(dropR, {seconds: 0.9, offset: 23});
  return {L, R, dropL, dropR, wetL, wetR, drops};
}

// ---------- music ----------

/** One sustained note: two slightly detuned sines plus a soft, filtered triangle. */
function addNote(buf, midi, t0, t1, amp, {attack = 2, release = 3, bright = 0.3, detune = 2.5, seed = 1} = {}) {
  const f = noteHz(midi);
  const r = rng(seed);
  const lp = new Biquad('lowpass', Math.min(1400, f * 3));
  const a = Math.floor(t0 * SR);
  const b = Math.min(N, Math.floor((t1 + release) * SR));
  let p1 = r() * TAU;
  let p2 = r() * TAU;
  let p3 = r() * TAU;
  const d = Math.pow(2, detune / 1200);
  const wob = smoothRandom(0.25, seed + 5);
  for (let n = a; n < b; n++) {
    const t = n / SR;
    const into = t - t0;
    let env = into < attack ? Math.pow(Math.sin(((into / attack) * Math.PI) / 2), 2) : 1;
    if (t > t1) env *= Math.exp(-(t - t1) / (release / 3));
    p1 += (TAU * f * d) / SR;
    p2 += (TAU * f / d) / SR;
    p3 += (TAU * f) / SR;
    const tri = (2 / Math.PI) * Math.asin(Math.sin(p3));
    // Unequal partners keep the beating shallow: warmth, not tremolo.
    const s = 0.85 * Math.sin(p1) + 0.15 * Math.sin(p2) + bright * lp.run(tri);
    buf[n] += s * env * amp * (1 + 0.04 * wob(t));
  }
}

/** A soft celesta-like note: quick attack, decaying partials. */
function addBell(buf, midi, t0, amp) {
  const f = noteHz(midi);
  const partials = [
    [1, 1, 1.4],
    [2, 0.22, 0.7],
    [3.01, 0.07, 0.4],
    [4.02, 0.04, 0.25],
  ];
  const a = Math.floor(t0 * SR);
  const len = Math.floor(4.5 * SR);
  for (let i = 0; i < len && a + i < N; i++) {
    const t = i / SR;
    const att = Math.min(1, t / 0.004);
    let s = 0;
    for (const [mul, g, tau] of partials) s += Math.sin(TAU * f * mul * t) * g * Math.exp(-t / tau);
    buf[a + i] += s * att * amp;
  }
}

function makeMusic() {
  const dry = new Float32Array(N);
  const bells = new Float32Array(N);
  const padStart = sec(timing.audio.padStart);
  // The opening drone: low A and E, the dominant of D, left unresolved until the pad comes in.
  addNote(dry, M.A1, 0.4, 12.4, 0.22, {attack: 3.5, release: 2.4, bright: 0.18, detune: 1.2, seed: 3});
  addNote(dry, M.E2, 1.2, 12.4, 0.11, {attack: 4, release: 2.4, bright: 0.12, detune: 1.5, seed: 4});

  // The pad: D, Bm7, Gmaj7, A, each about 10 s, then home to D for the outro.
  const chords = [
    {at: padStart, notes: [M.A2, M.D3, M.A3, M.D4, M.Fs4]},
    {at: 23.0, notes: [M.B2, M.Fs3, M.A3, M.D4, M.Fs4]},
    {at: 33.0, notes: [M.G2, M.D3, M.Fs3, M.B3, M.D4]},
    {at: 43.0, notes: [M.A2, M.E3, M.A3, M.Cs4, M.E4]},
    {at: 53.0, notes: [M.D3, M.A3, M.D4, M.Fs4, M.A4]},
    {at: 63.0, notes: [M.B2, M.Fs3, M.A3, M.D4, M.Fs4]},
    {at: 73.0, notes: [M.G2, M.D3, M.Fs3, M.B3, M.E4]},
    {at: 83.0, notes: [M.D2, M.A2, M.D3, M.Fs3, M.A3]},
  ];
  const lastEnd = DURATION - 2.6;
  chords.forEach((c, i) => {
    const end = i + 1 < chords.length ? chords[i + 1].at + 0.6 : lastEnd;
    const outro = i === chords.length - 1;
    c.notes.forEach((m, j) => {
      const bass = j === 0;
      const amp = (bass ? 0.11 : 0.085) * (outro && j >= 3 ? 0.7 : 1);
      // Very small detune on the low notes, so their beating stays slow and never reads as a pulse.
      addNote(dry, m, c.at, end, amp, {attack: 2, release: outro ? 2.2 : 3, bright: bass ? 0.2 : 0.32, detune: bass ? 0.8 : 1.6, seed: 50 + i * 10 + j});
    });
    // Fuller during the features: a quiet upper voice. None in the first chord or the outro.
    if (i > 0 && !outro) {
      const top = c.notes[c.notes.length - 1] + 12;
      addNote(dry, top, c.at + 0.5, end, 0.022, {attack: 3, release: 3, bright: 0.1, seed: 300 + i});
    }
  });
  // The two soft high notes: "Not anymore." and the logo.
  addBell(bells, M.A5, sec(timing.audio.notAnymoreNote), 0.16);
  addBell(bells, M.D6, sec(timing.audio.logoNote), 0.13);

  const send = new Float32Array(N);
  for (let n = 0; n < N; n++) send[n] = dry[n] * 0.8 + bells[n] * 1.4;
  const wetL = reverb(send, {seconds: 2.6, damp: 0.45, offset: 0});
  const wetR = reverb(send, {seconds: 2.6, damp: 0.45, offset: 31});
  const L = new Float32Array(N);
  const R = new Float32Array(N);
  // A gentle high-pass keeps rumble out; the drone's low A (55 Hz) still comes through.
  const hpL = [new Biquad('highpass', 45), new Biquad('highpass', 45)];
  const hpR = [new Biquad('highpass', 45), new Biquad('highpass', 45)];
  for (let n = 0; n < N; n++) {
    const d = dry[n] + bells[n];
    L[n] = hpL[1].run(hpL[0].run(d * 0.8 + wetL[n] * 0.42));
    R[n] = hpR[1].run(hpR[0].run(d * 0.8 + wetR[n] * 0.42));
  }
  return {L, R};
}

// ---------- ticks ----------

function makeTicks() {
  const buf = new Float32Array(N);
  const r = rng(42);
  const bp = new Biquad('bandpass', 3200, 1.2);
  for (const frame of timing.audio.ticks) {
    const a = Math.floor(sec(frame) * SR);
    for (let i = 0; i < Math.floor(0.03 * SR); i++) {
      const t = i / SR;
      const click = bp.run((r() * 2 - 1) * Math.exp(-t / 0.0018));
      const body = Math.sin(TAU * 1700 * t) * Math.exp(-t / 0.006) * 0.5;
      buf[a + i] += click + body;
    }
  }
  let peak = 0;
  for (let n = 0; n < N; n++) peak = Math.max(peak, Math.abs(buf[n]));
  const g = db(-30) / peak;
  for (let n = 0; n < N; n++) buf[n] *= g;
  return buf;
}

// ---------- files ----------

function writeWav(path, L, R) {
  const bytes = 3;
  const data = Buffer.alloc(N * 2 * bytes);
  let o = 0;
  const put = (v) => {
    const s = Math.max(-1, Math.min(1, v));
    const i = Math.round(s * 8388607);
    data.writeIntLE(i, o, 3);
    o += 3;
  };
  for (let n = 0; n < N; n++) {
    put(L[n]);
    put(R[n]);
  }
  const header = Buffer.alloc(44);
  header.write('RIFF', 0);
  header.writeUInt32LE(36 + data.length, 4);
  header.write('WAVE', 8);
  header.write('fmt ', 12);
  header.writeUInt32LE(16, 16);
  header.writeUInt16LE(1, 20);
  header.writeUInt16LE(2, 22);
  header.writeUInt32LE(SR, 24);
  header.writeUInt32LE(SR * 2 * bytes, 28);
  header.writeUInt16LE(2 * bytes, 32);
  header.writeUInt16LE(8 * bytes, 34);
  header.write('data', 36);
  header.writeUInt32LE(data.length, 40);
  writeFileSync(path, Buffer.concat([header, data]));
}

function loudness(path) {
  const r = ebur128(path);
  const summary = r.slice(r.lastIndexOf('Summary:'));
  const I = parseFloat(summary.match(/I:\s+(-?[\d.]+) LUFS/)[1]);
  const peak = parseFloat(summary.match(/Peak:\s+(-?[\d.]+) dBFS/)[1]);
  return {I, peak};
}

function ebur128(path) {
  // ffmpeg prints its filter summary on stderr.
  const res = execFileSync('/bin/sh', ['-c', `"${FFMPEG}" -hide_banner -nostats -i "${path}" -af ebur128=peak=true -f null - 2>&1`], {
    encoding: 'utf8',
    maxBuffer: 64 * 1024 * 1024,
  });
  return res;
}

// ---------- build ----------

console.log('water…');
const water = makeWater();
console.log('music…');
const music = makeMusic();
const ticks = makeTicks();

// Balance: the water sits about 6 dB under the pad during the features (30–80 s).
const padRms = (rms(music.L, 30, 80) + rms(music.R, 30, 80)) / 2;
const waterRms = (rms(water.L, 30, 80) + rms(water.R, 30, 80)) / 2;
const waterFeature = (padRms * db(-6)) / waterRms;
// Water automation in dB relative to its feature level: up for the open, down under the features,
// up again for the close, fading out last.
const S = timing.scenes;
const waterDb = envelope([
  [0, 5],
  [sec(S.s4) - 1, 5],
  [sec(S.s4) + 3, 0],
  [sec(S.s10) - 2, 0],
  [sec(S.s10) + 2, 3.5],
  [DURATION, 3.5],
]);
// Music automation: a touch fuller in the features, thinner in the outro.
const musicDb = envelope([
  [0, 0],
  [sec(S.s5), 0],
  [sec(S.s5) + 3, 1],
  [sec(timing.audio.outroThin), 1],
  [sec(timing.audio.outroThin) + 4, -2],
  [DURATION, -2],
]);
// Master: fade in over 1 s; the pad fades out over the last 3 s and the water a little after.
const fadeIn = (t) => Math.min(1, t / 1);
const fadeOutMusic = (t) => {
  const left = DURATION - 0.6 - t;
  return left <= 0 ? 0 : Math.min(1, left / 3);
};
const fadeOutWater = (t) => {
  const left = DURATION - t;
  return Math.min(1, Math.max(0, left / 3));
};

const wL = new Float32Array(N);
const wR = new Float32Array(N);
const mL = new Float32Array(N);
const mR = new Float32Array(N);
for (let n = 0; n < N; n++) {
  const t = n / SR;
  const wg = waterFeature * db(waterDb(t)) * fadeIn(t) * fadeOutWater(t);
  const dropGain = waterFeature * 0.16 * db(waterDb(t) * 0.5) * fadeIn(t) * fadeOutWater(t);
  wL[n] = water.L[n] * wg + (water.dropL[n] * 0.8 + water.wetL[n] * 0.5) * dropGain;
  wR[n] = water.R[n] * wg + (water.dropR[n] * 0.8 + water.wetR[n] * 0.5) * dropGain;
  const mg = db(musicDb(t)) * fadeIn(t) * fadeOutMusic(t);
  mL[n] = music.L[n] * mg;
  mR[n] = music.R[n] * mg;
}

// Measure the premix and set it to about -20 LUFS.
const pre = join(outDir, 'premix.tmp.wav');
const pL = new Float32Array(N);
const pR = new Float32Array(N);
for (let n = 0; n < N; n++) {
  pL[n] = (wL[n] + mL[n]) * 0.5;
  pR[n] = (wR[n] + mR[n]) * 0.5;
}
writeWav(pre, pL, pR);
const first = loudness(pre);
const gain = db(-20 - first.I) * 0.5;
console.log(`premix ${first.I} LUFS → gain ${(20 * Math.log10(gain)).toFixed(2)} dB`);
for (let n = 0; n < N; n++) {
  wL[n] *= gain;
  wR[n] *= gain;
  mL[n] *= gain;
  mR[n] *= gain;
}
const xL = new Float32Array(N);
const xR = new Float32Array(N);
for (let n = 0; n < N; n++) {
  xL[n] = wL[n] + mL[n] + ticks[n];
  xR[n] = wR[n] + mR[n] + ticks[n];
}
writeWav(join(outDir, 'water.wav'), wL, wR);
writeWav(join(outDir, 'music.wav'), mL, mR);
writeWav(join(outDir, 'ticks.wav'), ticks, ticks);
writeWav(join(outDir, 'mix.wav'), xL, xR);
copyFileSync(join(outDir, 'mix.wav'), join(publicDir, 'mix.wav'));
execFileSync('/bin/rm', ['-f', pre]);
const final = loudness(join(outDir, 'mix.wav'));
console.log(`mix: ${final.I} LUFS integrated, true peak ${final.peak} dBTP`);
console.log(`droplets at: ${water.drops.map((t) => t.toFixed(1)).join(', ')} s`);
