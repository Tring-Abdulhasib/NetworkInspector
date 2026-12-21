import type {CSSProperties, ReactNode} from 'react';
import {ease} from '../motion';
import {film, fonts, light} from '../theme';
import {Panel} from './Kit';
import type {Call} from './Traffic';

type Section = 'proxy' | 'mac' | 'simulators' | 'profile' | 'tv' | 'decryption' | 'agents';
type Page = Extract<Section, 'simulators' | 'profile' | 'tv'>;

const sections: readonly {id: Section; title: string; state: string}[] = [
  {id: 'proxy', title: 'Proxy', state: 'Listening'},
  {id: 'mac', title: 'This Mac', state: 'Certificate trusted'},
  {id: 'simulators', title: 'Simulators', state: '3 running'},
  {id: 'profile', title: 'iPhone & Apple TV', state: 'Scan or type the link'},
  {id: 'tv', title: 'Apple TV install', state: '2 of 2 awake'},
  {id: 'decryption', title: 'Decryption', state: 'Everything else decrypted'},
  {id: 'agents', title: 'AI agents', state: 'Off'},
];

const pages: Record<Page, {title: string; summary: string}> = {
  simulators: {
    title: 'Simulators',
    summary: 'Simulators use the Mac’s network; Pigeon installs its certificate in them.',
  },
  profile: {
    title: 'iPhone & Apple TV profile',
    summary: 'One profile sets up an iPhone or Apple TV: the certificate, plus the Wi-Fi with this Mac as its proxy.',
  },
  tv: {
    title: 'Apple TV: install without typing',
    summary: 'Send the profile to Apple TVs paired with Xcode, with no typing on the TV.',
  },
};

const sectionGlyphs: Record<Section, ReactNode> = {
  proxy: <><circle cx="9" cy="9" r="1.1" fill="currentColor" stroke="none" /><path d="M6.1 6a4 4 0 0 0 0 6m5.8-6a4 4 0 0 1 0 6M3.8 3.8a7.35 7.35 0 0 0 0 10.4m10.4-10.4a7.35 7.35 0 0 1 0 10.4" /></>,
  mac: <><rect x="3.5" y="3.6" width="11" height="8" rx="1.2" /><path d="m3.1 12-1 2.4h13.8l-1-2.4" /></>,
  simulators: <><rect x="2.5" y="5" width="7.5" height="10" rx="1.5" /><rect x="8.5" y="2.5" width="7" height="10" rx="1.5" /><path d="M4.9 12.65h2.6m4-7.55h2" /></>,
  profile: <><path d="M3 3h4v4H3zm8 0h4v4h-4zM3 11h4v4H3zm8 0h2v2h2v2m-4 0h1m3-5v1" /></>,
  tv: <><rect x="2.2" y="3.5" width="13.6" height="9.6" rx="1.35" /><path d="M6 15h6m-3-2v2" /></>,
  decryption: <><rect x="3.5" y="8" width="11" height="7" rx="1.5" /><path d="M6 8V5.8a3 3 0 0 1 6-0.2m-3 5.5v1.65" /></>,
  agents: <><path d="M8.5 3.2 10 7.5l4.3 1.5-4.3 1.5-1.5 4.3L7 10.5 2.7 9 7 7.5zm5.6-1v4m-2-2h4" /></>,
};

function SectionGlyph({id}: {id: Section}) {
  return <svg width="17" height="17" viewBox="0 0 18 18" fill="none" stroke="currentColor" strokeWidth="1.25" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">{sectionGlyphs[id]}</svg>;
}

export function Setup({page, simulatorCount = 3, children}: {page: Page; simulatorCount?: number; children: ReactNode}) {
  const sectionState = (section: (typeof sections)[number]) => section.id === 'simulators'
    ? simulatorCount === 0 ? 'None running' : `${simulatorCount} running`
    : section.state;
  const active = sections.find(section => section.id === page)!;

  return (
    <div style={{display: 'flex', position: 'relative', width: '100%', height: '100%', background: light.background, color: light.text, fontFamily: fonts.sans}}>
      <aside style={{width: 230, flex: '0 0 230px', boxSizing: 'border-box', background: light.chrome, borderRight: `1px solid ${light.line}`}}>
        <div style={{padding: '22px 16px 17px'}}>
          <div style={{fontSize: 16, fontWeight: 600}}>Setup</div>
          <div style={{fontSize: 11.5, color: light.muted, marginTop: 6}}>Pigeon changes nothing in your apps.</div>
        </div>
        <div style={{padding: '0 8px', display: 'grid', gap: 3}}>
          {sections.map(section => (
            <div key={section.id} style={{
              display: 'flex', alignItems: 'center', gap: 7, padding: '8px 7px', minHeight: 52, boxSizing: 'border-box', borderRadius: 7,
              color: section.id === page ? light.text : light.muted,
              background: section.id === page ? film.ivory : 'transparent',
            }}>
              <div style={{display: 'flex', flexShrink: 0}}><SectionGlyph id={section.id} /></div>
              <div style={{fontWeight: section.id === page ? 650 : 450, fontSize: 11.8, lineHeight: 1.2, flex: 1, color: light.text}}>{section.title}</div>
              <div style={{flex: '0 0 70px', textAlign: 'right', fontSize: 10, lineHeight: 1.25, color: section.id === 'proxy' || section.id === 'mac' ? light.ok : light.muted}}>
                {sectionState(section)}
              </div>
            </div>
          ))}
        </div>
      </aside>
      <div style={{flex: 1, minWidth: 0, position: 'relative', boxSizing: 'border-box', padding: '27px 27px', overflow: 'hidden'}}>
        <div style={{display: 'flex', alignItems: 'baseline', justifyContent: 'space-between', gap: 16, maxWidth: page === 'simulators' ? 'none' : 935, marginBottom: 18}}>
          <div>
            <div style={{fontSize: 16, lineHeight: '23px', fontWeight: 650}}>{pages[page].title}</div>
            <div style={{color: light.muted, fontSize: 12, marginTop: 4, lineHeight: '18px'}}>{pages[page].summary}</div>
          </div>
          <div style={{color: light.muted, display: 'flex', alignItems: 'center', gap: 6, flexShrink: 0, fontSize: 12}}>
            <span style={{width: 7, height: 7, background: page === 'profile' ? light.muted : light.ok, borderRadius: '50%'}} />
            {sectionState(active)}
          </div>
        </div>
        {children}
      </div>
    </div>
  );
}

export function SetupRow({label, children, style}: {label: ReactNode; children?: ReactNode; style?: CSSProperties}) {
  return <div style={{display: 'flex', alignItems: 'center', justifyContent: 'space-between', boxSizing: 'border-box', minHeight: 52, gap: 14, padding: '10px 15px', borderBottom: `1px solid ${light.line}`, fontSize: 14, ...style}}>
    <div style={{minWidth: 0}}>{label}</div>
    <div style={{display: 'flex', alignItems: 'center', gap: 10, flexShrink: 0}}>{children}</div>
  </div>;
}

export function Check({size = 16, color = light.ok}: {size?: number; color?: string}) {
  return (
    <svg width={size} height={size} viewBox="0 0 24 24" fill="none" stroke={color} strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">
      <path d="m5.5 12.5 4.2 4.25 8.8-9" />
    </svg>
  );
}

export function StateChip({children, tone = 'neutral', check = false}: {children: ReactNode; tone?: 'ok' | 'warn' | 'neutral'; check?: boolean}) {
  const color = {ok: light.ok, warn: light.warn, neutral: light.muted}[tone];
  const background = {ok: light.okBg, warn: light.warnBg, neutral: light.chrome}[tone];
  return <span style={{borderRadius: 5, padding: '4px 7px', display: 'inline-flex', alignItems: 'center', gap: 4, color, background, fontSize: 12, lineHeight: '16px', fontWeight: 550, whiteSpace: 'nowrap'}}>
    {check && <Check size={14} color={color} />}
    {children}
  </span>;
}

export function WaitingArc({frame}: {frame: number}) {
  return (
    <svg width="22" height="22" viewBox="0 0 24 24" fill="none" style={{transform: `rotate(${frame * 12}deg)`}} aria-hidden="true">
      <circle cx="12" cy="12" r="8" stroke={light.line} strokeWidth="1.8" />
      <path d="M12 4a8 8 0 0 1 8 8" stroke={light.muted} strokeWidth="1.8" strokeLinecap="round" />
    </svg>
  );
}

type TimedCall = {at: number; call: Call};

function PreviewRow({call, visibility, compact}: {call: Call; visibility: number; compact: boolean}) {
  const color = call.status >= 500 ? light.bad : call.status >= 400 ? light.warn : call.status >= 300 ? light.info : light.ok;
  const address = <div style={{flex: 1, whiteSpace: 'nowrap', minWidth: 0, overflow: 'hidden', textOverflow: 'ellipsis', fontFamily: fonts.mono}}>
    <span style={{fontWeight: 550}}>{call.host}</span> <span style={{color: light.muted}}>{call.path}</span>
  </div>;
  const device = <span style={{whiteSpace: 'nowrap', borderRadius: 4, padding: '3px 6px', background: light.chrome, color: light.muted, fontSize: 11}}>{call.device}</span>;
  const duration = <span style={{marginLeft: 'auto', color: light.muted, flexShrink: 0, fontFamily: fonts.mono, fontSize: 11}}>{call.ms} ms</span>;
  return (
    <div style={{boxSizing: 'border-box', padding: compact ? '8px 12px' : '0 13px', height: compact ? 63 : 43, borderBottom: `1px solid ${light.line}`, display: 'grid', alignContent: 'center', gap: 5}}>
      <div style={{display: 'flex', alignItems: 'center', gap: 8, transform: `translateX(${(1 - visibility) * 8}px)`, opacity: visibility, minWidth: 0, fontSize: 12}}>
        <span style={{fontFamily: fonts.mono, color, fontSize: 12, fontWeight: 650, flex: '0 0 29px'}}>{call.status}</span>
        <span style={{fontFamily: fonts.mono, color: light.text, fontSize: 11, flex: '0 0 32px'}}>{call.method}</span>
        {address}
        {!compact && <>{device}{duration}</>}
      </div>
      {compact && <div style={{display: 'flex', alignItems: 'center', gap: 8, opacity: visibility, transform: `translateX(${(1 - visibility) * 8}px)`, paddingLeft: 2}}>{device}{duration}</div>}
    </div>
  );
}

export function DeviceTraffic({frame, start, calls, compact = false, style}: {frame: number; start: number; calls: readonly TimedCall[]; compact?: boolean; style?: CSSProperties}) {
  const appearance = ease(frame, start, start + 24);
  return (
    <div style={{...style, opacity: appearance, transform: `translateX(${(1 - appearance) * (compact ? 37 : 15)}px)`}}>
      <Panel title="Traffic" style={{overflow: 'hidden', boxShadow: compact ? '0 8px 24px #2B33400d' : undefined}}>
        {calls.map(({at, call}) => <PreviewRow key={call.id} call={call} visibility={ease(frame, at, at + 14)} compact={compact} />)}
      </Panel>
    </div>
  );
}
