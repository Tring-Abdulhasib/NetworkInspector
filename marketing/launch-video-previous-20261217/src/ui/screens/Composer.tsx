// The Composer: request tabs, the address line, then the request on the left and the response on the right.
import React from 'react';
import {curlText, requestBody, responseBody} from '../../data';
import {fonts} from '../../theme';
import {IconEllipsis, IconPaperplane} from '../Icons';
import {Button, Code, Segmented, Spinner, usePalette} from '../kit';

const TABS_H = 46;
const LINE_H = 56;
/** Where Send sits, in window coordinates (rail included). */
export const SEND_BUTTON = {x: 1440 - 18 - 32 - 8 - 35, y: TABS_H + 12 + 16};

export const ComposerScreen: React.FC<{
  frame: number;
  typed: number;
  filled: number;
  sendPressed: number;
  response: 'none' | 'sending' | 'done';
  responseT: number;
  /** A fixed width for the address field (default: it fills the line). Long text scrolls to keep its end in view. */
  fieldWidth?: number;
}> = ({frame, typed, filled, sendPressed, response, responseT, fieldWidth}) => {
  const p = usePalette();
  const isFilled = filled >= 0.5;
  const fieldText = isFilled ? 'https://api.streamly.app/graphql' : curlText.slice(0, Math.max(0, Math.floor(typed)));
  const typing = !isFilled && typed > 0;
  const method = isFilled ? 'POST' : 'GET';
  const fade = isFilled ? (filled - 0.5) * 2 : 1 - filled * 2;
  return (
    <div style={{position: 'absolute', inset: 0, background: p.bg}}>
      {/* Tabs. */}
      <div style={{height: TABS_H, display: 'flex', alignItems: 'flex-end', padding: '8px 18px 0', gap: 4, boxSizing: 'border-box'}}>
        <div
          style={{
            height: 30,
            padding: '0 12px',
            display: 'flex',
            alignItems: 'center',
            gap: 8,
            borderRadius: '7px 7px 0 0',
            background: p.card2,
            border: `1px solid ${p.line}`,
            borderBottom: 'none',
            fontFamily: fonts.sans,
            fontSize: 12,
            color: p.text,
          }}
        >
          <span style={{fontFamily: fonts.mono, fontSize: 10.5, color: p.text2}}>{method}</span>
          <span>{isFilled ? 'graphql' : 'New request'}</span>
          <span style={{color: p.text3, fontSize: 11}}>×</span>
        </div>
        <div style={{width: 28, height: 30, display: 'flex', alignItems: 'center', justifyContent: 'center', color: p.text2, fontSize: 13}}>+</div>
        <div style={{flex: 1}} />
        <div style={{paddingBottom: 4}}>
          <Button>Paste cURL…</Button>
        </div>
      </div>
      {/* The address line. */}
      <div
        style={{
          height: LINE_H,
          display: 'flex',
          alignItems: 'center',
          gap: 8,
          padding: '0 18px',
          borderTop: `1px solid ${p.line}`,
          borderBottom: `1px solid ${p.line}`,
          boxSizing: 'border-box',
        }}
      >
        <div
          style={{
            height: 32,
            width: 74,
            boxSizing: 'border-box',
            display: 'flex',
            alignItems: 'center',
            justifyContent: 'center',
            border: `1px solid ${p.line2}`,
            borderRadius: 6,
            fontFamily: fonts.mono,
            fontSize: 12,
            color: p.text,
          }}
        >
          {method} ▾
        </div>
        <div
          style={{
            flex: fieldWidth ? 'none' : 1,
            width: fieldWidth,
            height: 32,
            boxSizing: 'border-box',
            display: 'flex',
            alignItems: 'center',
            padding: '0 10px',
            background: p.bg,
            border: `1px solid ${typing ? p.accent : p.line2}`,
            boxShadow: typing ? `0 0 0 1px ${p.accent}` : 'none',
            borderRadius: 6,
            fontFamily: fonts.mono,
            fontSize: 12.5,
            whiteSpace: 'nowrap',
            overflow: 'hidden',
          }}
        >
          {fieldText.length === 0 ? (
            <span style={{color: p.text3}}>https://api.example.com/v1/items, or paste a cURL command</span>
          ) : (
            <span
              style={{
                color: p.text,
                opacity: isFilled ? fade : 1,
                flex: 'none',
                transform: fieldWidth ? `translateX(${-Math.max(0, fieldText.length * 7.5 + 4 - (fieldWidth - 20))}px)` : undefined,
              }}
            >
              {fieldText}
            </span>
          )}
          {typing ? (
            <span
              style={{
                display: 'inline-block',
                flex: 'none',
                width: 1.5,
                height: 16,
                background: p.text,
                marginLeft: 1,
                transform: fieldWidth ? `translateX(${-Math.max(0, fieldText.length * 7.5 + 4 - (fieldWidth - 20))}px)` : undefined,
              }}
            />
          ) : null}
        </div>
        <Button prominent height={32} width={70} pressed={sendPressed}>
          Send
        </Button>
        <div
          style={{
            width: 32,
            height: 32,
            boxSizing: 'border-box',
            border: `1px solid ${p.line2}`,
            borderRadius: 6,
            display: 'flex',
            alignItems: 'center',
            justifyContent: 'center',
          }}
        >
          <IconEllipsis size={16} color={p.text2} />
        </div>
        {fieldWidth ? <div style={{flex: 1}} /> : null}
      </div>
      {/* Request on the left, response on the right. */}
      <div style={{position: 'absolute', top: TABS_H + LINE_H, left: 0, width: 688, bottom: 0, padding: '12px 18px', boxSizing: 'border-box'}}>
        <div style={{display: 'flex', alignItems: 'center', gap: 8}}>
          <Segmented items={isFilled ? ['Params', 'Headers (1)', 'Body •'] : ['Params', 'Headers', 'Body']} selected={isFilled ? 2 : 0} />
          <div style={{flex: 1}} />
          {isFilled ? (
            <>
              <span style={{fontFamily: fonts.sans, fontSize: 11.5, color: p.text2, opacity: fade}}>Content-Type: JSON ▾</span>
              <span style={{fontFamily: fonts.sans, fontSize: 11.5, color: p.accent, opacity: fade, marginLeft: 8}}>Format JSON</span>
            </>
          ) : null}
        </div>
        <div
          style={{
            marginTop: 10,
            border: `1px solid ${p.line}`,
            borderRadius: 8,
            padding: '12px 14px',
            minHeight: 160,
            background: p.card,
          }}
        >
          {isFilled ? (
            <div style={{opacity: fade}}>
              <Code text={requestBody} fontSize={12.5} />
            </div>
          ) : (
            <div style={{display: 'flex', flexDirection: 'column', gap: 8, opacity: fade}}>
              {[
                ['Parameter', 'Value'],
                ['', ''],
              ].map(([a, b], i) => (
                <div key={i} style={{display: 'flex', gap: 10, fontFamily: fonts.mono, fontSize: 12, color: p.text3}}>
                  <span style={{width: 200}}>{a}</span>
                  <span>{b}</span>
                </div>
              ))}
            </div>
          )}
        </div>
        {isFilled ? (
          <div style={{marginTop: 12, opacity: fade, display: 'flex', gap: 10, fontFamily: fonts.mono, fontSize: 12}}>
            <span style={{color: p.text2}}>Content-Type</span>
            <span style={{color: p.text}}>application/json</span>
          </div>
        ) : null}
      </div>
      <div style={{position: 'absolute', top: TABS_H + LINE_H, bottom: 0, left: 688, width: 1, background: p.line}} />
      <div style={{position: 'absolute', top: TABS_H + LINE_H, left: 689, right: 0, bottom: 0, padding: '12px 18px', boxSizing: 'border-box'}}>
        {response === 'none' ? (
          <div style={{position: 'absolute', inset: 0, display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'center', gap: 8}}>
            <IconPaperplane size={30} color={p.text3} weight={1.3} />
            <span style={{fontFamily: fonts.sans, fontSize: 15, fontWeight: 600, color: p.text}}>No response yet</span>
            <span style={{fontFamily: fonts.sans, fontSize: 12, color: p.text2}}>
              Press Send (⌘↩). Requests go straight to the server, not through the proxy.
            </span>
          </div>
        ) : response === 'sending' ? (
          <div style={{position: 'absolute', inset: 0, display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'center', gap: 8}}>
            <Spinner frame={frame} size={18} />
            <span style={{fontFamily: fonts.sans, fontSize: 12, color: p.text2}}>Sending…</span>
          </div>
        ) : (
          <div style={{opacity: responseT, transform: `translateY(${(1 - responseT) * 8}px)`}}>
            <div style={{display: 'flex', alignItems: 'center', gap: 8, height: 22}}>
              <span
                style={{
                  fontFamily: fonts.mono,
                  fontSize: 12,
                  fontWeight: 700,
                  color: p.ok,
                  background: p.okBg,
                  padding: '2px 8px',
                  borderRadius: 5,
                }}
              >
                200 OK
              </span>
              <span style={{fontFamily: fonts.sans, fontSize: 12, color: p.text2}}>184 ms · 212 bytes · api.streamly.app</span>
              <div style={{flex: 1}} />
              <Segmented items={['Body', 'Headers (6)']} selected={0} />
              <span style={{fontFamily: fonts.sans, fontSize: 12, color: p.accent, marginLeft: 6}}>Copy Body</span>
            </div>
            <div style={{marginTop: 10, border: `1px solid ${p.line}`, borderRadius: 8, padding: '12px 14px', background: p.card}}>
              <Code text={responseBody} fontSize={12.5} />
            </div>
          </div>
        )}
      </div>
    </div>
  );
};
