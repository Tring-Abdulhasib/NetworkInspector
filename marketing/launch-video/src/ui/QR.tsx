import QRCode from 'qrcode';
import {ease, linear} from '../motion';
import {film, light} from '../theme';

export const iphoneSetupURL = 'http://192.168.1.24:9090/iphone';

const {modules} = QRCode.create(iphoneSetupURL, {errorCorrectionLevel: 'M'});
const quietZone = 4;
const viewSize = modules.size + quietZone * 2;
const modulesPath = Array.from({length: modules.size}, (_, row) =>
  Array.from({length: modules.size}, (_, column) =>
    modules.get(row, column) ? `M${column + quietZone} ${row + quietZone}h1v1h-1z` : '',
  ).join(''),
).join('');

export function QR({frame, scanAt}: {frame: number; scanAt: number}) {
  const progress = linear(frame, scanAt, scanAt + 40);
  const scanOpacity = ease(frame, scanAt, scanAt + 6) * (1 - ease(frame, scanAt + 34, scanAt + 43));
  const y = quietZone + progress * modules.size;
  return (
    <svg width="222" height="222" viewBox={`0 0 ${viewSize} ${viewSize}`} style={{display: 'block', boxShadow: `0 0 0 1px ${light.line}`, borderRadius: 11}} role="img" aria-label="iPhone setup QR code">
      <rect width={viewSize} height={viewSize} fill={light.background} />
      <path d={modulesPath} fill={film.deepAsh} shapeRendering="crispEdges" />
      <line x1="2" x2={viewSize - 2} y1={y} y2={y} stroke={light.ok} strokeWidth=".33" opacity={scanOpacity * .85} />
    </svg>
  );
}
