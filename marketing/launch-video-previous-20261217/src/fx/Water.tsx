// Water that is felt more than seen: faint caustic lines (feTurbulence warped by feDisplacementMap),
// drifting slowly, and the single soft ripple ring used twice in the film.
import React from 'react';
import {AbsoluteFill} from 'remotion';
import {easeOut, seg} from '../anim';

/** Keeps only a narrow band of the noise around its middle value: thin, wandering contour lines. */
const LINE_TABLE = Array.from({length: 61}, (_, i) => {
  const d = Math.abs(i - 30);
  return d === 0 ? 1 : d === 1 ? 0.45 : d === 2 ? 0.08 : 0;
}).join(' ');

const CausticLayer: React.FC<{id: string; frame: number; freq: string; seed: number; drift: [number, number]; warpDrift: [number, number]}> = ({
  id,
  frame,
  freq,
  seed,
  drift,
  warpDrift,
}) => {
  const t = frame / 30;
  const disp = 34 + 12 * Math.sin(t * 0.37 + seed);
  return (
    <svg width={1920} height={1080} style={{position: 'absolute', inset: 0}}>
      <defs>
        <filter id={id} filterUnits="userSpaceOnUse" x={-300} y={-300} width={2600} height={1700} colorInterpolationFilters="sRGB">
          <feTurbulence type="fractalNoise" baseFrequency={freq} numOctaves={2} seed={seed} result="noise" />
          <feTurbulence type="fractalNoise" baseFrequency="0.006" numOctaves={1} seed={seed + 11} result="warp" />
          <feOffset in="warp" dx={warpDrift[0] * t} dy={warpDrift[1] * t} result="warpMoved" />
          <feDisplacementMap in="noise" in2="warpMoved" scale={disp} xChannelSelector="R" yChannelSelector="G" result="bent" />
          <feColorMatrix in="bent" type="matrix" values="0 0 0 0 0.949  0 0 0 0 0.929  0 0 0 0 0.878  1 0 0 0 0" result="lines" />
          <feComponentTransfer in="lines" result="thin">
            <feFuncA type="table" tableValues={LINE_TABLE} />
          </feComponentTransfer>
          <feGaussianBlur in="thin" stdDeviation={0.9} />
        </filter>
      </defs>
      <g transform={`translate(${drift[0] * t} ${drift[1] * t})`}>
        <rect x={-300} y={-300} width={2600} height={1700} filter={`url(#${id})`} />
      </g>
    </svg>
  );
};

export const WaterTexture: React.FC<{frame: number; strength: number}> = ({frame, strength}) => {
  if (strength <= 0.0005) return null;
  return (
    <AbsoluteFill style={{opacity: strength, mixBlendMode: 'screen'}}>
      <CausticLayer id="w1" frame={frame} freq="0.0026 0.0044" seed={4} drift={[-6, -2.5]} warpDrift={[3, 2]} />
      <AbsoluteFill style={{opacity: 0.7}}>
        <CausticLayer id="w2" frame={frame} freq="0.0041 0.0031" seed={9} drift={[4.5, -3.5]} warpDrift={[-2.5, 1.5]} />
      </AbsoluteFill>
    </AbsoluteFill>
  );
};

/** A single soft ring spreading out from a point and fading over 1.5 s. */
export const Ripple: React.FC<{frame: number; start: number; x: number; y: number; from?: number; to?: number}> = ({
  frame,
  start,
  x,
  y,
  from = 120,
  to = 470,
}) => {
  const dur = 45;
  const local = frame - start;
  if (local < 0 || local > dur) return null;
  const t = seg(local, 0, dur, easeOut);
  const r = from + (to - from) * t;
  const opacity = 0.24 * Math.min(1, local / 5) * (1 - seg(local, 0, dur, (v) => v));
  return (
    <svg width={1920} height={1080} style={{position: 'absolute', inset: 0, filter: 'blur(0.8px)'}}>
      <circle cx={x} cy={y} r={r} fill="none" stroke="#F2EDE0" strokeWidth={1.6 - 0.8 * t} opacity={opacity} />
    </svg>
  );
};
