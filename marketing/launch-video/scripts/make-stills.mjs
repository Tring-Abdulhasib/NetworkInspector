import {mkdir, rm} from 'node:fs/promises';
import {resolve} from 'node:path';
import {bundle} from '@remotion/bundler';
import {openBrowser, renderStill, selectComposition} from '@remotion/renderer';

const frames = [46, 292, 520, 666, 1030, 1464, 1862, 2315, 2538, 2674];
const browserExecutable = process.env.PIGEON_CHROME ?? null;
const serveUrl = await bundle({entryPoint: resolve('src/index.ts')});

try {
  await mkdir('out/stills', {recursive: true});
  const browser = await openBrowser('chrome', {browserExecutable});
  try {
    const composition = await selectComposition({serveUrl, id: 'PigeonLaunch', puppeteerInstance: browser});
    for (const [index, frame] of frames.entries()) {
      const scene = String(index + 1).padStart(2, '0');
      const output = resolve('out/stills', `scene${scene}.png`);
      await renderStill({composition, serveUrl, frame, output, imageFormat: 'png', puppeteerInstance: browser});
      console.log(`Scene ${scene} · frame ${frame}`);
    }
  } finally {
    await browser.close({silent: true});
  }
} finally {
  await rm(serveUrl, {recursive: true, force: true});
}
