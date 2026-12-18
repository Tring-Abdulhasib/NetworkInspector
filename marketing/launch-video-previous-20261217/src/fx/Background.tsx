// The film's stage: a soft vertical ash gradient, a faint ivory glow behind the subject, a gentle vignette.
import React from 'react';
import {AbsoluteFill} from 'remotion';
import {film} from '../theme';

export const Background: React.FC<{glow?: number; glowY?: number}> = ({glow = 0.05, glowY = 46}) => (
  <AbsoluteFill style={{background: `linear-gradient(180deg, ${film.deepAsh} 0%, ${film.darkerAsh} 100%)`}}>
    <AbsoluteFill
      style={{
        background: `radial-gradient(ellipse 46% 52% at 50% ${glowY}%, rgba(242,237,224,${glow}) 0%, rgba(242,237,224,0) 100%)`,
      }}
    />
    <AbsoluteFill
      style={{
        background: 'radial-gradient(ellipse 80% 75% at 50% 50%, rgba(24,29,36,0) 60%, rgba(24,29,36,0.55) 100%)',
      }}
    />
  </AbsoluteFill>
);
