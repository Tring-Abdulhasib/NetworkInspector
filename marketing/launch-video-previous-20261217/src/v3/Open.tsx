// Version 3 (as version 2): the mark, the hook, the reveal (dove mask → icon → the app), and the end card.
import React from 'react';
import {AbsoluteFill, Easing, Img, staticFile} from 'remotion';
import {easeOut, seg} from '../anim';
import {DovePass, DoveShape} from '../dove/Dove';
import {BIRD_CENTER, BIRD_WIDTH} from '../dove/paths';
import {Clutter} from '../scenes/Scene02';
import {streamRows} from '../scenes/Scene04';
import {fonts, light} from '../theme';
import {TrafficScreen} from '../ui/screens/Traffic';
import {Window} from '../ui/Window';
import {Key, poseAt, Rect} from './cam';
import {C, Card, Paper, Ring, Words, World} from './kit';
import T from './timeline.json';

/** Where the bird sits inside an icon of `size` px centred on (x, y). */
const birdIn = (x: number, y: number, size: number) => ({
  x: x - size / 2 + (BIRD_CENTER.x / 1024) * size,
  y: y - size / 2 + (BIRD_CENTER.y / 1024) * size,
  width: (BIRD_WIDTH / 1024) * size,
});

/** 0:00–0:02. A small dove mark on ivory: one wing beat, then it holds. */
export const MarkShot: React.FC<{f: number}> = ({f}) => {
  const width = 120;
  const size = (width * 1024) / BIRD_WIDTH;
  const beat = f >= 12 && f <= 30 ? 18 * Math.sin(((f - 12) / 18) * Math.PI * 2) : 0;
  const t = seg(f, 0, 12, easeOut);
  return (
    <AbsoluteFill>
      <Paper />
      <div
        style={{
          position: 'absolute',
          left: 960 - (BIRD_CENTER.x / 1024) * size,
          top: 540 - (BIRD_CENTER.y / 1024) * size,
          opacity: t,
          transform: `translateY(${(1 - t) * 8}px)`,
        }}
      >
        <DoveShape size={size} wing={beat} color={C.ash} />
      </div>
    </AbsoluteFill>
  );
};

export const TiredShot: React.FC<{f: number}> = ({f}) => <Card f={f} lines={['Tired of restarting Charles', 'every 30 minutes?']} />;

/** A tight close-up of a timer snapping from 30:00 down to 0:00, landing on the beat. */
export const TimerShot: React.FC<{f: number}> = ({f}) => {
  const snapAt = T.timerSnap - T.timer; // 18
  const run = seg(f, 2, snapAt, Easing.bezier(0.5, 0, 0.9, 0.5));
  const left = Math.round(1800 * (1 - run));
  const text = `${Math.floor(left / 60)}:${String(left % 60).padStart(2, '0')}`;
  const bump = 1 + 0.035 * (1 - seg(f, snapAt, snapAt + 8, easeOut)) * (f >= snapAt ? 1 : 0);
  return (
    <AbsoluteFill>
      <Paper />
      <AbsoluteFill style={{alignItems: 'center', justifyContent: 'center', transform: `scale(${(1 + 0.0006 * f) * bump})`}}>
        <div
          style={{
            fontFamily: fonts.sans,
            fontSize: 300,
            fontWeight: 500,
            fontVariantNumeric: 'tabular-nums',
            letterSpacing: '-0.02em',
            color: C.ash,
            opacity: f >= snapAt ? 1 : 0.9,
          }}
        >
          {text}
        </div>
      </AbsoluteFill>
    </AbsoluteFill>
  );
};

export const ClutterShot: React.FC<{f: number}> = ({f}) => (
  <AbsoluteFill>
    <Paper />
    <AbsoluteFill style={{opacity: 0.15, filter: 'blur(10px)', transform: `scale(${1.04 + 0.0008 * f})`}}>
      <Clutter />
    </AbsoluteFill>
    <AbsoluteFill style={{alignItems: 'center', justifyContent: 'center'}}>
      <Words f={f} lines={['Cluttered windows. Dated UI.', 'Setup that never sticks.']} start={2} size={80} />
    </AbsoluteFill>
  </AbsoluteFill>
);

/** "Not anymore." — and the film's first small dove flight (under 1 s, 30 %) lands where the mask grows from. */
export const MASK1 = {x: 960, y: 800};
export const NotShot: React.FC<{f: number}> = ({f}) => (
  <Card f={f} lines={['Not anymore.']}>
    <DovePass
      frame={f}
      pass={{
        start: 9,
        dur: 27,
        from: {x: 260, y: 1010},
        via: {x: 560, y: 840},
        to: MASK1,
        width: [96, 120],
        settle: true,
        peak: 0.3,
        fadeOut: 0,
        color: C.ash,
      }}
    />
  </Card>
);

// ---------- the reveal ----------

const ICON = {x: 960, y: 470, size: 220};
/** The icon's tile is about 80 % of the image, with rounded corners. */
const TILE = 0.72;
const ZOOM_AT = T.iconZoom - T.revealMask; // 90
const ZOOM_DUR = 18;

const iconSize = (r: number) => ICON.size * Math.pow(14, seg(r, ZOOM_AT, ZOOM_AT + ZOOM_DUR, Easing.bezier(0.6, 0, 0.85, 0.5)));

/** The icon tile's rectangle on screen at frame r of the reveal: the zoom-through grows the app out of it. */
export const iconTileRect = (r: number): Rect => {
  const s = iconSize(r) * TILE;
  return {x: ICON.x - s / 2, y: ICON.y - s / 2, w: s, h: s, r: s * 0.225};
};

export const RevealShot: React.FC<{f: number}> = ({f}) => {
  const size = iconSize(f);
  const icon = seg(f, 12, 22, easeOut);
  const out = seg(f, ZOOM_AT, ZOOM_AT + 5, (v) => v);
  return (
    <AbsoluteFill>
      <Paper />
      <Ring f={f} start={16} x={ICON.x} y={ICON.y} from={ICON.size * 0.42} to={560} />
      <Img
        src={staticFile('icon.png')}
        style={{
          position: 'absolute',
          left: ICON.x - size / 2,
          top: ICON.y - size / 2,
          width: size,
          height: size,
          opacity: icon,
          transform: `scale(${0.96 + 0.04 * icon})`,
        }}
      />
      <div style={{position: 'absolute', left: 0, right: 0, top: 640, opacity: 1 - out}}>
        <Words f={f} lines={['Meet Pigeon.']} start={26} size={84} />
      </div>
    </AbsoluteFill>
  );
};

/** The first look at the app: 3× on calls streaming in, then the camera pulls back to the whole window. */
const trafficKeys: Key[] = [
  // Framed between the filter row and the first call, with the timestamps in: no line half in frame.
  {f: 0, x: 360, y: 262, z: 3.0, drift: {z: 0.008}},
  // The pull-back ends with the window filling the frame's width.
  {f: 36, x: 720, y: 449, z: 1.21, d: 22, drift: {z: 0}},
];
export const TrafficWorld: React.FC<{f: number}> = ({f}) => {
  const rows = streamRows(f + 34);
  const count = rows.filter((r) => r.opacity > 0).length;
  return (
    <AbsoluteFill>
      <Paper />
      <World pose={poseAt(trafficKeys, f)}>
        <Window palette={light} railSel={0} badges={count ? {0: String(count)} : undefined}>
          <TrafficScreen rows={rows} count={count} />
        </Window>
      </World>
    </AbsoluteFill>
  );
};

// ---------- the end card ----------

const END_ICON = {x: 960, y: 430, size: 168};
export const EndShot: React.FC<{f: number}> = ({f}) => {
  const bird = birdIn(END_ICON.x, END_ICON.y, END_ICON.size);
  const icon = seg(f, 36, 46, easeOut); // lands on the final hit, a beat after the cut
  if (f >= 138) return <Paper grid={false} />;
  return (
    <AbsoluteFill>
      <Paper />
      <DovePass
        frame={f}
        pass={{
          start: 9,
          dur: 27,
          from: {x: 520, y: 820},
          via: {x: 700, y: 520},
          to: {x: bird.x, y: bird.y},
          width: [104, bird.width],
          settle: true,
          peak: 0.3,
          fadeOut: 0.25,
          color: C.ash,
        }}
      />
      <Ring f={f} start={40} x={END_ICON.x} y={END_ICON.y} from={END_ICON.size * 0.42} to={520} />
      <Img
        src={staticFile('icon.png')}
        style={{
          position: 'absolute',
          left: END_ICON.x - END_ICON.size / 2,
          top: END_ICON.y - END_ICON.size / 2,
          width: END_ICON.size,
          height: END_ICON.size,
          opacity: icon,
          transform: `scale(${0.96 + 0.04 * icon})`,
        }}
      />
      <div style={{position: 'absolute', left: 0, right: 0, top: 548}}>
        <Words f={f} lines={['Pigeon']} start={48} size={92} />
      </div>
      <div style={{position: 'absolute', left: 0, right: 0, top: 672}}>
        <Words f={f} lines={['Inspect everything. Set up nothing.']} start={60} size={34} weight={400} family={fonts.sans} color="rgba(43,51,64,0.85)" letterSpacing="0" />
      </div>
      <div style={{position: 'absolute', left: 0, right: 0, top: 732}}>
        <Words f={f} lines={['For macOS']} start={84} size={20} weight={500} family={fonts.sans} color="rgba(43,51,64,0.6)" letterSpacing="0.04em" />
      </div>
    </AbsoluteFill>
  );
};
