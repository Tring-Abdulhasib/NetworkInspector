// The dove: an ivory silhouette of Pigeon's bird whose wings beat around the shoulder, and its passes.
import React from 'react';
import {Easing, interpolate} from 'remotion';
import {clamp01} from '../anim';
import {film} from '../theme';
import {beak, BIRD_CENTER, BIRD_WIDTH, body, DOVE_OFFSET, FAR_SHOULDER, farWing, NEAR_SHOULDER, nearWing, tail} from './paths';

export const DoveShape: React.FC<{size: number; wing: number; color?: string}> = ({size, wing, color = film.ivory}) => (
  <svg width={size} height={size} viewBox="0 0 1024 1024" style={{display: 'block', overflow: 'visible'}}>
    <g transform={`translate(${DOVE_OFFSET.x} ${DOVE_OFFSET.y})`} fill={color}>
      {/* A downstroke (wing > 0) brings the near wing tip down and back, and the far wing down and forward. */}
      <path d={farWing} transform={`rotate(${wing * 0.8} ${FAR_SHOULDER.x} ${FAR_SHOULDER.y})`} />
      <path d={tail} />
      <path d={body} />
      <path d={beak} />
      <path d={nearWing} transform={`rotate(${-wing} ${NEAR_SHOULDER.x} ${NEAR_SHOULDER.y})`} />
    </g>
  </svg>
);

type Pt = {x: number; y: number};

export type Pass = {
  start: number;
  dur: number;
  from: Pt;
  via: Pt;
  to: Pt;
  /** Bird width in px at the start and end of the pass. */
  width: [number, number];
  /** Flying right to left: the drawing is mirrored. */
  mirror?: boolean;
  /** Ends in the icon's pose (no rotation), ready to cross-fade into the icon. */
  settle?: boolean;
  peak?: number;
  /** Fraction of the pass over which it fades out at the end. */
  fadeOut?: number;
  /** Fill colour (ivory by default; version 2 uses ash on light backgrounds). */
  color?: string;
};

const smooth = (a: number, b: number, v: number) => {
  const t = clamp01((v - a) / (b - a));
  return t * t * (3 - 2 * t);
};

const quad = (a: Pt, c: Pt, b: Pt, u: number): Pt => ({
  x: (1 - u) * (1 - u) * a.x + 2 * (1 - u) * u * c.x + u * u * b.x,
  y: (1 - u) * (1 - u) * a.y + 2 * (1 - u) * u * c.y + u * u * b.y,
});

const tangent = (a: Pt, c: Pt, b: Pt, u: number): Pt => ({
  x: 2 * (1 - u) * (c.x - a.x) + 2 * u * (b.x - c.x),
  y: 2 * (1 - u) * (c.y - a.y) + 2 * u * (b.y - c.y),
});

/** One pass of the dove, drawn in stage pixels. Renders nothing outside its time. */
export const DovePass: React.FC<{frame: number; pass: Pass; fps?: number}> = ({frame, pass, fps = 30}) => {
  const local = frame - pass.start;
  if (local < 0 || local > pass.dur) return null;
  const u = local / pass.dur;
  const ease = pass.settle ? Easing.bezier(0.3, 0.1, 0.25, 1) : Easing.bezier(0.35, 0.05, 0.55, 0.95);
  const e = ease(u);
  const pos = quad(pass.from, pass.via, pass.to, e);
  const tan = tangent(pass.from, pass.via, pass.to, Math.min(0.999, Math.max(0.001, e)));
  const phi = (Math.atan2(tan.y, tan.x) * 180) / Math.PI;
  // The drawing flies up and to the right at about 18°.
  let theta = pass.mirror ? phi - 198 : phi + 18;
  theta = ((((theta + 180) % 360) + 360) % 360) - 180;
  theta = Math.max(-22, Math.min(22, theta));
  if (pass.settle) theta *= 1 - smooth(0.55, 0.95, u);

  // About 2.5 beats a second, ±16°, then a glide for the last third.
  const amp = 16 * (1 - smooth(0.58, 0.7, u));
  const wing = amp * Math.sin((local / fps) * 2.5 * Math.PI * 2);

  const peak = pass.peak ?? 0.45;
  const fadeOut = pass.fadeOut ?? 0.22;
  const opacity = peak * smooth(0, 0.16, u) * (1 - smooth(1 - fadeOut, 1, u));
  const width = interpolate(e, [0, 1], pass.width);
  const size = (width * 1024) / BIRD_WIDTH;
  const ox = (BIRD_CENTER.x / 1024) * size;
  const oy = (BIRD_CENTER.y / 1024) * size;
  return (
    <div
      style={{
        position: 'absolute',
        left: pos.x - ox,
        top: pos.y - oy,
        width: size,
        height: size,
        opacity,
        transformOrigin: `${ox}px ${oy}px`,
        transform: `rotate(${theta}deg) scaleX(${pass.mirror ? -1 : 1})`,
        filter: 'blur(0.4px)',
      }}
    >
      <DoveShape size={size} wing={wing} color={pass.color} />
    </div>
  );
};
