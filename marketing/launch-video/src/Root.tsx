import {Composition} from 'remotion';
import {Video, durationInFrames, fps} from './Video';

export const Root = () => (
  <Composition id="PigeonLaunch" component={Video} width={1920} height={1080} fps={fps} durationInFrames={durationInFrames}/>
);
