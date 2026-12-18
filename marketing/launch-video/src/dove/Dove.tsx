import type { CSSProperties } from 'react';
import { Easing, interpolate } from 'remotion';
import { film } from '../theme';

// Outline coordinates from the carrier pigeon in Scripts/make-icon.swift.
// The original tail fan is separated from the body with an overlapping join.
const farWing = 'M600 505 C610 420 650 310 705 245 C715 232 725 226 735 225 C752 262 735 305 708 335 C698 365 684 395 675 425 C660 450 655 480 650 505 Z';
const tail = 'M360 590 L258 578 C222 600 210 660 232 690 L378 645 L411 640 L416 593 Z';
const body = 'M752 470 C748 432 705 420 676 440 C645 462 610 500 560 520 C500 545 420 565 360 590 L352 614 L370 644 L378 645 C455 680 555 690 620 645 C700 615 748 570 746 505 C750 492 753 480 752 470 Z M748 462 C770 462 790 470 800 482 C785 490 765 494 749 492 Z';
const nearWing = 'M640 500 C610 400 550 310 470 250 C420 215 370 185 330 170 C322 168 316 172 318 178 Q330 225 372 250 Q372 292 410 315 Q410 360 450 380 Q450 427 492 445 Q493 490 540 515 C580 530 620 520 640 500 Z';

export const doveViewBox = { x: 217, y: 158, width: 591, height: 553 };

const Dove = ({
  frame,
  width,
  glide,
  style,
}: {
  frame: number;
  width: number;
  glide: number;
  style: CSSProperties;
}) => {
  const cycle = (frame / 30) * Math.PI * 2 * 2.5;
  const nearAngle = Math.sin(cycle - 0.5) * 16 * glide;
  const farAngle = -Math.sin(cycle - 0.8) * 13 * glide;

  return (
    <svg
      aria-hidden="true"
      width={width}
      height={(width * doveViewBox.height) / doveViewBox.width}
      viewBox={`${doveViewBox.x} ${doveViewBox.y} ${doveViewBox.width} ${doveViewBox.height}`}
      fill={film.ivory}
      style={{ overflow: 'visible', ...style }}
    >
      <path d={farWing} transform={`rotate(${farAngle} 633 500)`} />
      <path d={tail} />
      <path d={body} />
      <path d={nearWing} transform={`rotate(${nearAngle} 640 500)`} />
    </svg>
  );
};

type Point = readonly [number, number];

export const DovePass = ({
  frame,
  start,
  duration = 42,
  from,
  through,
  to,
  width = 110,
  endWidth = width,
  opacity = 0.46,
  flip = to[0] < from[0],
  enterTilt = -9,
  exitTilt = 0,
  fadeIn = 8,
  fadeOut = 12,
  pathEasing,
}: {
  frame: number;
  start: number;
  duration?: number;
  from: Point;
  through: Point;
  to: Point;
  width?: number;
  endWidth?: number;
  opacity?: number;
  flip?: boolean;
  enterTilt?: number;
  exitTilt?: number;
  fadeIn?: number;
  fadeOut?: number;
  pathEasing?: (progress: number) => number;
}) => {
  const elapsed = frame - start;
  if (elapsed < 0 || elapsed >= duration) return null;

  const progress = elapsed / duration;
  const travel = pathEasing ? pathEasing(progress) : progress;
  const remainder = 1 - travel;
  const easing = Easing.bezier(0.22, 1, 0.36, 1);
  const distance = (axis: 0 | 1) =>
    remainder ** 2 * from[axis] +
    2 * remainder * travel * through[axis] +
    travel ** 2 * to[axis];
  const clamp = { extrapolateLeft: 'clamp', extrapolateRight: 'clamp' } as const;
  const enter = interpolate(elapsed, [0, fadeIn], [0, 1], { ...clamp, easing });
  const leave = interpolate(elapsed, [duration - fadeOut, duration], [1, 0], clamp);
  const glide = interpolate(progress, [0.53, 2 / 3], [1, 0], clamp);
  const rotation = interpolate(progress, [0, 1], [enterTilt, exitTilt]);

  return (
    <Dove
      frame={elapsed}
      width={interpolate(progress, [0, 1], [width, endWidth])}
      glide={glide}
      style={{
        position: 'absolute',
        top: distance(1),
        left: distance(0),
        opacity: opacity * enter * leave,
        filter: 'blur(0.25px)',
        transform: `translate(-50%, -50%) rotate(${rotation}deg) scaleX(${flip ? -1 : 1})`,
        pointerEvents: 'none',
      }}
    />
  );
};
