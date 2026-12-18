// Scene 8: overrides. A call is selected, Override response opens the rule, the status rolls to 500,
// Slow (3 s) is chosen, the banner slides in, and the next matching call comes back 500.
import React from 'react';
import {AbsoluteFill, useCurrentFrame} from 'remotion';
import {easeInOut, lerp, seg} from '../anim';
import {homeCalls, overriddenCall, WATCH_HISTORY, watchHistoryBody} from '../data';
import {DovePass} from '../dove/Dove';
import {light} from '../theme';
import {Cursor} from '../ui/Cursor';
import {OverridesScreen} from '../ui/screens/Overrides';
import {OVERRIDE_BUTTON, RowState, TrafficScreen} from '../ui/screens/Traffic';
import {Stage} from '../ui/Stage';
import {Headline, Secondary} from '../ui/Type';
import {Layer, Window} from '../ui/Window';

export const CLICK = 100;
const TO_OVERRIDES = 108;
const BACK_TO_TRAFFIC = 244;
const NEW_CALL = 272;

/** Traffic as it stands at a frame of this scene: every home call, then the overridden one. */
export const overrideRows = (frame: number): RowState[] => {
  const rows: RowState[] = homeCalls.map((call) => ({call, opacity: 1}));
  const t = seg(frame, NEW_CALL, NEW_CALL + 12);
  rows.push({call: overriddenCall, opacity: t, y: (1 - t) * 8, highlight: 1 - seg(frame, NEW_CALL + 20, NEW_CALL + 70, easeInOut)});
  return rows;
};

export const Scene08: React.FC<{start: number}> = ({start}) => {
  const frame = useCurrentFrame();
  const pressed = seg(frame, CLICK - 3, CLICK, (v) => v) * (1 - seg(frame, CLICK + 2, CLICK + 7, (v) => v));
  const toOverrides = seg(frame, TO_OVERRIDES, TO_OVERRIDES + 16, easeInOut);
  const back = seg(frame, BACK_TO_TRAFFIC, BACK_TO_TRAFFIC + 16, easeInOut);
  const banner = seg(frame, 204, 222);
  const railSel = lerp(3, 0, seg(frame, 2, 18, easeInOut)) + 2 * toOverrides - 2 * back;
  const rows = overrideRows(frame);
  const count = rows.filter((r) => r.opacity > 0).length;
  const glide = seg(frame, 54, 94, easeInOut);
  const cursor = {
    x: lerp(760, OVERRIDE_BUTTON.x, glide),
    y: lerp(600, OVERRIDE_BUTTON.y, glide),
    opacity: seg(frame, 44, 58) * (1 - seg(frame, 106, 120)),
  };
  const detail = {call: homeCalls[WATCH_HISTORY], pressed, body: watchHistoryBody};
  return (
    <AbsoluteFill>
      <Stage frame={start + frame}>
        <Window palette={light} railSel={railSel} badges={{0: String(count), 2: banner > 0.5 ? '1' : ''}}>
          <Layer>
            <TrafficScreen rows={rows} count={count} selected={WATCH_HISTORY} detail={detail} banner={back > 0 ? banner : 0} />
          </Layer>
          <Layer opacity={toOverrides * (1 - back)}>
            <OverridesScreen statusT={seg(frame, 148, 172, easeInOut)} slow={seg(frame, 184, 190)} banner={banner} />
          </Layer>
        </Window>
        <Cursor x={cursor.x} y={cursor.y} opacity={cursor.opacity} pressed={pressed} />
      </Stage>
      <DovePass
        frame={frame}
        pass={{
          start: 0,
          dur: 44,
          from: {x: 120, y: 132},
          via: {x: 330, y: 30},
          to: {x: 415, y: 74},
          width: [96, 104],
          peak: 0.45,
          fadeOut: 0.3,
        }}
      />
      <Headline frame={frame} start={32} end={368} y={92}>
        Change any response. No code.
      </Headline>
      <Secondary frame={frame} start={284} end={368} y={1024}>
        Test the edge cases without touching the server.
      </Secondary>
    </AbsoluteFill>
  );
};
