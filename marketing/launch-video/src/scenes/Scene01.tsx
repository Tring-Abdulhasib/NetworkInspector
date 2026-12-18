import { useCurrentFrame } from 'remotion';
import { DovePass } from '../dove/Dove';

export const Scene01 = () => {
  const frame = useCurrentFrame();

  return (
    <DovePass
      frame={frame}
      start={39}
      duration={45}
      from={[291, 384]}
      through={[536, 201]}
      to={[1005, 238]}
      width={113}
      endWidth={104}
      opacity={0.49}
      enterTilt={-10}
      exitTilt={-1}
    />
  );
};
