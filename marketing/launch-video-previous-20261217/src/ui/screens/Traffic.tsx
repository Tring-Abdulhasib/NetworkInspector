// The Traffic screen: header, filter bar, the call list and the selected call's details.
import React from 'react';
import {Call} from '../../data';
import {fonts, tone} from '../../theme';
import {IconTraffic, IconWarn} from '../Icons';
import {Button, Code, Panel, usePalette} from '../kit';
import {ROW_H, TrafficRow} from '../TrafficRow';

export const LIST_W = 800;
export const HEADER_H = 50;
export const FILTER_H = 52;
export const BANNER_H = 30;

export type RowState = {call: Call; opacity: number; y?: number; highlight?: number};

export const OverridesBanner: React.FC<{t: number}> = ({t}) => {
  const p = usePalette();
  if (t <= 0) return null;
  return (
    <div
      style={{
        position: 'absolute',
        left: 0,
        right: 0,
        top: 0,
        height: BANNER_H,
        transform: `translateY(${(t - 1) * BANNER_H}px)`,
        background: p.warnBg,
        borderBottom: `1px solid ${p.line}`,
        display: 'flex',
        alignItems: 'center',
        gap: 8,
        padding: '0 18px',
        fontFamily: fonts.sans,
        fontSize: 12,
        color: p.text,
        zIndex: 2,
      }}
    >
      <IconWarn size={13} color={p.warn} />
      <span>1 override on</span>
    </div>
  );
};

export const ScreenHeader: React.FC<{title: string; subtitle: string; children?: React.ReactNode}> = ({title, subtitle, children}) => {
  const p = usePalette();
  return (
    <div
      style={{
        height: HEADER_H,
        display: 'flex',
        alignItems: 'center',
        gap: 8,
        padding: '0 18px',
        borderBottom: `1px solid ${p.line}`,
        boxSizing: 'border-box',
      }}
    >
      <span style={{fontFamily: fonts.sans, fontSize: 16, fontWeight: 600, color: p.text}}>{title}</span>
      <span style={{fontFamily: fonts.sans, fontSize: 12, color: p.text2, whiteSpace: 'nowrap'}}>{subtitle}</span>
      <div style={{flex: 1}} />
      {children}
    </div>
  );
};

const FilterBar: React.FC = () => {
  const p = usePalette();
  return (
    <div
      style={{
        height: FILTER_H,
        boxSizing: 'border-box',
        padding: '10px 18px',
        display: 'flex',
        gap: 8,
        borderBottom: `1px solid ${p.line}`,
      }}
    >
      <div
        style={{
          flex: 1,
          display: 'flex',
          height: 32,
          boxSizing: 'border-box',
          border: `1px solid ${p.line2}`,
          borderRadius: 6,
          overflow: 'hidden',
        }}
      >
        <div
          style={{
            padding: '0 10px',
            display: 'flex',
            alignItems: 'center',
            background: p.field,
            borderRight: `1px solid ${p.line2}`,
            fontFamily: fonts.mono,
            fontSize: 12,
            color: p.text2,
          }}
        >
          Filter
        </div>
        <div
          style={{
            flex: 1,
            display: 'flex',
            alignItems: 'center',
            padding: '0 10px',
            background: p.bg,
            fontFamily: fonts.mono,
            fontSize: 12.5,
            color: p.text3,
          }}
        >
          Search by URL, method, or status
          <div style={{flex: 1}} />
          <span style={{fontSize: 11.5, fontWeight: 600, color: p.accent}}>{'{ }'}</span>
        </div>
      </div>
      <Button height={32} dim>
        Reset
      </Button>
    </div>
  );
};

const Placeholder: React.FC = () => {
  const p = usePalette();
  return (
    <div style={{position: 'absolute', inset: 0, display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'center', gap: 8}}>
      <IconTraffic size={34} color={p.text3} weight={1.3} />
      <span style={{fontFamily: fonts.sans, fontSize: 15, fontWeight: 600, color: p.text}}>Select a call</span>
      <span style={{fontFamily: fonts.sans, fontSize: 12, color: p.text2}}>Its response, request, headers and timing appear here.</span>
    </div>
  );
};

/** Where the Override response button sits, in window coordinates. */
export const OVERRIDE_BUTTON = {x: 64 + LIST_W + 1 + 18 + 132 + 8 + 68, y: HEADER_H + FILTER_H + 18 + 56 + 15};

const Detail: React.FC<{call: Call; pressed: number; body: string}> = ({call, pressed, body}) => {
  const p = usePalette();
  const t = tone(p, call.status);
  return (
    <div style={{position: 'absolute', inset: 0, padding: 18, boxSizing: 'border-box', display: 'flex', flexDirection: 'column', gap: 0}}>
      <div style={{display: 'flex', alignItems: 'center', gap: 8, height: 26}}>
        <span style={{fontFamily: fonts.mono, fontSize: 12, color: p.text2}}>{call.method}</span>
        <span style={{fontFamily: fonts.mono, fontSize: 13, fontWeight: 600, color: p.text}}>
          {call.host}
          {call.path}
        </span>
        <span
          style={{
            fontFamily: fonts.mono,
            fontSize: 12,
            fontWeight: 700,
            color: t.fg,
            background: t.bg,
            padding: '2px 8px',
            borderRadius: 5,
          }}
        >
          {call.status} OK
        </span>
      </div>
      <div style={{height: 30, display: 'flex', alignItems: 'center', fontFamily: fonts.sans, fontSize: 11.5, color: p.text2}}>
        {call.ms} · 2.4 KB · {call.tag} · {call.time}
      </div>
      <div style={{display: 'flex', gap: 8, height: 30, marginTop: 0}}>
        <Button prominent height={30} width={132}>
          Open in Composer
        </Button>
        <Button height={30} width={136} pressed={pressed}>
          Override response
        </Button>
        <Button height={30} width={92}>
          Copy cURL
        </Button>
      </div>
      <Panel title="Response" meta={`${call.status} · application/json · 2.4 KB`} style={{marginTop: 16}}>
        <div style={{padding: '10px 12px'}}>
          <Code text={body} fontSize={11.5} />
        </div>
      </Panel>
      <Panel title="Timing" meta={`${call.ms} total`} style={{marginTop: 12}}>
        <div style={{padding: '12px', display: 'flex', flexDirection: 'column', gap: 8}}>
          {[
            ['Connect', 0.12, 0.1],
            ['Waiting', 0.22, 0.55],
            ['Download', 0.77, 0.12],
          ].map(([label, start, len]) => (
            <div key={label as string} style={{display: 'flex', alignItems: 'center', gap: 10}}>
              <span style={{width: 70, fontFamily: fonts.sans, fontSize: 11.5, color: p.text2}}>{label}</span>
              <div style={{flex: 1, height: 6, borderRadius: 3, background: p.field, position: 'relative'}}>
                <div
                  style={{
                    position: 'absolute',
                    left: `${(start as number) * 100}%`,
                    width: `${(len as number) * 100}%`,
                    top: 0,
                    bottom: 0,
                    borderRadius: 3,
                    background: p.accent,
                    opacity: 0.55,
                  }}
                />
              </div>
            </div>
          ))}
        </div>
      </Panel>
    </div>
  );
};

export const TrafficScreen: React.FC<{
  rows: RowState[];
  count: number;
  selected?: number;
  detail?: {call: Call; pressed: number; body: string};
  banner?: number;
}> = ({rows, count, selected, detail, banner = 0}) => {
  const p = usePalette();
  const shift = banner * BANNER_H;
  return (
    <div style={{position: 'absolute', inset: 0, background: p.bg}}>
      <OverridesBanner t={banner} />
      <div style={{position: 'absolute', left: 0, right: 0, top: shift, bottom: -shift}}>
        <ScreenHeader title="Traffic" subtitle={`All devices · ${count} calls · updates as calls arrive`}>
          <Button>
            <div style={{width: 8, height: 8, borderRadius: 4, background: p.bad}} />
            Pause
          </Button>
          <Button>Export…</Button>
          <Button>Open…</Button>
          <Button>Clear</Button>
        </ScreenHeader>
        <FilterBar />
        <div style={{position: 'absolute', left: 0, width: LIST_W, top: HEADER_H + FILTER_H, bottom: 0, paddingTop: 4}}>
          {rows.map((r, i) =>
            r.opacity > 0 ? (
              <div key={i} style={{position: 'absolute', left: 0, right: 0, top: 4 + i * ROW_H}}>
                <TrafficRow call={r.call} opacity={r.opacity} y={r.y} selected={i === selected} highlight={r.highlight} />
              </div>
            ) : null,
          )}
        </div>
        <div
          style={{
            position: 'absolute',
            left: LIST_W,
            width: 1,
            top: HEADER_H + FILTER_H,
            bottom: 0,
            background: p.line,
          }}
        />
        <div style={{position: 'absolute', left: LIST_W + 1, right: 0, top: HEADER_H + FILTER_H, bottom: 0}}>
          {detail ? <Detail {...detail} /> : <Placeholder />}
        </div>
      </div>
    </div>
  );
};
