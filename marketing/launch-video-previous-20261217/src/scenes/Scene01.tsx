// Scene 1: cold open. An empty ash frame, the faint water, and the dove's first pass, high and slow.
import React from 'react';
import {AbsoluteFill, useCurrentFrame} from 'remotion';
import {DovePass} from '../dove/Dove';

export const Scene01: React.FC = () => {
  const frame = useCurrentFrame();
  return (
    <AbsoluteFill>
      <DovePass
        frame={frame}
        pass={{
          start: 24,
          dur: 48,
          from: {x: 1500, y: 330},
          via: {x: 1060, y: 220},
          to: {x: 520, y: 300},
          width: [118, 112],
          mirror: true,
          peak: 0.5,
        }}
      />
    </AbsoluteFill>
  );
};
