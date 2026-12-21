import type {CSSProperties, ReactNode} from 'react';
import {film, fonts, palette} from '../theme';

type Surface = {children: ReactNode; dark?: boolean; style?: CSSProperties};

export const Button = ({children, dark, filled, style}: Surface & {filled?: boolean}) => {
  const p = palette(dark);
  return (
    <span style={{
      display: 'inline-flex', alignItems: 'center', justifyContent: 'center', whiteSpace: 'nowrap',
      padding: '0 13px', height: 30, boxSizing: 'border-box', borderRadius: 6, fontSize: 12,
      fontWeight: 600, border: `1px solid ${filled ? p.text : p.border}`,
      color: filled ? p.background : p.text, background: filled ? p.text : p.chrome, ...style,
    }}>{children}</span>
  );
};

export const Header = ({title, subtitle, actions, dark}: {
  title: string; subtitle?: string; actions?: ReactNode; dark?: boolean;
}) => {
  const p = palette(dark);
  return (
    <header style={{
      boxSizing: 'border-box', height: 66, display: 'flex', alignItems: 'center', flex: '0 0 auto',
      justifyContent: 'space-between', padding: '0 22px', borderBottom: `1px solid ${p.line}`,
      background: p.chrome,
    }}>
      <div style={{display: 'grid', gap: 5}}>
        <div style={{fontSize: 16, fontWeight: 600}}>{title}</div>
        {subtitle && <div style={{fontSize: 12, color: p.muted}}>{subtitle}</div>}
      </div>
      <div style={{display: 'flex', alignItems: 'center', gap: 8}}>{actions}</div>
    </header>
  );
};

export const Panel = ({title, children, dark, style}: Surface & {title: string}) => {
  const p = palette(dark);
  return (
    <section style={{border: `1px solid ${p.line}`, borderRadius: 10, background: p.background, overflow: 'hidden', ...style}}>
      <div style={{
        boxSizing: 'border-box', height: 34, padding: '0 13px', display: 'flex', alignItems: 'center',
        background: p.card, borderBottom: `1px solid ${p.line}`, fontSize: 12, fontWeight: 600,
      }}>{title}</div>
      {children}
    </section>
  );
};

export const PanelRow = ({children, dark, style}: Surface) => {
  const p = palette(dark);
  return (
    <div style={{
      boxSizing: 'border-box', minHeight: 42, padding: '8px 13px', display: 'flex', alignItems: 'center',
      gap: 14, justifyContent: 'space-between', borderBottom: `1px solid ${p.line}`, fontSize: 14, ...style,
    }}>{children}</div>
  );
};

export const Toggle = ({progress}: {progress: number}) => (
  <span style={{
    width: 32, height: 18, borderRadius: 9, position: 'relative', display: 'inline-block',
    flexShrink: 0, background: '#D9D5CB', overflow: 'hidden',
  }}>
    <span style={{position: 'absolute', inset: 0, background: film.deepAsh, opacity: progress}}/>
    <span style={{
      position: 'absolute', width: 14, height: 14, left: 2 + progress * 14, top: 2, borderRadius: 7,
      background: '#FFFFFF', boxShadow: '0 1px 2px rgba(24,29,36,0.22)',
    }}/>
  </span>
);

export const Cursor = ({x, y, opacity = 1, press = 0}: {
  x: number; y: number; opacity?: number; press?: number;
}) => (
  <svg viewBox="0 0 24 29" width="24" height="29" style={{
    position: 'absolute', left: x, top: y, opacity, pointerEvents: 'none',
    transform: `scale(${1 - press * 0.12})`, transformOrigin: '3px 2px', zIndex: 5,
    filter: 'drop-shadow(0 1px 2px #181D2440)',
  }}>
    <path d="M3 2 L3 23 L8.9 18 L13.8 26 L17.5 23.8 L12.6 15.9 L21 15.6 Z" fill={film.darkest} stroke={film.ivory} strokeWidth={1.5} strokeLinejoin="round"/>
  </svg>
);

export const Field = ({children, dark, style}: Surface) => {
  const p = palette(dark);
  return <div style={{
    boxSizing: 'border-box', border: `1px solid ${p.border}`, borderRadius: 6, background: p.field,
    padding: '8px 11px', fontFamily: fonts.mono, fontSize: 13, ...style,
  }}>{children}</div>;
};
