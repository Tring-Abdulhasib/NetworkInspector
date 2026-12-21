import {loadFont as sourceSerif} from '@remotion/google-fonts/SourceSerif4';
import {loadFont as inter} from '@remotion/google-fonts/Inter';
import {loadFont as jetBrains} from '@remotion/google-fonts/JetBrainsMono';

export const fonts = {
  serif: sourceSerif('normal', {weights: ['400', '500'], subsets: ['latin']}).fontFamily,
  sans: inter('normal', {weights: ['400', '500', '600', '700'], subsets: ['latin']}).fontFamily,
  mono: jetBrains('normal', {weights: ['400', '600'], subsets: ['latin']}).fontFamily,
};

export const film = {
  deepAsh: '#2B3340',
  darkAsh: '#20262F',
  darkest: '#181D24',
  ash: '#4D5969',
  ink: '#333B47',
  ivory: '#F2EDE0',
  muted: '#D4CFC2',
  railText: '#B9B4A8',
};

export const light = {
  background: '#FFFFFF', chrome: '#FAF8F2', card: '#F7F4EC',
  line: '#E7E2D6', border: '#CFC9BB', text: film.deepAsh, muted: '#566171', field: '#FAF8F2',
  ok: '#2F7D55', warn: '#A86412', bad: '#C2413A', info: '#3767A6',
  okBg: '#E6F2EA', warnBg: '#FAF0DC', badBg: '#FBE9E6', infoBg: '#E6EEF8',
  string: '#2F7D55', number: '#3767A6', literal: '#795292',
};

export const dark: typeof light = {
  background: '#20262F', chrome: '#292F39', card: '#2B3340',
  line: '#3B4552', border: '#4D5969', text: film.ivory, muted: '#C0BBC0', field: film.ink,
  ok: '#9FD4B0', warn: '#DFC38B', bad: '#EF9B95', info: '#9DBFEA',
  okBg: '#2B4138', warnBg: '#42382C', badBg: '#493233', infoBg: '#2D4056',
  string: '#9FD4B0', number: '#9DBFEA', literal: '#C9A8E6',
};

export const palette = (isDark = false) => isDark ? dark : light;
export const tone = (status: number, isDark = false) => {
  const p = palette(isDark);
  if (status >= 500) return {color: p.bad, background: p.badBg};
  if (status >= 400) return {color: p.warn, background: p.warnBg};
  if (status >= 300) return {color: p.info, background: p.infoBg};
  return {color: p.ok, background: p.okBg};
};
