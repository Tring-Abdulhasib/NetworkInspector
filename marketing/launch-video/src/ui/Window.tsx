import type {ReactNode} from 'react';
import {ease, linear, mix, smooth} from '../motion';
import {film, fonts, palette} from '../theme';

export type Screen = 'Traffic' | 'Composer' | 'Overrides' | 'Setup';
type Scene = 4 | 5 | 6 | 7 | 8 | 9;
type Pose = {x: number; y: number; scale: number};

const poses: Record<Scene, Pose> = {
  4: {x: 960, y: 531, scale: 0.91},
  5: {x: 960, y: 550, scale: 0.87},
  6: {x: 775, y: 550, scale: 0.79},
  7: {x: 775, y: 550, scale: 0.79},
  8: {x: 960, y: 550, scale: 0.87},
  9: {x: 960, y: 550, scale: 0.87},
};

const durations: Record<Scene, number> = {4: 180, 5: 420, 6: 420, 7: 390, 8: 390, 9: 218};
const previous: Record<Scene, Scene> = {4: 4, 5: 4, 6: 5, 7: 6, 8: 7, 9: 8};
const next: Record<Scene, Scene> = {4: 5, 5: 6, 6: 7, 7: 8, 8: 9, 9: 9};

const between = (from: Pose, to: Pose, progress: number): Pose => ({
  x: mix(from.x, to.x, progress), y: mix(from.y, to.y, progress),
  scale: mix(from.scale, to.scale, progress),
});

const pushed = (p: Pose) => ({...p, scale: p.scale * 1.04});

const camera = (scene: Scene, frame: number): Pose => {
  const duration = durations[scene];
  const pose = poses[scene];
  if (scene === 4) {
    if (frame < duration) {
      return {...pose, y: pose.y + 60 * (1 - ease(frame, 0, 26)), scale: mix(pose.scale, pushed(pose).scale, linear(frame, 0, duration))};
    }
  } else if (frame < 25) {
    return between(pushed(poses[previous[scene]]), pose, smooth(frame, 0, 25));
  } else if (frame < duration) {
    return {...pose, scale: mix(pose.scale, pushed(pose).scale, linear(frame, 25, duration))};
  }
  if (scene === 9) return {...pose, scale: pushed(pose).scale * (1 - 0.045 * smooth(frame, duration, duration + 15))};
  return between(pushed(pose), poses[next[scene]], smooth(frame, duration, duration + 25));
};

const screens: Screen[] = ['Traffic', 'Composer', 'Overrides', 'Setup'];
const RailMark = ({screen}: {screen: Screen | 'Appearance'}) => {
  const drawings: Record<Screen | 'Appearance', string> = {
    Traffic: 'M2 6h13m-4-3 4 3-4 3M18 14H5m4-3-4 3 4 3',
    Composer: 'M4 3h8l4 4v10H4zM11 3v5h5M7 11h6m-6 3h6',
    Overrides: 'M3 5h14M3 10h14M3 15h14M7 3v4m6 1v4m-5 1v4',
    Setup: 'M4 5h12v10H4zM7 3v4m6-4v4M7 13v4m6-4v4M2 9h4m8 0h4m-9 0h2',
    Appearance: 'M10 2.8a7.2 7.2 0 1 1 0 14.4 7.2 7.2 0 0 1 0-14.4Zm0 0v14.4',
  };
  return (
    <svg width="19" height="19" viewBox="0 0 20 20" fill="none">
      <path d={drawings[screen]} stroke="currentColor" strokeWidth="1.35" strokeLinecap="round" strokeLinejoin="round"/>
    </svg>
  );
};

export const WindowFrame = ({frame, scene, selected, dark, themeProgress, children}: {
  frame: number; scene: Scene; selected: Screen; dark?: boolean; themeProgress?: number; children: ReactNode;
}) => {
  const p = palette(dark);
  const pose = camera(scene, frame);
  const opacity = scene === 4 ? ease(frame, 0, 26) :
    linear(frame, 0, 15) * (scene === 9 ? 1 - smooth(frame, durations[9], durations[9] + 15) : 1);
  if (opacity <= 0) return null;
  return (
    <div style={{
      position: 'absolute', left: pose.x - 720, top: pose.y - 450, width: 1440, height: 900,
      transform: `scale(${pose.scale})`, opacity, boxSizing: 'border-box', overflow: 'hidden',
      borderRadius: 14, background: p.background, color: p.text, fontFamily: fonts.sans,
      boxShadow: '0 40px 120px #00000059', outline: '1px solid #F2EDE01F',
    }}>
      <div style={{
        position: 'absolute', inset: '0 0 auto 0', height: 41, background: p.chrome,
        borderBottom: `1px solid ${p.line}`, boxSizing: 'border-box', zIndex: 1,
      }}>
        {themeProgress !== undefined && <div style={{
          position: 'absolute', inset: 0,
          background: `color-mix(in srgb, ${palette(true).chrome} ${themeProgress * 100}%, ${palette().chrome})`,
        }}/>}
        <div style={{display: 'flex', gap: 8, position: 'absolute', left: 17, top: 15}}>
          {[0, 1, 2].map((i) => <span key={i} style={{width: 11, height: 11, borderRadius: '50%', background: '#E0DCD2'}}/>)}
        </div>
      </div>
      <aside style={{
        position: 'absolute', top: 41, left: 0, bottom: 0, width: 64, background: film.deepAsh,
        display: 'flex', flexDirection: 'column', alignItems: 'center', paddingTop: 11, boxSizing: 'border-box', gap: 5,
      }}>
        {screens.map((screen) => (
          <div key={screen} style={{
            position: 'relative', width: 56, height: 52, borderRadius: 7,
            display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'center',
            color: screen === selected ? film.ivory : film.railText, fontSize: 9.5, gap: 4,
            background: screen === selected ? '#F2EDE021' : 'transparent',
          }}>
            <RailMark screen={screen}/>
            {screen}
            {screen === 'Traffic' && <div style={{position: 'absolute', right: 11, top: 9, width: 5, height: 5, borderRadius: '50%', background: '#9FD4B0'}}/>}
          </div>
        ))}
        <div style={{marginTop: 'auto', marginBottom: 16, color: film.railText}}><RailMark screen="Appearance"/></div>
      </aside>
      <main style={{position: 'absolute', inset: '41px 0 0 64px', overflow: 'hidden', fontSize: 14}}>
        {children}
      </main>
    </div>
  );
};
