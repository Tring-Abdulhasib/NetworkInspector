import {useCurrentFrame} from 'remotion';
import {DovePass} from '../dove/Dove';
import {fonts, light} from '../theme';
import {Phone} from '../ui/Devices';
import {Headline, Subline} from '../ui/FilmType';
import {Button, Panel, Toggle} from '../ui/Kit';
import {QR} from '../ui/QR';
import {DeviceTraffic, Setup, SetupRow} from '../ui/Setup';
import {WindowFrame} from '../ui/Window';

const iphoneCalls = [
  {at: 272, call: {id: 'phone-home', status: 200, method: 'GET', host: 'api.streamly.app', path: '/v2/home', ms: 146, device: 'iPhone'}},
  {at: 286, call: {id: 'phone-profile', status: 200, method: 'POST', host: 'api.streamly.app', path: '/graphql · GetUserProfile', ms: 174, device: 'iPhone'}},
  {at: 300, call: {id: 'phone-events', status: 204, method: 'POST', host: 'events.streamly.app', path: '/collect', ms: 78, device: 'iPhone'}},
];

export function Scene06() {
  const frame = useCurrentFrame();
  return (
    <>
      <Headline frame={frame} start={9} end={354}>Your iPhone. One scan.</Headline>
      <WindowFrame frame={frame} scene={6} selected="Setup">
        <Setup page="profile">
          <Panel title="iPhone & Apple TV profile" style={{maxWidth: 877}}>
            <div style={{display: 'flex', alignItems: 'start', gap: 27, padding: '17px 20px 15px', borderBottom: `1px solid ${light.line}`}}>
              <div style={{display: 'grid', justifyItems: 'center', gap: 8}}>
                <QR frame={frame} scanAt={67} />
                <div style={{fontSize: 12.5, color: light.muted}}>iPhone: scan, open in Safari</div>
              </div>
              <div style={{paddingTop: 15}}>
                <div style={{fontSize: 12, color: light.muted, marginBottom: 8}}>Apple TV: type this in Add Profile</div>
                <div style={{fontFamily: fonts.mono, fontSize: 17, fontWeight: 600}}>http://192.168.1.24:9090/tv</div>
                <div style={{display: 'flex', gap: 7, marginTop: 12}}>
                  <Button>Copy</Button>
                  <Button>Save Profile…</Button>
                </div>
              </div>
            </div>
            <SetupRow label="Include the Wi-Fi network in the profile" style={{minHeight: 47, fontSize: 13}}>
              <Toggle progress={0} />
            </SetupRow>
            <SetupRow label="Step-by-step for iPhone" style={{minHeight: 47, fontSize: 13, borderBottom: 0}}>
              <Button>Show steps</Button>
            </SetupRow>
          </Panel>
          <DeviceTraffic frame={frame} start={260} calls={iphoneCalls} style={{maxWidth: 877, marginTop: 17}} />
        </Setup>
      </WindowFrame>
      <Phone frame={frame} />
      <Subline frame={frame} start={222} end={356} y={1017}>Install the profile, trust it once, done.</Subline>
      <DovePass frame={frame} start={383} duration={36} from={[1760, 720]} through={[1548, 593]} to={[1440, 378]} width={104} opacity={.46} flip />
    </>
  );
}
