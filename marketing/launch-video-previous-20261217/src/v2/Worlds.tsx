// Version 2's feature worlds. Each is the app window (plus any device beside it) as a function of the
// section's frame, with its camera keyframes and the rectangle its zoom-through grows out of.
import React from 'react';
import {AbsoluteFill, Easing} from 'remotion';
import {easeInOut, lerp, seg} from '../anim';
import {curlText, homeCalls, iphoneCalls, overriddenCall, QR_URL, simulatorCalls, tvCalls, TV_URL, WATCH_HISTORY, watchHistoryBody} from '../data';
import {dark, fonts, light} from '../theme';
import {Cursor} from '../ui/Cursor';
import {Phone, TV} from '../ui/Devices';
import {IconCheck} from '../ui/Icons';
import {Button, PaletteContext, PanelRow, Spinner, Toggle, usePalette, ValueBox} from '../ui/kit';
import {QR} from '../ui/QR';
import {ComposerScreen, SEND_BUTTON} from '../ui/screens/Composer';
import {OverridesScreen} from '../ui/screens/Overrides';
import {SetupPanel, SetupScreen} from '../ui/screens/Setup';
import {OVERRIDE_BUTTON, RowState, TrafficScreen} from '../ui/screens/Traffic';
import {TrafficCorner} from '../ui/TrafficCorner';
import {Layer, Window} from '../ui/Window';
import {Key, poseAt, pushEase, Rect} from './cam';
import {Paper, World} from './kit';

const linear = (v: number) => v;
const press = (f: number, at: number) => seg(f, at - 3, at, linear) * (1 - seg(f, at + 2, at + 7, linear));

/** A cursor that glides to a target, clicks, and fades. */
const cursorAt = (f: number, from: {x: number; y: number}, to: {x: number; y: number}, appear: number, arrive: number, hide: number) => {
  const g = seg(f, appear + 2, arrive, Easing.bezier(0.3, 0, 0.2, 1));
  return {x: lerp(from.x, to.x, g), y: lerp(from.y, to.y, g), opacity: seg(f, appear, appear + 6) * (1 - seg(f, hide, hide + 8))};
};

/** Setup's sidebar rows, in window coordinates (rail included). */
export const sidebarRow = (i: number): Rect => ({x: 72, y: 78 + i * 47, w: 214, h: 44, r: 7});
const sidebarCentre = (i: number) => ({x: 72 + 80, y: 78 + i * 47 + 22});

// ---------- Simulators ----------

const SIMS = ['iPhone 17 Pro · iOS 26', 'iPad Air · iPadOS 26', 'Apple TV 4K · tvOS 26'];
const SIM_IN = [100, 108, 116];
const SIM_DONE = [162, 180, 198];

const SimRow: React.FC<{f: number; label: string; at: number; done: number; last: boolean}> = ({f, label, at, done, last}) => {
  const p = usePalette();
  const t = seg(f, at, at + 12);
  const d = seg(f, done, done + 8);
  if (t <= 0) return null;
  return (
    <div style={{height: 38 * t, overflow: 'hidden', opacity: t}}>
      <PanelRow label={label} last={last}>
        <div style={{position: 'relative', width: 170, height: 18, display: 'flex', justifyContent: 'flex-end', alignItems: 'center'}}>
          {d < 1 ? (
            <div style={{position: 'absolute', right: 0, opacity: 1 - d}}>
              <Spinner frame={f} size={15} />
            </div>
          ) : null}
          <div style={{display: 'flex', alignItems: 'center', gap: 5, opacity: d, transform: `translateX(${(1 - d) * 6}px) scale(${0.92 + 0.08 * d})`}}>
            <IconCheck size={14} color={p.ok} weight={2.2} />
            <span style={{fontFamily: fonts.sans, fontSize: 12, color: p.ok}}>Certificate installed</span>
          </div>
        </div>
      </PanelRow>
    </div>
  );
};

export const SIM = {
  click: 450,
  zoomAt: 468,
  keys: [
    {f: 36, x: 720, y: 450, z: 1},
    {f: 72, x: 820, y: 118, z: 3.0, drift: {x: 6}},
    {f: 144, x: 690, y: 127, z: 2.3, drift: {z: 0.006}},
    {f: 166, x: 690, y: 165, z: 2.3, d: 10, drift: {z: 0.006}},
    {f: 184, x: 690, y: 203, z: 2.3, d: 10, drift: {z: 0.006}},
    {f: 206, x: 690, y: 166, z: 1.9, d: 18},
    {f: 234, x: 1095, y: 632, z: 2.5, drift: {y: 22}},
    {f: 396, x: 360, y: 250, z: 1.8},
    {f: 420, x: 200, y: 241, z: 2.4, d: 20},
    {f: 468, x: 179, y: 241, z: 3.4, d: 18, ease: pushEase},
  ] as Key[],
  rect: sidebarRow(3),
};

export const SimWorld: React.FC<{f: number}> = ({f}) => {
  const booted = SIM_IN.filter((at) => f >= at).length;
  const empty = 1 - seg(f, SIM_IN[0] - 4, SIM_IN[0] + 8);
  const toProfile = f >= SIM.click + 2;
  const cur = cursorAt(f, {x: 520, y: 430}, sidebarCentre(3), 400, SIM.click - 4, SIM.zoomAt + 8);
  const pressed = press(f, SIM.click);
  return (
    <AbsoluteFill>
      <Paper />
      <World pose={poseAt(SIM.keys, f)}>
        <Window palette={light} railSel={3} badges={{0: '16'}}>
          <PaletteContext.Provider value={light}>
            {toProfile ? (
              <SetupScreen page="profile">
                <ProfilePanel f={0} />
              </SetupScreen>
            ) : (
              <SetupScreen page="simulators" states={{simulators: {text: booted ? `${booted} running` : 'None running'}}}>
                <SetupPanel>
                  <PanelRow label="Install the certificate in booted simulators automatically" last={booted === 0 && empty <= 0}>
                    <Toggle on={seg(f, 90, 98, linear)} />
                  </PanelRow>
                  {empty > 0.001 ? (
                    <div style={{height: 38 * empty, overflow: 'hidden', opacity: empty}}>
                      <PanelRow label="No simulators are running." last />
                    </div>
                  ) : null}
                  {SIMS.map((label, i) => (
                    <SimRow key={label} f={f} label={label} at={SIM_IN[i]} done={SIM_DONE[i]} last={i === SIMS.length - 1} />
                  ))}
                </SetupPanel>
              </SetupScreen>
            )}
          </PaletteContext.Provider>
          <TrafficCorner frame={f} start={222} rowsStart={238} every={9} calls={simulatorCalls} x={830} y={520} end={toProfile ? 0 : Infinity} />
        </Window>
        <Cursor x={cur.x} y={cur.y} opacity={cur.opacity} pressed={pressed} size={20} />
      </World>
    </AbsoluteFill>
  );
};

// ---------- iPhone ----------

const QR_SIZE = 196;
export const ProfilePanel: React.FC<{f: number; scanFrom?: number}> = ({f, scanFrom = 1e6}) => {
  const p = usePalette();
  const scan = seg(f, scanFrom, scanFrom + 28, easeInOut);
  const scanVis = seg(f, scanFrom - 4, scanFrom + 2) * (1 - seg(f, scanFrom + 26, scanFrom + 34));
  return (
    <SetupPanel>
      <div style={{display: 'flex', gap: 16, padding: 12, borderBottom: `1px solid ${p.line}`}}>
        <div style={{display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 6}}>
          <div style={{position: 'relative', border: `1px solid ${p.line}`, borderRadius: 12}}>
            <QR text={QR_URL} size={QR_SIZE} color="#2B3340" background="#FFFFFF" />
            {scanVis > 0.001 ? (
              <div
                style={{
                  position: 'absolute',
                  left: 6,
                  right: 6,
                  top: 4 + (QR_SIZE - 8) * scan - 26,
                  height: 26,
                  opacity: scanVis,
                  background: 'linear-gradient(180deg, rgba(77,89,105,0) 0%, rgba(77,89,105,0.16) 100%)',
                  borderBottom: '2px solid rgba(77,89,105,0.85)',
                }}
              />
            ) : null}
          </div>
          <span style={{fontFamily: fonts.sans, fontSize: 11, color: p.text2}}>iPhone: scan, open in Safari</span>
        </div>
        <div style={{display: 'flex', flexDirection: 'column', gap: 8, paddingTop: 2}}>
          <span style={{fontFamily: fonts.sans, fontSize: 11.5, color: p.text2}}>Apple TV: type this in Add Profile</span>
          <span style={{fontFamily: fonts.mono, fontSize: 18, fontWeight: 600, color: p.text}}>{TV_URL}</span>
          <div style={{display: 'flex', gap: 8}}>
            <Button>Copy</Button>
            <Button>Save Profile…</Button>
          </div>
        </div>
      </div>
      <PanelRow label="Include the Wi-Fi network in the profile" last>
        <Toggle on={1} />
      </PanelRow>
    </SetupPanel>
  );
};

const PHONE = {x: 1130, y: 110, w: 236};
export const IPH = {
  click: 450,
  zoomAt: 468,
  keys: [
    {f: 54, x: 431, y: 182, z: 3.0, drift: {z: 0.012}},
    {f: 126, x: 850, y: 340, z: 1.45, drift: {x: 8}},
    {f: 198, x: PHONE.x + PHONE.w / 2, y: 345, z: 2.5, drift: {z: 0.012}},
    {f: 288, x: 595, y: 548, z: 2.5, drift: {y: 22}},
    {f: 414, x: 360, y: 290, z: 1.8},
    {f: 426, x: 200, y: 288, z: 2.4, d: 20},
    {f: 468, x: 179, y: 288, z: 3.4, d: 18, ease: pushEase},
  ] as Key[],
  rect: sidebarRow(4),
};

export const IphoneWorld: React.FC<{f: number}> = ({f}) => {
  const phoneIn = seg(f, 126, 146);
  const toTV = f >= IPH.click + 2;
  const cur = cursorAt(f, {x: 620, y: 520}, sidebarCentre(4), 418, IPH.click - 4, IPH.zoomAt + 8);
  return (
    <AbsoluteFill>
      <Paper />
      <World pose={poseAt(IPH.keys, f)}>
        <Window palette={light} railSel={3} badges={{0: '24'}}>
          {toTV ? (
            <SetupScreen page="appleTV">
              <TVPanel f={0} />
            </SetupScreen>
          ) : (
            <SetupScreen page="profile">
              <ProfilePanel f={f} scanFrom={150} />
            </SetupScreen>
          )}
          <TrafficCorner frame={f} start={276} rowsStart={292} every={9} calls={iphoneCalls} x={330} y={420} end={toTV ? 0 : Infinity} />
        </Window>
        <Phone
          x={PHONE.x + (1 - phoneIn) * 80}
          y={PHONE.y}
          width={PHONE.w}
          opacity={phoneIn * (1 - seg(f, 396, 404))}
          profile={seg(f, 202, 214)}
          installed={seg(f, 252, 262)}
          onLight
        />
        <Cursor x={cur.x} y={cur.y} opacity={cur.opacity} pressed={press(f, IPH.click)} size={20} />
      </World>
    </AbsoluteFill>
  );
};

// ---------- Apple TV ----------

const BUTTON_W = 104;
const INSTALL = {x: 975, y: 90};
const TV_CLICK = 144;

const TVRow: React.FC<{label: string; waitingAt: number; installedAt: number; f: number; pressed?: number; last?: boolean}> = ({
  label,
  waitingAt,
  installedAt,
  f,
  pressed = 0,
  last,
}) => {
  const p = usePalette();
  const w = seg(f, waitingAt, waitingAt + 6);
  const done = seg(f, installedAt, installedAt + 8);
  const state = done > 0 ? 'installed' : w > 0 ? 'waiting' : 'none';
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

const TVPanel: React.FC<{f: number; pressed?: number}> = ({f, pressed = 0}) => (
  <SetupPanel>
    <TVRow label="Living Room · tvOS 26" waitingAt={TV_CLICK + 2} installedAt={198} f={f} pressed={pressed} />
    <TVRow label="Office · tvOS 26" waitingAt={220} installedAt={240} f={f} />
    <PanelRow label="Look for paired Apple TVs again" last>
      <Button height={24}>Refresh</Button>
    </PanelRow>
  </SetupPanel>
);

const TV_BOX = {x: 1080, y: 236, w: 320};
export const TVW = {
  click: 432,
  zoomAt: 450,
  keys: [
    {f: 54, x: 720, y: 450, z: 1},
    {f: 90, x: 800, y: 270, z: 1.8},
    {f: 102, x: 948, y: 112, z: 3.0, d: 24, drift: {z: 0.008}},
    {f: 162, x: 902, y: 91, z: 3.5, drift: {z: 0.008}},
    {f: 216, x: 902, y: 128, z: 3.3, drift: {z: 0.008}},
    {f: 252, x: TV_BOX.x + TV_BOX.w / 2, y: 345, z: 2.4},
    {f: 300, x: 826, y: 596, z: 2.3, d: 22, drift: {y: 18}},
    {f: 414, x: 230, y: 230, z: 1.8},
    {f: 418, x: 70, y: 90, z: 2.6, d: 20},
    {f: 450, x: 32, y: 65, z: 3.6, d: 18, ease: pushEase},
  ] as Key[],
  rect: {x: 3, y: 40, w: 58, h: 50, r: 8} as Rect,
};

export const TvWorld: React.FC<{f: number}> = ({f}) => {
  const install = cursorAt(f, {x: 700, y: 470}, {x: INSTALL.x + 4, y: INSTALL.y + 4}, 90, TV_CLICK - 4, 170);
  const rail = cursorAt(f, {x: 330, y: 420}, {x: 34, y: 66}, 412, TVW.click - 4, TVW.zoomAt + 8);
  const cur = f < 300 ? install : rail;
  const pressed = press(f, TV_CLICK) + press(f, TVW.click);
  const toTraffic = f >= TVW.click + 2;
  const railSel = 3 * (1 - seg(f, TVW.click, TVW.click + 12, easeInOut));
  const tvIn = seg(f, 244, 254);
  return (
    <AbsoluteFill>
      <Paper />
      <World pose={poseAt(TVW.keys, f)}>
        <Window palette={light} railSel={railSel} badges={{0: '30'}}>
          {toTraffic ? (
            <TrafficScreen rows={homeCalls.map((call) => ({call, opacity: 1}))} count={homeCalls.length} />
          ) : (
            <SetupScreen page="appleTV">
              <TVPanel f={f} pressed={press(f, TV_CLICK)} />
            </SetupScreen>
          )}
          <TrafficCorner frame={f} start={296} rowsStart={312} every={9} calls={tvCalls} x={560} y={480} end={toTraffic ? 0 : Infinity} />
        </Window>
        <TV x={TV_BOX.x + (1 - tvIn) * 60} y={TV_BOX.y} width={TV_BOX.w} opacity={tvIn * (1 - seg(f, 396, 404))} icon={seg(f, 278, 290)} onLight />
        <Cursor x={cur.x} y={cur.y} opacity={cur.opacity} pressed={pressed} size={20} />
      </World>
    </AbsoluteFill>
  );
};

// ---------- Overrides ----------

const OVR_CLICK = 144;
const NEW_ROW = 336;
export const OVR = {
  zoomAt: 162,
  backAt: 324,
  /** The Traffic screen, before the override. */
  keysA: [
    {f: 54, x: 410, y: 332, z: 2.5, drift: {x: 14}},
    {f: 108, x: 1030, y: 250, z: 2.2},
    {f: 116, x: 1091, y: 197, z: 3.0, d: 22, drift: {z: 0.008}},
    {f: 162, x: 1091, y: 191, z: 4.6, d: 18, ease: pushEase},
  ] as Key[],
  /** The Overrides editor. */
  keysB: [
    {f: 162, x: 1010, y: 410, z: 1.7},
    {f: 163, x: 1010, y: 420, z: 1.3, d: 30},
    {f: 198, x: 690, y: 402, z: 3.5, drift: {z: 0.006}},
    {f: 252, x: 1300, y: 445, z: 3.0},
    {f: 288, x: 300, y: 44, z: 2.5, drift: {x: 10}, free: true},
  ] as Key[],
  /** Back in Traffic. */
  keysC: [{f: 324, x: 420, y: 632, z: 2.9, drift: {x: 10}}] as Key[],
  rect: {x: OVERRIDE_BUTTON.x - 59, y: OVERRIDE_BUTTON.y - 13, w: 118, h: 26, r: 6} as Rect,
};

const overrideRows = (f: number): RowState[] => {
  const rows: RowState[] = homeCalls.map((call) => ({call, opacity: 1}));
  const t = seg(f, NEW_ROW, NEW_ROW + 10);
  rows.push({call: overriddenCall, opacity: t, y: (1 - t) * 8, highlight: 1 - seg(f, NEW_ROW + 30, NEW_ROW + 80, easeInOut)});
  return rows;
};

export const OvrWorld: React.FC<{f: number; part: 'A' | 'B' | 'C'}> = ({f, part}) => {
  const detail = {call: homeCalls[WATCH_HISTORY], pressed: press(f, OVR_CLICK), body: watchHistoryBody};
  const banner = seg(f, 292, 304);
  if (part === 'B') {
    return (
      <AbsoluteFill>
        <Paper />
        <World pose={poseAt(OVR.keysB, f)}>
          <Window palette={light} railSel={2} badges={{0: '16', 2: banner > 0.5 ? '1' : ''}}>
            <OverridesScreen statusT={seg(f, 206, 232, easeInOut)} slow={seg(f, 264, 270)} banner={banner} />
          </Window>
        </World>
      </AbsoluteFill>
    );
  }
  if (part === 'C') {
    const rows = overrideRows(f);
    const count = rows.filter((r) => r.opacity > 0).length;
    return (
      <AbsoluteFill>
        <Paper />
        <World pose={poseAt(OVR.keysC, f)}>
          <Window palette={light} railSel={0} badges={{0: String(count), 2: '1'}}>
            <TrafficScreen rows={rows} count={count} selected={WATCH_HISTORY} detail={{...detail, pressed: 0}} banner={1} />
          </Window>
        </World>
      </AbsoluteFill>
    );
  }
  const cur = cursorAt(f, {x: 980, y: 420}, {x: OVERRIDE_BUTTON.x + 6, y: OVERRIDE_BUTTON.y + 4}, 108, OVR_CLICK - 4, 172);
  return (
    <AbsoluteFill>
      <Paper />
      <World pose={poseAt(OVR.keysA, f)}>
        <Window palette={light} railSel={0} badges={{0: '16'}}>
          <TrafficScreen rows={homeCalls.map((call) => ({call, opacity: 1}))} count={homeCalls.length} selected={WATCH_HISTORY} detail={detail} />
        </Window>
        <Cursor x={cur.x} y={cur.y} opacity={cur.opacity} pressed={press(f, OVR_CLICK)} size={20} />
      </World>
    </AbsoluteFill>
  );
};

// ---------- Composer (the dark beat) ----------

const TYPE_START = 58;
const CPF = 1.7;
const TYPED_AT = TYPE_START + curlText.length / CPF;
const SEND_AT = 198;
export const COMP = {
  keys: [
    {f: 54, x: 420, y: 74, z: 3.0, drift: {z: 0}},
    {f: TYPE_START, x: 420, y: 74, z: 3.0, drift: {z: 0}},
    {f: TYPE_START + 1, x: 905, y: 74, z: 3.0, d: Math.round(TYPED_AT - TYPE_START), ease: linear, drift: {z: 0}},
    {f: 126, x: 560, y: 190, z: 1.9},
    {f: 132, x: 720, y: 250, z: 1.6, d: 44},
    {f: 180, x: 1230, y: 112, z: 3.0},
    {f: 184, x: 1318, y: 84, z: 3.0, d: 12, drift: {z: 0.008}},
    {f: 216, x: 1010, y: 214, z: 2.5, drift: {y: 10}},
  ] as Key[],
};

export const ComposerWorld: React.FC<{f: number}> = ({f}) => {
  const typed = Math.max(0, (f - TYPE_START) * CPF);
  const filled = seg(f, TYPED_AT + 2, TYPED_AT + 14, linear);
  const pressed = press(f, SEND_AT);
  const response = f < SEND_AT + 1 ? 'none' : f < SEND_AT + 10 ? 'sending' : 'done';
  const cur = cursorAt(f, {x: 1120, y: 300}, {x: SEND_BUTTON.x + 4, y: SEND_BUTTON.y + 4}, 178, SEND_AT - 4, 226);
  return (
    <AbsoluteFill>
      <Paper dark />
      <World pose={poseAt(COMP.keys, f)} dark>
        <Window palette={dark} railSel={1} badges={{0: '17', 2: '1'}}>
          <Layer>
            <ComposerScreen frame={f} typed={typed} filled={filled} sendPressed={pressed} response={response} responseT={seg(f, SEND_AT + 10, SEND_AT + 22)} />
          </Layer>
        </Window>
        <Cursor x={cur.x} y={cur.y} opacity={cur.opacity} pressed={pressed} size={20} />
      </World>
    </AbsoluteFill>
  );
};
