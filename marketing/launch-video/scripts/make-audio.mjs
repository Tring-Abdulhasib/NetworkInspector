import { copyFileSync, mkdirSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const sampleRate = 48_000;
const framesPerSecond = 30;
const duration = 90;
const sampleCount = duration * sampleRate;
const tau = 2 * Math.PI;

const music = new Float32Array(sampleCount * 2);
const water = new Float32Array(sampleCount * 2);
const mix = new Float32Array(sampleCount * 2);

function sampleAt(seconds) {
  return Math.round(seconds * sampleRate);
}

function secondsAtFrame(frame) {
  return frame / framesPerSecond;
}

function smooth(value) {
  const amount = Math.min(1, Math.max(0, value));
  return amount * amount * (3 - 2 * amount);
}

function gainAtDb(db) {
  return 10 ** (db / 20);
}

function randomGenerator(seed) {
  return function next() {
    seed = (Math.imul(seed, 1_664_525) + 1_013_904_223) >>> 0;
    return seed / 2_147_483_648 - 1;
  };
}

function addTone({ start, end, midi, gain, pan, attack, release }) {
  const frequency = 440 * 2 ** ((midi - 69) / 12);
  const pitch = tau * frequency / sampleRate;
  const secondaryPitch = tau * (frequency + 0.11 + (midi % 5) * 0.019) / sampleRate;
  const phase = (midi * 1.689) % tau;
  const startSample = sampleAt(start);
  const endSample = Math.min(sampleCount, sampleAt(end));

  for (let sample = startSample; sample < endSample; sample++) {
    const age = (sample - startSample) / sampleRate;
    const remaining = (endSample - sample) / sampleRate;
    const level = gain * smooth(age / attack) * smooth(remaining / release);
    const angle = pitch * sample + phase;
    const triangle = Math.sin(angle) - Math.sin(3 * angle) / 9 + Math.sin(5 * angle) / 25;
    const core = 0.8 * triangle + 0.12 * Math.sin(2 * angle + phase);
    const detuned = 0.13 * Math.sin(secondaryPitch * sample - phase);
    music[sample * 2] += level * ((1 - pan) * core + detuned);
    music[sample * 2 + 1] += level * ((1 + pan) * core - 0.7 * detuned);
  }
}

// A single A2 hangs underneath the opening until the pad enters.
const padStart = secondsAtFrame(378);
addTone({ start: 0, end: padStart + 1.1, midi: 45, gain: 0.037, pan: 0, attack: 2.3, release: 1.7 });

const voicings = {
  'D add 9': [
    [38, 0.036, 0], [45, 0.027, -0.15], [54, 0.024, 0.21], [57, 0.016, -0.24], [64, 0.008, 0.25],
  ],
  'G major 7/D': [
    [38, 0.036, 0], [43, 0.018, -0.12], [47, 0.025, 0.19], [54, 0.026, 0.21], [62, 0.009, -0.27],
  ],
  'B minor 7': [
    [35, 0.030, 0], [42, 0.024, -0.10], [50, 0.025, 0.21], [57, 0.018, -0.24], [66, 0.008, 0.27],
  ],
  'A sus 4': [
    [33, 0.030, 0], [40, 0.021, -0.15], [45, 0.018, 0.12], [50, 0.022, -0.25], [64, 0.010, 0.25],
  ],
};

const chords = [
  { start: padStart, name: 'D add 9' },
  { start: 22.6, name: 'G major 7/D' },
  { start: 32.6, name: 'B minor 7' },
  { start: 42.6, name: 'A sus 4' },
  { start: 52.6, name: 'D add 9' },
  { start: 62.6, name: 'G major 7/D' },
  { start: 72.6, name: 'A sus 4' },
  { start: 81.6, name: 'D add 9' },
];

for (const [index, chord] of chords.entries()) {
  const nextChord = chords[index + 1];
  const end = nextChord ? nextChord.start + 2.2 : 89.04;
  for (const [midi, gain, pan] of voicings[chord.name]) {
    addTone({ start: chord.start, end, midi, gain, pan, attack: 2.0, release: 2.2 });
  }
}

for (let sample = sampleAt(81.6); sample < sampleCount; sample++) {
  const time = sample / sampleRate;
  const gain = (1 - 0.57 * smooth((time - 81.6) / 5.1)) * (1 - smooth((time - 87.0) / 2.37));
  music[sample * 2] *= gain;
  music[sample * 2 + 1] *= gain;
}

// A soft sine strike at each reveal. The octave partial dies out first.
for (const { frame, frequency, gain } of [
  { frame: 390, frequency: 880, gain: 0.020 },
  { frame: 2610, frequency: 1174.659, gain: 0.023 },
]) {
  const start = sampleAt(secondsAtFrame(frame));
  const end = Math.min(sampleCount, start + sampleAt(1.5));
  for (let sample = start; sample < end; sample++) {
    const age = (sample - start) / sampleRate;
    const envelope = gain * smooth(age / 0.014) * Math.exp(-age / 0.24) * (1 - smooth((age - 1.1) / 0.4));
    const angle = tau * frequency * age;
    const signal = envelope * (Math.sin(angle) + 0.09 * Math.exp(-age / 0.05) * Math.sin(2 * angle));
    music[sample * 2] += signal * 0.94;
    music[sample * 2 + 1] += signal;
  }
}

function addRoom(track) {
  const earlyReflections = [
    [0.029, 0.042, 0.015], [0.047, 0.016, 0.046], [0.066, 0.025, 0.020],
    [0.091, 0.019, 0.028], [0.129, 0.017, 0.011], [0.167, 0.012, 0.016],
    [0.204, 0.009, 0.012], [0.296, 0.005, 0.003],
  ].map(([delay, left, right], index) => ({ delay: sampleAt(delay) * 2, left, right, swap: index % 2 }));
  const damped = new Float32Array(track.length);

  for (let offset = 0; offset < track.length; offset += 2) {
    damped[offset] = 0.19 * track[offset] + 0.81 * (damped[offset - 2] ?? 0);
    damped[offset + 1] = 0.19 * track[offset + 1] + 0.81 * (damped[offset - 1] ?? 0);
  }

  for (const { delay, left, right, swap } of earlyReflections) {
    for (let offset = delay; offset < track.length; offset += 2) {
      track[offset] += left * damped[offset - delay + swap];
      track[offset + 1] += right * damped[offset - delay + (1 - swap)];
    }
  }
}

addRoom(music);

function biquad(cutoff, type) {
  const angle = tau * cutoff / sampleRate;
  const cosine = Math.cos(angle);
  const alpha = Math.sin(angle) / Math.SQRT2;
  const denominator = 1 + alpha;
  const first = type === 'highpass' ? (1 + cosine) / 2 : (1 - cosine) / 2;
  const b0 = first / denominator;
  const b1 = (type === 'highpass' ? -2 : 2) * b0;
  const a1 = -2 * cosine / denominator;
  const a2 = (1 - alpha) / denominator;
  let state1 = 0;
  let state2 = 0;

  return function process(input) {
    const output = input * b0 + state1;
    state1 = input * b1 - output * a1 + state2;
    state2 = input * b0 - output * a2;
    return output;
  };
}

function streamNoise(random) {
  const highpass = biquad(310, 'highpass');
  const lowpass = biquad(2740, 'lowpass');
  const eddy = biquad(780, 'lowpass');
  let brown = 0;
  let pink = 0;

  return function next(time) {
    const white = random();
    brown = 0.994 * brown + 0.083 * white;
    pink = 0.935 * pink + 0.21 * white;
    const flow = lowpass(highpass(0.64 * brown + 0.36 * pink));
    const current = 0.8 + 0.17 * Math.sin(tau * 0.31 * time + 1.2);
    return 0.67 * flow + current * eddy(flow);
  };
}

function variedFlow(random) {
  let start = 0;
  let end = 0;
  let from = 1;
  let to = 1;

  return function level(time) {
    if (time >= end) {
      start = end;
      end += 4.8 + 2 * random();
      from = to;
      to = 1 + 0.28 * random();
    }
    return from + (to - from) * smooth((time - start) / (end - start));
  };
}

const stream = streamNoise(randomGenerator(193541));
const leftBank = streamNoise(randomGenerator(260891));
const rightBank = streamNoise(randomGenerator(934151));
const flowLevel = variedFlow(randomGenerator(6864));

for (let sample = 0; sample < sampleCount; sample++) {
  const time = sample / sampleRate;
  const opening = 1 - smooth((time - padStart) / 5);
  const closing = smooth((time - 81.2) / 5.1);
  const level = 0.32 * (1 + 0.25 * opening + 0.32 * closing) * flowLevel(time);
  const center = stream(time);
  water[sample * 2] = level * (0.81 * center + 0.30 * leftBank(time));
  water[sample * 2 + 1] = level * (0.81 * center + 0.30 * rightBank(time));
}

const droplets = [
  [3.45, 1750, 0.010, -0.28], [9.92, 2230, 0.009, 0.20], [15.19, 1370, 0.010, -0.15],
  [23.12, 1990, 0.007, 0.33], [28.30, 1510, 0.008, -0.28], [34.64, 2380, 0.007, 0.17],
  [41.90, 1880, 0.008, -0.08], [46.47, 1450, 0.008, 0.29], [53.42, 2160, 0.007, -0.20],
  [60.87, 1720, 0.008, 0.12], [65.36, 2280, 0.007, -0.28], [72.11, 1290, 0.008, 0.22],
  [79.52, 1850, 0.007, 0.12], [84.14, 1590, 0.010, -0.24], [88.59, 2050, 0.008, 0.15],
];

for (const [time, frequency, gain, pan] of droplets) {
  const start = sampleAt(time);
  const end = start + sampleAt(0.20);
  for (let sample = start; sample < end; sample++) {
    const age = (sample - start) / sampleRate;
    const level = gain * smooth(age / 0.005) * Math.exp(-age / 0.030) * (1 - smooth((age - 0.14) / 0.06));
    const signal = level * Math.sin(tau * (frequency * age - 135 * age * age));
    water[sample * 2] += signal * (1 - pan);
    water[sample * 2 + 1] += signal * (1 + pan);
  }
}

const musicLevel = gainAtDb(9.1);
const waterLevel = gainAtDb(-3.2);

for (let sample = 0; sample < sampleCount; sample++) {
  const time = sample / sampleRate;
  const master = smooth(time / 1) * (1 - smooth((time - 87) / 3));
  for (let channel = 0; channel < 2; channel++) {
    const offset = sample * 2 + channel;
    music[offset] *= master * musicLevel;
    water[offset] *= master * waterLevel;
    mix[offset] = music[offset] + water[offset];
  }
}

function addTick(frame, seed) {
  const start = sampleAt(secondsAtFrame(frame));
  const length = sampleAt(0.042);
  const random = randomGenerator(seed);
  const highpass = biquad(720, 'highpass');
  const lowpass = biquad(2350, 'lowpass');
  const wave = new Float32Array(length);
  let peak = 0;

  for (let index = 0; index < length; index++) {
    const time = index / sampleRate;
    const noise = lowpass(highpass(random()));
    const tone = Math.sin(tau * (1_020 * time - 3_100 * time * time));
    const envelope = smooth(time / 0.0024) * Math.exp(-time / 0.0068) * (1 - smooth((time - 0.028) / 0.014));
    wave[index] = envelope * (0.55 * noise + 0.22 * tone);
    peak = Math.max(peak, Math.abs(wave[index]));
  }

  const scale = gainAtDb(-30) / peak;
  for (let index = 0; index < length; index++) {
    const offset = 2 * (start + index);
    mix[offset] += scale * wave[index];
    mix[offset + 1] += scale * wave[index];
  }
}

// Install Profile, Override response, Send.
addTick(1674, 920345);
addTick(2046, 524175);
addTick(2487, 760181);

function writeWav(destination, samples) {
  const channels = 2;
  const bytesPerSample = 3;
  const byteLength = samples.length * bytesPerSample;
  const file = Buffer.allocUnsafe(44 + byteLength);
  file.write('RIFF', 0);
  file.writeUInt32LE(36 + byteLength, 4);
  file.write('WAVEfmt ', 8);
  file.writeUInt32LE(16, 16);
  file.writeUInt16LE(1, 20);
  file.writeUInt16LE(channels, 22);
  file.writeUInt32LE(sampleRate, 24);
  file.writeUInt32LE(sampleRate * channels * bytesPerSample, 28);
  file.writeUInt16LE(channels * bytesPerSample, 32);
  file.writeUInt16LE(bytesPerSample * 8, 34);
  file.write('data', 36);
  file.writeUInt32LE(byteLength, 40);

  for (let index = 0; index < samples.length; index++) {
    const sample = samples[index];
    if (!Number.isFinite(sample) || Math.abs(sample) >= 1) {
      throw new Error(`Invalid audio sample at offset ${index} while writing ${destination}`);
    }
    file.writeIntLE(Math.round(sample * 0x7fffff), 44 + index * bytesPerSample, 3);
  }
  writeFileSync(destination, file);
}

const audioFolder = fileURLToPath(new URL('../out/audio/', import.meta.url));
const mediaFolder = fileURLToPath(new URL('../public/audio/', import.meta.url));
mkdirSync(audioFolder, { recursive: true });
mkdirSync(mediaFolder, { recursive: true });
writeWav(audioFolder + 'music-bed.wav', music);
writeWav(audioFolder + 'water-layer.wav', water);
writeWav(audioFolder + 'mix.wav', mix);
copyFileSync(audioFolder + 'mix.wav', mediaFolder + 'mix.wav');
