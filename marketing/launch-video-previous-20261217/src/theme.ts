// Pigeon's colours, copied from NetworkInspector/Theme.swift, and the film's fonts.
import {loadFont as loadSerif} from '@remotion/google-fonts/SourceSerif4';
import {loadFont as loadInter} from '@remotion/google-fonts/Inter';
import {loadFont as loadMono} from '@remotion/google-fonts/JetBrainsMono';

const serif = loadSerif('normal', {weights: ['400', '500'], subsets: ['latin']});
const inter = loadInter('normal', {weights: ['400', '500', '600', '700'], subsets: ['latin']});
const mono = loadMono('normal', {weights: ['400', '500', '600', '700'], subsets: ['latin']});

export const fonts = {
  serif: serif.fontFamily,
  sans: inter.fontFamily,
  mono: mono.fontFamily,
};

/** Film-level colours (the dark ash stage the app floats on). */
export const film = {
  deepAsh: '#2B3340',
  darkerAsh: '#20262F',
  darkest: '#181D24',
  ash: '#4D5969',
  ink: '#333B47',
  ivory: '#F2EDE0',
  ivoryShade: '#D4CFC2',
  railText: '#B9B4A8',
};

export type Palette = {
  dark: boolean;
  bg: string;
  chrome: string;
  rail: string;
  card: string;
  card2: string;
  field: string;
  line: string;
  line2: string;
  text: string;
  text2: string;
  text3: string;
  accent: string;
  primary: string;
  onPrimary: string;
  ok: string;
  warn: string;
  bad: string;
  info: string;
  okBg: string;
  warnBg: string;
  badBg: string;
  infoBg: string;
  selection: string;
  string: string;
  number: string;
  literal: string;
  spark: string;
  railText: string;
  railOn: string;
  railOnBg: string;
  windowEdge: string;
  dot: string;
};

export const light: Palette = {
  dark: false,
  bg: '#FFFFFF',
  chrome: '#FAF8F2',
  rail: '#2B3340',
  card: '#FFFFFF',
  card2: '#F7F4EC',
  field: '#F2EDE0',
  line: '#E7E2D6',
  line2: '#CFC9BB',
  text: '#2B3340',
  text2: '#5B6573',
  text3: '#7A828D',
  accent: '#4D5969',
  primary: '#2B3340',
  onPrimary: '#F7F3E8',
  ok: '#2F7D55',
  warn: '#A86412',
  bad: '#C2413A',
  info: '#3767A6',
  okBg: '#E6F2EA',
  warnBg: '#FAF0DC',
  badBg: '#FBE9E6',
  infoBg: '#E6EEF8',
  selection: '#F2EDE0',
  string: '#2F7D55',
  number: '#3767A6',
  literal: '#8A4FB8',
  spark: '#4D5969',
  railText: '#B9B4A8',
  railOn: '#F2EDE0',
  railOnBg: 'rgba(242,237,224,0.13)',
  windowEdge: 'rgba(24,29,36,0.10)',
  dot: '#E0DCD2',
};

export const dark: Palette = {
  dark: true,
  bg: '#20262F',
  chrome: '#262D37',
  rail: '#181D24',
  card: '#2B3340',
  card2: '#282F3A',
  field: '#333B47',
  line: '#363E4A',
  line2: '#4D5969',
  text: '#F2EDE0',
  text2: '#C4BFB3',
  text3: '#959AA0',
  accent: '#F2EDE0',
  primary: '#F2EDE0',
  onPrimary: '#2B3340',
  ok: '#7FC69A',
  warn: '#E8B865',
  bad: '#EE8A80',
  info: '#8FB5E6',
  okBg: '#243A31',
  warnBg: '#3B3426',
  badBg: '#3E2A2C',
  infoBg: '#26344A',
  selection: '#3A4352',
  string: '#9FD4B0',
  number: '#9DBFEA',
  literal: '#C9A8E6',
  spark: '#D4CFC2',
  railText: '#B9B4A8',
  railOn: '#F2EDE0',
  railOnBg: 'rgba(242,237,224,0.13)',
  windowEdge: 'rgba(242,237,224,0.10)',
  dot: '#5A6372',
};

/** The text colour and soft background for an HTTP status, as Theme.tone(status:). */
export const tone = (p: Palette, status: number) => {
  if (status >= 500) return {fg: p.bad, bg: p.badBg};
  if (status >= 400) return {fg: p.warn, bg: p.warnBg};
  if (status >= 300) return {fg: p.info, bg: p.infoBg};
  return {fg: p.ok, bg: p.okBg};
};
