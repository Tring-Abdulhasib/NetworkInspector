// The whole film: the stage, the window's shadow, ten scenes on one timeline, and the audio mix.
import React from 'react';
import {AbsoluteFill, Audio, interpolate, Sequence, staticFile, useCurrentFrame} from 'remotion';
import timing from './timing.json';
import {seg} from './anim';
import {Background} from './fx/Background';
import {WaterTexture} from './fx/Water';
import {WindowShadow} from './ui/Stage';
import {Scene01} from './scenes/Scene01';
import {Scene02} from './scenes/Scene02';
import {Scene03} from './scenes/Scene03';
import {Scene04} from './scenes/Scene04';
import {Scene05} from './scenes/Scene05';
import {Scene06} from './scenes/Scene06';
import {Scene07} from './scenes/Scene07';
import {Scene08} from './scenes/Scene08';
import {Scene09} from './scenes/Scene09';
import {Scene10} from './scenes/Scene10';

const S = timing.scenes;
/** Frames each scene stays on screen under the next one, so they cross-dissolve. */
const TAIL = 15;

/** Water: strongest in the cold open and the outro, nearly gone during the features. */
const waterStrength = (f: number) =>
  interpolate(f, [0, 40, S.s4, S.s4 + 60, S.s10 - 20, S.s10 + 50, timing.total], [0, 0.028, 0.026, 0.006, 0.006, 0.024, 0.02], {
    extrapolateLeft: 'clamp',
    extrapolateRight: 'clamp',
  });

/** A scene that fades in over the one before it. */
const Dissolve: React.FC<{children: React.ReactNode; fade?: boolean}> = ({children, fade = true}) => {
  const frame = useCurrentFrame();
  return <AbsoluteFill style={{opacity: fade ? seg(frame, 0, TAIL, (v) => v) : 1}}>{children}</AbsoluteFill>;
};

export const Video: React.FC = () => {
  const frame = useCurrentFrame();
  const scenes: {from: number; to: number; tail?: number; fade?: boolean; node: React.ReactNode}[] = [
    {from: S.s1, to: S.s2, node: <Scene01 />, fade: false},
    {from: S.s2, to: S.s3, node: <Scene02 />, fade: false},
    {from: S.s3, to: S.s4, node: <Scene03 />, fade: false},
    {from: S.s4, to: S.s5, node: <Scene04 start={S.s4} />, fade: false},
    {from: S.s5, to: S.s6, node: <Scene05 start={S.s5} />},
    {from: S.s6, to: S.s7, node: <Scene06 start={S.s6} />},
    {from: S.s7, to: S.s8, node: <Scene07 start={S.s7} />},
    {from: S.s8, to: S.s9, node: <Scene08 start={S.s8} />},
    {from: S.s9, to: S.s10, tail: 26, node: <Scene09 start={S.s9} />},
    {from: S.s10, to: timing.total, tail: 0, node: <Scene10 />, fade: false},
  ];
  return (
    <AbsoluteFill style={{backgroundColor: '#20262F'}}>
      <Background />
      <WaterTexture frame={frame} strength={waterStrength(frame)} />
      <WindowShadow frame={frame} />
      {scenes.map((s, i) => (
        <Sequence key={i} from={s.from} durationInFrames={s.to - s.from + (s.tail ?? TAIL)} name={`Scene ${i + 1}`}>
          <Dissolve fade={s.fade}>{s.node}</Dissolve>
        </Sequence>
      ))}
      <Audio src={staticFile('audio/mix.wav')} />
    </AbsoluteFill>
  );
};
