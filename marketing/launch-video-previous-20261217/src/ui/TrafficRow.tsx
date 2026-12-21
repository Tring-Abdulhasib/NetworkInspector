// One call in the Traffic list (CallRow in TrafficView.swift).
import React from 'react';
import {Call} from '../data';
import {fonts, tone} from '../theme';
import {Tag, usePalette} from './kit';

export const ROW_H = 30;

export const TrafficRow: React.FC<{
  call: Call;
  selected?: boolean;
  compact?: boolean;
  opacity?: number;
  y?: number;
  highlight?: number;
}> = ({call, selected, compact, opacity = 1, y = 0, highlight = 0}) => {
  const p = usePalette();
  const t = tone(p, call.status);
  return (
    <div
      style={{
        height: ROW_H,
        display: 'flex',
        alignItems: 'center',
        padding: compact ? '0 12px' : '0 18px',
        background: selected ? p.selection : highlight > 0 ? `rgba(194,65,58,${0.07 * highlight})` : 'transparent',
        opacity,
        transform: `translateY(${y}px)`,
        borderBottom: compact ? `1px solid ${p.line}` : 'none',
        boxSizing: 'border-box',
      }}
    >
      {compact ? null : (
        <span style={{width: 70, fontFamily: fonts.mono, fontSize: 11, color: p.text3, flexShrink: 0}}>{call.time}</span>
      )}
      <span style={{width: 38, fontFamily: fonts.mono, fontSize: 12, fontWeight: 600, color: t.fg, flexShrink: 0}}>{call.status}</span>
      <span style={{width: compact ? 42 : 50, fontFamily: fonts.mono, fontSize: 10.5, color: p.text2, flexShrink: 0}}>{call.method}</span>
      <span
        style={{
          flex: 1,
          minWidth: 0,
          fontFamily: fonts.mono,
          fontSize: 11.5,
          fontWeight: call.path.includes('·') ? 500 : 400,
          color: p.text,
          whiteSpace: 'nowrap',
          overflow: 'hidden',
          textOverflow: 'ellipsis',
        }}
      >
        {compact ? call.path : `${call.host}${call.path}`}
      </span>
      {call.override ? (
        <span style={{marginLeft: 8}}>
          <Tag color={p.warn} bg={p.warnBg}>
            override
          </Tag>
        </span>
      ) : null}
      {call.tag ? (
        <span style={{marginLeft: 8}}>
          <Tag>{call.tag}</Tag>
        </span>
      ) : null}
      <span
        style={{
          width: compact ? 58 : 66,
          textAlign: 'right',
          fontFamily: fonts.mono,
          fontSize: 11,
          color: call.override ? p.bad : p.text3,
          flexShrink: 0,
        }}
      >
        {call.ms}
      </span>
    </div>
  );
};
