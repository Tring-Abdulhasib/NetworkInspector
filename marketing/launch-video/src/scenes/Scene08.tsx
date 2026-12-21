import {AbsoluteFill, useCurrentFrame} from 'remotion';
import type {ReactNode} from 'react';
import {ease, linear, mix, smooth} from '../motion';
import {fonts, light} from '../theme';
import {Headline, Subline} from '../ui/FilmType';
import {Button, Cursor, Field, Header, Panel, PanelRow, Toggle} from '../ui/Kit';
import {Json} from '../ui/Json';
import {Traffic, failedCall, OverrideBanner, sampleCalls} from '../ui/Traffic';
import {WindowFrame} from '../ui/Window';

const RuleField = ({label, children}: {label: string; children: ReactNode}) => (
  <PanelRow style={{display: 'grid', gridTemplateColumns: '125px 1fr'}}>
    <span>{label}</span>{children}
  </PanelRow>
);

const RollingStatus = ({frame}: {frame: number}) => {
  const roll = smooth(frame, 169, 190);
  return (
    <Field style={{display: 'inline-flex', width: 86}}>
      <div style={{height: 18, overflow: 'hidden', lineHeight: '18px', fontWeight: 600}}>
        <div style={{transform: `translateY(${-roll * 18}px)`}}>
          <div style={{color: light.ok}}>200</div>
          <div style={{color: light.bad}}>500</div>
        </div>
      </div>
    </Field>
  );
};

const OverrideEditor = ({frame}: {frame: number}) => {
  const delay = frame >= 215;
  return (
    <div style={{height: '100%', background: light.background, display: 'flex', flexDirection: 'column'}}>
      <Header title="Overrides" subtitle="1 rule" actions={<><Button>+ Add</Button><Button>Delete</Button><Button>Share ▾</Button></>}/>
      <OverrideBanner progress={ease(frame, 221, 242)}/>
      <div style={{display: 'grid', gridTemplateColumns: '290px 1fr', flex: 1}}>
        <div style={{background: light.chrome, borderRight: `1px solid ${light.line}`, padding: 14}}>
          <div style={{background: '#F2EDE0', borderRadius: 7, padding: '13px 11px', fontWeight: 600}}>
            WatchHistory fails with 500
            <div style={{fontFamily: fonts.mono, color: light.muted, fontSize: 11, marginTop: 8}}>GET /v2/watch-history</div>
          </div>
        </div>
        <div style={{padding: '20px 23px', display: 'grid', alignContent: 'start', gap: 12}}>
          <Panel title="Rule">
            <RuleField label="Name"><Field>WatchHistory fails with 500</Field></RuleField>
            <RuleField label="On"><Toggle progress={1}/></RuleField>
          </Panel>
          <Panel title="Match">
            <RuleField label="Method"><Field>GET</Field></RuleField>
            <RuleField label="Host contains"><Field>api.streamly.app</Field></RuleField>
            <RuleField label="Path contains"><Field>/v2/watch-history</Field></RuleField>
          </Panel>
          <Panel title="Respond with">
            <RuleField label="Action"><Field>Local response</Field></RuleField>
            <RuleField label="Status"><RollingStatus frame={frame}/></RuleField>
            <RuleField label="Delay">
              <div style={{display: 'flex', alignItems: 'center', gap: 8}}>
                <Button filled={!delay}>None</Button><Button filled={delay}>Slow (3 s)</Button>
              </div>
            </RuleField>
            <RuleField label="Body">
              <Field><Json size={13} value={{error: 'watch_history_unavailable', retry: true}}/></Field>
            </RuleField>
          </Panel>
        </div>
      </div>
    </div>
  );
};

const fixedTraffic = [sampleCalls[0], failedCall, ...sampleCalls.slice(1)];
export const overriddenTraffic = fixedTraffic;

export const Scene08 = () => {
  const frame = useCurrentFrame();
  const pick = frame >= 54;
  const press = 1 - Math.min(1, Math.abs(frame - 96) / 5);
  const edit = linear(frame, 112, 127);
  const returnToTraffic = linear(frame, 249, 264);
  const pending = {...failedCall, status: 0, ms: 0};
  const result = frame < 346 ? [sampleCalls[0], pending, ...sampleCalls.slice(1)] : fixedTraffic;
  const resultSelection = frame < 346 ? 'history' : failedCall.id;
  return (
    <AbsoluteFill>
      <WindowFrame frame={frame} scene={8} selected={edit > 0.5 && returnToTraffic < 0.5 ? 'Overrides' : 'Traffic'}>
        <Traffic frame={frame} stream={false} selected={pick ? 'history' : undefined} click={press}/>
        {edit > 0 && <AbsoluteFill style={{opacity: edit}}><OverrideEditor frame={frame}/></AbsoluteFill>}
        {returnToTraffic > 0 && <AbsoluteFill style={{opacity: returnToTraffic}}>
          <Traffic frame={frame} rows={frame < 256 ? sampleCalls : result} selected={resultSelection} stream={false} banner={1}/>
        </AbsoluteFill>}
        <Cursor
          x={mix(480, 1015, smooth(frame, 58, 94))}
          y={mix(438, 262, smooth(frame, 58, 94))}
          opacity={ease(frame, 55, 73) * (1 - ease(frame, 100, 113))}
          press={press}
        />
      </WindowFrame>
      <Headline frame={frame} start={19} end={369}>Change any response. No code.</Headline>
      <Subline frame={frame} start={270} end={369}>Test the edge cases without touching the server.</Subline>
    </AbsoluteFill>
  );
};
