import { Easing, interpolate } from 'remotion';
import { film } from '../theme';

export const Ripple = ({
  frame,
  start,
  x,
  y,
  fromRadius,
  toRadius,
}: {
  frame: number;
  start: number;
  x: number;
  y: number;
  fromRadius: number;
  toRadius: number;
}) => {
  const elapsed = frame - start;
  if (elapsed < 0 || elapsed >= 45) return null;

  const radius = interpolate(elapsed, [0, 45], [fromRadius, toRadius], {
    easing: Easing.bezier(0.22, 1, 0.36, 1),
  });
  const opacity = interpolate(elapsed, [0, 6, 23, 45], [0, 0.16, 0.06, 0]);

  return (
    <svg
      aria-hidden="true"
      width={1920}
      height={1080}
      style={{ position: 'absolute', inset: 0, opacity, filter: 'blur(1.2px)', pointerEvents: 'none' }}
    >
      <circle cx={x} cy={y} r={radius} fill="none" stroke={film.ivory} strokeWidth={2} />
    </svg>
  );
};
