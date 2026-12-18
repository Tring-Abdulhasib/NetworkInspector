// The film's words: serif headlines in ivory, quieter secondary lines, small captions.
import React from 'react';
import {fadeUp} from '../anim';
import {film, fonts} from '../theme';

type Timed = {frame: number; start: number; end?: number};

/** A centred serif headline at a vertical position (its centre line). */
export const Headline: React.FC<
  Timed & {children: React.ReactNode; y: number; size?: number; weight?: 400 | 500; width?: number}
> = ({frame, start, end, children, y, size = 64, weight = 400, width = 1600}) => {
  const v = fadeUp(frame, start, end, {dur: 24, dist: 16});
  if (v.opacity <= 0.001) return null;
  return (
    <div
      style={{
        position: 'absolute',
        left: (1920 - width) / 2,
        width,
        top: y,
        transform: `translateY(calc(-50% + ${v.y}px))`,
        opacity: v.opacity,
        textAlign: 'center',
        fontFamily: fonts.serif,
        fontSize: size,
        fontWeight: weight,
        letterSpacing: '-0.01em',
        lineHeight: 1.12,
        color: film.ivory,
      }}
    >
      {children}
    </div>
  );
};

/** A centred secondary line in Inter, ivory shade at 85 %. */
export const Secondary: React.FC<Timed & {children: React.ReactNode; y: number; size?: number}> = ({frame, start, end, children, y, size = 26}) => {
  const v = fadeUp(frame, start, end, {dur: 22, dist: 12});
  if (v.opacity <= 0.001) return null;
  return (
    <div
      style={{
        position: 'absolute',
        left: 160,
        right: 160,
        top: y,
        transform: `translateY(calc(-50% + ${v.y}px))`,
        opacity: v.opacity * 0.85,
        textAlign: 'center',
        fontFamily: fonts.sans,
        fontSize: size,
        fontWeight: 400,
        letterSpacing: '-0.005em',
        color: film.ivoryShade,
      }}
    >
      {children}
    </div>
  );
};

/** A caption pinned to a corner (left-aligned at x). */
export const Caption: React.FC<Timed & {children: React.ReactNode; x: number; y: number; size?: number}> = ({
  frame,
  start,
  end,
  children,
  x,
  y,
  size = 26,
}) => {
  const v = fadeUp(frame, start, end, {dur: 22, dist: 12});
  if (v.opacity <= 0.001) return null;
  return (
    <div
      style={{
        position: 'absolute',
        left: x,
        top: y,
        transform: `translateY(calc(-50% + ${v.y}px))`,
        opacity: v.opacity * 0.85,
        fontFamily: fonts.sans,
        fontSize: size,
        color: film.ivoryShade,
        whiteSpace: 'nowrap',
      }}
    >
      {children}
    </div>
  );
};
