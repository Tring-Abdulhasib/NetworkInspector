import {Easing, interpolate} from 'remotion';

const clamp = {extrapolateLeft: 'clamp', extrapolateRight: 'clamp'} as const;
const settle = Easing.bezier(0.22, 1, 0.36, 1);
const glide = Easing.bezier(0.45, 0, 0.55, 1);

export const linear = (frame: number, start: number, end: number) =>
  interpolate(frame, [start, end], [0, 1], clamp);
export const ease = (frame: number, start: number, end: number) =>
  settle(linear(frame, start, end));
export const smooth = (frame: number, start: number, end: number) =>
  glide(linear(frame, start, end));
export const mix = (from: number, to: number, progress: number) => from + (to - from) * progress;
export const fade = (frame: number, start: number, end?: number, duration = 22) =>
  ease(frame, start, start + duration) * (end === undefined ? 1 : 1 - smooth(frame, end, end + 16));
