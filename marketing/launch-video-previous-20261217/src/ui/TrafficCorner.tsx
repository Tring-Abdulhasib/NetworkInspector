// A corner of the Traffic list that slides in over the window to show calls arriving from a device.
import React from 'react';
import {Call} from '../data';
import {seg} from '../anim';
import {fonts} from '../theme';
import {Panel, usePalette} from './kit';
import {ROW_H, TrafficRow} from './TrafficRow';

export const TrafficCorner: React.FC<{
  frame: number;
  start: number;
  rowsStart: number;
  every: number;
  calls: Call[];
  x?: number;
  y?: number;
  width?: number;
  end?: number;
  /** Grow with the rows that have arrived, instead of reserving room for all of them. */
  grow?: boolean;
}> = ({frame, start, rowsStart, every, calls, x = 880, y = 520, width = 530, end = Infinity, grow}) => {
  const p = usePalette();
  const tin = seg(frame, start, start + 26);
  const tout = end === Infinity ? 0 : seg(frame, end, end + 15);
  const opacity = tin * (1 - tout);
  if (opacity <= 0.001) return null;
  return (
    <div
      style={{
        position: 'absolute',
        left: x,
        top: y,
        width,
        opacity,
        transform: `translateX(${(1 - tin) * 70}px)`,
        boxShadow: '0 18px 50px rgba(24,29,36,0.22)',
        borderRadius: 10,
      }}
    >
      <Panel
        title="Traffic"
        meta="updates as calls arrive"
        accessory={<div style={{width: 7, height: 7, borderRadius: 4, background: p.ok, marginRight: 4}} />}
      >
        <div
          style={{
            height: grow ? calls.reduce((h, _, i) => h + seg(frame, rowsStart + i * every, rowsStart + i * every + 12) * ROW_H, 0) : calls.length * ROW_H,
            overflow: 'hidden',
            position: 'relative',
            fontFamily: fonts.sans,
          }}
        >
          {calls.map((call, i) => {
            const t = seg(frame, rowsStart + i * every, rowsStart + i * every + 12);
            return t > 0 ? (
              <div key={i} style={{position: 'absolute', left: 0, right: 0, top: i * ROW_H}}>
                <TrafficRow call={call} compact opacity={t} y={(1 - t) * -6} />
              </div>
            ) : null;
          })}
        </div>
      </Panel>
    </div>
  );
};
