// Version 3's feature worlds. Each is the app window (plus any device beside it) as a function of the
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
import {ComposerScreen} from '../ui/screens/Composer';
import {OverridesScreen} from '../ui/screens/Overrides';
import {SetupPanel, SetupScreen} from '../ui/screens/Setup';
import {OVERRIDE_BUTTON, RowState, TrafficScreen} from '../ui/screens/Traffic';
import {TrafficCorner} from '../ui/TrafficCorner';
import {Layer, Window} from '../ui/Window';
import {Key, poseAt, pushEase, Rect} from './cam';
import {Focus, FocusSpan, Paper, World} from './kit';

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

/** Establishing shots: the window fills the frame's width; the top edge sits between the page title and its summary. */
const WIDE = {x: 720, y: 445, z: 1.21, drift: {z: 0}};
/** Focus rectangles shared by the worlds (window coordinates). */
const PAGE_PANEL = {x: 310, y: 8, w: 740, h: 226} as Rect;
const SIDEBAR = {x: 0, y: 0, w: 295, h: 900} as Rect;
const RAIL = {x: 0, y: 0, w: 64, h: 900} as Rect;
const cornerRect = (x: number, y: number, rows: number): Rect => ({x: x - 8, y: y - 6, w: 600, h: 48 + rows * 30});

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
    {f: 36, ...WIDE},
    // The toggle with its whole label, then the rows: every name beside its spinner or check.
    {f: 72, x: 680, y: 213, z: 2.3, drift: {z: 0.006}},
    {f: 150, x: 680, y: 205, z: 2.05, d: 18, drift: {z: 0.008}},
    {f: 234, x: 1091, y: 632, z: 2.5, drift: {y: 22}},
    {f: 396, ...WIDE},
    {f: 408, x: 200, y: 241, z: 2.4, d: 20},
    {f: 468, x: 179, y: 241, z: 3.4, d: 18, ease: pushEase},
  ] as Key[],
  focus: [
    {from: 150, to: 234, rect: PAGE_PANEL, cutOut: true},
    {from: 410, to: 500, rect: SIDEBAR, cutOut: true},
  ] as FocusSpan[],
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
          {/* In place, with three rows, before the camera arrives at 234. */}
          <TrafficCorner frame={f} start={200} rowsStart={206} every={9} calls={simulatorCalls} x={830} y={520} grow end={toProfile ? 0 : Infinity} />
        </Window>
        <Focus f={f} spans={SIM.focus} bg={light.bg} />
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

const PHONE = {x: 1190, y: 110, w: 236};
const PHONE_RECT = {x: PHONE.x - 10, y: PHONE.y - 10, w: PHONE.w + 20, h: PHONE.w * 2.04 + 20} as Rect;
const IPH_CORNER = {x: 330, y: 420};
const INSTALL_TAP = {x: PHONE.x + PHONE.w / 2, y: 408};
export const IPH = {
  click: 360,
  zoomAt: 378,
  keys: [
    // The QR code with its link and buttons beside it (the whole profile panel).
    {f: 54, x: 640, y: 223, z: 2.15, drift: {z: 0.012}},
    {f: 126, ...WIDE},
    // The phone, already showing Install when the camera lands.
    {f: 144, x: PHONE.x + PHONE.w / 2, y: 365, z: 2.6, free: true, drift: {z: 0.01}},
    // One beat on the Traffic card, already holding three rows.
    {f: 234, x: 595, y: 520, z: 2.5, drift: {y: 14}},
    {f: 306, ...WIDE},
    {f: 318, x: 200, y: 288, z: 2.4, d: 20},
    {f: 378, x: 179, y: 288, z: 3.4, d: 18, ease: pushEase},
  ] as Key[],
  focus: [
    {from: 54, to: 126, rect: {x: 305, y: 0, w: 745, h: 900}, cutIn: true, cutOut: true},
    {from: 144, to: 234, rect: PHONE_RECT, cutIn: true, cutOut: true},
    {from: 234, to: 252, rect: cornerRect(IPH_CORNER.x, IPH_CORNER.y, 5), cutIn: true, cutOut: true},
    {from: 320, to: 410, rect: SIDEBAR, cutOut: true},
  ] as FocusSpan[],
  rect: sidebarRow(4),
};

export const IphoneWorld: React.FC<{f: number}> = ({f}) => {
  const phoneIn = seg(f, 106, 122);
  const toTV = f >= IPH.click + 2;
  const cur = cursorAt(f, {x: 620, y: 520}, sidebarCentre(4), 322, IPH.click - 4, IPH.zoomAt + 8);
  const tap = seg(f, 172, 186);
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
              <ProfilePanel f={f} scanFrom={64} />
            </SetupScreen>
          )}
          <TrafficCorner frame={f} start={196} rowsStart={204} every={9} calls={iphoneCalls} x={IPH_CORNER.x} y={IPH_CORNER.y} grow end={toTV ? 0 : Infinity} />
        </Window>
        <Phone x={PHONE.x + (1 - phoneIn) * 80} y={PHONE.y} width={PHONE.w} opacity={phoneIn} profile={1} installed={seg(f, 180, 190)} onLight />
        {tap > 0 && tap < 1 ? (
          <div
            style={{
              position: 'absolute',
              left: INSTALL_TAP.x - 22,
              top: INSTALL_TAP.y - 22,
              width: 44,
              height: 44,
              borderRadius: 22,
              background: 'rgba(242,237,224,0.55)',
              opacity: 1 - tap,
              transform: `scale(${0.5 + 0.9 * tap})`,
            }}
          />
        ) : null}
        <Focus f={f} spans={IPH.focus} bg={light.bg} />
        <Cursor x={cur.x} y={cur.y} opacity={cur.opacity} pressed={press(f, IPH.click)} size={20} />
      </World>
    </AbsoluteFill>
  );
};

// ---------- Apple TV ----------

const BUTTON_W = 104;
const INSTALL = {x: 975, y: 90};
const TV_CLICK = 126;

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
    <TVRow label="Living Room · tvOS 26" waitingAt={TV_CLICK + 2} installedAt={174} f={f} pressed={pressed} />
    <TVRow label="Office · tvOS 26" waitingAt={186} installedAt={210} f={f} />
    <PanelRow label="Look for paired Apple TVs again" last>
      <Button height={24}>Refresh</Button>
    </PanelRow>
  </SetupPanel>
);

const TV_BOX = {x: 1080, y: 236, w: 320};
const TV_RECT = {x: TV_BOX.x - 10, y: TV_BOX.y - 10, w: TV_BOX.w + 20, h: TV_BOX.w * 0.58 + 66} as Rect;
const TV_CORNER = {x: 560, y: 480};
export const TVW = {
  click: 396,
  zoomAt: 414,
  keys: [
    {f: 54, ...WIDE},
    // Both TVs' rows whole: each name beside Not installed, Waiting, Installed.
    {f: 72, x: 680, y: 213, z: 2.3, d: 18, drift: {z: 0.006}},
    // The TV, its icon arriving as the camera lands.
    {f: 234, x: TV_BOX.x + TV_BOX.w / 2, y: 352, z: 2.4, free: true, drift: {z: 0.01}},
    {f: 288, x: 826, y: 590, z: 2.3, drift: {y: 14}},
    {f: 360, ...WIDE},
    {f: 372, x: 70, y: 90, z: 2.6, d: 20},
    {f: 414, x: 32, y: 65, z: 3.6, d: 18, ease: pushEase},
  ] as Key[],
  focus: [
    {from: 234, to: 288, rect: TV_RECT, cutIn: true, cutOut: true},
    {from: 288, to: 306, rect: cornerRect(TV_CORNER.x, TV_CORNER.y, 5), cutIn: true, cutOut: true},
    {from: 374, to: 440, rect: RAIL, cutOut: true},
  ] as FocusSpan[],
  rect: {x: 3, y: 40, w: 58, h: 50, r: 8} as Rect,
};

export const TvWorld: React.FC<{f: number}> = ({f}) => {
  const install = cursorAt(f, {x: 760, y: 300}, {x: INSTALL.x + 4, y: INSTALL.y + 4}, 86, TV_CLICK - 4, 150);
  const rail = cursorAt(f, {x: 330, y: 420}, {x: 34, y: 66}, 364, TVW.click - 4, TVW.zoomAt + 8);
  const cur = f < 300 ? install : rail;
  const pressed = press(f, TV_CLICK) + press(f, TVW.click);
  const toTraffic = f >= TVW.click + 2;
  const railSel = 3 * (1 - seg(f, TVW.click, TVW.click + 12, easeInOut));
  const tvIn = seg(f, 220, 232);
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
          <TrafficCorner frame={f} start={250} rowsStart={258} every={9} calls={tvCalls} x={TV_CORNER.x} y={TV_CORNER.y} grow end={toTraffic ? 0 : Infinity} />
        </Window>
        <TV x={TV_BOX.x + (1 - tvIn) * 60} y={TV_BOX.y} width={TV_BOX.w} opacity={tvIn * (1 - seg(f, 352, 360))} icon={seg(f, 236, 246)} onLight />
        <Focus f={f} spans={TVW.focus} bg={light.bg} />
        <Cursor x={cur.x} y={cur.y} opacity={cur.opacity} pressed={pressed} size={20} />
      </World>
    </AbsoluteFill>
  );
};

// ---------- Overrides ----------

const OVR_CLICK = 144;
const NEW_ROW = 462;
/** The edit shot: the Body editor, from section frame EDIT to EDIT + 72. */
export const EDIT = 288;
const BANNER_AT = 418;
export const OVR = {
  zoomAt: 162,
  editAt: EDIT,
  editCaptionAt: EDIT + 72,
  bannerShotAt: EDIT + 126,
  backAt: 450,
  /** The Traffic screen, before the override. */
  keysA: [
    // Whole rows: time, status, method, URL, device and duration, framed on row boundaries.
    {f: 54, x: 464, y: 329, z: 2.2, drift: {z: 0.004}},
    {f: 108, x: 1030, y: 250, z: 2.2},
    {f: 116, x: 1091, y: 197, z: 3.0, d: 22, drift: {z: 0.008}},
    {f: 162, x: 1091, y: 191, z: 4.6, d: 18, ease: pushEase},
  ] as Key[],
  /** The Overrides editor. */
  keysB: [
    {f: 162, x: 1010, y: 410, z: 1.7},
    {f: 163, x: 720, y: 438, z: 1.21, d: 30, drift: {z: 0}},
    // Status: its label, the field and the presets row above the body, framed between text lines.
    {f: 198, x: 690, y: 402, z: 3.5, drift: {z: 0.004}},
    // Delay's presets with the status buttons above.
    {f: 252, x: 1149, y: 455, z: 3.0, drift: {z: 0.006}},
    // The Body editor: the Body label, Format JSON and the JSON together.
    {f: EDIT, x: 765, y: 522, z: 2.8, drift: {z: 0.004}},
    {f: EDIT + 126, x: 300, y: 44, z: 2.5, drift: {x: 10}, free: true},
  ] as Key[],
  /** The detail pane alone while the camera is on Override response. */
  focusA: [{from: 108, to: 200, rect: {x: 858, y: 100, w: 582, h: 800}, cutOut: true}] as FocusSpan[],
  /** The Body editor and the Delay row above it, in the edit shot. */
  focusB: [{from: EDIT, to: EDIT + 72, rect: {x: 446, y: 425, w: 700, h: 200}, cutIn: true, cutOut: true}] as FocusSpan[],
  /** Back in Traffic: whole rows, the new red 500 row near the bottom (rows sit 30 px lower under the banner). */
  keysC: [{f: 450, x: 464, y: 449, z: 2.2, drift: {z: 0.004}}] as Key[],
  rect: {x: OVERRIDE_BUTTON.x - 59, y: OVERRIDE_BUTTON.y - 13, w: 118, h: 26, r: 6} as Rect,
};

// ---------- the Body editor: retyping the message, then Format JSON ----------

const SELECT_AT = EDIT + 12;
const TYPE_AT = EDIT + 18;
const FORMAT_CLICK = EDIT + 52;
const OLD_MESSAGE = 'Watch history is unavailable';
const NEW_MESSAGE = 'Try again in a minute';
const CHAR_W = 7.2; // the editor's monospace advance at 12 px
const BODY_X = 469; // the JSON's left edge (window coordinates)
const BODY_LINE0 = 505; // the top of its first line
const LINE_H = 18.6;

type Tok = {t: string; c: 'text' | 'string' | 'number'};
const tokLine = (line: string): Tok[] => {
  const out: Tok[] = [];
  const re = /("(?:[^"\\]|\\.)*")(\s*:)?|(-?\d+)/g;
  let last = 0;
  let m: RegExpExecArray | null;
  while ((m = re.exec(line))) {
    if (m.index > last) out.push({t: line.slice(last, m.index), c: 'text'});
    if (m[1] && m[2]) out.push({t: m[1] + m[2], c: 'text'});
    else if (m[1]) out.push({t: m[1], c: 'string'});
    else out.push({t: m[3], c: 'number'});
    last = m.index + m[0].length;
  }
  if (last < line.length) out.push({t: line.slice(last), c: 'text'});
  return out;
};

/** The body as it is at frame f: unformatted, then the message retyped, then formatted. */
const bodyAt = (f: number) => {
  const typed = Math.max(0, Math.min(NEW_MESSAGE.length, Math.floor(f - TYPE_AT + 1)));
  const message = f < TYPE_AT ? OLD_MESSAGE : NEW_MESSAGE.slice(0, typed);
  const formatted = f >= FORMAT_CLICK + 1;
  const lines = formatted
    ? ['{', '  "error": "internal",', `  "message": "${message}",`, '  "retryAfter": 30', '}']
    : ['{"error": "internal", "message":', `"${message}",`, '   "retryAfter": 30}'];
  return {lines, formatted, messageLine: formatted ? 2 : 1, messageCol: formatted ? 14 : 1, typed, message};
};

const BodyEditor: React.FC<{f: number}> = ({f}) => {
  const p = usePalette();
  const b = bodyAt(f);
  const sel = f >= SELECT_AT && f < TYPE_AT ? seg(f, SELECT_AT, SELECT_AT + 5, linear) : 0;
  const caret = f >= EDIT + 10 && f < FORMAT_CLICK - 4 && Math.floor((f - EDIT) / 8) % 2 === 0 ? 1 : f >= TYPE_AT && f < TYPE_AT + 24 ? 1 : 0;
  const settle = b.formatted ? seg(f, FORMAT_CLICK + 1, FORMAT_CLICK + 9, Easing.bezier(0.2, 0.7, 0.3, 1)) : 1;
  const colors = {text: p.text, string: p.string, number: p.number};
  return (
    <div style={{fontFamily: fonts.mono, fontSize: 12, lineHeight: `${LINE_H}px`, whiteSpace: 'pre', position: 'relative', opacity: 0.4 + 0.6 * settle, transform: `translateY(${(1 - settle) * 3}px)`}}>
      {b.lines.map((line, li) => (
        <div key={li} style={{position: 'relative', height: LINE_H}}>
          {li === b.messageLine && sel > 0 ? (
            <div
              style={{
                position: 'absolute',
                left: (b.messageCol + 1) * CHAR_W,
                top: 1,
                height: LINE_H - 2,
                width: OLD_MESSAGE.length * CHAR_W * sel,
                background: 'rgba(77,120,200,0.22)',
                borderRadius: 2,
              }}
            />
          ) : null}
          <span style={{position: 'relative'}}>
            {tokLine(line).map((tk, i) => (
              <span key={i} style={{color: colors[tk.c]}}>
                {tk.t}
              </span>
            ))}
          </span>
          {li === b.messageLine && caret ? (
            <div
              style={{
                position: 'absolute',
                left: (b.messageCol + 1 + (f < TYPE_AT ? (sel > 0 ? OLD_MESSAGE.length * sel : 0) : b.typed)) * CHAR_W,
                top: 2,
                width: 1.5,
                height: LINE_H - 4,
                background: p.text,
              }}
            />
          ) : null}
        </div>
      ))}
    </div>
  );
};

/** Where the cursor goes in the edit shot (window coordinates; the banner isn't showing yet). */
const messageStart = {x: BODY_X + 2 * CHAR_W, y: BODY_LINE0 + LINE_H * 1.5};
const FORMAT_BUTTON = {x: 544, y: 480};

const overrideRows = (f: number): RowState[] => {
  const rows: RowState[] = homeCalls.map((call) => ({call, opacity: 1}));
  const t = seg(f, NEW_ROW, NEW_ROW + 10);
  rows.push({call: overriddenCall, opacity: t, y: (1 - t) * 8, highlight: 1 - seg(f, NEW_ROW + 30, NEW_ROW + 80, easeInOut)});
  return rows;
};

export const OvrWorld: React.FC<{f: number; part: 'A' | 'B' | 'C'}> = ({f, part}) => {
  const detail = {call: homeCalls[WATCH_HISTORY], pressed: press(f, OVR_CLICK), body: watchHistoryBody};
  const banner = seg(f, BANNER_AT, BANNER_AT + 12);
  if (part === 'B') {
    // In the edit shot the cursor clicks into the message, drags across it, then clicks Format JSON.
    const toText = cursorAt(f, {x: 900, y: 700}, {x: messageStart.x - 2, y: messageStart.y + 6}, EDIT, EDIT + 9, 1e6);
    const drag = seg(f, SELECT_AT, SELECT_AT + 5, linear);
    const toFormat = cursorAt(f, {x: messageStart.x + OLD_MESSAGE.length * CHAR_W, y: messageStart.y + 6}, {x: FORMAT_BUTTON.x, y: FORMAT_BUTTON.y + 4}, TYPE_AT + 18, FORMAT_CLICK - 3, FORMAT_CLICK + 16);
    const cx = f < TYPE_AT + 18 ? toText.x + drag * OLD_MESSAGE.length * CHAR_W : toFormat.x;
    const cy = f < TYPE_AT + 18 ? toText.y : toFormat.y;
    const co = f < EDIT ? 0 : f < TYPE_AT + 18 ? toText.opacity : toFormat.opacity;
    return (
      <AbsoluteFill>
        <Paper />
        <World pose={poseAt(OVR.keysB, f)}>
          <Window palette={light} railSel={2} badges={{0: '16', 2: banner > 0.5 ? '1' : ''}}>
            <OverridesScreen
              statusT={seg(f, 206, 232, easeInOut)}
              slow={seg(f, 264, 270)}
              banner={banner}
              body={<BodyEditor f={f} />}
              formatButton
              formatPressed={press(f, FORMAT_CLICK)}
            />
          </Window>
          <Focus f={f} spans={OVR.focusB} bg={light.bg} />
          <Cursor x={cx} y={cy} opacity={co} pressed={press(f, EDIT + 10) + press(f, FORMAT_CLICK)} size={20} />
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
        <Focus f={f} spans={OVR.focusA} bg={light.bg} />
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
/** The address field is a fixed 360 px here, so Send sits right after the URL. */
const FIELD_W = 360;
const SEND_BUTTON = {x: 64 + 18 + 74 + 8 + FIELD_W + 8 + 35, y: 46 + 12 + 16};
export const COMP = {
  keys: [
    // The address line: method, the field (its text scrolls as the cURL is typed) and Send.
    {f: 54, x: 363, y: 90, z: 2.8, free: true, drift: {z: 0.004}},
    {f: 126, ...WIDE},
    // Send with the URL beside it, and the filled request under them.
    {f: 150, x: 405, y: 196, z: 2.5, d: 16, drift: {z: 0.006}},
    // The response, landing as the camera arrives.
    {f: 204, x: 1091, y: 214, z: 2.5, drift: {y: 10}},
  ] as Key[],
  focus: [
    {from: 54, to: 126, rect: {x: 70, y: 50, w: 590, h: 48}, cutIn: true, cutOut: true},
    // The response pane starts at the divider (x 752; the request pane is 688 wide after the 64 px rail).
    {from: 204, to: 260, rect: {x: 753, y: 102, w: 687, h: 798}, cutIn: true, cutOut: true},
  ] as FocusSpan[],
};

export const ComposerWorld: React.FC<{f: number}> = ({f}) => {
  const typed = Math.max(0, (f - TYPE_START) * CPF);
  const filled = seg(f, TYPED_AT + 2, TYPED_AT + 14, linear);
  const pressed = press(f, SEND_AT);
  const response = f < SEND_AT + 1 ? 'none' : f < 204 ? 'sending' : 'done';
  const cur = cursorAt(f, {x: 1120, y: 300}, {x: SEND_BUTTON.x + 4, y: SEND_BUTTON.y + 4}, 178, SEND_AT - 4, 226);
  return (
    <AbsoluteFill>
      <Paper dark />
      <World pose={poseAt(COMP.keys, f)} dark>
        <Window palette={dark} railSel={1} badges={{0: '17', 2: '1'}}>
          <Layer>
            <ComposerScreen
              frame={f}
              typed={typed}
              filled={filled}
              sendPressed={pressed}
              response={response}
              responseT={seg(f, 204, 213)}
              fieldWidth={FIELD_W}
            />
          </Layer>
        </Window>
        <Focus f={f} spans={COMP.focus} bg={dark.bg} />
        <Cursor x={cur.x} y={cur.y} opacity={cur.opacity} pressed={pressed} size={20} />
      </World>
    </AbsoluteFill>
  );
};
