import {useCurrentFrame} from 'remotion';
import {ease, fade} from '../motion';
import {light} from '../theme';
import {Television} from '../ui/Devices';
import {Headline, Subline} from '../ui/FilmType';
import {Button, Cursor, Panel} from '../ui/Kit';
import {DeviceTraffic, Setup, SetupRow, StateChip} from '../ui/Setup';
import {WindowFrame} from '../ui/Window';

const firstClick = 114;
const secondClick = 205;
const televisions = [
  {name: 'Living Room', clicked: firstClick, installed: 182},
  {name: 'Office', clicked: secondClick, installed: 264},
] as const;

const televisionCalls = [
  {at: 265, call: {id: 'apple-tv-home', status: 200, method: 'GET', host: 'api.streamly.app', path: '/v2/home', ms: 138, device: 'Apple TV'}},
  {at: 281, call: {id: 'apple-tv-art', status: 200, method: 'GET', host: 'cdn.streamly.app', path: '/posters/featured.webp', ms: 103, device: 'Apple TV'}},
  {at: 297, call: {id: 'apple-tv-events', status: 204, method: 'POST', host: 'events.streamly.app', path: '/collect', ms: 83, device: 'Apple TV'}},
];

function TVRow({name, frame, clicked, installed}: {name: string; frame: number; clicked: number; installed: number}) {
  const waiting = ease(frame, clicked, clicked + 12);
  const ready = ease(frame, installed, installed + 14);
  const pressed = ease(frame, clicked - 4, clicked) * (1 - ease(frame, clicked + 1, clicked + 9));

  return (
    <SetupRow label={`${name} · tvOS 26`} style={{height: 62}}>
      <div style={{position: 'relative', width: 113, height: 26, display: 'grid', alignItems: 'center', justifyItems: 'end'}}>
        <div style={{gridArea: '1 / 1', opacity: 1 - waiting}}><StateChip>Not installed</StateChip></div>
        <div style={{gridArea: '1 / 1', opacity: waiting * (1 - ready)}}><StateChip tone="warn">Waiting</StateChip></div>
        <div style={{gridArea: '1 / 1', opacity: ready}}><StateChip tone="ok" check>Installed</StateChip></div>
      </div>
      <div style={{width: 116, height: 26, position: 'relative', display: 'grid', placeItems: 'center'}}>
        <div style={{position: 'absolute', opacity: 1 - waiting, transform: `scale(${1 - pressed * .04})`}}>
          <Button filled style={{minWidth: 115, height: 26}}>Install Profile</Button>
        </div>
        <div style={{position: 'absolute', opacity: waiting * (1 - ready)}}>
          <Button style={{minWidth: 115, height: 26}}>Send Again</Button>
        </div>
        <div style={{position: 'absolute', opacity: ready}}>
          <Button style={{minWidth: 115, height: 26}}>Remove</Button>
        </div>
      </div>
    </SetupRow>
  );
}

export function Scene07() {
  const frame = useCurrentFrame();
  const moveToFirst = ease(frame, 70, 111);
  const moveToSecond = ease(frame, 178, 202);
  const depart = ease(frame, 217, 237);
  const press = Math.max(
    ease(frame, firstClick - 3, firstClick) * (1 - ease(frame, firstClick + 1, firstClick + 8)),
    ease(frame, secondClick - 3, secondClick) * (1 - ease(frame, secondClick + 1, secondClick + 8)),
  );

  return (
    <>
      <Headline frame={frame} start={8} end={368}>Apple TV. One click.</Headline>
      <WindowFrame frame={frame} scene={7} selected="Setup">
        <Setup page="tv">
          <div style={{position: 'relative', maxWidth: 880}}>
            <Panel title="Apple TV install">
              {televisions.map(tv => <TVRow key={tv.name} {...tv} frame={frame} />)}
              <SetupRow label="Look for paired Apple TVs again" style={{minHeight: 46, fontSize: 12.5}}>
                <Button>Refresh</Button>
              </SetupRow>
              <SetupRow label="Pair a new Apple TV (once per TV)" style={{minHeight: 46, fontSize: 12.5}}>
                <Button>Show steps</Button>
              </SetupRow>
              <div style={{fontSize: 12.5, lineHeight: 1.5, color: light.muted, background: light.chrome, padding: '12px 15px'}}>
                tvOS still asks for one confirmation: open Settings on the TV and select the Pigeon profile.
              </div>
            </Panel>
            <Cursor
              x={570 + 228 * moveToFirst + 32 * depart}
              y={214 - 151 * moveToFirst + 62 * moveToSecond + 45 * depart}
              opacity={fade(frame, 63, 220, 17)}
              press={press}
            />
          </div>
          <DeviceTraffic frame={frame} start={258} calls={televisionCalls} style={{maxWidth: 880, marginTop: 18}} />
        </Setup>
      </WindowFrame>
      <Television frame={frame} />
      <Subline frame={frame} start={259} end={368} y={1017}>No typing on the TV. No Apple Configurator.</Subline>
    </>
  );
}
