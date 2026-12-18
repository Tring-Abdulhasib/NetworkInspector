import {Easing, interpolate} from 'remotion';

/** The film's one ease-out curve. */
export const easeOut = Easing.bezier(0.22, 1, 0.36, 1);
/** A soft ease-in-out for camera moves and slow drifts. */
export const easeInOut = Easing.bezier(0.45, 0, 0.25, 1);

/** 0 → 1 between frames a and b, eased and clamped. */
export const seg = (frame: number, a: number, b: number, easing = easeOut) =>
  interpolate(frame, [a, b], [0, 1], {
    extrapolateLeft: 'clamp',
    extrapolateRight: 'clamp',
    easing,
  });

export const lerp = (a: number, b: number, t: number) => a + (b - a) * t;

export const clamp01 = (v: number) => Math.max(0, Math.min(1, v));

/**
 * Visibility of an element that fades up at `start` (over `dur` frames) and fades out at `end`
 * (over `outDur` frames). Returns opacity and a translateY in px.
 */
export const fadeUp = (
  frame: number,
  start: number,
  end = Infinity,
  {dur = 22, outDur = 15, dist = 16}: {dur?: number; outDur?: number; dist?: number} = {},
) => {
  const tin = seg(frame, start, start + dur);
  const tout = end === Infinity ? 0 : seg(frame, end, end + outDur, easeInOut);
  return {
    opacity: tin * (1 - tout),
    y: (1 - tin) * dist,
  };
};

/** Deterministic pseudo-random number in [0, 1) for an integer seed. */
export const rand = (seed: number) => {
  const x = Math.sin(seed * 12.9898 + 78.233) * 43758.5453;
  return x - Math.floor(x);
};
