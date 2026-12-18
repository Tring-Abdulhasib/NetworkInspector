import type {ReactNode} from 'react';
import {ease, fade} from '../motion';
import {film, fonts} from '../theme';

type Line = {
  children: ReactNode;
  frame: number;
  start?: number;
  end?: number;
  y?: number;
  size?: number;
};

export const Headline = ({
  children, frame, start = 0, end, y = 82, size = 70, width = 1600, weight = 400,
}: Line & {width?: number; weight?: 400 | 500}) => {
  const opacity = fade(frame, start, end, 24);
  if (opacity <= 0) return null;
  return (
    <div style={{
      position: 'absolute', left: (1920 - width) / 2, width, top: y, textAlign: 'center',
      transform: `translateY(calc(-50% + ${16 * (1 - ease(frame, start, start + 24))}px))`,
      color: film.ivory, fontFamily: fonts.serif, fontWeight: weight, fontSize: size,
      lineHeight: 1.09, letterSpacing: '-0.01em', opacity,
    }}>{children}</div>
  );
};

export const Subline = ({
  children, frame, start = 0, end, y = 1030, size = 24, align = 'center',
}: Line & {align?: 'left' | 'center'}) => {
  const opacity = fade(frame, start, end);
  if (opacity <= 0) return null;
  return (
    <div style={{
      position: 'absolute', left: align === 'left' ? 316 : 120, right: 120, top: y, textAlign: align,
      transform: `translateY(calc(-50% + ${14 * (1 - ease(frame, start, start + 22))}px))`,
      color: film.muted, fontFamily: fonts.sans, fontSize: size, lineHeight: 1.3,
      opacity: opacity * 0.85,
    }}>{children}</div>
  );
};
