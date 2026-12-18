import { Img, staticFile } from 'remotion';

const stampTile = 824;
const stampImage = 1024;

export const AppStamp = ({
  size,
  x = 960,
  y,
  opacity,
  scale = 1,
}: {
  size: number;
  x?: number;
  y: number;
  opacity: number;
  scale?: number;
}) => {
  const imageSize = (size * stampImage) / stampTile;

  return (
    <Img
      src={staticFile('icon.png')}
      alt=""
      style={{
        position: 'absolute',
        left: x,
        top: y,
        width: imageSize,
        height: imageSize,
        opacity,
        transform: `translate(-50%, -50%) scale(${scale})`,
        pointerEvents: 'none',
      }}
    />
  );
};
