// The Overrides screen: the rules on the left, the chosen rule's editor (Rule, Match, Respond with) on the right.
import React from 'react';
import {fonts} from '../../theme';
import {Button, Code, Field, Panel, PanelRow, Segmented, Toggle, usePalette} from '../kit';
import {BANNER_H, OverridesBanner} from './Traffic';

const LIST_W = 360;

/** Three status digits; the first rolls from one digit to another as `t` runs 0 → 1. */
const RollingStatus: React.FC<{from: number; to: number; t: number}> = ({from, to, t}) => {
  const p = usePalette();
  const a = Math.floor(from / 100);
  const b = Math.floor(to / 100);
  const pos = a + (b - a) * t;
  const lh = 16;
  return (
    <div style={{display: 'flex', fontFamily: fonts.mono, fontSize: 12, color: p.text, height: lh, overflow: 'hidden', lineHeight: `${lh}px`}}>
      <div style={{transform: `translateY(${-pos * lh}px)`, display: 'flex', flexDirection: 'column'}}>
        {Array.from({length: 10}, (_, d) => (
          <span key={d} style={{height: lh}}>
            {d}
          </span>
        ))}
      </div>
      <span>{String(to % 100).padStart(2, '0')}</span>
    </div>
  );
};

export const OverridesScreen: React.FC<{
  statusT: number;
  slow: number;
  banner: number;
  /** Replaces the body's JSON (for the editing shot). */
  body?: React.ReactNode;
  /** Puts Format JSON beside the Body label as a button (pressed by `formatPressed`). */
  formatButton?: boolean;
  formatPressed?: number;
}> = ({statusT, slow, banner, body, formatButton, formatPressed = 0}) => {
  const p = usePalette();
  const status = statusT >= 0.5 ? 500 : 200;
  const shift = banner * BANNER_H;
  return (
    <div style={{position: 'absolute', inset: 0, background: p.bg}}>
      <OverridesBanner t={banner} />
      <div style={{position: 'absolute', left: 0, right: 0, top: shift, bottom: -shift}}>
        {/* The list of rules. */}
        <div style={{position: 'absolute', left: 0, top: 0, bottom: 0, width: LIST_W, borderRight: `1px solid ${p.line}`}}>
          <div
            style={{
              padding: '12px 14px',
              display: 'flex',
              alignItems: 'center',
              gap: 6,
              borderBottom: `1px solid ${p.line}`,
            }}
          >
            <div style={{display: 'flex', flexDirection: 'column', gap: 1, flex: 1, minWidth: 0}}>
              <span style={{fontFamily: fonts.sans, fontSize: 16, fontWeight: 600, color: p.text}}>Overrides</span>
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
                1 override, 1 on · matching calls get local data, not the real server
              </span>
            </div>
            <Button prominent>+ Add</Button>
            <Button>Delete</Button>
          </div>
          <div
            style={{
              display: 'flex',
              alignItems: 'center',
              gap: 10,
              padding: '10px 14px',
              background: p.selection,
              borderBottom: `1px solid ${p.line}`,
            }}
          >
            <Toggle on={1} size="mini" />
            <div style={{display: 'flex', flexDirection: 'column', gap: 2, flex: 1, minWidth: 0}}>
              <span style={{fontFamily: fonts.sans, fontSize: 12.5, color: p.text}}>WatchHistory fails with 500</span>
              <span style={{fontFamily: fonts.mono, fontSize: 11, color: p.text2, whiteSpace: 'nowrap'}}>
                GET · api.streamly.app · /v2/watch-history → {status}
              </span>
            </div>
          </div>
        </div>
        {/* The editor. */}
        <div style={{position: 'absolute', left: LIST_W + 1, right: 0, top: 0, padding: 18, display: 'flex', flexDirection: 'column', gap: 14}}>
          <Panel title="Rule">
            <PanelRow label="Name" labelWidth={150}>
              <Field>WatchHistory fails with 500</Field>
            </PanelRow>
            <PanelRow label="On" labelWidth={150} last>
              <Toggle on={1} />
              <div style={{flex: 1}} />
            </PanelRow>
          </Panel>
          <Panel title="Match">
            <PanelRow label="Method" labelWidth={150}>
              <div
                style={{
                  height: 22,
                  padding: '0 8px',
                  display: 'flex',
                  alignItems: 'center',
                  gap: 6,
                  border: `1px solid ${p.line2}`,
                  borderRadius: 5,
                  fontFamily: fonts.sans,
                  fontSize: 12,
                  color: p.text,
                }}
              >
                GET <span style={{fontSize: 9, color: p.text2}}>▾</span>
              </div>
              <div style={{flex: 1}} />
            </PanelRow>
            <PanelRow label="Host contains" labelWidth={150}>
              <Field>api.streamly.app</Field>
            </PanelRow>
            <PanelRow label="Path contains" labelWidth={150} last>
              <Field>/v2/watch-history</Field>
            </PanelRow>
          </Panel>
          <Panel title="Respond with">
            <PanelRow label="Action" labelWidth={150}>
              <Segmented items={['Local response', 'Drop the connection']} selected={0} />
              <div style={{flex: 1}} />
            </PanelRow>
            <PanelRow label="Status" labelWidth={150}>
              <Field width={70}>
                <RollingStatus from={200} to={500} t={statusT} />
              </Field>
              <span style={{fontFamily: fonts.sans, fontSize: 11.5, color: p.text2}}>Use 100–599</span>
              <div style={{flex: 1}} />
              {[200, 401, 404, 500].map((code) => (
                <Button key={code} selected={code === status}>
                  {code}
                </Button>
              ))}
            </PanelRow>
            <PanelRow label="Delay" labelWidth={150}>
              <Field width={70}>{slow >= 0.5 ? '3000' : '0'}</Field>
              <span style={{fontFamily: fonts.sans, fontSize: 11.5, color: p.text2}}>ms</span>
              <div style={{flex: 1}} />
              <span style={{fontFamily: fonts.sans, fontSize: 11.5, color: p.text2}}>Presets:</span>
              <Button selected={slow < 0.5}>None</Button>
              <Button selected={slow >= 0.5}>Slow (3 s)</Button>
            </PanelRow>
            <div style={{padding: '8px 12px 12px', display: 'flex', flexDirection: 'column', gap: 6}}>
              {formatButton ? (
                <div style={{display: 'flex', alignItems: 'center', gap: 10, height: 15}}>
                  <span style={{fontFamily: fonts.sans, fontSize: 12, color: p.text}}>Body</span>
                  <div data-m="format">
                    <Button height={22} pressed={formatPressed}>
                      Format JSON
                    </Button>
                  </div>
                </div>
              ) : (
                <div style={{display: 'flex'}}>
                  <span style={{fontFamily: fonts.sans, fontSize: 12, color: p.text}}>Body</span>
                  <div style={{flex: 1}} />
                  <span style={{fontFamily: fonts.sans, fontSize: 11.5, color: p.accent}}>Format JSON</span>
                </div>
              )}
              <div data-m="bodybox" style={{border: `1px solid ${p.line2}`, borderRadius: 6, padding: '10px 12px', background: p.bg}}>
                {body ?? <Code
                  text={`{\n  "error": "internal",\n  "message": "Watch history is unavailable",\n  "retryAfter": 30\n}`}
                  fontSize={12}
                />}
              </div>
            </div>
          </Panel>
        </div>
      </div>
    </div>
  );
};
