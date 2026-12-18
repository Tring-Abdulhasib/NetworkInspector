// A tool composition, not part of the film: draws one world at one frame with the camera pinned to the whole
// window, then logs every text element's rectangle in window coordinates (via the browser console).
import React, {useLayoutEffect, useRef} from 'react';
import {AbsoluteFill} from 'remotion';
import {FIT} from './cam';
import {ComposerWorld, IphoneWorld, OvrWorld, SimWorld, TvWorld} from './Worlds';

export const Measure: React.FC<{world: string; f: number}> = ({world, f}) => {
  // Only this composition pins the camera (the film never renders Measure).
  (globalThis as {__measurePose?: unknown}).__measurePose = {x: 720, y: 450, z: 1};
  const ref = useRef<HTMLDivElement>(null);
  useLayoutEffect(() => {
    const root = ref.current;
    if (!root) return;
    const out: string[] = [];
    const w = (sx: number, sy: number) => [Math.round((sx - 960) / FIT + 720), Math.round((sy - 540) / FIT + 450)];
    root.querySelectorAll('*').forEach((el) => {
      const own = Array.from(el.childNodes)
        .filter((n) => n.nodeType === 3)
        .map((n) => n.textContent ?? '')
        .join('')
        .trim();
      const tag = (el as HTMLElement).dataset?.m;
      if (!own && !tag) return;
      const r = el.getBoundingClientRect();
      if (r.width === 0) return;
      const [x0, y0] = w(r.left, r.top);
      const [x1, y1] = w(r.right, r.bottom);
      out.push(`M|${tag ?? own.slice(0, 60)}|${x0},${y0},${x1},${y1}`);
    });
    console.log(out.join('\n'));
  }, [world, f]);
  const W = {sim: SimWorld, iph: IphoneWorld, tv: TvWorld, comp: ComposerWorld}[world];
  return (
    <AbsoluteFill ref={ref}>
      {world.startsWith('ovr') ? <OvrWorld f={f} part={world.slice(3) as 'A' | 'B' | 'C'} /> : W ? <W f={f} /> : null}
    </AbsoluteFill>
  );
};
