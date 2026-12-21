import { interpolate, useCurrentFrame } from 'remotion';
import { film, fonts } from '../theme';
import { Headline } from '../ui/FilmType';

const clamp = { extrapolateLeft: 'clamp', extrapolateRight: 'clamp' } as const;
const rows = Array.from({ length: 21 }, (_, index) => index);
const columns = [341, 490, 747, 968, 1129];

const ProxyWindow = ({ opacity }: { opacity: number }) => (
  <svg
    aria-hidden="true"
    width={1376}
    height={696}
    viewBox="0 0 1376 696"
    style={{ position: 'absolute', left: 272, top: 184, filter: 'blur(12px)', opacity }}
  >
    <rect x="40" y="52" width="1311" height="588" rx="10" fill="#7E8389" />
    <rect x="4" y="9" width="1269" height="653" rx="15" fill="#A0A4A9" />
    <rect x="5" y="9" width="1267" height="46" rx="11" fill="#555B63" />
    <rect x="5" y="53" width="1267" height="68" fill="#C8C9CB" />
    {[25, 65, 105, 172, 220, 277, 367, 480].map((x, index) => (
      <g key={x} fill="#565B62">
        <rect x={x} y="76" width={index > 5 ? 73 : 18} height="22" rx="3" />
        <rect x={x + 2} y="31" width={30 + (index % 3) * 10} height="6" rx="2" fill="#DBDBDA" />
      </g>
    ))}
    <rect x="11" y="125" width="314" height="526" fill="#555B62" />
    <rect x="332" y="125" width="930" height="28" fill="#4F555E" />
    <rect x="332" y="154" width="930" height="325" fill="#C0C2C3" />
    <rect x="332" y="484" width="930" height="166" fill="#595F66" />
    <rect x="336" y="516" width="474" height="125" fill="#A5A8AB" />
    <rect x="816" y="516" width="442" height="125" fill="#A5A8AB" />
    {rows.map((index) => {
      const tab = index % 6;
      const indent = tab === 0 ? 0 : tab < 3 ? 16 : 33;
      return (
        <g key={index}>
          <rect x={26 + indent} y={151 + index * 22} width={12} height={10} rx={2} fill="#ADB0B2" />
          <rect
            x={47 + indent}
            y={152 + index * 22}
            width={75 + ((index * 41) % 102)}
            height={8}
            rx={2}
            fill={tab === 0 ? '#DFE0DF' : '#B4B6B8'}
          />
          {index < 13 && (
            <>
              <rect x={334} y={160 + index * 23} width={925} height={18} fill={index % 2 ? '#8E9296' : '#CACBCD'} />
              {columns.map((x, column) => (
                <rect
                  key={x}
                  x={x}
                  y={165 + index * 23}
                  width={29 + ((index * 29 + column * 37) % 100)}
                  height={7}
                  rx={2}
                  fill="#51565C"
                />
              ))}
            </>
          )}
          {index < 5 && (
            <>
              <rect x={347} y={528 + index * 22} width={150 + ((index * 47) % 206)} height={7} rx={2} fill="#535963" />
              <rect x={836} y={528 + index * 22} width={126 + ((index * 89) % 240)} height={7} rx={2} fill="#535963" />
            </>
          )}
        </g>
      );
    })}
  </svg>
);

export const Scene02 = () => {
  const frame = useCurrentFrame();
  const proxyOpacity = interpolate(frame, [0, 25, 174, 228], [0, 0.2, 0.2, 0], clamp);
  const timerOpacity = interpolate(frame, [81, 100, 217, 236], [0, 0.76, 0.76, 0], clamp);
  const remaining = Math.round(interpolate(frame, [95, 210], [1800, 0], clamp));
  const countdown = `${Math.floor(remaining / 60)}:${String(remaining % 60).padStart(2, '0')}`;

  return (
    <>
      <ProxyWindow opacity={proxyOpacity} />
      <Headline frame={frame} start={0} end={70} y={537} size={76} width={1460}>
        Tired of restarting Charles
        <br />
        every 30 minutes?
      </Headline>
      <Headline frame={frame} start={79} end={224} y={537} size={72} width={1500}>
        Cluttered windows. Dated UI.
        <br />
        Setup that never sticks.
      </Headline>
      <div
        style={{
          position: 'absolute',
          top: 143,
          right: 174,
          color: film.ivory,
          fontFamily: fonts.mono,
          fontSize: 23,
          textAlign: 'right',
          fontVariantNumeric: 'tabular-nums',
          opacity: timerOpacity,
        }}
      >
        {countdown}
      </div>
    </>
  );
};
