// The app's small building blocks (Theme.swift): buttons, toggles, panels, rows, value boxes, tabs, code.
import React, {createContext, useContext} from 'react';
import {fonts, light, Palette} from '../theme';

export const PaletteContext = createContext<Palette>(light);
export const usePalette = () => useContext(PaletteContext);

/** A small outlined button (HeaderButtonStyle), or a filled one when prominent. */
export const Button: React.FC<{
  children: React.ReactNode;
  prominent?: boolean;
  height?: number;
  width?: number;
  pressed?: number;
  selected?: boolean;
  dim?: boolean;
  style?: React.CSSProperties;
}> = ({children, prominent, height = 26, width, pressed = 0, selected, dim, style}) => {
  const p = usePalette();
  const big = height > 28;
  return (
    <div
      style={{
        height,
        width,
        boxSizing: 'border-box',
        padding: width ? 0 : `0 ${big ? 14 : 10}px`,
        display: 'flex',
        alignItems: 'center',
        justifyContent: 'center',
        gap: 6,
        borderRadius: 6,
        fontFamily: fonts.sans,
        fontSize: big ? 12.5 : 12,
        fontWeight: prominent ? 600 : 400,
        whiteSpace: 'nowrap',
        flexShrink: 0,
        color: prominent ? p.onPrimary : dim ? p.text2 : p.text,
        background: prominent ? p.primary : selected ? p.selection : p.card,
        border: prominent ? 'none' : `1px solid ${selected ? p.accent : p.line2}`,
        transform: `scale(${1 - 0.04 * pressed})`,
        filter: pressed ? `brightness(${1 - 0.12 * pressed})` : undefined,
        ...style,
      }}
    >
      {children}
    </div>
  );
};

/** A macOS switch. `on` runs 0 → 1 so it can slide. */
export const Toggle: React.FC<{on: number; size?: 'small' | 'mini'}> = ({on, size = 'small'}) => {
  const p = usePalette();
  const w = size === 'mini' ? 26 : 32;
  const h = size === 'mini' ? 15 : 18;
  const knob = h - 4;
  const offColor = p.dark ? '#4A5361' : '#D9D4C8';
  return (
    <div
      style={{
        width: w,
        height: h,
        borderRadius: h / 2,
        position: 'relative',
        flexShrink: 0,
        background: mixColor(offColor, p.primary, on),
      }}
    >
      <div
        style={{
          position: 'absolute',
          top: 2,
          left: 2 + (w - knob - 4) * on,
          width: knob,
          height: knob,
          borderRadius: knob / 2,
          background: p.dark ? mixColor('#F2EDE0', '#2B3340', on) : '#FFFFFF',
          boxShadow: '0 1px 2px rgba(0,0,0,0.25)',
        }}
      />
    </div>
  );
};

/** A value in a small monospaced label (ValueBox). */
export const ValueBox: React.FC<{children: React.ReactNode; color?: string; style?: React.CSSProperties}> = ({children, color, style}) => {
  const p = usePalette();
  return (
    <span style={{fontFamily: fonts.mono, fontSize: 11.5, color: color ?? p.text, whiteSpace: 'nowrap', ...style}}>{children}</span>
  );
};

/** The small macOS spinner. */
export const Spinner: React.FC<{frame: number; size?: number}> = ({frame, size = 14}) => {
  const p = usePalette();
  return (
    <svg width={size} height={size} viewBox="0 0 20 20" style={{display: 'block', flexShrink: 0}}>
      {Array.from({length: 8}, (_, i) => {
        const a = (i / 8) * Math.PI * 2;
        const step = Math.floor(frame / 3) % 8;
        const age = (i - step + 8) % 8;
        return (
          <line
            key={i}
            x1={10 + Math.cos(a) * 4.5}
            y1={10 + Math.sin(a) * 4.5}
            x2={10 + Math.cos(a) * 8}
            y2={10 + Math.sin(a) * 8}
            stroke={p.text2}
            strokeWidth={2}
            strokeLinecap="round"
            opacity={0.25 + 0.75 * (1 - age / 8)}
          />
        );
      })}
    </svg>
  );
};

/** A bordered panel with a title bar (Panel in Theme.swift). Without a title it is a plain card. */
export const Panel: React.FC<{
  title?: string;
  meta?: string;
  accessory?: React.ReactNode;
  children: React.ReactNode;
  style?: React.CSSProperties;
}> = ({title, meta, accessory, children, style}) => {
  const p = usePalette();
  return (
    <div
      style={{
        background: p.card,
        border: `1px solid ${p.line}`,
        borderRadius: 10,
        overflow: 'hidden',
        ...style,
      }}
    >
      {title ? (
        <div
          style={{
            height: 34,
            display: 'flex',
            alignItems: 'center',
            gap: 6,
            padding: '0 8px 0 12px',
            background: p.card2,
            borderBottom: `1px solid ${p.line}`,
          }}
        >
          <span style={{fontFamily: fonts.sans, fontSize: 12, fontWeight: 600, color: p.text}}>{title}</span>
          {meta ? <span style={{fontFamily: fonts.sans, fontSize: 11.5, color: p.text2, whiteSpace: 'nowrap'}}>{meta}</span> : null}
          <div style={{flex: 1}} />
          {accessory}
        </div>
      ) : null}
      {children}
    </div>
  );
};

/** One line inside a panel: label on the left, its value or control on the right, a hairline below. */
export const PanelRow: React.FC<{
  label: React.ReactNode;
  note?: string;
  labelWidth?: number;
  children?: React.ReactNode;
  last?: boolean;
  style?: React.CSSProperties;
}> = ({label, note, labelWidth, children, last, style}) => {
  const p = usePalette();
  return (
    <div
      style={{
        minHeight: 38,
        boxSizing: 'border-box',
        display: 'flex',
        alignItems: 'center',
        gap: 10,
        padding: '7px 12px',
        borderBottom: last ? 'none' : `1px solid ${p.line}`,
        ...style,
      }}
    >
      <div style={{width: labelWidth, flex: labelWidth ? 'none' : 1, display: 'flex', flexDirection: 'column', gap: 2}}>
        <span style={{fontFamily: fonts.sans, fontSize: 12, color: p.text}}>{label}</span>
        {note ? <span style={{fontFamily: fonts.sans, fontSize: 11, color: p.text2}}>{note}</span> : null}
      </div>
      {children}
    </div>
  );
};

/** A text field in a small bordered box. */
export const Field: React.FC<{children?: React.ReactNode; width?: number; height?: number; style?: React.CSSProperties}> = ({
  children,
  width,
  height = 24,
  style,
}) => {
  const p = usePalette();
  return (
    <div
      style={{
        width,
        flex: width ? 'none' : 1,
        height,
        boxSizing: 'border-box',
        display: 'flex',
        alignItems: 'center',
        padding: '0 8px',
        fontFamily: fonts.mono,
        fontSize: 12,
        color: p.text,
        background: p.bg,
        border: `1px solid ${p.line2}`,
        borderRadius: 5,
        overflow: 'hidden',
        whiteSpace: 'nowrap',
        ...style,
      }}
    >
      {children}
    </div>
  );
};

/** The segmented picker the app uses for tabs (pigeonTabs). */
export const Segmented: React.FC<{items: string[]; selected: number}> = ({items, selected}) => {
  const p = usePalette();
  return (
    <div
      style={{
        display: 'flex',
        height: 22,
        padding: 2,
        gap: 2,
        boxSizing: 'border-box',
        borderRadius: 7,
        background: p.dark ? '#262D37' : '#EFEBE1',
        border: `1px solid ${p.line}`,
        flexShrink: 0,
      }}
    >
      {items.map((item, i) => (
        <div
          key={item}
          style={{
            padding: '0 9px',
            display: 'flex',
            alignItems: 'center',
            borderRadius: 5,
            fontFamily: fonts.sans,
            fontSize: 11,
            fontWeight: i === selected ? 600 : 400,
            whiteSpace: 'nowrap',
            color: i === selected ? p.text : p.text2,
            background: i === selected ? (p.dark ? '#3A4352' : '#FFFFFF') : 'transparent',
            boxShadow: i === selected ? '0 1px 1.5px rgba(0,0,0,0.12)' : 'none',
          }}
        >
          {item}
        </div>
      ))}
    </div>
  );
};

/** A small rounded label, used for device tags in the call list. */
export const Tag: React.FC<{children: React.ReactNode; color?: string; bg?: string}> = ({children, color, bg}) => {
  const p = usePalette();
  return (
    <span
      style={{
        fontFamily: fonts.sans,
        fontSize: 10.5,
        color: color ?? p.text2,
        background: bg ?? p.field,
        padding: '1px 6px',
        borderRadius: 4,
        whiteSpace: 'nowrap',
        flexShrink: 0,
      }}
    >
      {children}
    </span>
  );
};

/** Pretty-printed JSON with the theme's code colours. */
export const Code: React.FC<{text: string; fontSize?: number; lineHeight?: number; style?: React.CSSProperties}> = ({
  text,
  fontSize = 12,
  lineHeight = 1.55,
  style,
}) => {
  const p = usePalette();
  const lines = text.split('\n');
  const token = /("(?:[^"\\]|\\.)*")(\s*:)?|(-?\d+(?:\.\d+)?)|\b(true|false|null)\b/g;
  return (
    <div style={{fontFamily: fonts.mono, fontSize, lineHeight, color: p.text, whiteSpace: 'pre', ...style}}>
      {lines.map((line, li) => {
        const parts: React.ReactNode[] = [];
        let last = 0;
        let m: RegExpExecArray | null;
        token.lastIndex = 0;
        while ((m = token.exec(line))) {
          if (m.index > last) parts.push(line.slice(last, m.index));
          if (m[1] && m[2]) {
            parts.push(
              <span key={m.index} style={{color: p.text}}>
                {m[1]}
              </span>,
              m[2],
            );
          } else if (m[1]) {
            parts.push(
              <span key={m.index} style={{color: p.string}}>
                {m[1]}
              </span>,
            );
          } else if (m[3]) {
            parts.push(
              <span key={m.index} style={{color: p.number}}>
                {m[3]}
              </span>,
            );
          } else {
            parts.push(
              <span key={m.index} style={{color: p.literal}}>
                {m[4]}
              </span>,
            );
          }
          last = m.index + m[0].length;
        }
        if (last < line.length) parts.push(line.slice(last));
        return <div key={li}>{parts.length ? parts : ' '}</div>;
      })}
    </div>
  );
};

/** Mixes two #RRGGBB colours. */
export const mixColor = (a: string, b: string, t: number) => {
  const pa = parseInt(a.slice(1), 16);
  const pb = parseInt(b.slice(1), 16);
  const ch = (v: number, s: number) => (v >> s) & 0xff;
  const m = (s: number) => Math.round(ch(pa, s) + (ch(pb, s) - ch(pa, s)) * t);
  return `rgb(${m(16)}, ${m(8)}, ${m(0)})`;
};
