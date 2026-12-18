// A simple macOS-style arrow: dark fill with an ivory outline, so it reads on light and dark UI.
import React from 'react';

export const Cursor: React.FC<{x: number; y: number; opacity: number; pressed?: number; size?: number}> = ({
  x,
  y,
  opacity,
  pressed = 0,
  size = 26,
}) => {
  if (opacity <= 0.001) return null;
  return (
    <svg
      width={size}
      height={size * 1.4}
      viewBox="0 0 20 28"
      style={{
        position: 'absolute',
        left: x - size * 0.12,
        top: y - size * 0.06,
        opacity,
        transform: `scale(${1 - 0.1 * pressed})`,
        transformOrigin: '12% 5%',
        filter: 'drop-shadow(0 2px 3px rgba(0,0,0,0.25))',
        zIndex: 10,
      }}
    >
      <path
        d="M2.2 1.6v21.2l5.1-4.9 3.4 7.8 3.4-1.5-3.3-7.6h7.1Z"
        fill="#2B3340"
        stroke="#F2EDE0"
        strokeWidth="1.5"
        strokeLinejoin="round"
      />
    </svg>
  );
};
