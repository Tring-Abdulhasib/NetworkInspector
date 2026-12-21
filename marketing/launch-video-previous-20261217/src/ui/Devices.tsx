// Flat, generic device outlines in an ivory hairline: no product renders, no logos.
import React from 'react';
import {Img, staticFile} from 'remotion';
import {film, fonts} from '../theme';
import {IconCheck} from './Icons';

const OK = '#7FC69A';

/** Outline colours: ivory hairlines on the dark stage (version 1), ash hairlines on ivory (version 2). */
const look = (onLight?: boolean) =>
  onLight
    ? {edge: 'rgba(43,51,64,0.72)', inner: 'rgba(242,237,224,0.14)', fill: '#2B3340', stand: 'rgba(43,51,64,0.6)'}
    : {edge: 'rgba(242,237,224,0.75)', inner: 'rgba(242,237,224,0.16)', fill: 'rgba(24,29,36,0.55)', stand: 'rgba(242,237,224,0.6)'};

export const Phone: React.FC<{
  x: number;
  y: number;
  opacity: number;
  profile: number;
  installed: number;
  width?: number;
  onLight?: boolean;
}> = ({x, y, opacity, profile, installed, width = 236, onLight}) => {
  const c = look(onLight);
  const height = width * 2.04;
  if (opacity <= 0.001) return null;
  return (
    <div style={{position: 'absolute', left: x, top: y, width, height, opacity}}>
      <div
        style={{
          position: 'absolute',
          inset: 0,
          borderRadius: 38,
          border: `1.5px solid ${c.edge}`,
          background: c.fill,
        }}
      />
      <div
        style={{
          position: 'absolute',
          inset: 10,
          borderRadius: 29,
          border: `1px solid ${c.inner}`,
          overflow: 'hidden',
          display: 'flex',
          flexDirection: 'column',
          alignItems: 'center',
          justifyContent: 'center',
        }}
      >
        <div
          style={{
            opacity: profile,
            transform: `translateY(${(1 - profile) * 12}px)`,
            display: 'flex',
            flexDirection: 'column',
            alignItems: 'center',
            gap: 12,
          }}
        >
          <Img src={staticFile('icon.png')} style={{width: 70, height: 70}} />
          <span style={{fontFamily: fonts.sans, fontSize: 17, fontWeight: 600, color: film.ivory}}>Pigeon profile</span>
          <div style={{position: 'relative', height: 34, width: 120}}>
            <div
              style={{
                position: 'absolute',
                inset: 0,
                borderRadius: 17,
                background: film.ivory,
                color: film.deepAsh,
                fontFamily: fonts.sans,
                fontSize: 14,
                fontWeight: 600,
                display: 'flex',
                alignItems: 'center',
                justifyContent: 'center',
                opacity: 1 - installed,
              }}
            >
              Install
            </div>
            <div
              style={{
                position: 'absolute',
                left: 43,
                top: 0,
                width: 34,
                height: 34,
                borderRadius: 17,
                background: OK,
                display: 'flex',
                alignItems: 'center',
                justifyContent: 'center',
                opacity: installed,
                transform: `scale(${0.85 + 0.15 * installed})`,
              }}
            >
              <IconCheck size={20} color={film.darkest} weight={2.4} />
            </div>
          </div>
        </div>
      </div>
    </div>
  );
};

export const TV: React.FC<{x: number; y: number; opacity: number; icon: number; width?: number; onLight?: boolean}> = ({
  x,
  y,
  opacity,
  icon,
  width = 380,
  onLight,
}) => {
  const c = look(onLight);
  const height = width * 0.58;
  if (opacity <= 0.001) return null;
  return (
    <div style={{position: 'absolute', left: x, top: y, width, height: height + 46, opacity}}>
      <div
        style={{
          position: 'absolute',
          left: 0,
          top: 0,
          width,
          height,
          borderRadius: 10,
          border: `1.5px solid ${c.edge}`,
          background: c.fill,
          display: 'flex',
          alignItems: 'center',
          justifyContent: 'center',
          boxSizing: 'border-box',
        }}
      >
        <Img src={staticFile('icon.png')} style={{width: 92, height: 92, opacity: icon, transform: `scale(${0.94 + 0.06 * icon})`}} />
      </div>
      <div style={{position: 'absolute', left: width / 2 - 0.75, top: height, width: 1.5, height: 34, background: c.stand}} />
      <div style={{position: 'absolute', left: width / 2 - 60, top: height + 34, width: 120, height: 1.5, background: c.stand}} />
    </div>
  );
};
