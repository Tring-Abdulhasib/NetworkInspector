// The Setup screen: a sidebar of sections with their state, and the chosen section on the right.
import React from 'react';
import {fonts} from '../../theme';
import {IconLaptop, IconLockOpen, IconPhone, IconQR, IconRadiowaves, IconSparkles, IconTV} from '../Icons';
import {usePalette} from '../kit';

export const SIDEBAR_W = 230;
/** Left edge and width of the section's content, in window coordinates (rail included). */
export const PAGE_X = 64 + SIDEBAR_W + 1 + 24;
export const PAGE_W = 720;
export const PAGE_TOP = 18;
export const PANEL_TOP = PAGE_TOP + 52;

export type SectionKey = 'proxy' | 'mac' | 'simulators' | 'profile' | 'appleTV' | 'decryption' | 'agents';

const SECTIONS: {key: SectionKey; name: string; Icon: React.FC<{size?: number; color?: string; weight?: number}>}[] = [
  {key: 'proxy', name: 'Proxy', Icon: IconRadiowaves},
  {key: 'mac', name: 'This Mac', Icon: IconLaptop},
  {key: 'simulators', name: 'Simulators', Icon: IconPhone},
  {key: 'profile', name: 'iPhone & Apple TV', Icon: IconQR},
  {key: 'appleTV', name: 'Apple TV install', Icon: IconTV},
  {key: 'decryption', name: 'Decryption', Icon: IconLockOpen},
  {key: 'agents', name: 'AI agents', Icon: IconSparkles},
];

type State = {text: string; tone?: 'ok' | 'warn' | 'bad'};

export const defaultStates = (): Record<SectionKey, State> => ({
  proxy: {text: 'Listening on 192.168.1.24', tone: 'ok'},
  mac: {text: 'Capturing · Certificate trusted', tone: 'ok'},
  simulators: {text: '3 running'},
  profile: {text: 'Scan or type the link'},
  appleTV: {text: '2 of 2 awake'},
  decryption: {text: 'Everything else decrypted'},
  agents: {text: 'Off'},
});

const PAGES: Record<SectionKey, {title: string; summary: string}> = {
  proxy: {title: 'Proxy', summary: 'The port devices connect to, and how they find this Mac.'},
  mac: {title: 'This Mac', summary: "Capture this Mac's own traffic and trust Pigeon's certificate."},
  simulators: {title: 'Simulators', summary: "Simulators use the Mac's network; Pigeon installs its certificate in them."},
  profile: {
    title: 'iPhone & Apple TV profile',
    summary: 'One profile sets up an iPhone or Apple TV: the certificate, plus the Wi-Fi with this Mac as its proxy.',
  },
  appleTV: {title: 'Apple TV: install without typing', summary: 'Send the profile to Apple TVs paired with Xcode, with no typing on the TV.'},
  decryption: {title: 'Decryption', summary: 'Choose hosts Pigeon never decrypts, and see the ones it passed through.'},
  agents: {title: 'AI agents (MCP)', summary: 'Let Cursor, Claude, VS Code and other agents read calls and send requests.'},
};

export const SetupScreen: React.FC<{
  page: SectionKey;
  states?: Partial<Record<SectionKey, State>>;
  children: React.ReactNode;
}> = ({page, states, children}) => {
  const p = usePalette();
  const all = {...defaultStates(), ...states};
  const color = (s: State) => (s.tone ? p[s.tone] : p.text2);
  const current = all[page];
  return (
    <div style={{position: 'absolute', inset: 0, background: p.bg}}>
      <div
        style={{
          position: 'absolute',
          left: 0,
          top: 0,
          bottom: 0,
          width: SIDEBAR_W,
          background: p.chrome,
          borderRight: `1px solid ${p.line}`,
        }}
      >
        <div style={{padding: '16px 16px 4px', fontFamily: fonts.sans, fontSize: 16, fontWeight: 600, color: p.text}}>Setup</div>
        <div style={{padding: '0 16px 10px', fontFamily: fonts.sans, fontSize: 11.5, color: p.text2}}>Pigeon changes nothing in your apps.</div>
        <div style={{padding: '0 8px', display: 'flex', flexDirection: 'column', gap: 2}}>
          {SECTIONS.map(({key, name, Icon}) => {
            const selected = key === page;
            const s = all[key];
            return (
              <div
                key={key}
                style={{
                  display: 'flex',
                  gap: 10,
                  padding: '7px 8px',
                  borderRadius: 7,
                  background: selected ? p.selection : 'transparent',
                  alignItems: 'flex-start',
                }}
              >
                <Icon size={17} color={selected ? p.text : p.text2} weight={1.5} />
                <div style={{display: 'flex', flexDirection: 'column', gap: 2, minWidth: 0, flex: 1}}>
                  <span style={{fontFamily: fonts.sans, fontSize: 12.5, fontWeight: selected ? 600 : 400, color: p.text}}>{name}</span>
                  <div style={{display: 'flex', alignItems: 'center', gap: 5, minWidth: 0}}>
                    {s.tone ? <div style={{width: 6, height: 6, borderRadius: 3, background: color(s), flexShrink: 0}} /> : null}
                    <span
                      style={{
                        fontFamily: fonts.sans,
                        fontSize: 11,
                        color: p.text2,
                        whiteSpace: 'nowrap',
                        overflow: 'hidden',
                        textOverflow: 'ellipsis',
                      }}
                    >
                      {s.text}
                    </span>
                  </div>
                </div>
              </div>
            );
          })}
        </div>
      </div>
      <div style={{position: 'absolute', left: PAGE_X - 64, top: PAGE_TOP, width: PAGE_W}}>
        <div style={{display: 'flex', alignItems: 'baseline', gap: 12, minHeight: 40, marginBottom: 12}}>
          <div style={{display: 'flex', flexDirection: 'column', gap: 3, flex: 1}}>
            <span style={{fontFamily: fonts.sans, fontSize: 16, fontWeight: 600, color: p.text}}>{PAGES[page].title}</span>
            <span style={{fontFamily: fonts.sans, fontSize: 12, color: p.text2}}>{PAGES[page].summary}</span>
          </div>
          <div style={{display: 'flex', alignItems: 'center', gap: 5}}>
            <div style={{width: 7, height: 7, borderRadius: 4, background: color(current)}} />
            <span style={{fontFamily: fonts.sans, fontSize: 12, color: color(current), whiteSpace: 'nowrap'}}>{current.text}</span>
          </div>
        </div>
        {children}
      </div>
    </div>
  );
};

/** A Setup section's rows in one bordered card (SetupPanel), with no title bar. */
export const SetupPanel: React.FC<{children: React.ReactNode}> = ({children}) => {
  const p = usePalette();
  return <div style={{background: p.card, border: `1px solid ${p.line}`, borderRadius: 10, overflow: 'hidden'}}>{children}</div>;
};
