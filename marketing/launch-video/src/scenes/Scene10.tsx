import { Easing, interpolate, useCurrentFrame } from 'remotion';
import { DovePass, doveViewBox } from '../dove/Dove';
import { AppStamp } from '../fx/AppStamp';
import { Ripple } from '../fx/Ripple';
import { Headline, Subline } from '../ui/FilmType';

const clamp = { extrapolateLeft: 'clamp', extrapolateRight: 'clamp' } as const;
const entrance = Easing.bezier(0.22, 1, 0.36, 1);

const icon = { x: 960, y: 421, size: 160 };
// Use the icon script's drawing translation and 824-point tile to meet the
// actual carrier pigeon on the stamp at the end of the flight.
const tileScale = icon.size / 824;
const birdOnStamp = [
  icon.x + (doveViewBox.x + doveViewBox.width / 2 - 6 - 512) * tileScale,
  icon.y + (doveViewBox.y + doveViewBox.height / 2 + 62 - 512) * tileScale,
] as const;

export const Scene10 = () => {
  const frame = useCurrentFrame();
  const reveal = interpolate(frame, [50, 68], [0, 1], { ...clamp, easing: entrance });
  const leave = interpolate(frame, [124, 140], [1, 0], clamp);

  return (
    <>
      <Ripple frame={frame} start={52} x={icon.x} y={icon.y} fromRadius={86} toRadius={296} />
      <AppStamp size={icon.size} x={icon.x} y={icon.y} opacity={reveal * leave} />
      <DovePass
        frame={frame}
        start={18}
        duration={42}
        from={[288, 398]}
        through={[895, 296]}
        to={birdOnStamp}
        width={109}
        endWidth={doveViewBox.width * tileScale}
        opacity={0.51}
        enterTilt={-11}
        exitTilt={0}
        fadeOut={13}
        pathEasing={Easing.out(Easing.quad)}
      />
      <Headline frame={frame} start={52} end={124} y={568} size={72}>
        Pigeon
      </Headline>
      <Subline frame={frame} start={55} end={124} y={635} size={26} align="center">
        Inspect everything. Set up nothing.
      </Subline>
      <Subline frame={frame} start={57} end={124} y={682} size={22} align="center">
        For macOS
      </Subline>
    </>
  );
};
