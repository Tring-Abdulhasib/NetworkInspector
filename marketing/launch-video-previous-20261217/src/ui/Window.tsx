// The window shell: hidden title bar with muted traffic lights, the rail, and the screen on the right.
import React from 'react';
import {fonts, Palette} from '../theme';
import {IconGear, IconMoon, IconPaperplane, IconPencilSquare, IconSun, IconTraffic} from './Icons';
import {PaletteContext} from './kit';
import {WINDOW_H, WINDOW_W} from '../camera';

export const RAIL_W = 64;
const RAIL_ITEMS = [
  {name: 'Traffic', Icon: IconTraffic},
  {name: 'Composer', Icon: IconPaperplane},
  {name: 'Overrides', Icon: IconPencilSquare},
  {name: 'Setup', Icon: IconGear},
];
const ITEM_H = 50;
const ITEM_GAP = 6;
const RAIL_TOP = 40;

const Rail: React.FC<{p: Palette; sel: number; recording: boolean; badges?: Record<number, string>}> = ({p, sel, recording, badges}) => {
  const nearest = Math.round(sel);
  return (
    <div style={{position: 'absolute', left: 0, top: 0, bottom: 0, width: RAIL_W, background: p.rail}}>
      {/* The selection, which slides between items. */}
      <div
        style={{
          position: 'absolute',
          left: 3,
          width: RAIL_W - 6,
          top: RAIL_TOP + sel * (ITEM_H + ITEM_GAP),
          height: ITEM_H,
          borderRadius: 8,
          background: p.railOnBg,
        }}
      />
      {RAIL_ITEMS.map(({name, Icon}, i) => {
        const selected = i === nearest;
        const color = selected ? p.railOn : p.railText;
        return (
          <div
            key={name}
            style={{
              position: 'absolute',
              left: 3,
              width: RAIL_W - 6,
              top: RAIL_TOP + i * (ITEM_H + ITEM_GAP),
              height: ITEM_H,
              display: 'flex',
              flexDirection: 'column',
              alignItems: 'center',
              justifyContent: 'center',
              gap: 3,
              color,
            }}
          >
            <div style={{position: 'relative'}}>
              <Icon size={19} color={color} weight={1.5} />
              {i === 0 ? (
                <div
                  style={{
                    position: 'absolute',
                    left: -10,
                    top: 7,
                    width: 6,
                    height: 6,
                    borderRadius: 3,
                    background: recording ? '#7FC69A' : 'rgba(185,180,168,0.5)',
                  }}
                />
              ) : null}
              {badges?.[i] ? (
                <div
                  style={{
                    position: 'absolute',
                    left: 15,
                    top: -6,
                    minWidth: 16,
                    height: 15,
                    padding: '0 4px',
                    boxSizing: 'border-box',
                    borderRadius: 8,
                    background: p.railOn,
                    color: '#2B3340',
                    fontFamily: fonts.sans,
                    fontSize: 9.5,
                    fontWeight: 700,
                    display: 'flex',
                    alignItems: 'center',
                    justifyContent: 'center',
                    fontVariantNumeric: 'tabular-nums',
                  }}
                >
                  {badges[i]}
                </div>
              ) : null}
            </div>
            <span style={{fontFamily: fonts.sans, fontSize: 10, fontWeight: selected ? 600 : 400}}>{name}</span>
          </div>
        );
      })}
      {/* Appearance and the proxy's state at the bottom. */}
      <div
        style={{
          position: 'absolute',
          bottom: 66,
          left: 0,
          width: RAIL_W,
          display: 'flex',
          flexDirection: 'column',
          alignItems: 'center',
          gap: 3,
          color: p.railText,
        }}
      >
        {p.dark ? <IconMoon size={15} color={p.railText} weight={1.5} /> : <IconSun size={15} color={p.railText} weight={1.5} />}
        <span style={{fontFamily: fonts.sans, fontSize: 9.5}}>{p.dark ? 'Dark' : 'Light'}</span>
      </div>
      <div
        style={{
          position: 'absolute',
          bottom: 16,
          left: 0,
          width: RAIL_W,
          display: 'flex',
          flexDirection: 'column',
          alignItems: 'center',
          gap: 3,
        }}
      >
        <div style={{width: 8, height: 8, borderRadius: 4, background: '#7FC69A'}} />
        <span style={{fontFamily: fonts.mono, fontSize: 9.5, color: p.railText}}>:9090</span>
      </div>
    </div>
  );
};

export const Window: React.FC<{
  palette: Palette;
  railSel: number;
  recording?: boolean;
  badges?: Record<number, string>;
  children: React.ReactNode;
  style?: React.CSSProperties;
}> = ({palette: p, railSel, recording = true, badges, children, style}) => (
  <PaletteContext.Provider value={p}>
    <div
      style={{
        position: 'absolute',
        left: 0,
        top: 0,
        width: WINDOW_W,
        height: WINDOW_H,
        borderRadius: 14,
        overflow: 'hidden',
        background: p.bg,
        color: p.text,
        fontFamily: fonts.sans,
        ...style,
      }}
    >
      <Rail p={p} sel={railSel} recording={recording} badges={badges} />
      {/* Traffic lights, muted. */}
      <div style={{position: 'absolute', left: 10, top: 13, display: 'flex', gap: 7}}>
        {[0, 1, 2].map((i) => (
          <div key={i} style={{width: 11, height: 11, borderRadius: 6, background: p.dark ? '#5A6372' : '#E0DCD2', opacity: 0.9}} />
        ))}
      </div>
      <div style={{position: 'absolute', left: RAIL_W, top: 0, right: 0, bottom: 0, background: p.bg, overflow: 'hidden'}}>{children}</div>
      {/* A hairline edge so the window reads on the dark stage. */}
      <div
        style={{
          position: 'absolute',
          inset: 0,
          borderRadius: 14,
          boxShadow: `inset 0 0 0 1px ${p.windowEdge}`,
          pointerEvents: 'none',
        }}
      />
    </div>
  </PaletteContext.Provider>
);

/** Content stacked inside the screen area, so screens can cross-dissolve. */
export const Layer: React.FC<{opacity?: number; children: React.ReactNode; style?: React.CSSProperties}> = ({opacity = 1, children, style}) =>
  opacity <= 0.001 ? null : <div style={{position: 'absolute', inset: 0, opacity, isolation: 'isolate', zIndex: 0, ...style}}>{children}</div>;
