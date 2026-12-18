// Scene 3: "Not anymore." Then the dove glides in and becomes the icon, with the first ripple ring.
import React from 'react';
import {AbsoluteFill, Img, staticFile, useCurrentFrame} from 'remotion';
import {easeInOut, seg} from '../anim';
import {DovePass} from '../dove/Dove';
import {BIRD_CENTER, BIRD_WIDTH} from '../dove/paths';
import {Ripple} from '../fx/Water';
import {Headline, Secondary} from '../ui/Type';

export const ICON_3 = {x: 960, y: 430, size: 220};

export const Scene03: React.FC = () => {
  const frame = useCurrentFrame();
  const {x, y, size} = ICON_3;
  const birdX = x - size / 2 + (BIRD_CENTER.x / 1024) * size;
  const birdY = y - size / 2 + (BIRD_CENTER.y / 1024) * size;
  const icon = seg(frame, 106, 134) * (1 - seg(frame, 208, 224, easeInOut));
  return (
    <AbsoluteFill>
      <Headline frame={frame} start={6} end={74} y={540} size={76}>
        Not anymore.
      </Headline>
      <DovePass
        frame={frame}
        pass={{
          start: 80,
          dur: 46,
          from: {x: 140, y: 760},
          via: {x: 520, y: 380},
          to: {x: birdX, y: birdY},
          width: [104, (BIRD_WIDTH / 1024) * size],
          settle: true,
          peak: 0.55,
          fadeOut: 0.32,
        }}
      />
      <Ripple frame={frame} start={112} x={x} y={y} />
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
            transform: `scale(${0.97 + 0.03 * seg(frame, 106, 140)})`,
          }}
        />
      ) : null}
      <Headline frame={frame} start={128} end={208} y={618} size={72} weight={500}>
        Meet Pigeon.
      </Headline>
      <Secondary frame={frame} start={142} end={208} y={692} size={28}>
        A network inspector for Mac that sets itself up.
      </Secondary>
    </AbsoluteFill>
  );
};
