// Version 2's building blocks: the ivory grid paper, the camera's world, written-on title cards,
// the dove mask and zoom-through transitions, and the thin ash ripple.
import React from 'react';
import {AbsoluteFill, Easing} from 'remotion';
import {easeOut, seg} from '../anim';
import {beak, BIRD_CENTER, BIRD_WIDTH, body, DOVE_OFFSET, farWing, nearWing, tail} from '../dove/paths';
import {fonts} from '../theme';
import {moveEase, Pose, Rect, scaleOf} from './cam';

export const C = {
  ivory: '#F2EDE0',
  card: '#FAF8F2',
  ash: '#2B3340',
};

/** The main background: ivory with a very faint 40 px grid (ash at 3.5 %); ash with an ivory grid in the dark beat. */
export const Paper: React.FC<{dark?: boolean; grid?: boolean}> = ({dark, grid = true}) => {
  const line = dark ? 'rgba(242,237,224,0.035)' : 'rgba(43,51,64,0.035)';
  return (
    <AbsoluteFill
      style={{
        backgroundColor: dark ? C.ash : C.ivory,
        backgroundImage: grid ? `linear-gradient(to right, ${line} 1px, transparent 1px), linear-gradient(to bottom, ${line} 1px, transparent 1px)` : undefined,
        backgroundSize: '40px 40px',
        backgroundPosition: '20px 20px',
      }}
    />
  );
};

/** Draws its children in window coordinates, framed by the camera pose, with the window's soft shadow. */
export const World: React.FC<{pose: Pose; children: React.ReactNode; shadow?: boolean; dark?: boolean}> = ({pose: camPose, children, shadow = true, dark}) => {
  // The measuring composition pins the camera to the whole window, so layout can be read in window coordinates.
  const pose: Pose = (globalThis as {__measurePose?: Pose}).__measurePose ?? camPose;
  const s = scaleOf(pose);
  return (
    <div
      style={{
        position: 'absolute',
        left: 0,
        top: 0,
        width: 1440,
        height: 900,
        transformOrigin: '0 0',
        transform: `translate(${960 - pose.x * s}px, ${540 - pose.y * s}px) scale(${s})`,
      }}
    >
      {shadow ? (
        <div
          style={{
            position: 'absolute',
            inset: 0,
            borderRadius: 14,
            boxShadow: `0 ${30 / s}px ${80 / s}px rgba(${dark ? '0,0,0,0.35' : '43,51,64,0.18'})`,
          }}
        />
      ) : null}
      {children}
    </div>
  );
};

/** Words that write on one by one: about 4 frames apart, each rising 10 px as it fades in. */
export const Words: React.FC<{
  f: number;
  lines: string[];
  start?: number;
  size?: number;
  weight?: 400 | 500 | 600;
  color?: string;
  family?: string;
  lineHeight?: number;
  gap?: number;
  letterSpacing?: string;
}> = ({f, lines, start = 0, size = 84, weight = 500, color = C.ash, family = fonts.serif, lineHeight = 1.14, gap = 4, letterSpacing = '-0.012em'}) => {
  let i = 0;
  return (
    <div style={{textAlign: 'center', fontFamily: family, fontSize: size, fontWeight: weight, color, lineHeight, letterSpacing}}>
      {lines.map((line, li) => (
        <div key={li} style={{whiteSpace: 'nowrap'}}>
          {line.split(' ').map((w, wi, all) => {
            const t = seg(f, start + gap * i, start + gap * i + 10, easeOut);
            i++;
            return (
              <span key={wi} style={{display: 'inline-block', opacity: t, transform: `translateY(${(1 - t) * 10}px)`}}>
                {w}
                {wi < all.length - 1 ? ' ' : ''}
              </span>
            );
          })}
        </div>
      ))}
    </div>
  );
};

/** A plain title or caption card: one or two short serif lines, written on, centred. */
export const Card: React.FC<{f: number; lines: string[]; dark?: boolean; caption?: boolean; start?: number; children?: React.ReactNode}> = ({
  f,
  lines,
  dark,
  caption,
  start = 2,
  children,
}) => (
  <AbsoluteFill style={{backgroundColor: dark ? C.ash : C.card}}>
    <AbsoluteFill style={{alignItems: 'center', justifyContent: 'center'}}>
      <Words f={f} lines={lines} start={start} size={caption ? 60 : 84} weight={caption ? 400 : 500} color={dark ? C.ivory : C.ash} />
    </AbsoluteFill>
    {children}
  </AbsoluteFill>
);

/** The dove's silhouette (wings in the icon's pose) as SVG paths. A clipPath can't hold a <g>, so each path carries the transform. */
const DovePaths: React.FC<{transform: string}> = ({transform}) => (
  <>
    {[farWing, tail, body, beak, nearWing].map((d, i) => (
      <path key={i} d={d} transform={`${transform} translate(${DOVE_OFFSET.x} ${DOVE_OFFSET.y})`} />
    ))}
  </>
);

/**
 * The dove mask: the dove's silhouette grows from `startWidth` px at (cx, cy) until its body fills the frame,
 * and a round blob grown from the body finishes the fill. The next scene shows inside the shape. Early on the
 * shape is tinted (so it reads as a dove), and the tint gives way to the scene as it grows.
 */
export const DoveMask: React.FC<{
  t: number;
  cx: number;
  cy: number;
  startWidth?: number;
  tint: string;
  startOpacity?: number;
  children: React.ReactNode;
}> = ({t, cx, cy, startWidth = 120, tint, startOpacity = 0.42, children}) => {
  const e = moveEase(Math.max(0, Math.min(1, t)));
  const width = startWidth * Math.pow(5200 / startWidth, e);
  const k = width / BIRD_WIDTH;
  const far = Math.max(Math.hypot(cx, cy), Math.hypot(1920 - cx, cy), Math.hypot(cx, 1080 - cy), Math.hypot(1920 - cx, 1080 - cy));
  const blob = Math.pow(Math.max(0, (e - 0.3) / 0.7), 1.3) * far * 1.04;
  const id = `dove-mask-${Math.round(cx)}-${Math.round(cy)}`;
  const groupOpacity = startOpacity + (1 - startOpacity) * seg(t, 0, 0.3, (v) => v);
  const tintOpacity = 1 - seg(t, 0.28, 0.82, Easing.bezier(0.45, 0, 0.55, 1));
  return (
    <>
      <svg width={1920} height={1080} style={{position: 'absolute', left: 0, top: 0}}>
        <defs>
          <clipPath id={id} clipPathUnits="userSpaceOnUse">
            <DovePaths transform={`translate(${cx} ${cy}) scale(${k}) translate(${-BIRD_CENTER.x} ${-BIRD_CENTER.y})`} />
            {blob > 0 ? <circle cx={cx} cy={cy} r={blob} /> : null}
          </clipPath>
        </defs>
      </svg>
      <AbsoluteFill style={{clipPath: `url(#${id})`, opacity: groupOpacity}}>
        {children}
        {tintOpacity > 0.001 ? <AbsoluteFill style={{backgroundColor: tint, opacity: tintOpacity}} /> : null}
      </AbsoluteFill>
    </>
  );
};

/** Zoom-through: the next scene shows inside a rectangle that grows from a UI element to the whole frame. */
export const RectReveal: React.FC<{t: number; from: Rect; children: React.ReactNode}> = ({t, from, children}) => {
  const e = moveEase(Math.max(0, Math.min(1, t)));
  const x0 = from.x + (-2 - from.x) * e;
  const y0 = from.y + (-2 - from.y) * e;
  const x1 = from.x + from.w + (1922 - from.x - from.w) * e;
  const y1 = from.y + from.h + (1082 - from.y - from.h) * e;
  const r = (from.r ?? 0) * (1 - e);
  const inner = 1.1 - 0.1 * e;
  return (
    <AbsoluteFill
      style={{
        clipPath: `inset(${y0}px ${1920 - x1}px ${1080 - y1}px ${x0}px round ${r}px)`,
        opacity: seg(t, 0, 0.3, (v) => v),
      }}
    >
      <AbsoluteFill style={{transform: `scale(${inner})`}}>{children}</AbsoluteFill>
    </AbsoluteFill>
  );
};

/** One thin ash ring spreading from a point (8–10 % on ivory), over 1.5 s. */
export const Ring: React.FC<{f: number; start: number; x: number; y: number; from: number; to: number}> = ({f, start, x, y, from, to}) => {
  const local = f - start;
  if (local < 0 || local > 45) return null;
  const t = seg(local, 0, 45, easeOut);
  const opacity = 0.095 * Math.min(1, local / 4) * (1 - seg(local, 8, 45, (v) => v));
  return (
    <svg width={1920} height={1080} style={{position: 'absolute', left: 0, top: 0}}>
      <circle cx={x} cy={y} r={from + (to - from) * t} fill="none" stroke={C.ash} strokeWidth={2 - 0.8 * t} opacity={opacity} />
    </svg>
  );
};


/** One stretch of a world's focus: everything in the window outside `rect` fades to the window's background. */
export type FocusSpan = {from: number; to: number; rect: Rect; cutIn?: boolean; cutOut?: boolean};

const rgba = (hex: string, a: number) => {
  const v = parseInt(hex.slice(1), 16);
  return `rgba(${(v >> 16) & 255},${(v >> 8) & 255},${v & 255},${a})`;
};

/**
 * Draws, in window coordinates, a veil over the window outside each active span's rectangle (soft-edged), so a
 * close-up shows its subject and nothing half-cut beside it. Spans fade in and out over 8 frames unless they
 * start or end on a cut.
 */
export const Focus: React.FC<{f: number; spans: FocusSpan[]; bg: string}> = ({f, spans, bg}) => (
  <div style={{position: 'absolute', left: 0, top: 0, width: 1440, height: 900, overflow: 'hidden', borderRadius: 14, pointerEvents: 'none'}}>
    {spans.map((s, i) => {
      if (f < s.from || f >= s.to) return null;
      const t = (s.cutIn ? 1 : seg(f, s.from, s.from + 8)) * (s.cutOut ? 1 : 1 - seg(f, s.to - 8, s.to));
      if (t <= 0) return null;
      const c = rgba(bg, 0.95 * t);
      return (
        <div
          key={i}
          style={{
            position: 'absolute',
            left: s.rect.x,
            top: s.rect.y,
            width: s.rect.w,
            height: s.rect.h,
            borderRadius: 10,
            boxShadow: `0 0 16px 10px ${c}, 0 0 0 3000px ${c}`,
          }}
        />
      );
    })}
  </div>
);
