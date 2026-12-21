import React from 'react';
import {Composition} from 'remotion';
import timing from './timing.json';
import {Video} from './Video';
import {Film} from './v2/Film';
import timeline2 from './v2/timeline.json';
import {Film as Film3} from './v3/Film';
import timeline3 from './v3/timeline.json';
import {Measure} from './v3/Measure';

export const Root: React.FC = () => (
  <>
    <Composition id="PigeonLaunch" component={Video} durationInFrames={timing.total} fps={timing.fps} width={1920} height={1080} />
    <Composition
      id="PigeonLaunchV2"
      component={Film}
      durationInFrames={timeline2.total}
      fps={timeline2.fps}
      width={1920}
      height={1080}
    />
    <Composition
      id="PigeonLaunchV3"
      component={Film3}
      durationInFrames={timeline3.total}
      fps={timeline3.fps}
      width={1920}
      height={1080}
    />
    <Composition id="Measure" component={Measure} durationInFrames={1} fps={30} width={1920} height={1080} defaultProps={{world: 'sim', f: 200}} />
  </>
);
