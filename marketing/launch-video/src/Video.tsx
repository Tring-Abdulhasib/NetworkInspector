import {AbsoluteFill, Audio, Sequence, staticFile, useCurrentFrame} from 'remotion';
import {FilmBackground} from './fx/FilmBackground';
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

export const fps = 30;
export const durationInFrames = 2700;

const timeline = [
  {from: 0, name: 'Cold open', component: Scene01},
  {from: 120, name: 'The problem', component: Scene02},
  {from: 360, name: 'Meet Pigeon', component: Scene03},
  {from: 540, name: 'Traffic', component: Scene04},
  {from: 720, name: 'Simulator setup', component: Scene05},
  {from: 1140, name: 'iPhone setup', component: Scene06},
  {from: 1560, name: 'Apple TV setup', component: Scene07},
  {from: 1950, name: 'Overrides', component: Scene08},
  {from: 2340, name: 'Composer', component: Scene09},
  {from: 2558, name: 'Pigeon', component: Scene10},
];

export const Video = () => {
  const frame = useCurrentFrame();
  return (
    <AbsoluteFill>
      <FilmBackground frame={frame}/>
      {timeline.map(({from, name, component: Scene}, i) => {
        const next = timeline[i + 1];
        return (
          <Sequence key={name} name={name} from={from} durationInFrames={(next ? next.from + 15 : durationInFrames) - from}>
            <Scene/>
          </Sequence>
        );
      })}
      <Audio src={staticFile('audio/mix.wav')}/>
    </AbsoluteFill>
  );
};
