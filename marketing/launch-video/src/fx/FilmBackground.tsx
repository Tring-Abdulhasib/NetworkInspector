import { AbsoluteFill, interpolate } from 'remotion';
import { film } from '../theme';
import { WaterTexture } from './WaterTexture';

export const FilmBackground = ({ frame }: { frame: number }) => {
  const waterOpacity = interpolate(
    frame,
    [0, 106, 153, 375, 457, 540, 710, 2525, 2610, 2661, 2699],
    [0.032, 0.032, 0.005, 0.006, 0.025, 0.011, 0.003, 0.003, 0.032, 0.028, 0],
    { extrapolateLeft: 'clamp', extrapolateRight: 'clamp' },
  );
  const atmosphere = interpolate(frame, [2665, 2699], [1, 0], {
    extrapolateLeft: 'clamp',
    extrapolateRight: 'clamp',
  });

  return (
    <AbsoluteFill style={{ overflow: 'hidden', background: film.darkAsh }}>
      <AbsoluteFill
        style={{
          opacity: atmosphere,
          background: `
            radial-gradient(ellipse at 50% 43%, rgba(242, 237, 224, 0.05), transparent 54%),
            radial-gradient(ellipse at 50% 42%, transparent 35%, rgba(24, 29, 36, 0.42) 100%),
            linear-gradient(180deg, ${film.deepAsh}, ${film.darkAsh})`,
        }}
      />
      <WaterTexture frame={frame} opacity={waterOpacity} />
    </AbsoluteFill>
  );
};
