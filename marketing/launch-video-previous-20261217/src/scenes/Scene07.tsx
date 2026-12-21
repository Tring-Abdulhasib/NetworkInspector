// Scene 7: Apple TV, one click. The cursor clicks Install Profile; each paired TV goes Not installed →
// Waiting → Installed, the TV outline shows the icon, and its calls arrive.
import React from 'react';
import {AbsoluteFill, useCurrentFrame} from 'remotion';
import {easeInOut, lerp, seg} from '../anim';
import {tvCalls} from '../data';
import {light} from '../theme';
import {Cursor} from '../ui/Cursor';
import {TV} from '../ui/Devices';
import {Button, PanelRow, ValueBox, usePalette} from '../ui/kit';
import {PAGE_W, PAGE_X, SetupPanel, SetupScreen} from '../ui/screens/Setup';
import {Stage} from '../ui/Stage';
import {TrafficCorner} from '../ui/TrafficCorner';
import {Headline, Secondary} from '../ui/Type';
import {Window} from '../ui/Window';

const PANEL_Y = 70;
const BUTTON_W = 104;
export const INSTALL_BUTTON = {x: PAGE_X + PAGE_W - 12 - BUTTON_W / 2, y: PANEL_Y + 1 + 19};
export const CLICK = 124;

type TVState = 'none' | 'waiting' | 'installed';

const TVRow: React.FC<{label: string; waitingAt: number; installedAt: number; frame: number; pressed?: number; last?: boolean}> = ({
  label,
  waitingAt,
  installedAt,
  frame,
  pressed = 0,
  last,
}) => {
  const p = usePalette();
  const w = seg(frame, waitingAt, waitingAt + 8);
  const done = seg(frame, installedAt, installedAt + 10);
  const state: TVState = done > 0 ? 'installed' : w > 0 ? 'waiting' : 'none';
  const text = state === 'installed' ? 'Installed' : state === 'waiting' ? 'Waiting' : 'Not installed';
  const color = state === 'installed' ? p.ok : state === 'waiting' ? p.warn : p.text2;
  const textOpacity = state === 'installed' ? done : state === 'waiting' ? w : 1;
  return (
    <PanelRow label={label} last={last}>
      <ValueBox color={color} style={{opacity: textOpacity}}>
        {text}
      </ValueBox>
      <div style={{position: 'relative', width: BUTTON_W, height: 24}}>
        <div style={{position: 'absolute', inset: 0, opacity: 1 - w}}>
          <Button height={24} width={BUTTON_W} pressed={pressed}>
            Install Profile
          </Button>
        </div>
        <div style={{position: 'absolute', inset: 0, opacity: done}}>
          <Button height={24} width={BUTTON_W} dim>
            Remove
          </Button>
        </div>
      </div>
    </PanelRow>
  );
};

export const Scene07: React.FC<{start: number}> = ({start}) => {
  const frame = useCurrentFrame();
  const pressed = seg(frame, CLICK - 3, CLICK, (v) => v) * (1 - seg(frame, CLICK + 2, CLICK + 7, (v) => v));
  const glide = seg(frame, 76, 118, easeInOut);
  const cursor = {
    x: lerp(1180, INSTALL_BUTTON.x, glide),
    y: lerp(560, INSTALL_BUTTON.y, glide) + seg(frame, 150, 170, easeInOut) * 30,
    opacity: seg(frame, 64, 78) * (1 - seg(frame, 150, 166)),
  };
  const tvIn = seg(frame, 36, 68);
  const tvOut = seg(frame, 362, 378, easeInOut);
  const tvIcon = seg(frame, 194, 208) * (1 - seg(frame, 250, 268, easeInOut));
  return (
    <AbsoluteFill>
      <Stage frame={start + frame}>
        <Window palette={light} railSel={3} badges={{0: '30'}}>
          <SetupScreen page="appleTV">
            <SetupPanel>
              <TVRow label="Living Room · tvOS 26" waitingAt={CLICK + 2} installedAt={186} frame={frame} pressed={pressed} />
              <TVRow label="Office · tvOS 26" waitingAt={150} installedAt={212} frame={frame} />
              <PanelRow label="Look for paired Apple TVs again" last>
                <Button height={24}>Refresh</Button>
              </PanelRow>
            </SetupPanel>
          </SetupScreen>
          <TrafficCorner frame={frame} start={230} rowsStart={252} every={9} calls={tvCalls} x={830} y={560} />
        </Window>
        <Cursor x={cursor.x} y={cursor.y} opacity={cursor.opacity} pressed={pressed} />
      </Stage>
      <TV x={1436 + (1 - tvIn) * 90} y={448} opacity={tvIn * (1 - tvOut)} icon={tvIcon} />
      <Headline frame={frame} start={12} end={362} y={92}>
        Apple TV. One click.
      </Headline>
      <Secondary frame={frame} start={262} end={362} y={1024}>
        No typing on the TV. No Apple Configurator.
      </Secondary>
    </AbsoluteFill>
  );
};
