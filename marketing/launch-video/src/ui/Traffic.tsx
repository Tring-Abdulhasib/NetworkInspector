import {ease} from '../motion';
import {fonts, palette, tone} from '../theme';
import {Button, Header, Panel, PanelRow} from './Kit';
import {Json} from './Json';

export type Call = {
  id: string; status: number; method: string; host: string; path: string; ms: number;
  device?: string; override?: boolean;
};

export const sampleCalls: readonly Call[] = [
  {id: 'home', status: 200, method: 'GET', host: 'api.streamly.app', path: '/v2/home', ms: 142},
  {id: 'profile', status: 200, method: 'POST', host: 'api.streamly.app', path: '/graphql · GetUserProfile', ms: 218},
  {id: 'river', status: 200, method: 'GET', host: 'cdn.streamly.app', path: '/posters/the-river.webp', ms: 45},
  {id: 'collect', status: 204, method: 'POST', host: 'events.streamly.app', path: '/collect', ms: 67},
  {id: 'history', status: 200, method: 'GET', host: 'api.streamly.app', path: '/v2/watch-history', ms: 184},
  {id: 'playlist', status: 304, method: 'GET', host: 'api.streamly.app', path: '/v2/playlists', ms: 39},
  {id: 'show', status: 200, method: 'GET', host: 'api.streamly.app', path: '/v2/shows/night-train', ms: 122},
  {id: 'subtitles', status: 404, method: 'GET', host: 'cdn.streamly.app', path: '/subtitles/en-US.vtt', ms: 29},
  {id: 'poster', status: 200, method: 'GET', host: 'cdn.streamly.app', path: '/posters/night-train.webp', ms: 52},
  {id: 'keep', status: 200, method: 'GET', host: 'api.streamly.app', path: '/v2/continue-watching', ms: 110},
  {id: 'progress', status: 204, method: 'POST', host: 'api.streamly.app', path: '/v2/watch-progress', ms: 101},
  {id: 'events', status: 204, method: 'POST', host: 'events.streamly.app', path: '/collect', ms: 58},
];

export const failedCall: Call = {...sampleCalls[4], id: 'history-override', status: 500, ms: 3008, override: true};

export const TrafficRow = ({call, opacity = 1, shift = 0, dark, selected}: {
  call: Call; opacity?: number; shift?: number; dark?: boolean; selected?: boolean;
}) => {
  const p = palette(dark);
  const label = call.override ? 'override' : call.device;
  return (
    <div style={{
      display: 'grid', gridTemplateColumns: '44px 41px minmax(84px, 0.65fr) minmax(98px, 1.3fr) auto 59px',
      alignItems: 'center', gap: 6, padding: '0 11px', minHeight: 38, boxSizing: 'border-box',
      borderBottom: `1px solid ${p.line}`, opacity, transform: `translateY(${shift}px)`,
      background: selected ? p.card : p.background, color: p.text, fontSize: 12,
    }}>
      <span style={{...tone(call.status, dark), fontFamily: fonts.mono, fontWeight: 600, borderRadius: 4, padding: '2px 5px', justifySelf: 'start'}}>
        {call.status || '…'}
      </span>
      <span style={{fontWeight: 600, fontSize: 11}}>{call.method}</span>
      <span style={{color: p.muted, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap'}}>{call.host}</span>
      <span style={{fontFamily: fonts.mono, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap'}}>{call.path}</span>
      {label ? <span style={{
        whiteSpace: 'nowrap', color: call.override ? p.bad : p.muted, background: call.override ? p.badBg : p.card,
        borderRadius: 4, padding: '2px 5px', fontSize: 11,
      }}>{label}</span> : <span/>}
      <span style={{color: p.muted, fontFamily: fonts.mono, textAlign: 'right', whiteSpace: 'nowrap'}}>{call.ms ? `${call.ms} ms` : '—'}</span>
    </div>
  );
};

export const OverrideBanner = ({progress, dark}: {progress: number; dark?: boolean}) => {
  const p = palette(dark);
  if (progress <= 0) return null;
  return (
    <div style={{height: 32 * progress, overflow: 'hidden', background: p.warnBg, opacity: progress}}>
      <div style={{
        height: 32, display: 'flex', alignItems: 'center', paddingLeft: 23, gap: 9, color: p.warn, fontSize: 12,
        fontWeight: 600, transform: `translateY(${-(1 - progress) * 18}px)`,
      }}><span style={{width: 6, height: 6, background: p.warn, borderRadius: '50%'}}/>1 override on</div>
    </div>
  );
};

export const Traffic = ({frame, rows = sampleCalls, selected, dark, streamStart = 28, stream = true,
  banner = 0, click = 0}: {
  frame: number; rows?: readonly Call[]; selected?: string; dark?: boolean;
  streamStart?: number; stream?: boolean; banner?: number; click?: number;
}) => {
  const p = palette(dark);
  const detail = rows.find((row) => row.id === selected);
  const visibleCount = stream ? rows.filter((_, i) => frame >= streamStart + i * 5).length : rows.length;
  return (
    <div style={{height: '100%', display: 'flex', flexDirection: 'column', background: p.background}}>
      <Header title="Traffic" subtitle="All devices · All apps" dark={dark} actions={<>
        <Button dark={dark} filled>Pause</Button><Button dark={dark}>Export…</Button>
        <Button dark={dark}>Open…</Button><Button dark={dark}>Clear</Button>
      </>}/>
      <OverrideBanner progress={banner} dark={dark}/>
      <div style={{padding: '14px 22px', background: p.background, display: 'flex', alignItems: 'center', gap: 10}}>
        <span style={{fontWeight: 600, fontSize: 12}}>Filter</span>
        <div style={{
          border: `1px solid ${p.line}`, borderRadius: 6, padding: '8px 11px', flex: 1,
          background: p.chrome, color: p.muted, fontSize: 12,
        }}>Search by URL, method, or status</div>
        <Button dark={dark}>List</Button>
      </div>
      <div style={{
        display: 'grid', gridTemplateColumns: 'minmax(0, 1.32fr) minmax(0, 1fr)', gap: 16,
        margin: '0 22px 21px', flex: 1, minHeight: 0,
      }}>
        <Panel title={`${visibleCount} calls`} dark={dark}>
          {rows.map((call, i) => {
            const progress = stream ? ease(frame, streamStart + i * 5, streamStart + i * 5 + 18) : 1;
            return <TrafficRow key={call.id} call={call} opacity={progress} shift={(1 - progress) * 7}
              dark={dark} selected={selected === call.id}/>;
          })}
        </Panel>
        <Panel title={detail ? 'Response' : 'Select a call'} dark={dark}>
          {detail && <>
            <div style={{padding: '17px 15px', borderBottom: `1px solid ${p.line}`}}>
              <div style={{
                display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: 8,
                whiteSpace: 'nowrap', fontFamily: fonts.mono, fontSize: 13,
              }}>
                <span>{detail.method} {detail.path}</span>
                <span style={{...tone(detail.status, dark), borderRadius: 4, padding: '4px 8px', fontWeight: 600}}>
                  {detail.status === 500 ? '500 Internal Server Error' : detail.status === 200 ? '200 OK' : '…'}
                </span>
              </div>
              <div style={{color: p.muted, marginTop: 8, fontSize: 12, fontFamily: fonts.mono}}>{detail.host}</div>
            </div>
            <PanelRow dark={dark} style={{justifyContent: 'flex-start'}}>
              <Button dark={dark}>Open in Composer</Button>
              <Button dark={dark} filled style={{transform: `scale(${1 - click * 0.06})`, transformOrigin: '50% 50%'}}>Override response</Button>
            </PanelRow>
            <div style={{padding: 16}}>
              <Json dark={dark} value={detail.override ? {error: 'watch_history_unavailable', retry: true} :
                detail.id === 'home' ? {featured: {id: 'night-train', title: 'Night Train'}, sections: 4} :
                  {items: [{id: 'night-train', progress: 0.72}], next: null}}/>
            </div>
          </>}
        </Panel>
      </div>
    </div>
  );
};
