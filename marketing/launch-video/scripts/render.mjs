import {spawnSync} from 'node:child_process';
import {mkdirSync, mkdtempSync, renameSync, rmSync} from 'node:fs';
import {join} from 'node:path';

const run = (command, args) => {
  const {error, status} = spawnSync(command, args, {stdio: 'inherit'});
  if (error) throw error;
  if (status !== 0) throw new Error(`${command} failed with exit code ${status}`);
};

mkdirSync('out', {recursive: true});
const workspace = mkdtempSync(join('out', '.render-'));
const temporaryVideo = join(workspace, 'picture.mp4');
const muxedVideo = join(workspace, 'pigeon-launch.mp4');
try {
  run('node_modules/.bin/remotion', [
    'render', 'src/index.ts', 'PigeonLaunch', temporaryVideo, '--muted',
    ...process.argv.slice(2), '--codec=h264', '--crf=18',
  ]);
  // Mux from the exact-length PCM master so AAC padding does not extend the film.
  run('ffmpeg', [
    '-hide_banner', '-loglevel', 'warning', '-i', temporaryVideo, '-i', 'out/audio/mix.wav',
    '-map', '0:v:0', '-map', '1:a:0', '-c:v', 'copy', '-c:a', 'aac',
    '-ar', '48000', '-ac', '2', '-b:a', '320k', '-t', '90',
    '-movflags', '+faststart', muxedVideo,
  ]);
  renameSync(muxedVideo, 'out/pigeon-launch.mp4');
} finally {
  rmSync(workspace, {recursive: true, force: true});
}
