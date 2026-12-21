// Version 3 audio, synthesised from nothing, in Float64 throughout. No water and no sustained sounds
// (nothing rings longer than about 1 s): a rhythmic track at 100 BPM in D major.
//   - drums: a soft sine kick (120 → 50 Hz in 80 ms) on 1 and 3, a band-passed snap on 2 and 4, closed hats
//     (high-passed noise) on sixteenths in the features and eighths in the hook, with off-beat accents.
//   - a plucked marimba-like arpeggio on sixteenths (D, Bm, G, A, one chord a bar) and a plucked bass on eighths.
//   - transitions: a filtered-noise riser over the 10 frames before the dove mask, each hard cut on the downbeat and each zoom-through, and a hit
//     (kick, snap and a pluck chord) on the cut frame.
//   - title cards: the drums and bass drop out for one beat as each card writes on.
//   - the Composer is half-time (kick on 1 only) with a low-passed pluck; the end card is one hit on the logo
//     and a short pluck echo (under 1.5 s), then silence.
//   - four soft UI ticks.
// Every sound starts and ends with a window that reaches zero. The bus is a look-ahead limiter and a soft
// knee, set to about -15.5 LUFS with true peaks under -1.5 dBTP, written as 24-bit WAV with TPDF dither.
//
//   node scripts/make-audio-v3.mjs

import {execFileSync} from 'node:child_process';
import {copyFileSync, mkdirSync, unlinkSync, writeFileSync} from 'node:fs';
import {dirname, join} from 'node:path';
import {fileURLToPath} from 'node:url';
import T from '../src/v3/timeline.json' with {type: 'json'};

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const outDir = join(root, 'out', 'audio-v3');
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

const TARGET_LUFS = -15.5;
const CEILING_DB = -2.4; // limiter ceiling; the soft knee tops out 0.6 dB above it, under -1.5 dBTP
const TICK_DB = -27;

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


/** Smooth value noise in [-1, 1] at about `rate` Hz (cosine-interpolated, so its slope is continuous). */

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


// ---------- instruments (each writes one windowed note into a stereo bus) ----------

class Bus {
  constructor() {
    this.L = new Float64Array(N);
    this.R = new Float64Array(N);
  }
  add(a, i, v, p = 0) {
    const n = a + i;
    if (n < 0 || n >= N) return;
    const [l, r] = pan(p);
    this.L[n] += v * l;
    this.R[n] += v * r;
  }
}

/** Writes `len` seconds of `fn(t)` at t0, with a raised-cosine attack and a raised-cosine fall to exactly 0. */
function note(bus, t0, len, att, rel, p, fn) {
  const a = Math.round(t0 * SR);
  const n = Math.floor(len * SR);
  const attN = Math.max(1, Math.floor(att * SR));
  const relN = Math.max(1, Math.floor(rel * SR));
  for (let i = 0; i <= n; i++) {
    const env = rise(i, attN) * (i > n - relN ? fall(i - (n - relN), relN) : 1);
    bus.add(a, i, fn(i / SR) * env, p);
  }
}

/** A soft, rounded kick: a sine gliding from 120 Hz to 50 Hz over 80 ms. */
function kick(bus, t0, amp) {
  let ph = 0;
  note(bus, t0, 0.24, 0.003, 0.04, 0, (t) => {
    const f = 50 + 70 * Math.exp(-t / 0.028);
    ph += (TAU * f) / SR;
    return Math.sin(ph) * Math.exp(-t / 0.075) * amp;
  });
}

/** A soft snap: noise through two band-passes around 1.5 and 2.4 kHz, 2 ms attack, about 80 ms decay. */
function snap(bus, t0, amp, seed) {
  const r = rng(seed);
  const a = new Biquad('bandpass', 1500, 1.1);
  const b = new Biquad('bandpass', 2400, 1.4);
  note(bus, t0, 0.13, 0.002, 0.03, 0.08, (t) => {
    const x = r() * 2 - 1;
    return (a.run(x) * 0.9 + b.run(x) * 0.7) * Math.exp(-t / 0.032) * amp * 2.2;
  });
}

/** A closed hat: noise high-passed above 7 kHz, about 30 ms. */
function hat(bus, t0, amp, seed, p) {
  const r = rng(seed);
  const h1 = new Biquad('highpass', 7000, 0.8);
  const h2 = new Biquad('highpass', 7000, 0.8);
  note(bus, t0, 0.05, 0.001, 0.012, p, (t) => h2.run(h1.run(r() * 2 - 1)) * Math.exp(-t / 0.011) * amp);
}

/** A marimba-like pluck: fundamental, a quick 2nd harmonic and a bright 4th-partial transient; about 200 ms. */
function pluck(bus, midi, t0, amp, p = 0) {
  const w = TAU * hz(midi);
  note(bus, t0, 0.3, 0.003, 0.05, p, (t) =>
    (Math.sin(w * t) * Math.exp(-t / 0.085) + 0.28 * Math.sin(2 * w * t) * Math.exp(-t / 0.04) + 0.1 * Math.sin(3.98 * w * t) * Math.exp(-t / 0.012)) * amp,
  );
}

/** A plucked bass note: sine plus a little 2nd and 3rd harmonic, gone within 150 ms. */
function bass(bus, midi, t0, amp) {
  const w = TAU * hz(midi);
  note(bus, t0, 0.17, 0.004, 0.035, 0, (t) =>
    (Math.sin(w * t) + 0.4 * Math.sin(2 * w * t) * Math.exp(-t / 0.045) + 0.12 * Math.sin(3 * w * t) * Math.exp(-t / 0.025)) * Math.exp(-t / 0.06) * amp,
  );
}

/** A riser: noise through a resonant band-pass sweeping 600 Hz → 7 kHz, swelling until the cut. */
function riser(bus, tCut, dur, amp, seed) {
  const r = rng(seed);
  // A TPT state-variable filter; its cutoff moves smoothly every sample (an exponential sweep).
  let ic1 = 0, ic2 = 0;
  const k = 1 / 2.2;
  note(bus, tCut - dur, dur, 0.02, 0.006, 0, (t) => {
    const u = t / dur;
    const fc = 600 * Math.pow(7000 / 600, u);
    const g = Math.tan((Math.PI * fc) / SR);
    const a1 = 1 / (1 + g * (g + k));
    const v0 = r() * 2 - 1;
    const v1 = a1 * ic1 + g * a1 * (v0 - ic2);
    const v2 = ic2 + g * v1;
    ic1 = 2 * v1 - ic1;
    ic2 = 2 * v2 - ic2;
    return v1 * k * u * u * amp * 3;
  });
}

const CHORDS = {
  D: {root: 50, tones: [74, 78, 81, 86]},
  Bm: {root: 47, tones: [71, 74, 78, 83]},
  G: {root: 43, tones: [67, 71, 74, 79]},
  A: {root: 45, tones: [69, 73, 76, 81]},
};
const LOOP = ['D', 'Bm', 'G', 'A'];
const chordAt = (frame) => CHORDS[LOOP[Math.floor(frame / T.bar) % 4]];
/** The arpeggio over one bar of sixteenths, as indexes into the chord's four tones. */
const ARP = [0, 1, 2, 3, 2, 1, 2, 3, 0, 2, 1, 3, 2, 1, 2, 1];

const SIXTEENTH = T.beat / 4; // 4.5 frames
const inCardBreath = (frame) => T.cards.some((c) => frame >= c && frame < c + T.beat);
const inDark = (frame) => frame >= T.darkFrom && frame < T.darkTo;
const HOOK_END = T.notAnymore;
const HITS = [T.notAnymore, ...T.masks, ...T.cuts, ...T.zooms];
const END = T.end;

function makeMusic() {
  const drums = new Bus();
  const plucks = new Bus();
  const darkPlucks = new Bus();
  const bassBus = new Bus();
  const fx = new Bus();
  let seed = 1;
  const r = rng(7);

  // The grid, one sixteenth at a time, up to the end card.
  for (let s = 0; s * SIXTEENTH < END; s++) {
    const frame = s * SIXTEENTH;
    const t = sec(frame);
    const step = s % 16; // position in the bar
    const beatIn = Math.floor(step / 4); // 0..3
    const sub = step % 4; // 0 = on the beat, 2 = the "&"
    const chord = chordAt(frame);
    const hook = frame < HOOK_END;
    const dark = inDark(frame);
    const breath = inCardBreath(frame);
    // A hit on this sixteenth replaces the grid's drums and bass (they'd stack).
    const onHit = HITS.some((c) => Math.abs(c - frame) < 0.5);
    const bar = Math.floor(frame / T.bar);
    const vary = 0.9 + 0.2 * r();

    // Pluck arpeggio: in the hook it builds from eighths to sixteenths.
    const tone = chord.tones[ARP[step]];
    let pv = 0.38;
    if (hook) pv = bar === 0 ? (sub % 2 === 0 ? 0.16 + 0.05 * (step / 16) : 0) : 0.2 + 0.05 * (bar - 1);
    if (breath) pv *= 0.75;
    if (pv > 0) {
      const accent = sub === 0 ? 1 : sub === 2 ? 0.85 : 0.7;
      pluck(dark ? darkPlucks : plucks, tone, t, pv * accent * vary, step % 2 ? 0.28 : -0.28);
    }
    if (breath || onHit) continue;

    // Hats: eighths in the hook (from bar 1), sixteenths in the features, eighths in the dark beat.
    const hatOn = hook ? bar >= 1 && sub % 2 === 0 : dark ? sub % 2 === 0 : true;
    if (hatOn) {
      const hv = sub === 2 ? 1 : sub === 0 ? 0.62 : 0.45;
      hat(drums, t, 0.13 * hv * vary, seed++, sub === 2 ? 0.2 : -0.12);
    }
    if (sub !== 0) {
      // Bass on the "&" of each beat (eighths) after the hook.
      if (!hook && sub === 2 && !dark) bass(bassBus, chord.root + (beatIn === 3 ? 12 : 0), t, 0.3 * vary);
      continue;
    }
    // On the beat.
    if (!hook) {
      if (dark) {
        if (beatIn === 0) kick(drums, t, 0.55);
        if (beatIn === 2) snap(drums, t, 0.5, seed++);
        if (beatIn === 0 || beatIn === 2) bass(bassBus, chord.root, t, 0.18);
      } else {
        if (beatIn === 0 || beatIn === 2) kick(drums, t, 0.5);
        if (beatIn === 1 || beatIn === 3) snap(drums, t, 0.48, seed++);
        bass(bassBus, chord.root, t, beatIn === 0 || beatIn === 2 ? 0.12 : 0.26);
      }
    } else if (bar === 2 && (beatIn === 1 || beatIn === 3)) {
      snap(drums, t, 0.3, seed++);
    }
  }

  // Transition accents: a riser over the 10 frames before each cut, and a hit on the cut frame.
  const hit = (frame, big = 1) => {
    const t = sec(frame);
    const chord = chordAt(frame);
    kick(fx, t, 0.5 * big);
    snap(fx, t, 0.5 * big, seed++);
    chord.tones.slice(0, 3).forEach((m, i) => pluck(fx, m - 12, t, 0.15 * big, (i - 1) * 0.3));
    bass(fx, chord.root, t, 0.12 * big);
  };
  const cuts = [T.notAnymore, ...T.masks, ...T.cuts, ...T.zooms];
  for (const c of cuts) {
    riser(fx, sec(c), sec(10), c === T.end ? 0.22 : 0.28, seed++);
    hit(c, 1);
  }

  // The end card: two beats of soft pluck, the hit on the logo, then a short echo of the D chord.
  for (let s = 0; s < 8; s++) {
    const frame = T.end + s * SIXTEENTH;
    if (s % 2 === 0) pluck(plucks, CHORDS.D.tones[ARP[s]], sec(frame), 0.17 * (1 - s / 10), s % 4 ? 0.28 : -0.28);
  }
  hit(T.endHit, 1);
  const tEnd = sec(T.endHit);
  [0.3, 0.6, 0.9, 1.2].forEach((d, k) => {
    CHORDS.D.tones.slice(0, 3).forEach((m, i) => pluck(fx, m, tEnd + d, 0.2 * Math.pow(0.5, k), (k % 2 ? 0.35 : -0.35) * (i - 1)));
  });

  // The dark beat's plucks are low-passed (a fixed filter over the whole bus; each note is windowed).
  const lpL = new Biquad('lowpass', 1400, 0.7), lpR = new Biquad('lowpass', 1400, 0.7);
  const lpL2 = new Biquad('lowpass', 1400, 0.7), lpR2 = new Biquad('lowpass', 1400, 0.7);
  for (let n = 0; n < N; n++) {
    darkPlucks.L[n] = lpL2.run(lpL.run(darkPlucks.L[n])) * 1.5;
    darkPlucks.R[n] = lpR2.run(lpR.run(darkPlucks.R[n])) * 1.5;
  }
  // A short room on the plucks only (0.5 s decay), mixed low.
  const wetL = reverb(plucks.L, {seconds: 0.5, damp: 0.45});
  const wetR = reverb(plucks.R, {seconds: 0.5, damp: 0.45, offset: 23});
  const L = new Float64Array(N);
  const R = new Float64Array(N);
  for (let n = 0; n < N; n++) {
    L[n] = drums.L[n] + plucks.L[n] + wetL[n] * 0.16 + darkPlucks.L[n] + bassBus.L[n] + fx.L[n];
    R[n] = drums.R[n] + plucks.R[n] + wetR[n] * 0.16 + darkPlucks.R[n] + bassBus.R[n] + fx.R[n];
  }
  return {L, R, stems: {drums, plucks, bass: bassBus, fx}};
}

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
  let deep = 0;
  let worst = 1;
  for (let n = 0; n < N; n++) {
    s = g[n] < s ? g[n] : s + (g[n] - s) * k;
    if (s < 0.999) reduced++;
    if (s < db(-3)) {
      deep++;
      const fr = Math.floor((n / SR) * 30);
      limit.frames = limit.frames ?? new Map();
      limit.frames.set(fr, Math.min(limit.frames.get(fr) ?? 0, 20 * Math.log10(s)));
    }
    worst = Math.min(worst, s);
    L[n] *= s;
    R[n] *= s;
  }
  limit.frameList = limit.frames; limit.frames = undefined;
  limit.last = {deep: deep / N, worstDb: 20 * Math.log10(worst)};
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

// ---------- build ----------

console.log('music…');
const music = makeMusic();
const ticks = makeTicks();

function premix(g) {
  const L = new Float64Array(N);
  const R = new Float64Array(N);
  const tk = db(TICK_DB);
  for (let n = 0; n < N; n++) {
    L[n] = music.L[n] * g + ticks.L[n] * tk;
    R[n] = music.R[n] * g + ticks.R[n] * tk;
  }
  return {L, R};
}

let gain = 1;
let mix;
let reduced = 0;
let m;
for (let pass = 0; pass < 6; pass++) {
  mix = premix(gain);
  reduced = limit(mix.L, mix.R, db(CEILING_DB));
  softKnee(mix.L, mix.R, db(CEILING_DB + 0.6));
  m = measure(mix.L, mix.R);
  console.log(`  pass ${pass + 1}: gain ${(20 * Math.log10(gain)).toFixed(2)} dB → ${m.I} LUFS, true peak ${m.peak} dBTP, limiter active ${(reduced * 100).toFixed(1)} % of samples, over 3 dB on ${(limit.last.deep * 100).toFixed(1)} %, deepest ${limit.last.worstDb.toFixed(1)} dB`);
  if (Math.abs(m.I - TARGET_LUFS) < 0.2 && m.peak < -1.5) break;
  gain *= db(TARGET_LUFS - m.I);
}

if (process.env.DEBUG) {
  const fl = [...(limit.frameList ?? new Map()).entries()];
  const bySec = new Map();
  for (const [fr, v] of fl) bySec.set(Math.floor(fr / 30), Math.min(bySec.get(Math.floor(fr / 30)) ?? 0, v));
  console.log('deep GR seconds:', [...bySec.entries()].map(([s, v]) => `${s}s:${v.toFixed(1)}`).join(' '));
  const mod = new Map();
  for (const [fr] of fl) mod.set(fr % 18, (mod.get(fr % 18) ?? 0) + 1);
  console.log('frame within beat:', [...mod.entries()].sort((a, b) => a[0] - b[0]).map(([k, v]) => `${k}:${v}`).join(' '));
}
// Stems before the bus, at the mix's gain, for reference.
for (const [name, b] of Object.entries(music.stems)) writeWav(join(outDir, `${name}.wav`), b.L.map((v) => v * gain), b.R.map((v) => v * gain));
const clipped = writeWav(join(outDir, 'mix.wav'), mix.L, mix.R);
copyFileSync(join(outDir, 'mix.wav'), join(publicDir, 'mix-v3.wav'));
let over = 0;
for (let n = 0; n < N; n++) if (Math.abs(mix.L[n]) >= 1 || Math.abs(mix.R[n]) >= 1) over++;
console.log(`mix written: ${clipped} samples clamped when converting to 24-bit, ${over} samples at or above full scale`);
