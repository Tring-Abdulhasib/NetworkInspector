// Scene 6: the iPhone, by QR code. A flat phone outline scans the code, installs the profile, and its
// calls arrive.
import React from 'react';
import {AbsoluteFill, useCurrentFrame} from 'remotion';
import {easeInOut, seg} from '../anim';
import {iphoneCalls, QR_URL, TV_URL} from '../data';
import {DovePass} from '../dove/Dove';
import {fonts, light} from '../theme';
import {Phone} from '../ui/Devices';
import {Button, PanelRow, Toggle, usePalette} from '../ui/kit';
import {QR} from '../ui/QR';
import {SetupPanel, SetupScreen} from '../ui/screens/Setup';
import {Stage} from '../ui/Stage';
import {TrafficCorner} from '../ui/TrafficCorner';
import {Headline, Secondary} from '../ui/Type';
import {Window} from '../ui/Window';

const QR_SIZE = 196;

const ProfilePanel: React.FC<{frame: number}> = ({frame}) => {
  const p = usePalette();
  const scan = seg(frame, 104, 138, easeInOut);
  const scanVis = seg(frame, 100, 106) * (1 - seg(frame, 136, 146));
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

export const Scene06: React.FC<{start: number}> = ({start}) => {
  const frame = useCurrentFrame();
  const phoneIn = seg(frame, 68, 100);
  const phoneOut = seg(frame, 392, 408, easeInOut);
  return (
    <AbsoluteFill>
      <Stage frame={start + frame}>
        <Window palette={light} railSel={3} badges={{0: '24'}}>
          <SetupScreen page="profile">
            <ProfilePanel frame={frame} />
          </SetupScreen>
          <TrafficCorner frame={frame} start={206} rowsStart={228} every={9} calls={iphoneCalls} x={830} y={560} />
        </Window>
      </Stage>
      <Phone
        x={1482 + (1 - phoneIn) * 120}
        y={326}
        opacity={phoneIn * (1 - phoneOut)}
        profile={seg(frame, 140, 158)}
        installed={seg(frame, 186, 198)}
      />
      <DovePass
        frame={frame}
        pass={{
          start: 0,
          dur: 42,
          from: {x: 1800, y: 118},
          via: {x: 1520, y: 34},
          to: {x: 1405, y: 72},
          width: [104, 96],
          mirror: true,
          peak: 0.45,
          fadeOut: 0.3,
        }}
      />
      <Headline frame={frame} start={30} end={392} y={92}>
        Your iPhone. One scan.
      </Headline>
      <Secondary frame={frame} start={236} end={392} y={1024} size={23}>
        Install the profile, trust it once, done.
      </Secondary>
    </AbsoluteFill>
  );
};
