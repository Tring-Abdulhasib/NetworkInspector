// Version 3: the whole film as a list of shots on the 100 BPM grid. The dove mask is used once, on the reveal
// after "Not anymore."; the other transitions are zoom-throughs (the shot before keeps playing underneath) and
// hard cuts on the downbeat, each with the riser and the hit in the audio.
import React from 'react';
import {AbsoluteFill, Audio, staticFile, useCurrentFrame} from 'remotion';
import {Pose, poseAt, Rect, rectOnScreen} from './cam';
import {C, Card, DoveMask, RectReveal} from './kit';
import {ClutterShot, EndShot, iconTileRect, MarkShot, MASK1, NotShot, RevealShot, TimerShot, TiredShot, TrafficWorld} from './Open';
import T from './timeline.json';
import {ComposerWorld, IPH, IphoneWorld, OVR, OvrWorld, SIM, SimWorld, TVW, TvWorld} from './Worlds';

type Enter = {kind: 'mask'; dur: number; x: number; y: number; tint: string} | {kind: 'zoom'; dur: number; rect: (f: number) => Rect};
type Shot = {from: number; to: number; render: (f: number) => React.ReactNode; enter?: Enter};

const zoomFrom = (keys: Parameters<typeof poseAt>[0], rect: Rect, base: number) => (f: number) =>
  rectOnScreen(poseAt(keys, f - base) as Pose, rect);

const S = T;
const SHOTS: Shot[] = [
  {from: 0, to: S.tired, render: (f) => <MarkShot f={f} />},
  {from: S.tired, to: S.timer, render: (f) => <TiredShot f={f - S.tired} />},
  {from: S.timer, to: S.clutter, render: (f) => <TimerShot f={f - S.timer} />},
  {from: S.clutter, to: S.notAnymore, render: (f) => <ClutterShot f={f - S.clutter} />},
  {from: S.notAnymore, to: S.revealMask, render: (f) => <NotShot f={f - S.notAnymore} />},
  {
    from: S.revealMask,
    to: S.iconZoom,
    render: (f) => <RevealShot f={f - S.revealMask} />,
    enter: {kind: 'mask', dur: 18, x: MASK1.x, y: MASK1.y, tint: C.ash},
  },
  {
    from: S.iconZoom,
    to: S.sim,
    render: (f) => <TrafficWorld f={f - S.traffic} />,
    enter: {kind: 'zoom', dur: 18, rect: (f) => iconTileRect(f - S.revealMask)},
  },

  // Simulators.
  {from: S.sim, to: S.sim + 36, render: (f) => <Card f={f - S.sim} lines={['Every simulator. Zero setup.']} />},
  {from: S.sim + 36, to: S.sim + 342, render: (f) => <SimWorld f={f - S.sim} />},
  {from: S.sim + 342, to: S.sim + 396, render: (f) => <Card f={f - S.sim - 342} lines={['Boot a simulator. Pigeon does the rest.']} caption />},
  {from: S.sim + 396, to: S.iphone, render: (f) => <SimWorld f={f - S.sim} />},

  // iPhone.
  {
    from: S.iphone,
    to: S.iphone + 54,
    render: (f) => <Card f={f - S.iphone - 6} lines={['Your iPhone. One scan.']} />,
    enter: {kind: 'zoom', dur: 18, rect: zoomFrom(SIM.keys, SIM.rect, S.sim)},
  },
  {from: S.iphone + 54, to: S.iphone + 252, render: (f) => <IphoneWorld f={f - S.iphone} />},
  {from: S.iphone + 252, to: S.iphone + 306, render: (f) => <Card f={f - S.iphone - 252} lines={['Install the profile, trust it once, done.']} caption />},
  {from: S.iphone + 306, to: S.tv, render: (f) => <IphoneWorld f={f - S.iphone} />},

  // Apple TV.
  {
    from: S.tv,
    to: S.tv + 54,
    render: (f) => <Card f={f - S.tv - 6} lines={['Apple TV. One click.']} />,
    enter: {kind: 'zoom', dur: 18, rect: zoomFrom(IPH.keys, IPH.rect, S.iphone)},
  },
  {from: S.tv + 54, to: S.tv + 306, render: (f) => <TvWorld f={f - S.tv} />},
  {from: S.tv + 306, to: S.tv + 360, render: (f) => <Card f={f - S.tv - 306} lines={['No typing on the TV. No Apple Configurator.']} caption />},
  {from: S.tv + 360, to: S.ovr, render: (f) => <TvWorld f={f - S.tv} />},

  // Overrides.
  {
    from: S.ovr,
    to: S.ovr + 54,
    render: (f) => <Card f={f - S.ovr - 6} lines={['Change any response. No code.']} />,
    enter: {kind: 'zoom', dur: 18, rect: zoomFrom(TVW.keys, TVW.rect, S.tv)},
  },
  {from: S.ovr + 54, to: S.ovr + OVR.zoomAt, render: (f) => <OvrWorld f={f - S.ovr} part="A" />},
  {
    from: S.ovr + OVR.zoomAt,
    to: S.ovr + OVR.editCaptionAt,
    render: (f) => <OvrWorld f={f - S.ovr} part="B" />,
    enter: {kind: 'zoom', dur: 18, rect: zoomFrom(OVR.keysA, OVR.rect, S.ovr)},
  },
  {
    from: S.ovr + OVR.editCaptionAt,
    to: S.ovr + OVR.bannerShotAt,
    render: (f) => <Card f={f - S.ovr - OVR.editCaptionAt} lines={['Edit the JSON right in Pigeon. No files to upload.']} caption />,
  },
  {from: S.ovr + OVR.bannerShotAt, to: S.ovr + OVR.backAt, render: (f) => <OvrWorld f={f - S.ovr} part="B" />},
  {from: S.ovr + OVR.backAt, to: S.ovr + 504, render: (f) => <OvrWorld f={f - S.ovr} part="C" />},
  {
    from: S.ovr + 504,
    to: S.composer,
    render: (f) => <Card f={f - S.ovr - 504} lines={['Test the edge cases without touching the server.']} caption />,
  },

  // Composer: the dark beat. A hard cut on the downbeat: the ash background arrives with the hit.
  {from: S.composer, to: S.composer + 54, render: (f) => <Card f={f - S.composer} lines={['A composer, built in.']} dark />},
  {from: S.composer + 54, to: S.composer + 252, render: (f) => <ComposerWorld f={f - S.composer} />},
  {
    from: S.composer + 252,
    to: S.end,
    render: (f) => <Card f={f - S.composer - 252} lines={['Paste a cURL. Edit. Send.']} dark caption />,
  },

  // The end card: a hard cut on the downbeat, then the film's second (and last) small dove flight lands into the icon.
  {from: S.end, to: S.total, render: (f) => <EndShot f={f - S.end} />},
];


export const shotAt = (f: number) => SHOTS.findIndex((s) => f >= s.from && f < s.to);

export const Film: React.FC = () => {
  const f = useCurrentFrame();
  const i = Math.max(0, shotAt(f));
  const shot = SHOTS[i];
  const content = shot.render(f);
  const e = shot.enter;
  let body: React.ReactNode = content;
  if (e && i > 0 && f < shot.from + e.dur) {
    const t = (f - shot.from) / e.dur;
    const prev = SHOTS[i - 1].render(f);
    body = (
      <>
        {prev}
        {e.kind === 'mask' ? (
          <DoveMask t={t} cx={e.x} cy={e.y} tint={e.tint}>
            {content}
          </DoveMask>
        ) : (
          <RectReveal t={t} from={e.rect(f)}>
            {content}
          </RectReveal>
        )}
      </>
    );
  }
  return (
    <AbsoluteFill style={{backgroundColor: C.ivory}}>
      {body}
      <Audio src={staticFile('audio/mix-v3.wav')} />
    </AbsoluteFill>
  );
};
