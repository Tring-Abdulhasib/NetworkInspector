// Places the app window (and anything drawn in window coordinates) where the camera says.
import React from 'react';
import {camera, WINDOW_H, WINDOW_W} from '../camera';

export const Stage: React.FC<{frame: number; children: React.ReactNode; opacity?: number}> = ({frame, children, opacity = 1}) => {
  const cam = camera(frame);
  if (cam.opacity * opacity <= 0.001) return null;
  return (
    <div
      style={{
        position: 'absolute',
        left: cam.cx - WINDOW_W / 2,
        top: cam.cy - WINDOW_H / 2,
        width: WINDOW_W,
        height: WINDOW_H,
        transform: `translateY(${cam.ty}px) scale(${cam.s})`,
        transformOrigin: '50% 50%',
        opacity: cam.opacity * opacity,
      }}
    >
      {children}
    </div>
  );
};

/** The window's one soft shadow, drawn once under every scene's window: 0 40 120 px, black at 35 %. */
export const WindowShadow: React.FC<{frame: number}> = ({frame}) => {
  const cam = camera(frame);
  if (cam.opacity <= 0.001) return null;
  return (
    <div
      style={{
        position: 'absolute',
        left: cam.cx - WINDOW_W / 2,
        top: cam.cy - WINDOW_H / 2,
        width: WINDOW_W,
        height: WINDOW_H,
        transform: `translateY(${cam.ty}px) scale(${cam.s})`,
        transformOrigin: '50% 50%',
        borderRadius: 14,
        boxShadow: `0 ${40 / cam.s}px ${120 / cam.s}px rgba(0,0,0,${0.35 * cam.opacity})`,
      }}
    />
  );
};
