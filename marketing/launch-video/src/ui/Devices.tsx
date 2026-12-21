import type {CSSProperties} from 'react';
import {Img, staticFile} from 'remotion';
import {ease} from '../motion';
import {film, fonts} from '../theme';
import {Check} from './Setup';

const deviceOutline = '#F2EDE0a8';
const deviceColor = '#262D37';
const deviceGreen = '#9FD4B0';

const iconAsset = () => staticFile('icon.png');

export function Phone({frame, enter = 32, leave = 350}: {frame: number; enter?: number; leave?: number}) {
  const arrive = ease(frame, enter, enter + 26);
  const leaveProgress = ease(frame, leave, leave + 16);
  const profile = ease(frame, 102, 123) * (1 - ease(frame, 186, 204));
  const installed = ease(frame, 169, 185);
  const trust = ease(frame, 187, 209);
  const enabled = ease(frame, 238, 246);
  const trustTap = ease(frame, 231, 238) * (1 - ease(frame, 243, 253));
  const pressing = ease(frame, 159, 165) * (1 - ease(frame, 166, 174));
  const stage: CSSProperties = {position: 'absolute', inset: '62px 19px 49px', display: 'grid', alignContent: 'center', justifyItems: 'center', textAlign: 'center'};

  return (
    <div style={{
      position: 'absolute', top: 267, left: 1440, width: 258, height: 526, border: `1.5px solid ${deviceOutline}`, borderRadius: 36,
      background: deviceColor, color: film.ivory, fontFamily: fonts.sans,
      opacity: arrive * (1 - leaveProgress), transform: `translateX(${(1 - arrive) * 72}px)`,
    }}>
      <div style={{position: 'absolute', inset: 10, border: '1px solid #F2EDE026', borderRadius: 28}} />
      <div style={{position: 'absolute', top: 25, left: '50%', transform: 'translateX(-50%)', height: 2, width: 28, background: '#F2EDE047', borderRadius: 2}} />
      <div style={{position: 'absolute', bottom: 26, left: '50%', transform: 'translateX(-50%)', height: 2, width: 57, background: '#F2EDE04d', borderRadius: 2}} />
      <div style={{...stage, opacity: profile, transform: `translateY(${(1 - profile) * 9}px)`}}>
        <Img src={iconAsset()} width={94} height={94} style={{display: 'block', marginBottom: 8}} />
        <div style={{fontSize: 24, fontWeight: 550}}>Pigeon profile</div>
        <div style={{marginTop: 23, position: 'relative', width: 110, height: 38, display: 'grid', placeItems: 'center'}}>
          <span style={{
            position: 'absolute', inset: 0, display: 'grid', placeItems: 'center', borderRadius: 6, border: '1px solid #F2EDE055',
            background: `rgba(242,237,224,${.065 + pressing * .13})`, fontSize: 15, opacity: 1 - installed,
          }}>Install</span>
          <span style={{opacity: installed, display: 'grid', placeItems: 'center', width: 38, height: 38, border: '1px solid #9FD4B066', borderRadius: '50%'}}><Check size={24} color={deviceGreen} /></span>
        </div>
      </div>
      <div style={{...stage, opacity: trust, transform: `translateY(${(1 - trust) * 10}px)`}}>
        <div style={{fontSize: 21, fontWeight: 550, lineHeight: 1.2, maxWidth: 180}}>Certificate Trust Settings</div>
        <div style={{width: '100%', marginTop: 24, borderTop: '1px solid #F2EDE030', borderBottom: '1px solid #F2EDE030'}}>
          <div style={{display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: 9, padding: '14px 9px', fontSize: 14, whiteSpace: 'nowrap'}}>
            Pigeon Root CA
            <span style={{borderRadius: 16, width: 35, height: 19, position: 'relative', background: `rgba(159,212,176,${enabled * .45})`, boxShadow: 'inset 0 0 0 1px #F2EDE050'}}>
              <span style={{position: 'absolute', left: 3 + enabled * 16, top: 3, background: film.ivory, borderRadius: '50%', width: 13, height: 13}} />
              <span style={{position: 'absolute', top: 9, left: 13, width: 16, height: 16, borderRadius: '50%', border: '1px solid #F2EDE0b0', background: '#F2EDE01d', opacity: trustTap, transform: `translateY(${(1 - trustTap) * 6}px)`}} />
            </span>
          </div>
        </div>
      </div>
    </div>
  );
}

export function Television({frame}: {frame: number}) {
  const arrive = ease(frame, 34, 60);
  const leave = ease(frame, 365, 383);
  const icon = ease(frame, 127, 149) * (1 - ease(frame, 288, 309));
  const idleCheck = ease(frame, 286, 307);
  return (
    <div style={{position: 'absolute', left: 1405, top: 419, width: 390, height: 242, opacity: arrive * (1 - leave), transform: `translateX(${(1 - arrive) * 40}px)`}}>
      <div style={{
        position: 'absolute', left: 0, top: 0, width: '100%', aspectRatio: '16 / 9', background: deviceColor,
        border: `1.5px solid ${deviceOutline}`, borderRadius: 11, display: 'grid', placeItems: 'center', boxSizing: 'border-box',
      }}>
        <div style={{position: 'absolute', inset: 8, border: '1px solid #F2EDE027', borderRadius: 5}} />
        <Img src={iconAsset()} width={116} height={116} style={{opacity: icon, transform: `scale(${.98 + icon * .02})`}} />
        <div style={{position: 'absolute', display: 'grid', placeItems: 'center', opacity: idleCheck}}><Check size={35} color={deviceGreen} /></div>
      </div>
      <div style={{position: 'absolute', width: 1, height: 24, top: 219, left: '50%', background: deviceOutline}} />
      <div style={{position: 'absolute', width: 101, height: 1, top: 242, left: '50%', transform: 'translateX(-50%)', background: deviceOutline}} />
    </div>
  );
}
