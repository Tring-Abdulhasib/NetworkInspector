// Scene 5: every simulator, zero setup. The auto-install toggle switches on and each booted simulator
// gets the certificate on its own; their calls start to flow.
import React from 'react';
import {AbsoluteFill, useCurrentFrame} from 'remotion';
import {easeInOut, seg} from '../anim';
import {simulatorCalls} from '../data';
import {fonts, light} from '../theme';
import {IconCheck} from '../ui/Icons';
import {PaletteContext, PanelRow, Spinner, Toggle, usePalette} from '../ui/kit';
import {SetupPanel, SetupScreen} from '../ui/screens/Setup';
import {Stage} from '../ui/Stage';
import {TrafficCorner} from '../ui/TrafficCorner';
import {Headline, Secondary} from '../ui/Type';
import {Window} from '../ui/Window';

const SIMS = ['iPhone 17 Pro · iOS 26', 'iPad Air · iPadOS 26', 'Apple TV 4K · tvOS 26'];
const SIM_AT = [80, 98, 116];
const INSTALL_AFTER = 34;

const SimRow: React.FC<{frame: number; label: string; at: number; last: boolean}> = ({frame, label, at, last}) => {
  const p = usePalette();
  const t = seg(frame, at, at + 14);
  const done = seg(frame, at + INSTALL_AFTER, at + INSTALL_AFTER + 10);
  if (t <= 0) return null;
  return (
    <div style={{height: 38 * t, overflow: 'hidden', opacity: t}}>
      <PanelRow label={label} last={last}>
        <div style={{position: 'relative', width: 170, height: 18, display: 'flex', justifyContent: 'flex-end', alignItems: 'center'}}>
          {done < 1 ? (
            <div style={{position: 'absolute', right: 0, opacity: 1 - done}}>
              <Spinner frame={frame} size={15} />
            </div>
          ) : null}
          <div style={{display: 'flex', alignItems: 'center', gap: 5, opacity: done, transform: `translateX(${(1 - done) * 6}px)`}}>
            <IconCheck size={14} color={p.ok} weight={2.2} />
            <span style={{fontFamily: fonts.sans, fontSize: 12, color: p.ok}}>Certificate installed</span>
          </div>
        </div>
      </PanelRow>
    </div>
  );
};

export const Scene05: React.FC<{start: number}> = ({start}) => {
  const frame = useCurrentFrame();
  const booted = SIM_AT.filter((at) => frame >= at).length;
  const empty = 1 - seg(frame, SIM_AT[0] - 4, SIM_AT[0] + 8);
  const railSel = 3 * seg(frame, 2, 18, easeInOut);
  return (
    <AbsoluteFill>
      <Stage frame={start + frame}>
        <Window palette={light} railSel={railSel} badges={{0: '16'}}>
          <PaletteContext.Provider value={light}>
            <SetupScreen page="simulators" states={{simulators: {text: booted ? `${booted} running` : 'None running'}}}>
              <SetupPanel>
                <PanelRow label="Install the certificate in booted simulators automatically" last={booted === 0 && empty <= 0}>
                  <Toggle on={seg(frame, 56, 64, (v) => v)} />
                </PanelRow>
                {empty > 0.001 ? (
                  <div style={{height: 38 * empty, overflow: 'hidden', opacity: empty}}>
                    <PanelRow label="No simulators are running." last />
                  </div>
                ) : null}
                {SIMS.map((label, i) => (
                  <SimRow key={label} frame={frame} label={label} at={SIM_AT[i]} last={i === SIMS.length - 1} />
                ))}
              </SetupPanel>
            </SetupScreen>
          </PaletteContext.Provider>
          <TrafficCorner frame={frame} start={170} rowsStart={196} every={9} calls={simulatorCalls} x={830} y={548} />
        </Window>
      </Stage>
      <Headline frame={frame} start={12} end={392} y={92}>
        Every simulator. Zero setup.
      </Headline>
      <Secondary frame={frame} start={150} end={392} y={1024}>
        Boot a simulator. Pigeon does the rest.
      </Secondary>
    </AbsoluteFill>
  );
};
