import {AbsoluteFill, useCurrentFrame} from 'remotion';
import {ease, linear, mix, smooth} from '../motion';
import {dark, fonts} from '../theme';
import {Headline, Subline} from '../ui/FilmType';
import {Button, Cursor, Field, Header, Panel, PanelRow} from '../ui/Kit';
import {Json} from '../ui/Json';
import {failedCall, Traffic} from '../ui/Traffic';
import {WindowFrame} from '../ui/Window';
import {overriddenTraffic} from './Scene08';

const endpoint = 'https://api.streamly.app/graphql';
const request = {query: '{ viewer { id name active } }'};
const command = `curl -X POST ${endpoint} -H 'Content-Type: application/json' -d '${JSON.stringify(request)}'`;
const typingStart = 40;
const typingEnd = typingStart + Math.ceil(command.length * 30 / 40);

const Composer = ({frame}: {frame: number}) => {
  const parsed = ease(frame, typingEnd, typingEnd + 11);
  const response = ease(frame, 155, 174);
  const chars = Math.min(command.length, Math.max(0, Math.floor((frame - typingStart) * 40 / 30)));
  const press = 1 - Math.min(1, Math.abs(frame - 147) / 5);
  return (
    <div style={{background: dark.background, height: '100%', display: 'flex', flexDirection: 'column'}}>
      <Header dark title="Composer" subtitle="Request and response"/>
      <div style={{
        display: 'grid', gridTemplateColumns: '79px 1fr auto', alignItems: 'center', gap: 9,
        padding: '17px 22px 16px',
      }}>
        <Field dark style={{textAlign: 'center', color: parsed > 0.5 ? dark.string : dark.muted}}>
          {parsed > 0.5 ? 'POST' : 'GET'}
        </Field>
        <Field dark style={{position: 'relative', height: 36, fontSize: 14, whiteSpace: 'nowrap', overflow: 'hidden'}}>
          <span style={{opacity: 1 - parsed}}>
            {command.slice(0, chars)}
            {frame >= typingStart && frame < typingEnd && <span style={{
              display: 'inline-block', width: 2, height: '0.9em', marginLeft: 1, verticalAlign: 'middle', background: dark.text,
            }}/>}
          </span>
          <span style={{position: 'absolute', top: 8, left: 11, opacity: parsed}}>{endpoint}</span>
        </Field>
        <Button dark filled style={{height: 36, minWidth: 77, transform: `scale(${1 - press * 0.08})`}}>Send</Button>
      </div>
      <div style={{
        display: 'grid', gridTemplateColumns: '1fr 1fr', flex: 1, gap: 16, padding: '0 22px 22px', minHeight: 0,
      }}>
        <div style={{display: 'flex', flexDirection: 'column', gap: 14}}>
          <Panel dark title="Headers">
            <PanelRow dark style={{justifyContent: 'flex-start', alignItems: 'baseline', height: 44}}>
              <span style={{opacity: parsed, fontFamily: fonts.mono, color: dark.muted}}>Content-Type</span>
              <span style={{opacity: parsed, fontFamily: fonts.mono}}>application/json</span>
            </PanelRow>
          </Panel>
          <Panel dark title="Body" style={{flex: 1}}>
            <div style={{padding: 14, opacity: parsed}}><Json dark value={request}/></div>
          </Panel>
        </div>
        <Panel dark title="Response">
          <div style={{opacity: response, transform: `translateY(${7 * (1 - response)}px)`}}>
            <PanelRow dark style={{justifyContent: 'flex-start'}}>
              <span style={{
                color: dark.ok, background: dark.okBg, padding: '4px 7px',
                borderRadius: 5, fontWeight: 600, fontFamily: fonts.mono,
              }}>200 OK</span>
            </PanelRow>
            <div style={{padding: 14}}><Json dark value={{data: {viewer: {id: 108, name: 'Sam', active: true}}}}/></div>
          </div>
        </Panel>
      </div>
      <Cursor x={mix(1002, 1308, smooth(frame, 122, 145))}
        y={mix(220, 100, smooth(frame, 122, 145))}
        opacity={ease(frame, 122, 138) * (1 - ease(frame, 151, 168))} press={press}/>
    </div>
  );
};

export const Scene09 = () => {
  const frame = useCurrentFrame();
  const changeTheme = linear(frame, 14, 34);
  const changeScreen = linear(frame, 34, 49);
  return (
    <AbsoluteFill>
      <WindowFrame frame={frame} scene={9} dark={changeTheme > 0.5} themeProgress={changeTheme} selected={changeScreen > 0.5 ? 'Composer' : 'Traffic'}>
        <Traffic frame={frame} rows={overriddenTraffic} stream={false} selected={failedCall.id} banner={1}/>
        {changeTheme > 0 && <AbsoluteFill style={{opacity: changeTheme}}>
          <Traffic frame={frame} dark rows={overriddenTraffic} stream={false} selected={failedCall.id} banner={1}/>
        </AbsoluteFill>}
        {changeScreen > 0 && <AbsoluteFill style={{opacity: changeScreen}}><Composer frame={frame}/></AbsoluteFill>}
      </WindowFrame>
      <Headline frame={frame} start={19} end={204}>A composer, built in.</Headline>
      <Subline frame={frame} start={160} end={204}>Paste a cURL. Edit. Send.</Subline>
    </AbsoluteFill>
  );
};
