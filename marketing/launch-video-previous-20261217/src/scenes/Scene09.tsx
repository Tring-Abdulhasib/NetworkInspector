// Scene 9: the Composer, in dark mode. A cURL command types itself in, the request fills in, Send, 200 OK.
import React from 'react';
import {AbsoluteFill, useCurrentFrame} from 'remotion';
import {easeInOut, lerp, seg} from '../anim';
import {curlText, homeCalls, WATCH_HISTORY, watchHistoryBody} from '../data';
import {dark, light} from '../theme';
import {Cursor} from '../ui/Cursor';
import {ComposerScreen, SEND_BUTTON} from '../ui/screens/Composer';
import {TrafficScreen} from '../ui/screens/Traffic';
import {Stage} from '../ui/Stage';
import {Headline, Secondary} from '../ui/Type';
import {Layer, Window} from '../ui/Window';
import {overrideRows} from './Scene08';

const TYPE_START = 56;
/** About 45 characters a second. */
const CHARS_PER_FRAME = 1.5;
export const CLICK = 150;

export const Scene09: React.FC<{start: number}> = ({start}) => {
  const frame = useCurrentFrame();
  const toDark = seg(frame, 12, 32, easeInOut);
  const toComposer = seg(frame, 40, 56, easeInOut);
  const typed = Math.max(0, (frame - TYPE_START) * CHARS_PER_FRAME);
  const typingDone = TYPE_START + curlText.length / CHARS_PER_FRAME;
  const filled = seg(frame, typingDone + 2, typingDone + 14, (v) => v);
  const pressed = seg(frame, CLICK - 3, CLICK, (v) => v) * (1 - seg(frame, CLICK + 2, CLICK + 7, (v) => v));
  const response = frame < CLICK + 1 ? 'none' : frame < CLICK + 12 ? 'sending' : 'done';
  const glide = seg(frame, 128, 147, easeInOut);
  const cursor = {
    x: lerp(1120, SEND_BUTTON.x, glide),
    y: lerp(330, SEND_BUTTON.y, glide),
    opacity: seg(frame, 124, 136) * (1 - seg(frame, 166, 180)),
  };
  // Traffic as Scene 8 left it, so the dissolve between the scenes is seamless.
  const rows = overrideRows(10_000);
  const traffic = (
    <TrafficScreen
      rows={rows}
      count={rows.length}
      selected={WATCH_HISTORY}
      detail={{call: homeCalls[WATCH_HISTORY], pressed: 0, body: watchHistoryBody}}
      banner={1}
    />
  );
  const railSel = toComposer;
  return (
    <AbsoluteFill>
      <Stage frame={start + frame}>
        {toDark < 1 ? (
          <Window palette={light} railSel={railSel} badges={{0: String(rows.length), 2: '1'}}>
            <Layer>{traffic}</Layer>
          </Window>
        ) : null}
        {toDark > 0 ? (
          <Window palette={dark} railSel={railSel} badges={{0: String(rows.length), 2: '1'}} style={{opacity: toDark}}>
            <Layer>{traffic}</Layer>
            <Layer opacity={toComposer}>
              <ComposerScreen
                frame={frame}
                typed={typed}
                filled={filled}
                sendPressed={pressed}
                response={response}
                responseT={seg(frame, CLICK + 12, CLICK + 26)}
              />
            </Layer>
          </Window>
        ) : null}
        <Cursor x={cursor.x} y={cursor.y} opacity={cursor.opacity} pressed={pressed} />
      </Stage>
      <Headline frame={frame} start={10} end={204} y={92}>
        A composer, built in.
      </Headline>
      <Secondary frame={frame} start={96} end={204} y={1024}>
        Paste a cURL. Edit. Send.
      </Secondary>
    </AbsoluteFill>
  );
};
