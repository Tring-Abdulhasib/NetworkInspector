// Version 2's virtual camera: keyframes of {frame, x, y, zoom} over the world (the app window in its own
// 1440×900 coordinates, plus anything placed beside it). x, y is the world point at the centre of the
// frame; z = 1 frames the whole window. Moves ease with cubic-bezier(0.65, 0, 0.35, 1); between moves the
// camera drifts (by default it pushes in 1 % a second), so it is never perfectly still.
import {Easing} from 'remotion';

/** Screen pixels per window pixel when the whole window is framed (z = 1): 1584 × 990 on screen. */
export const FIT = 1.1;
export const moveEase = Easing.bezier(0.65, 0, 0.35, 1);
export const pushEase = Easing.bezier(0.55, 0, 0.9, 0.6);

export type Pose = {x: number; y: number; z: number};
export type Key = Pose & {
  /** Frame (relative to the section) at which this key starts. */
  f: number;
  /** Frames to move here from the previous key; 0 (the default) is a hard cut. */
  d?: number;
  ease?: (t: number) => number;
  /** Drift after arriving, per second: world px for x and y, a fraction for z (default 0.01). */
  drift?: {x?: number; y?: number; z?: number};
  /** Let this shot show past the window's edges (otherwise close-ups stay inside the window). */
  free?: boolean;
};

/** When the window is larger than the frame, keep the frame inside the window, so close-ups are all UI. */
const inside = (p: Pose): Pose => {
  const s = FIT * p.z;
  const hw = 960 / s;
  const hh = 540 / s;
  const x = 1440 > 2 * hw ? Math.min(1440 - hw, Math.max(hw, p.x)) : p.x;
  const y = 900 > 2 * hh ? Math.min(900 - hh, Math.max(hh, p.y)) : p.y;
  return {x, y, z: p.z};
};

const settled = (k: Key, f: number): Pose => {
  const t = Math.max(0, (f - (k.f + (k.d ?? 0))) / 30);
  return {x: k.x + (k.drift?.x ?? 0) * t, y: k.y + (k.drift?.y ?? 0) * t, z: k.z * (1 + (k.drift?.z ?? 0.01) * t)};
};

export const poseAt = (keys: Key[], f: number): Pose => {
  let i = 0;
  while (i + 1 < keys.length && keys[i + 1].f <= f) i++;
  const p = rawPose(keys, f);
  return keys[i].free ? p : inside(p);
};

const rawPose = (keys: Key[], f: number): Pose => {
  let i = 0;
  while (i + 1 < keys.length && keys[i + 1].f <= f) i++;
  const k = keys[i];
  if (f < k.f) return {x: k.x, y: k.y, z: k.z};
  const d = k.d ?? 0;
  if (i === 0 || d === 0 || f >= k.f + d) return settled(k, f);
  const from = settled(keys[i - 1], k.f);
  const t = (k.ease ?? moveEase)(Math.min(1, (f - k.f) / d));
  return {
    x: from.x + (k.x - from.x) * t,
    y: from.y + (k.y - from.y) * t,
    z: from.z * Math.pow(k.z / from.z, t),
  };
};

export type Rect = {x: number; y: number; w: number; h: number; r?: number};

export const scaleOf = (p: Pose) => FIT * p.z;

/** A world rectangle on screen. */
export const rectOnScreen = (p: Pose, r: Rect): Rect => {
  const s = scaleOf(p);
  return {x: (r.x - p.x) * s + 960, y: (r.y - p.y) * s + 540, w: r.w * s, h: r.h * s, r: (r.r ?? 0) * s};
};
