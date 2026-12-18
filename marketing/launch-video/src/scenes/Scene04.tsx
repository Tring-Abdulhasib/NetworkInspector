import {useCurrentFrame} from 'remotion';
import {Subline} from '../ui/FilmType';
import {Traffic} from '../ui/Traffic';
import {WindowFrame} from '../ui/Window';

export function Scene04() {
  const frame = useCurrentFrame();
  return (
    <>
      <WindowFrame frame={frame} scene={4} selected="Traffic">
        <Traffic frame={frame} selected={frame >= 115 ? 'home' : undefined} />
      </WindowFrame>
      <Subline frame={frame} start={50} end={157} y={1017} align="left" size={24}>Clean. Calm. Built for Mac.</Subline>
    </>
  );
}
