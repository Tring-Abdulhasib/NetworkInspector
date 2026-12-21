import { film } from '../theme';

// A few light bands bend across the surface. Store the filtered drawing as an
// SVG image so Chromium can reuse it while the surface drifts.
const bands = [
  'M-300 874 C-50 713 166 650 379 759 S694 984 1064 770 S1635 579 2160 720',
  'M-265 911 C-79 772 172 727 361 806 S691 1016 1070 826 S1646 609 2230 733',
  'M-300 1000 C-39 908 158 851 376 935 S657 1109 1043 911 S1566 723 2173 831',
  'M-261 1059 C-47 1010 145 926 366 1003 S637 1135 1007 1009 S1581 788 2115 884',
  'M-229 1142 C-62 1081 196 1026 388 1111 S640 1246 1056 1114 S1580 896 2166 990',
  'M-240 1255 C65 1087 220 1147 451 1236 S775 1301 1114 1183 S1604 1036 2240 1054',
];

const details = [
  'M-200 925 Q82 769 330 802 T770 902',
  'M822 1106 C1061 1034 1188 1016 1506 914 S2012 920 2260 956',
  'M1060 824 C1276 693 1461 673 1751 695',
  'M-112 1138 Q152 1001 402 1118 T850 1202',
];

const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="2160" height="1320" viewBox="-120 -120 2160 1320">
  <defs>
    <filter id="caustics" x="-20%" y="-40%" width="140%" height="180%">
      <feTurbulence type="fractalNoise" baseFrequency=".004 .006" numOctaves="2" seed="26" result="surface"/>
      <feDisplacementMap in="SourceGraphic" in2="surface" scale="67" xChannelSelector="R" yChannelSelector="G"/>
      <feGaussianBlur stdDeviation="3.2"/>
    </filter>
    <linearGradient id="light" x1="0" y1="0" x2="1" y2="0.22" gradientUnits="objectBoundingBox">
      <stop stop-color="${film.ivory}" stop-opacity=".08"/>
      <stop offset=".28" stop-color="${film.ivory}" stop-opacity=".80"/>
      <stop offset=".53" stop-color="${film.ivory}" stop-opacity=".21"/>
      <stop offset=".77" stop-color="${film.ivory}" stop-opacity=".89"/>
      <stop offset="1" stop-color="${film.ivory}" stop-opacity=".13"/>
    </linearGradient>
  </defs>
  <g fill="none" stroke="url(#light)" filter="url(#caustics)">
    ${bands.map((d, index) => `<path d="${d}" stroke-width="${index % 2 === 0 ? 15 : 9}"/>`).join('')}
    ${details.map((d) => `<path d="${d}" stroke-width="5"/>`).join('')}
  </g>
</svg>`;

const surface = `url("data:image/svg+xml,${encodeURIComponent(svg)}")`;

export const WaterTexture = ({ frame, opacity }: { frame: number; opacity: number }) => (
  <div
    aria-hidden="true"
    style={{
      position: 'absolute',
      width: 2160,
      height: 1320,
      left: -120,
      top: -120,
      backgroundImage: surface,
      backgroundRepeat: 'no-repeat',
      transform: `translate(${Math.sin(frame / 263) * 29}px, ${Math.sin(frame / 194) * 16}px)`,
      opacity,
      pointerEvents: 'none',
    }}
  />
);
