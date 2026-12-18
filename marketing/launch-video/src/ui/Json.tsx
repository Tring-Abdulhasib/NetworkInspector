import {Fragment} from 'react';
import {fonts, palette} from '../theme';

export const Json = ({value, dark, size = 14}: {value: unknown; dark?: boolean; size?: number}) => {
  const p = palette(dark);
  const json = JSON.stringify(value, null, 2);
  const tokens = json.split(/("(?:[^"\\]|\\.)*"|\b(?:true|false|null)\b|-?\d+(?:\.\d+)?)/g);
  return (
    <pre style={{
      margin: 0, color: p.text, fontFamily: fonts.mono, fontSize: size,
      lineHeight: 1.65, whiteSpace: 'pre-wrap', overflowWrap: 'anywhere',
    }}>
      {tokens.map((token, i) => {
        if (i % 2 === 0) return <Fragment key={i}>{token}</Fragment>;
        const isKey = token.startsWith('"') && /^\s*:/.test(tokens[i + 1] ?? '');
        const color = isKey ? p.text : token.startsWith('"') ? p.string :
          /^[\d-]/.test(token) ? p.number : p.literal;
        return <span key={i} style={{color}}>{token}</span>;
      })}
    </pre>
  );
};
