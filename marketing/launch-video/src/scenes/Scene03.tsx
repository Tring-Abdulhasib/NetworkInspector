import { Easing, interpolate, useCurrentFrame } from 'remotion';
import { DovePass } from '../dove/Dove';
import { AppStamp } from '../fx/AppStamp';
import { Ripple } from '../fx/Ripple';
import { Headline, Subline } from '../ui/FilmType';

const clamp = { extrapolateLeft: 'clamp', extrapolateRight: 'clamp' } as const;
const entrance = Easing.bezier(0.22, 1, 0.36, 1);

export const Scene03 = () => {
  const frame = useCurrentFrame();
  const reveal = interpolate(frame, [85, 110], [0, 1], { ...clamp, easing: entrance });
  const leave = interpolate(frame, [173, 189], [1, 0], clamp);
  const y = 448;

  return (
    <>
      <Headline frame={frame} start={0} end={70} y={535} size={79}>
        Not anymore.
      </Headline>
      <Ripple frame={frame} start={86} x={960} y={y} fromRadius={111} toRadius={345} />
      <DovePass
        frame={frame}
        start={50}
        duration={44}
        from={[1515, 218]}
        through={[1129, 169]}
        to={[962, 418]}
        width={103}
        endWidth={114}
        opacity={0.5}
        enterTilt={6}
        exitTilt={-8}
      />
      <AppStamp size={220} y={y + 12 * (1 - reveal)} opacity={reveal * leave} scale={0.95 + reveal * 0.05} />
      <Headline frame={frame} start={100} end={174} y={620} size={75}>
        Meet Pigeon.
      </Headline>
      <Subline frame={frame} start={106} end={174} y={687} size={26} align="center">
        A network inspector for Mac that sets itself up.
      </Subline>
    </>
  );
};
