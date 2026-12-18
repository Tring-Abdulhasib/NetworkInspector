// Scene 10: outro. The window has gone; the dove flies in and becomes the icon, with the last ripple.
import React from 'react';
import {AbsoluteFill, Img, staticFile, useCurrentFrame} from 'remotion';
import {easeInOut, fadeUp, seg} from '../anim';
import {DovePass} from '../dove/Dove';
import {BIRD_CENTER, BIRD_WIDTH} from '../dove/paths';
import {Ripple} from '../fx/Water';
import {film, fonts} from '../theme';
import {Headline, Secondary} from '../ui/Type';

export const ICON_10 = {x: 960, y: 420, size: 160};
const END = 136;

export const Scene10: React.FC = () => {
  const frame = useCurrentFrame();
  const {x, y, size} = ICON_10;
  const birdX = x - size / 2 + (BIRD_CENTER.x / 1024) * size;
  const birdY = y - size / 2 + (BIRD_CENTER.y / 1024) * size;
  const out = 1 - seg(frame, END, 150, easeInOut);
  const icon = seg(frame, 46, 66);
  const small = fadeUp(frame, 70, Infinity, {dur: 20, dist: 10});
  return (
    <AbsoluteFill>
      <DovePass
        frame={frame}
        pass={{
          start: 14,
          dur: 42,
          from: {x: 200, y: 1010},
          via: {x: 560, y: 560},
          to: {x: birdX, y: birdY},
          width: [108, (BIRD_WIDTH / 1024) * size],
          settle: true,
          peak: 0.55,
          fadeOut: 0.32,
        }}
      />
      <AbsoluteFill style={{opacity: out}}>
        <Ripple frame={frame} start={48} x={x} y={y} from={90} to={420} />
        {icon > 0.001 ? (
          <Img
            src={staticFile('icon.png')}
            style={{
              position: 'absolute',
              left: x - size / 2,
              top: y - size / 2,
              width: size,
              height: size,
              opacity: icon,
              transform: `scale(${0.97 + 0.03 * seg(frame, 46, 72)})`,
            }}
          />
        ) : null}
        <Headline frame={frame} start={54} y={574} size={72} weight={500}>
          Pigeon
        </Headline>
        <Secondary frame={frame} start={62} y={648} size={30}>
          Inspect everything. Set up nothing.
        </Secondary>
        {small.opacity > 0.001 ? (
          <div
            style={{
              position: 'absolute',
              left: 0,
              right: 0,
              top: 700,
              textAlign: 'center',
              opacity: small.opacity * 0.85,
              transform: `translateY(${small.y}px)`,
              fontFamily: fonts.sans,
              fontSize: 19,
              letterSpacing: '0.04em',
              color: film.railText,
            }}
          >
            For macOS
          </div>
        ) : null}
      </AbsoluteFill>
    </AbsoluteFill>
  );
};
