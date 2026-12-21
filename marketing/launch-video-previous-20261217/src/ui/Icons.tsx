// Simple line icons standing in for the SF Symbols the app uses. Drawn on a 24-unit grid.
import React from 'react';

type IconProps = {size?: number; color?: string; weight?: number; style?: React.CSSProperties};

const Svg: React.FC<IconProps & {children: React.ReactNode}> = ({size = 16, color = 'currentColor', weight = 1.6, style, children}) => (
  <svg
    width={size}
    height={size}
    viewBox="0 0 24 24"
    fill="none"
    stroke={color}
    strokeWidth={weight}
    strokeLinecap="round"
    strokeLinejoin="round"
    style={{display: 'block', flexShrink: 0, ...style}}
  >
    {children}
  </svg>
);

export const IconTraffic: React.FC<IconProps> = (p) => (
  <Svg {...p}>
    <path d="M4 8h15M15 4l4 4-4 4" />
    <path d="M20 16H5M9 12l-4 4 4 4" />
  </Svg>
);

export const IconPaperplane: React.FC<IconProps> = (p) => (
  <Svg {...p}>
    <path d="M3.5 11.2 20.5 3.5l-6.6 17-3-7.2-7.4-2.1Z" />
    <path d="m10.9 13.3 9.6-9.8" />
  </Svg>
);

export const IconPencilSquare: React.FC<IconProps> = (p) => (
  <Svg {...p}>
    <path d="M11 4.5H6.5a2 2 0 0 0-2 2v11a2 2 0 0 0 2 2h11a2 2 0 0 0 2-2V13" />
    <path d="M17.6 3.6a1.9 1.9 0 0 1 2.8 2.8L12 14.8l-3.6.8.8-3.6 8.4-8.4Z" />
  </Svg>
);

export const IconGear: React.FC<IconProps> = (p) => {
  const teeth = Array.from({length: 8}, (_, i) => {
    const a = (i * Math.PI) / 4;
    const x1 = 12 + Math.cos(a) * 6.6;
    const y1 = 12 + Math.sin(a) * 6.6;
    const x2 = 12 + Math.cos(a) * 9;
    const y2 = 12 + Math.sin(a) * 9;
    return <path key={i} d={`M${x1.toFixed(2)} ${y1.toFixed(2)}L${x2.toFixed(2)} ${y2.toFixed(2)}`} strokeWidth={(p.weight ?? 1.6) * 1.9} />;
  });
  return (
    <Svg {...p}>
      <circle cx="12" cy="12" r="6.4" />
      <circle cx="12" cy="12" r="2.6" />
      {teeth}
    </Svg>
  );
};

export const IconSun: React.FC<IconProps> = (p) => (
  <Svg {...p}>
    <circle cx="12" cy="12" r="4" />
    {Array.from({length: 8}, (_, i) => {
      const a = (i * Math.PI) / 4;
      return (
        <path
          key={i}
          d={`M${(12 + Math.cos(a) * 7).toFixed(2)} ${(12 + Math.sin(a) * 7).toFixed(2)}L${(12 + Math.cos(a) * 9.2).toFixed(2)} ${(12 + Math.sin(a) * 9.2).toFixed(2)}`}
        />
      );
    })}
  </Svg>
);

export const IconMoon: React.FC<IconProps> = (p) => (
  <Svg {...p}>
    <path d="M19.5 14.5A8 8 0 0 1 9.5 4.5a8 8 0 1 0 10 10Z" />
  </Svg>
);

export const IconRadiowaves: React.FC<IconProps> = (p) => (
  <Svg {...p}>
    <circle cx="12" cy="12" r="1.6" />
    <path d="M8.5 8.5a5 5 0 0 0 0 7M15.5 8.5a5 5 0 0 1 0 7" />
    <path d="M5.6 5.6a9 9 0 0 0 0 12.8M18.4 5.6a9 9 0 0 1 0 12.8" />
  </Svg>
);

export const IconLaptop: React.FC<IconProps> = (p) => (
  <Svg {...p}>
    <rect x="5" y="5.5" width="14" height="9.5" rx="1.4" />
    <path d="M2.5 18.5h19" />
  </Svg>
);

export const IconPhone: React.FC<IconProps> = (p) => (
  <Svg {...p}>
    <rect x="7" y="2.8" width="10" height="18.4" rx="2.2" />
    <path d="M10.6 18.4h2.8" />
  </Svg>
);

export const IconQR: React.FC<IconProps> = (p) => (
  <Svg {...p}>
    <rect x="4" y="4" width="6" height="6" rx="0.8" />
    <rect x="14" y="4" width="6" height="6" rx="0.8" />
    <rect x="4" y="14" width="6" height="6" rx="0.8" />
    <path d="M14 14h2.5v2.5H14zM18 18h2v2h-2zM14 19.5h1M19.5 14v1.5" />
  </Svg>
);

export const IconTV: React.FC<IconProps> = (p) => (
  <Svg {...p}>
    <rect x="3" y="4.5" width="18" height="12" rx="1.6" />
    <path d="M8.5 20h7M12 16.5V20" />
  </Svg>
);

export const IconLockOpen: React.FC<IconProps> = (p) => (
  <Svg {...p}>
    <rect x="5" y="11" width="14" height="9.5" rx="1.8" />
    <path d="M8.5 11V7.5a3.5 3.5 0 0 1 6.8-1.2" />
  </Svg>
);

export const IconSparkles: React.FC<IconProps> = (p) => (
  <Svg {...p}>
    <path d="M10 3.5c.6 3.6 2.4 5.4 6 6-3.6.6-5.4 2.4-6 6-.6-3.6-2.4-5.4-6-6 3.6-.6 5.4-2.4 6-6Z" />
    <path d="M18 14.5c.3 1.8 1.2 2.7 3 3-1.8.3-2.7 1.2-3 3-.3-1.8-1.2-2.7-3-3 1.8-.3 2.7-1.2 3-3Z" />
  </Svg>
);

export const IconCheck: React.FC<IconProps> = (p) => (
  <Svg {...p}>
    <path d="m5 12.5 4.4 4.4L19 7.4" />
  </Svg>
);

export const IconCheckCircle: React.FC<IconProps & {fill?: string}> = ({fill, ...p}) => (
  <Svg {...p}>
    <circle cx="12" cy="12" r="9.5" fill={fill ?? 'none'} stroke={fill ?? p.color} />
    <path d="m7.6 12.4 3 3 5.8-6.2" stroke={fill ? '#FFFFFF' : p.color} strokeWidth={(p.weight ?? 1.6) * 1.2} />
  </Svg>
);

export const IconWarn: React.FC<IconProps> = (p) => (
  <Svg {...p}>
    <path d="M10.3 4.4a2 2 0 0 1 3.4 0l7.4 12.8a2 2 0 0 1-1.7 3H4.6a2 2 0 0 1-1.7-3Z" fill={p.color} stroke="none" />
    <path d="M12 9.2v4.6" stroke="#FFFFFF" strokeWidth={2} />
    <circle cx="12" cy="16.8" r="1.1" fill="#FFFFFF" stroke="none" />
  </Svg>
);

export const IconPencilLine: React.FC<IconProps> = (p) => (
  <Svg {...p}>
    <path d="M15.5 4.5a2 2 0 0 1 2.9 2.9L8 17.8 4 19l1.2-4Z" />
    <path d="M13 20h7" />
  </Svg>
);

export const IconEllipsis: React.FC<IconProps> = (p) => (
  <Svg {...p}>
    <circle cx="6" cy="12" r="1.1" fill={p.color} />
    <circle cx="12" cy="12" r="1.1" fill={p.color} />
    <circle cx="18" cy="12" r="1.1" fill={p.color} />
  </Svg>
);
