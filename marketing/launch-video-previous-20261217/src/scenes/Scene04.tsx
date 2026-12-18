// Scene 4: the app arrives. The window rises onto the stage and calls stream into Traffic.
import React from 'react';
import {AbsoluteFill, useCurrentFrame} from 'remotion';
import {seg} from '../anim';
import {homeCalls} from '../data';
import {light} from '../theme';
import {RowState, TrafficScreen} from '../ui/screens/Traffic';
import {Stage} from '../ui/Stage';
import {Caption} from '../ui/Type';
import {Window} from '../ui/Window';

export const ROWS_START = 28;
export const ROW_EVERY = 5;

export const streamRows = (frame: number): RowState[] =>
  homeCalls.map((call, i) => {
    const t = seg(frame, ROWS_START + i * ROW_EVERY, ROWS_START + i * ROW_EVERY + 12);
    return {call, opacity: t, y: (1 - t) * 8};
  });

export const Scene04: React.FC<{start: number}> = ({start}) => {
  const frame = useCurrentFrame();
  const rows = streamRows(frame);
  const count = rows.filter((r) => r.opacity > 0).length;
  return (
    <AbsoluteFill>
      <Stage frame={start + frame}>
        <Window palette={light} railSel={0} badges={count ? {0: String(count)} : undefined}>
          <TrafficScreen rows={rows} count={count} />
        </Window>
      </Stage>
      <Caption frame={frame} start={54} end={148} x={316} y={1000}>
        Clean. Calm. Built for Mac.
      </Caption>
    </AbsoluteFill>
  );
};
