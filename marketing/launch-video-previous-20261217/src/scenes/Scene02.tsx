// Scene 2: the problem. Two lines over an out-of-focus, generic, crowded proxy window, and a timer that
// runs down from 30:00.
import React from 'react';
import {AbsoluteFill, useCurrentFrame} from 'remotion';
import {easeInOut, rand, seg} from '../anim';
import {film, fonts} from '../theme';
import {Headline} from '../ui/Type';

const G1 = '#CDD0D4';
const G2 = '#7A7F87';
const G3 = '#363B43';

/** A deliberately generic, busy window: toolbars, a nested tree, a table of tiny columns, tabs. */
export const Clutter: React.FC = () => {
  const bar = (key: React.Key, w: number, h = 10, c = G3, style: React.CSSProperties = {}) => (
    <div key={key} style={{width: w, height: h, background: c, borderRadius: 1, flexShrink: 0, ...style}} />
  );
  return (
    <div
      style={{
        position: 'absolute',
        left: 960 - 640,
        top: 540 - 390,
        width: 1280,
        height: 780,
        background: G1,
        borderRadius: 6,
        overflow: 'hidden',
        display: 'flex',
        flexDirection: 'column',
      }}
    >
      <div style={{height: 26, background: '#B5B9BF', display: 'flex', alignItems: 'center', gap: 6, padding: '0 10px'}}>
        {[0, 1, 2].map((i) => (
          <div key={i} style={{width: 11, height: 11, borderRadius: 6, background: G3}} />
        ))}
        <div style={{flex: 1}} />
        {bar('t', 260, 7, G2)}
        <div style={{flex: 1}} />
      </div>
      {[0, 1].map((row) => (
        <div key={row} style={{height: 40, display: 'flex', alignItems: 'center', gap: 5, padding: '0 8px', borderBottom: `1px solid ${G2}`}}>
          {Array.from({length: 34}, (_, i) =>
            i % 7 === 6 ? (
              <div key={i} style={{width: 1, height: 20, background: G3, margin: '0 4px'}} />
            ) : (
              <div key={i} style={{width: 20 + rand(row * 50 + i) * 12, height: 26, background: i % 3 ? G2 : G3, borderRadius: 3}} />
            ),
          )}
        </div>
      ))}
      <div style={{flex: 1, display: 'flex'}}>
        <div style={{width: 300, borderRight: `4px solid ${G3}`, padding: '6px 4px', display: 'flex', flexDirection: 'column', gap: 9}}>
          {Array.from({length: 30}, (_, i) => {
            const depth = Math.floor(rand(i + 3) * 5);
            return (
              <div key={i} style={{display: 'flex', alignItems: 'center', gap: 5, paddingLeft: depth * 16}}>
                {bar(`a${i}`, 7, 7, G3)}
                {bar(`b${i}`, 9, 9, G2)}
                {bar(`c${i}`, 60 + rand(i * 7) * 160, 10, G3)}
              </div>
            );
          })}
        </div>
        <div style={{flex: 1, display: 'flex', flexDirection: 'column'}}>
          <div style={{flex: 1.3, display: 'flex', flexDirection: 'column'}}>
            <div style={{height: 22, display: 'flex', background: '#B5B9BF', borderBottom: `1px solid ${G3}`}}>
              {Array.from({length: 16}, (_, i) => (
                <div key={i} style={{flex: 1, borderRight: `1px solid ${G3}`, display: 'flex', alignItems: 'center', padding: '0 4px'}}>
                  {bar(`h${i}`, 20 + rand(i + 99) * 20, 5, G3)}
                </div>
              ))}
            </div>
            {Array.from({length: 16}, (_, r) => (
              <div key={r} style={{height: 22, display: 'flex', background: r % 2 ? '#9EA3AA' : G1}}>
                {Array.from({length: 16}, (_, i) => (
                  <div key={i} style={{flex: 1, borderRight: `2px solid ${G3}`, display: 'flex', alignItems: 'center', padding: '0 4px'}}>
                    {bar(`r${r}-${i}`, 8 + rand(r * 31 + i) * 30, 8, G3)}
                  </div>
                ))}
              </div>
            ))}
          </div>
          <div style={{height: 26, display: 'flex', gap: 2, padding: '0 6px', alignItems: 'flex-end', borderTop: `2px solid ${G2}`}}>
            {Array.from({length: 11}, (_, i) => (
              <div key={i} style={{width: 66, height: 20, background: i === 2 ? G1 : G2, borderRadius: '3px 3px 0 0'}} />
            ))}
          </div>
          <div style={{flex: 1, padding: 8, display: 'flex', flexDirection: 'column', gap: 5}}>
            {Array.from({length: 10}, (_, i) => bar(`l${i}`, 120 + rand(i * 13 + 5) * 600, 10, G3, {marginLeft: (i % 4) * 14}))}
          </div>
        </div>
      </div>
      <div style={{height: 22, background: '#B5B9BF', display: 'flex', alignItems: 'center', gap: 12, padding: '0 10px'}}>
        {Array.from({length: 8}, (_, i) => bar(`s${i}`, 40 + rand(i + 300) * 60, 5, G3))}
      </div>
    </div>
  );
};

const Timer: React.FC<{frame: number}> = ({frame}) => {
  const vis = seg(frame, 24, 44) * (1 - seg(frame, 212, 230, easeInOut));
  if (vis <= 0.001) return null;
  const left = Math.round(1800 * (1 - seg(frame, 112, 192, easeInOut)));
  const text = `${Math.floor(left / 60)}:${String(left % 60).padStart(2, '0')}`;
  return (
    <div
      style={{
        position: 'absolute',
        right: 120,
        top: 84,
        opacity: vis * 0.8,
        fontFamily: fonts.sans,
        fontSize: 24,
        fontWeight: 500,
        fontVariantNumeric: 'tabular-nums',
        color: film.railText,
        letterSpacing: '0.02em',
        textAlign: 'right',
        width: 120,
      }}
    >
      {text}
    </div>
  );
};

export const Scene02: React.FC = () => {
  const frame = useCurrentFrame();
  const clutter = seg(frame, 0, 24) * (1 - seg(frame, 194, 228, easeInOut));
  return (
    <AbsoluteFill>
      {clutter > 0.001 ? (
        <AbsoluteFill style={{opacity: 0.2 * clutter, filter: 'blur(12px)'}}>
          <Clutter />
        </AbsoluteFill>
      ) : null}
      <Timer frame={frame} />
      <Headline frame={frame} start={10} end={86} y={540} size={68}>
        Tired of restarting Charles every 30 minutes?
      </Headline>
      <Headline frame={frame} start={102} end={214} y={540} size={64}>
        Cluttered windows. Dated UI.
        <br />
        Setup that never sticks.
      </Headline>
    </AbsoluteFill>
  );
};
