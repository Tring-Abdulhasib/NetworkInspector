// One camera for the app window across every UI scene, as a function of the absolute frame. Every
// scene that draws the window asks this, so during a cross-dissolve both scenes put the window in
// exactly the same place and only the content dissolves.
import timing from './timing.json';
import {easeInOut, easeOut, lerp, seg} from './anim';

export const WINDOW_W = 1440;
export const WINDOW_H = 900;

type Base = {cx: number; cy: number; s: number};

const S = timing.scenes;

/** Where the window sits in each scene (stage pixels for its centre, and its scale). */
const shots: {start: number; end: number; base: Base}[] = [
  {start: S.s4, end: S.s5, base: {cx: 960, cy: 520, s: 0.9}},
  {start: S.s5, end: S.s6, base: {cx: 960, cy: 568, s: 0.86}},
  {start: S.s6, end: S.s7, base: {cx: 790, cy: 568, s: 0.8}},
  {start: S.s7, end: S.s8, base: {cx: 790, cy: 568, s: 0.8}},
  {start: S.s8, end: S.s9, base: {cx: 960, cy: 568, s: 0.86}},
  {start: S.s9, end: S.s10, base: {cx: 960, cy: 568, s: 0.86}},
];

/** Frames to move from one shot to the next. */
const MOVE = 26;
/** The slow push-in over each shot. */
const PUSH = 0.04;

export type Cam = {cx: number; cy: number; s: number; opacity: number; ty: number};

export const camera = (f: number): Cam => {
  if (f < S.s4) {
    return {...shots[0].base, opacity: 0, ty: 60};
  }
  if (f >= S.s10) {
    const last = shots[shots.length - 1].base;
    const t = seg(f, S.s10, S.s10 + 24, easeInOut);
    return {
      cx: last.cx,
      cy: last.cy,
      s: last.s * (1 + PUSH) * lerp(1, 0.93, t),
      opacity: 1 - t,
      ty: 0,
    };
  }
  const k = shots.findIndex((shot) => f >= shot.start && f < shot.end);
  const shot = shots[k];
  const local = f - shot.start;
  const len = shot.end - shot.start;
  if (k === 0) {
    const rise = seg(f, shot.start, shot.start + 32);
    const push = 1 + PUSH * seg(local, 0, len, easeInOut);
    return {...shot.base, s: shot.base.s * push, opacity: rise, ty: (1 - rise) * 60};
  }
  if (local < MOVE) {
    const prev = shots[k - 1].base;
    const t = seg(local, 0, MOVE, easeInOut);
    return {
      cx: lerp(prev.cx, shot.base.cx, t),
      cy: lerp(prev.cy, shot.base.cy, t),
      s: lerp(prev.s * (1 + PUSH), shot.base.s, t),
      opacity: 1,
      ty: 0,
    };
  }
  const push = 1 + PUSH * seg(local, MOVE, len, easeInOut);
  return {...shot.base, s: shot.base.s * push, opacity: 1, ty: 0};
};

/** Maps a point in window coordinates (0…1440, 0…900) to stage pixels. */
export const toStage = (cam: Cam, x: number, y: number) => ({
  x: cam.cx + (x - WINDOW_W / 2) * cam.s,
  y: cam.cy + cam.ty + (y - WINDOW_H / 2) * cam.s,
});

export {easeOut};
