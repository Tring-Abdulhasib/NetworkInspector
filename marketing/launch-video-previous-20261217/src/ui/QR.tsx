// A real QR code, generated with the qrcode package and drawn as SVG, with the app icon in the middle
// as the app draws it.
import React, {useMemo} from 'react';
import QRCode from 'qrcode';
import {Img, staticFile} from 'remotion';

export const QR: React.FC<{text: string; size: number; color: string; background: string}> = ({text, size, color, background}) => {
  const {n, path} = useMemo(() => {
    const qr = QRCode.create(text, {errorCorrectionLevel: 'H'});
    const count = qr.modules.size;
    let d = '';
    for (let y = 0; y < count; y++) {
      for (let x = 0; x < count; x++) {
        if (qr.modules.get(x, y)) d += `M${x} ${y}h1v1h-1z`;
      }
    }
    return {n: count, path: d};
  }, [text]);
  const quiet = 2;
  const logo = size * 0.22;
  return (
    <div style={{position: 'relative', width: size, height: size, borderRadius: 12, overflow: 'hidden', background}}>
      <svg width={size} height={size} viewBox={`${-quiet} ${-quiet} ${n + quiet * 2} ${n + quiet * 2}`} shapeRendering="crispEdges">
        <path d={path} fill={color} />
      </svg>
      <div
        style={{
          position: 'absolute',
          left: (size - logo) / 2 - 4,
          top: (size - logo) / 2 - 4,
          width: logo + 8,
          height: logo + 8,
          borderRadius: 10,
          background,
        }}
      />
      <Img src={staticFile('icon.png')} style={{position: 'absolute', left: (size - logo) / 2, top: (size - logo) / 2, width: logo, height: logo}} />
    </div>
  );
};
