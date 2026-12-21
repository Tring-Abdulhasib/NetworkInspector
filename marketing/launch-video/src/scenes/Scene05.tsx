import {useCurrentFrame} from 'remotion';
import {ease} from '../motion';
import {light} from '../theme';
import {Headline, Subline} from '../ui/FilmType';
import {Button, Panel, Toggle} from '../ui/Kit';
import {DeviceTraffic, Setup, SetupRow, StateChip, WaitingArc} from '../ui/Setup';
import {WindowFrame} from '../ui/Window';

const simulators = [
  {name: 'iPhone 17 Pro', system: 'iOS 26', boot: 110, ready: 172},
  {name: 'iPad Air', system: 'iPadOS 26', boot: 128, ready: 190},
  {name: 'Apple TV 4K', system: 'tvOS 26', boot: 146, ready: 208},
] as const;

const simulatorCalls = [
  {at: 233, call: {id: 'sim-phone', status: 200, method: 'GET', host: 'api.streamly.app', path: '/v2/home', ms: 142, device: 'iPhone 17 Pro'}},
  {at: 249, call: {id: 'sim-pad', status: 200, method: 'POST', host: 'api.streamly.app', path: '/graphql', ms: 187, device: 'iPad Air'}},
  {at: 265, call: {id: 'sim-tv', status: 204, method: 'POST', host: 'events.streamly.app', path: '/collect', ms: 82, device: 'Apple TV 4K'}},
];

export function Scene05() {
  const frame = useCurrentFrame();
  const count = simulators.filter(simulator => frame >= simulator.boot).length;

  return (
    <>
      <Headline frame={frame} start={9} end={399}>Every simulator. Zero setup.</Headline>
      <WindowFrame frame={frame} scene={5} selected="Setup">
        <Setup page="simulators" simulatorCount={count}>
          <div style={{display: 'grid', gridTemplateColumns: 'minmax(605px, 1fr) 365px', gap: 19, alignItems: 'start'}}>
            <Panel title="Simulators">
              <SetupRow label="Install the certificate in booted simulators automatically">
                <Toggle progress={ease(frame, 88, 96)} />
              </SetupRow>
              {simulators.map(({name, system, boot, ready}) => {
                const appearance = ease(frame, boot, boot + 21);
                const installed = ease(frame, ready, ready + 13);
                return (
                  <div key={name} style={{height: 62 * appearance, overflow: 'hidden', opacity: appearance}}>
                    <SetupRow label={`${name} · ${system}`} style={{height: 62, transform: `translateY(${(1 - appearance) * 8}px)`}}>
                      <div style={{position: 'relative', minWidth: 150, minHeight: 26, display: 'flex', justifyContent: 'end', alignItems: 'center'}}>
                        <span style={{position: 'absolute', right: 4, opacity: 1 - installed, display: 'flex'}}><WaitingArc frame={Math.max(0, Math.min(frame, ready + 13) - boot)} /></span>
                        <span style={{opacity: installed, transform: `translateY(${(1 - installed) * 3}px)`}}><StateChip tone="ok" check>Certificate installed</StateChip></span>
                      </div>
                    </SetupRow>
                  </div>
                );
              })}
              <div style={{height: 47 * ease(frame, 151, 170), overflow: 'hidden', opacity: ease(frame, 151, 170)}}>
                <SetupRow label="All booted simulators" style={{minHeight: 47, color: light.muted, fontSize: 12, borderBottom: 0}}>
                  <Button>Install Again in All Simulators</Button>
                </SetupRow>
              </div>
            </Panel>
            <DeviceTraffic frame={frame} start={223} calls={simulatorCalls} compact style={{marginTop: 41, marginRight: -10}} />
          </div>
        </Setup>
      </WindowFrame>
      <Subline frame={frame} start={226} end={399} y={1017}>Boot a simulator. Pigeon does the rest.</Subline>
    </>
  );
}
