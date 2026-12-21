// Version 2 audio, synthesised from nothing, in Float64 throughout:
//   - water: a small stream made by bubble synthesis (many tiny rising sine bubbles, Poisson-timed,
//     each Hann-windowed in and out) over a steady, quiet pink-noise bed. No swells, no droplets.
//   - music: 100 BPM in D major. A plucked four-note figure on eighth notes, a warm pad under it,
//     a soft sub note on beat 1 of each bar, and a very quiet off-beat shaker in the features.
//   - four soft UI ticks.
// Every note and grain starts and ends with a window that reaches zero; nothing is ever cut off.
// Nothing is modulated per block: filters are fixed, levels move only along smooth ramps.
// The mix goes through a look-ahead limiter, is set to about -17 LUFS with true peaks under -3 dBTP,
// and is written as 24-bit WAV with TPDF dither.
//
//   node scripts/make-audio-v2.mjs
import {execFileSync} from 'node:child_process';
import {copyFileSync, mkdirSync, unlinkSync, writeFileSync} from 'node:fs';
import {dirname, join} from 'node:path';
import {fileURLToPath} from 'node:url';
import T from '../src/v2/timeline.json' with {type: 'json'};

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const outDir = join(root, 'out', 'audio-v2');
const publicDir = join(root, 'public', 'audio');
mkdirSync(outDir, {recursive: true});
mkdirSync(publicDir, {recursive: true});
const FFMPEG = process.env.FFMPEG ?? '/opt/homebrew/bin/ffmpeg';

const SR = 48000;
const DURATION = T.total / T.fps; // 90 s
const N = Math.round(DURATION * SR);
const sec = (frame) => frame / T.fps;
const TAU = Math.PI * 2;
const db = (v) => Math.pow(10, v / 20);
const hz = (midi) => 440 * Math.pow(2, (midi - 69) / 12);

const TARGET_LUFS = -17;
const CEILING_DB = -3.8; // sample ceiling; the true peak lands a little higher, still under -3 dBTP
const TICK_DB = -30;
const SHAKER_DB = -32;

// ---------- small DSP kit (all Float64) ----------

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

/** A fixed biquad (RBJ), transposed direct form II. Its coefficients never change after construction. */
class Biquad {
  constructor(type, freq, q = Math.SQRT1_2) {
    const w = (TAU * freq) / SR;
    const cos = Math.cos(w);
    const alpha = Math.sin(w) / (2 * q);
    let b0, b1, b2;
    if (type === 'lowpass') [b0, b1, b2] = [(1 - cos) / 2, 1 - cos, (1 - cos) / 2];
    else if (type === 'highpass') [b0, b1, b2] = [(1 + cos) / 2, -(1 + cos), (1 + cos) / 2];
    else [b0, b1, b2] = [alpha, 0, -alpha]; // band-pass, 0 dB peak
    const a0 = 1 + alpha;
    this.b0 = b0 / a0;
    this.b1 = b1 / a0;
    this.b2 = b2 / a0;
    this.a1 = (-2 * cos) / a0;
    this.a2 = (1 - alpha) / a0;
    this.z1 = 0;
    this.z2 = 0;
  }
  run(x) {
    const y = this.b0 * x + this.z1;
    this.z1 = this.b1 * x - this.a1 * y + this.z2;
    this.z2 = this.b2 * x - this.a2 * y;
    return y;
  }
}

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

/** Smooth value noise in [-1, 1] at about `rate` Hz (cosine-interpolated, so its slope is continuous). */
function smoothRandom(rate, seed) {
  const r = rng(seed);
  const knots = Array.from({length: Math.ceil(DURATION * rate) + 4}, () => r() * 2 - 1);
  return (t) => {
    const x = t * rate;
    const i = Math.floor(x);
    const w = (1 - Math.cos(Math.PI * (x - i))) / 2;
    return knots[i] * (1 - w) + knots[i + 1] * w;
  };
}

/** Automation through [seconds, dB] points; each segment is a raised-cosine ramp, so the slope never jumps. */
function automation(points) {
  return (t) => {
    if (t <= points[0][0]) return db(points[0][1]);
    for (let i = 1; i < points.length; i++) {
      if (t <= points[i][0]) {
        const [t0, v0] = points[i - 1];
        const [t1, v1] = points[i];
        const w = (1 - Math.cos((Math.PI * (t - t0)) / (t1 - t0))) / 2;
        return db(v0 + (v1 - v0) * w);
      }
    }
    return db(points[points.length - 1][1]);
  };
}

/** Raised-cosine rise from 0 to 1 over n samples (i = 0 gives exactly 0). */
const rise = (i, n) => (i >= n ? 1 : 0.5 - 0.5 * Math.cos((Math.PI * i) / n));
/** Raised-cosine fall: 1 at i = 0, exactly 0 at i = n. */
const fall = (i, n) => (i >= n ? 0 : 0.5 + 0.5 * Math.cos((Math.PI * i) / n));

/** A Schroeder reverb (four damped combs, two all-passes), fixed parameters. */
function reverb(input, {seconds = 1.4, damp = 0.4, offset = 0} = {}) {
  const combs = [1557, 1617, 1491, 1422].map((d) => d + offset);
  const allpasses = [225 + offset, 556 + offset];
  const out = new Float64Array(input.length);
  const cb = combs.map((d) => ({buf: new Float64Array(d), i: 0, lp: 0, fb: Math.pow(0.001, d / SR / seconds)}));
  const ab = allpasses.map((d) => ({buf: new Float64Array(d), i: 0}));
  for (let n = 0; n < input.length; n++) {
    const x = input[n];
    let s = 0;
    for (const c of cb) {
      const y = c.buf[c.i];
      c.lp = y * (1 - damp) + c.lp * damp;
      c.buf[c.i] = x + c.lp * c.fb;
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

const pan = (p) => [Math.cos(((p + 1) * Math.PI) / 4), Math.sin(((p + 1) * Math.PI) / 4)];

// ---------- water: a small stream ----------

function makeWater() {
  const L = new Float64Array(N);
  const R = new Float64Array(N);
  const r = rng(4242);
  const density = smoothRandom(0.07, 77);
  let t = 0.05;
  let count = 0;
  while (t < DURATION) {
    const rate = 42 + 4 * density(t); // 38–46 a second: no slow swell
    t += -Math.log(1 - r()) / rate;
    if (t >= DURATION - 0.1) break;
    count++;
    const u = r();
    const f0 = 400 * Math.pow(1800 / 400, u); // log-uniform 400–1800 Hz
    const dur = 0.015 + 0.045 * r(); // 15–60 ms
    const riseBy = 0.1 + 0.2 * r(); // pitch rises 10–30 % over its life
    // Mostly very quiet, a few a bit louder; larger (lower) bubbles a touch louder, as in a real brook.
    const amp = db(-12 - 18 * Math.pow(r(), 0.6) - 4 * u);
    const [gl, gr] = pan((r() * 2 - 1) * 0.85);
    const start = Math.floor(t * SR);
    const len = Math.floor(dur * SR);
    const att = Math.floor(0.0025 * SR); // 2.5 ms Hann rise
    const rel = Math.floor(len * 0.3); // the last 30 % falls to exactly zero
    const tau = dur / 3.2;
    let phase = 0; // the Hann rise starts from silence, so the phase doesn't matter
    for (let i = 0; i <= len && start + i < N; i++) {
      const tt = i / SR;
      const f = f0 * (1 + (riseBy * tt) / dur);
      const env = Math.exp(-tt / tau) * rise(i, att) * (i > len - rel ? fall(i - (len - rel), rel) : 1);
      const s = Math.sin(phase) * env * amp;
      phase += (TAU * f) / SR;
      L[start + i] += s * gl;
      R[start + i] += s * gr;
    }
  }
  // A touch of space, so the bubbles sit in the same little room.
  const wetL = reverb(L, {seconds: 0.6, damp: 0.5, offset: 0});
  const wetR = reverb(R, {seconds: 0.6, damp: 0.5, offset: 31});
  for (let n = 0; n < N; n++) {
    L[n] += wetL[n] * 0.22;
    R[n] += wetR[n] * 0.22;
  }
  // The bed: pink noise, high-passed at 150 Hz and low-passed at 1.2 kHz, steady (±0.4 dB, very slow).
  const bubbleRms = Math.sqrt(L.reduce((a, v) => a + v * v, 0) / N);
  const bedL = new Float64Array(N);
  const bedR = new Float64Array(N);
  for (const [buf, seed] of [
    [bedL, 501],
    [bedR, 502],
  ]) {
    const noise = pinkNoise(seed);
    const f = [new Biquad('highpass', 150), new Biquad('highpass', 150), new Biquad('lowpass', 1200), new Biquad('lowpass', 1200)];
    for (let n = 0; n < N; n++) {
      let x = noise();
      for (const b of f) x = b.run(x);
      buf[n] = x;
    }
  }
  const bedRms = Math.sqrt(bedL.reduce((a, v) => a + v * v, 0) / N);
  const bedGain = (bubbleRms / bedRms) * db(-12);
  const steady = smoothRandom(0.03, 9);
  for (let n = 0; n < N; n++) {
    const g = bedGain * (1 + 0.045 * steady(n / SR));
    L[n] += bedL[n] * g;
    R[n] += bedR[n] * g;
  }
  return {L, R, count};
}

// ---------- music ----------

const CHORDS = {
  D: {pad: [50, 54, 57, 62], sub: 38, fig: [74, 69, 78, 69]},
  Bm: {pad: [47, 54, 59, 62], sub: 35, fig: [74, 66, 71, 66]},
  G: {pad: [43, 50, 55, 59], sub: 31, fig: [74, 67, 71, 67]},
  A: {pad: [45, 52, 57, 61], sub: 33, fig: [73, 69, 76, 69]},
};
const LOOP = ['D', 'Bm', 'G', 'A'];

/** A pad note: a sine with soft 2nd and 3rd harmonics, no detune, raised-cosine in and out. */
function padNote(buf, midi, t0, t1, amp, {attack = 0.45, release = 0.9} = {}) {
  const f = hz(midi);
  const a = Math.floor(t0 * SR);
  const sustainEnd = Math.floor(t1 * SR);
  const relN = Math.floor(release * SR);
  const attN = Math.floor(attack * SR);
  const b = Math.min(N - 1, sustainEnd + relN);
  for (let n = a; n <= b; n++) {
    const t = (n - a) / SR;
    const env = rise(n - a, attN) * (n > sustainEnd ? fall(n - sustainEnd, relN) : 1);
    const w = TAU * f * t;
    buf[n] += (Math.sin(w) + 0.22 * Math.sin(2 * w) + 0.06 * Math.sin(3 * w)) * env * amp;
  }
}

/** A soft pluck (kalimba-like): a sine and a quiet, faster-dying 2nd harmonic; 5 ms attack, ~0.45 s decay. */
function pluck(buf, midi, t0, amp) {
  const f = hz(midi);
  const a = Math.floor(t0 * SR);
  const len = Math.floor(1.1 * SR);
  const attN = Math.floor(0.005 * SR);
  const relN = Math.floor(0.06 * SR);
  for (let i = 0; i <= len && a + i < N; i++) {
    const t = i / SR;
    const env = rise(i, attN) * (i > len - relN ? fall(i - (len - relN), relN) : 1);
    const w = TAU * f * t;
    const s = Math.sin(w) * Math.exp(-t / 0.15) + 0.14 * Math.sin(2 * w) * Math.exp(-t / 0.07) + 0.03 * Math.sin(3 * w) * Math.exp(-t / 0.04);
    buf[a + i] += s * env * amp;
  }
}

/** A soft sub note on beat 1. */
function sub(buf, midi, t0, amp) {
  const f = hz(midi);
  const a = Math.floor(t0 * SR);
  const len = Math.floor(1.8 * SR);
  const attN = Math.floor(0.012 * SR);
  const relN = Math.floor(0.15 * SR);
  for (let i = 0; i <= len && a + i < N; i++) {
    const t = i / SR;
    const env = rise(i, attN) * Math.exp(-t / 0.45) * (i > len - relN ? fall(i - (len - relN), relN) : 1);
    buf[a + i] += Math.sin(TAU * f * t) * env * amp;
  }
}

const inThin = (frame) => T.thinBefore.some((card) => frame >= card - T.bar && frame < card);
const inDark = (frame) => frame >= T.darkFrom && frame < T.darkTo;

function makeMusic() {
  const padBuf = new Float64Array(N);
  const pluckL = new Float64Array(N);
  const pluckR = new Float64Array(N);
  const subBuf = new Float64Array(N);
  const r = rng(808);

  // The hook: one held pad note (D3) under the water, until "Not anymore.".
  padNote(padBuf, 50, 0.6, sec(T.notAnymore), 0.05, {attack: 2.5, release: 1.2});

  // Bars from "Not anymore." to the end card.
  const firstBar = T.notAnymore / T.bar; // 3
  const lastFrame = T.end;
  for (let b = firstBar; b * T.bar < lastFrame; b++) {
    const f0 = b * T.bar;
    const f1 = Math.min((b + 1) * T.bar, lastFrame);
    const chord = CHORDS[LOOP[(b - firstBar) % 4]];
    // Pad: dropped in the dark Composer beat (its notes there are simply not played; the last one rings out).
    if (!inDark(f0)) {
      chord.pad.forEach((m, i) => padNote(padBuf, m, sec(f0), sec(f1), [0.034, 0.026, 0.024, 0.02][i], {attack: 0.4, release: 0.9}));
    }
    // Sub on beat 1.
    sub(subBuf, chord.sub + 12, sec(f0), 0.11);
    // The figure, on eighth notes (9 frames each).
    for (let k = 0; f0 + k * 9 < f1; k++) {
      const frame = f0 + k * 9;
      if (inThin(frame)) continue;
      const note = chord.fig[k % 4];
      const vel = (k % 2 === 0 ? 1 : 0.78) * (0.93 + 0.1 * r());
      const [gl, gr] = pan(k % 4 === 2 ? 0.25 : -0.1);
      const start = sec(frame) + (r() - 0.5) * 0.004; // ±2 ms, so it doesn't feel mechanical
      const g = 0.1 * vel;
      pluck(pluckL, note, start, g * gl);
      pluck(pluckR, note, start, g * gr);
    }
  }
  // The end card: a D major chord, pad and a gentle strum, ringing out.
  const endT = sec(T.end);
  [50, 54, 57, 62, 66].forEach((m, i) => padNote(padBuf, m, endT, DURATION - 2.4, [0.034, 0.026, 0.024, 0.02, 0.014][i], {attack: 0.5, release: 1.8}));
  [62, 66, 69, 74].forEach((m, i) => {
    pluck(pluckL, m, endT + 0.5 + i * 0.07, 0.075 * pan(-0.3 + i * 0.2)[0]);
    pluck(pluckR, m, endT + 0.5 + i * 0.07, 0.075 * pan(-0.3 + i * 0.2)[1]);
  });
  sub(subBuf, 50, endT + 0.5, 0.1);

  // Pad level: a few dB under the pluck, steady.
  const L = new Float64Array(N);
  const R = new Float64Array(N);
  for (let n = 0; n < N; n++) {
    L[n] = padBuf[n] * 0.9 + pluckL[n] + subBuf[n];
    R[n] = padBuf[n] * 0.9 + pluckR[n] + subBuf[n];
  }
  const wetL = reverb(L, {seconds: 1.6, damp: 0.45, offset: 0});
  const wetR = reverb(R, {seconds: 1.6, damp: 0.45, offset: 23});
  const hp = [new Biquad('highpass', 40), new Biquad('highpass', 40)];
  const hq = [new Biquad('highpass', 40), new Biquad('highpass', 40)];
  for (let n = 0; n < N; n++) {
    L[n] = hp[1].run(hp[0].run(L[n] + wetL[n] * 0.3));
    R[n] = hq[1].run(hq[0].run(R[n] + wetR[n] * 0.3));
  }
  return {L, R};
}

/** Off-beat shaker ticks in the feature sections: tiny Hann-windowed noise grains, band-limited to 5–9 kHz. Peak-normalised. */
function makeShaker() {
  const L = new Float64Array(N);
  const R = new Float64Array(N);
  const r = rng(31337);
  for (let frame = T.sim + 9; frame < T.darkFrom; frame += T.beat) {
    if (inThin(frame) || T.titleCards.some((c) => frame >= c && frame < c + 36)) continue;
    const len = Math.floor(0.028 * SR);
    const hpA = new Biquad('highpass', 5000, 0.8);
    const hpB = new Biquad('highpass', 5000, 0.8);
    const lpA = new Biquad('lowpass', 9000);
    const lpB = new Biquad('lowpass', 9000);
    const a = Math.floor(sec(frame) * SR);
    const [gl, gr] = pan(0.35);
    const tail = Math.floor(0.012 * SR);
    for (let i = 0; i <= len + tail && a + i < N; i++) {
      const w = i <= len ? Math.sin((Math.PI * i) / len) ** 2 : 0;
      let x = (r() * 2 - 1) * w;
      x = lpB.run(lpA.run(hpB.run(hpA.run(x))));
      x *= i > len ? fall(i - len, tail) : 1;
      L[a + i] += x * gl * 0.9;
      R[a + i] += x * gr * 0.9;
    }
  }
  return normalisePeak(L, R);
}

/** The four UI ticks: a 2.5 ms Hann-windowed click through a 3 kHz band-pass, with a short tail that fades to zero. */
function makeTicks() {
  const L = new Float64Array(N);
  const R = new Float64Array(N);
  const r = rng(99);
  for (const frame of T.ticks) {
    const a = Math.floor(sec(frame) * SR);
    const burst = Math.floor(0.0025 * SR);
    const len = Math.floor(0.03 * SR);
    const relN = Math.floor(0.008 * SR);
    const bp = new Biquad('bandpass', 3000, 1.6);
    for (let i = 0; i <= len && a + i < N; i++) {
      const w = i <= burst ? Math.sin((Math.PI * i) / burst) ** 2 : 0;
      let x = bp.run((r() * 2 - 1) * w);
      x *= i > len - relN ? fall(i - (len - relN), relN) : 1;
      L[a + i] += x;
      R[a + i] += x;
    }
  }
  return normalisePeak(L, R);
}

function normalisePeak(L, R) {
  let p = 0;
  for (let n = 0; n < N; n++) p = Math.max(p, Math.abs(L[n]), Math.abs(R[n]));
  for (let n = 0; n < N; n++) {
    L[n] /= p;
    R[n] /= p;
  }
  return {L, R};
}

// ---------- the bus: look-ahead limiter and a soft knee ----------

/** An estimate of the inter-sample peak at sample n (cubic interpolation at the midpoints either side). */
function truePeakAt(x, n) {
  const a = x[n - 1] ?? 0, b = x[n], c = x[n + 1] ?? 0, d = x[n + 2] ?? 0;
  const mid = (-a + 9 * b + 9 * c - d) / 16;
  return Math.max(Math.abs(b), Math.abs(mid));
}

function limit(L, R, ceiling) {
  const LA = Math.floor(0.012 * SR); // 12 ms each side: gain ramps last at least 24 ms
  const target = new Float64Array(N);
  for (let n = 0; n < N; n++) {
    const p = Math.max(truePeakAt(L, n), truePeakAt(R, n));
    target[n] = p > ceiling ? ceiling / p : 1;
  }
  // Sliding minimum over ±LA, then a ±LA moving average: the result never exceeds the target at any sample.
  const mins = slidingMin(target, LA);
  const prefix = new Float64Array(N + 1);
  for (let n = 0; n < N; n++) prefix[n + 1] = prefix[n] + mins[n];
  const g = new Float64Array(N);
  const W = 2 * LA + 1;
  for (let n = 0; n < N; n++) {
    const lo = n - LA;
    const hi = n + LA;
    const cl = Math.max(0, lo);
    const ch = Math.min(N - 1, hi);
    const outside = cl - lo + (hi - ch); // samples beyond the ends count as gain 1
    g[n] = (prefix[ch + 1] - prefix[cl] + outside) / W;
  }
  // A slower release on top (one pole, 120 ms), never above the computed gain.
  const k = 1 - Math.exp(-1 / (0.12 * SR));
  let s = 1;
  let reduced = 0;
  for (let n = 0; n < N; n++) {
    s = g[n] < s ? g[n] : s + (g[n] - s) * k;
    if (s < 0.999) reduced++;
    L[n] *= s;
    R[n] *= s;
  }
  return reduced / N;
}

function slidingMin(x, r) {
  // Monotonic deque over the window [n - r, n + r].
  const out = new Float64Array(x.length);
  const dq = new Int32Array(x.length);
  let head = 0, tail = 0;
  let next = 0;
  for (let n = 0; n < x.length; n++) {
    const hi = Math.min(x.length - 1, n + r);
    while (next <= hi) {
      while (tail > head && x[dq[tail - 1]] >= x[next]) tail--;
      dq[tail++] = next++;
    }
    while (dq[head] < n - r) head++;
    out[n] = x[dq[head]];
  }
  return out;
}

/** A soft knee: transparent below 85 % of the ceiling, approaches the ceiling smoothly above it. */
function softKnee(L, R, ceiling) {
  const k = 0.85 * ceiling;
  const f = (v) => {
    const a = Math.abs(v);
    if (a <= k) return v;
    return Math.sign(v) * (k + (ceiling - k) * Math.tanh((a - k) / (ceiling - k)));
  };
  for (let n = 0; n < N; n++) {
    L[n] = f(L[n]);
    R[n] = f(R[n]);
  }
}

// ---------- files ----------

/** 24-bit PCM with TPDF dither (or 32-bit float for measuring). */
function writeWav(path, L, R, {float = false} = {}) {
  const bytes = float ? 4 : 3;
  const data = Buffer.alloc(N * 2 * bytes);
  const r = rng(2024);
  let o = 0;
  let clipped = 0;
  const FS = 8388607;
  for (let n = 0; n < N; n++) {
    for (const v of [L[n], R[n]]) {
      if (float) {
        data.writeFloatLE(v, o);
      } else {
        const dither = r() - r(); // triangular, ±1 LSB
        let i = Math.round(v * FS + dither);
        if (i > FS || i < -FS - 1) {
          clipped++;
          i = Math.max(-FS - 1, Math.min(FS, i));
        }
        data.writeIntLE(i, o, 3);
      }
      o += bytes;
    }
  }
  const header = Buffer.alloc(44);
  header.write('RIFF', 0);
  header.writeUInt32LE(36 + data.length, 4);
  header.write('WAVE', 8);
  header.write('fmt ', 12);
  header.writeUInt32LE(16, 16);
  header.writeUInt16LE(float ? 3 : 1, 20);
  header.writeUInt16LE(2, 22);
  header.writeUInt32LE(SR, 24);
  header.writeUInt32LE(SR * 2 * bytes, 28);
  header.writeUInt16LE(2 * bytes, 32);
  header.writeUInt16LE(8 * bytes, 34);
  header.write('data', 36);
  header.writeUInt32LE(data.length, 40);
  writeFileSync(path, Buffer.concat([header, data]));
  return clipped;
}

function measure(L, R) {
  const tmp = join(outDir, '.measure.wav');
  writeWav(tmp, L, R, {float: true});
  const res = ebur128(tmp);
  unlinkSync(tmp);
  return res;
}

function ebur128(path) {
  // ffmpeg prints the ebur128 summary on stderr; capture it via a shell redirect.
  const out = execFileSync('/bin/sh', ['-c', `"${FFMPEG}" -hide_banner -nostats -i "${path}" -af ebur128=peak=true -f null - 2>&1`], {
    encoding: 'utf8',
    maxBuffer: 64 * 1024 * 1024,
  });
  const summary = out.slice(out.lastIndexOf('Summary:'));
  return {
    I: parseFloat(summary.match(/I:\s+(-?[\d.]+) LUFS/)[1]),
    peak: parseFloat(summary.match(/Peak:\s+(-?[\d.]+) dBFS/)[1]),
  };
}

// ---------- build ----------

console.log('water…');
const water = makeWater();
console.log(`  ${water.count} bubbles (${(water.count / DURATION).toFixed(1)} a second on average)`);
console.log('music…');
const music = makeMusic();
const shaker = makeShaker();
const ticks = makeTicks();

// Balance: the water at full level sits about 5 dB under the music of the features.
const mFeat = measureSection(music, sec(T.sim), sec(T.darkFrom));
const wAll = measureSection(water, 0, DURATION);
const waterTrim = db(mFeat - 5 - wAll);
console.log(`  music (features) ${mFeat.toFixed(1)} LUFS, water ${wAll.toFixed(1)} LUFS → water trim ${(20 * Math.log10(waterTrim)).toFixed(1)} dB`);

function measureSection(st, from, to) {
  const a = Math.floor(from * SR);
  const b = Math.floor(to * SR);
  const tmp = join(outDir, '.section.wav');
  writeWavN(tmp, st.L.subarray(a, b), st.R.subarray(a, b));
  const res = ebur128(tmp);
  unlinkSync(tmp);
  return res.I;
}

function writeWavN(path, L, R) {
  const n = L.length;
  const data = Buffer.alloc(n * 8);
  for (let i = 0; i < n; i++) {
    data.writeFloatLE(L[i], i * 8);
    data.writeFloatLE(R[i], i * 8 + 4);
  }
  const header = Buffer.alloc(44);
  header.write('RIFF', 0);
  header.writeUInt32LE(36 + data.length, 4);
  header.write('WAVE', 8);
  header.write('fmt ', 12);
  header.writeUInt32LE(16, 16);
  header.writeUInt16LE(3, 20);
  header.writeUInt16LE(2, 22);
  header.writeUInt32LE(SR, 24);
  header.writeUInt32LE(SR * 8, 28);
  header.writeUInt16LE(8, 32);
  header.writeUInt16LE(32, 34);
  header.write('data', 36);
  header.writeUInt32LE(data.length, 40);
  writeFileSync(path, Buffer.concat([header, data]));
}

// Level automation (dB), every move a raised-cosine ramp of at least 0.8 s.
const tWaterDown = sec(T.revealMask + 36);
const waterAuto = automation([
  [0, -60],
  [0.9, 0],
  [tWaterDown, 0],
  [tWaterDown + 2.0, -12],
  [sec(T.end), -12],
  [sec(T.end) + 1.2, -1],
  [DURATION - 1.6, -1],
  [DURATION - 0.02, -70],
]);
const musicAuto = automation([
  [0, -60],
  [1.2, 0],
  [DURATION - 2.6, 0],
  [DURATION - 0.9, -70],
]);

function premix(g) {
  const L = new Float64Array(N);
  const R = new Float64Array(N);
  for (let n = 0; n < N; n++) {
    const t = n / SR;
    const w = waterAuto(t) * waterTrim;
    const m = musicAuto(t);
    L[n] = (music.L[n] * m + water.L[n] * w) * g;
    R[n] = (music.R[n] * m + water.R[n] * w) * g;
  }
  // The UI sounds and the shaker sit at absolute levels on top.
  const tk = db(TICK_DB);
  const sh = db(SHAKER_DB);
  for (let n = 0; n < N; n++) {
    L[n] += ticks.L[n] * tk + shaker.L[n] * sh;
    R[n] += ticks.R[n] * tk + shaker.R[n] * sh;
  }
  return {L, R};
}

let gain = 1;
let mix;
let reduced = 0;
for (let pass = 0; pass < 4; pass++) {
  mix = premix(gain);
  reduced = limit(mix.L, mix.R, db(CEILING_DB));
  softKnee(mix.L, mix.R, db(CEILING_DB + 0.6));
  const m = measure(mix.L, mix.R);
  console.log(`  pass ${pass + 1}: gain ${(20 * Math.log10(gain)).toFixed(2)} dB → ${m.I} LUFS, true peak ${m.peak} dBTP, limiter active ${(reduced * 100).toFixed(1)} % of samples`);
  if (Math.abs(m.I - TARGET_LUFS) < 0.25 && m.peak < -3) break;
  gain *= db(TARGET_LUFS - m.I);
}

// Stems at the mix's levels (before the bus), for reference.
const stem = (src, auto, trim) => {
  const L = new Float64Array(N);
  const R = new Float64Array(N);
  for (let n = 0; n < N; n++) {
    const g = auto(n / SR) * trim * gain;
    L[n] = src.L[n] * g;
    R[n] = src.R[n] * g;
  }
  return [L, R];
};
writeWav(join(outDir, 'water.wav'), ...stem(water, waterAuto, waterTrim));
writeWav(join(outDir, 'music.wav'), ...stem(music, musicAuto, 1));
const tk = [ticks.L.map((v) => v * db(TICK_DB)), ticks.R.map((v) => v * db(TICK_DB))];
writeWav(join(outDir, 'ticks.wav'), ...tk);
const clipped = writeWav(join(outDir, 'mix.wav'), mix.L, mix.R);
copyFileSync(join(outDir, 'mix.wav'), join(publicDir, 'mix-v2.wav'));
let over = 0;
for (let n = 0; n < N; n++) if (Math.abs(mix.L[n]) >= 1 || Math.abs(mix.R[n]) >= 1) over++;
console.log(`mix written: ${clipped} samples clamped when converting to 24-bit, ${over} samples at or above full scale`);
