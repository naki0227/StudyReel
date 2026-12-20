import React from 'react';

// 広告のキャラクター（仮）。線を使わず、きっちりした円と楕円だけで作る。白い体に薄い陰、色は墨・空色・録画の赤だけ。
// viewBox 600×600。足元が y=540
const INK = '#2E3A46';
const RED = '#E8463A';
const SKY = '#9EC3E2';
const SHADE = '#E6ECF2';
const SHADE_DEEP = '#D5DEE7';

export type MochiPose = {
  squash: number;    // 1 がふつう。小さいとつぶれる、大きいと伸びる
  hop: number;       // 地面からの高さ（px）
  tilt: number;      // 体の傾き（度）
  armL: number;      // 腕の角度（度。0 は体の横に下ろす。正で外へ上げる）
  armR: number;
  eyes: 'open' | 'closed' | 'happy' | 'focus';
  look: number;      // 目の向き（-1〜1）
  mouth: 'small' | 'open' | 'smile' | 'none';
};

export const MOCHI_POSES: Record<string, MochiPose> = {
  idle: { squash: 1, hop: 0, tilt: 0, armL: 8, armR: 8, eyes: 'open', look: 0, mouth: 'small' },
  focus: { squash: 0.97, hop: 0, tilt: 6, armL: -30, armR: -40, eyes: 'focus', look: 0.5, mouth: 'none' },
  stretch: { squash: 1.12, hop: 6, tilt: 0, armL: 160, armR: 160, eyes: 'closed', look: 0, mouth: 'open' },
  sleepy: { squash: 0.9, hop: 0, tilt: 14, armL: 4, armR: 4, eyes: 'closed', look: 0, mouth: 'small' },
  happy: { squash: 1.04, hop: 40, tilt: 0, armL: 120, armR: 120, eyes: 'happy', look: 0, mouth: 'smile' },
  wave: { squash: 1, hop: 0, tilt: -4, armL: 8, armR: 140, eyes: 'happy', look: 0, mouth: 'smile' },
};

const Arm: React.FC<{ side: -1 | 1; angle: number }> = ({ side, angle }) => {
  // 肩（体の横）を中心に回す。左は時計回りで外へ、右は反時計回りで外へ
  const sx = 300 + side * 150;
  const sy = 370;
  return (
    <g transform={`rotate(${-side * angle} ${sx} ${sy - 10})`}>
      {/* 薄い陰の縁を少し大きく敷いて、白い腕が背景と体から浮くようにする */}
      <ellipse cx={sx + side * 6} cy={sy + 31} rx={30} ry={48} fill={SHADE_DEEP} />
      <ellipse cx={sx + side * 4} cy={sy + 28} rx={26} ry={44} fill="white" />
    </g>
  );
};

export const Mochi: React.FC<{ pose: MochiPose; blink?: boolean; id?: string; hideDot?: boolean }> = ({ pose, blink = false, id = 'm', hideDot = false }) => {
  const eyes = blink && pose.eyes !== 'closed' ? 'closed' : pose.eyes;
  const lookX = pose.look * 10;
  // 伸び縮みは足元を中心に。体積を保つよう横は逆に
  const sx = 1 / Math.sqrt(pose.squash);
  const sy = pose.squash;
  const shadowScale = Math.max(0.55, 1 - pose.hop / 200);
  return (
    <svg viewBox="0 0 600 600" width="100%" height="100%" style={{ overflow: 'visible' }}>
      <defs>
        <clipPath id={`${id}-body`}>
          <ellipse cx={300} cy={355} rx={165} ry={175} />
        </clipPath>
      </defs>
      {/* 影（跳ぶと小さく薄く） */}
      <ellipse cx={300} cy={545} rx={140 * shadowScale} ry={18 * shadowScale} fill={SHADE_DEEP} opacity={0.9 * shadowScale} />
      <g transform={`translate(0 ${-pose.hop}) translate(300 540) rotate(${pose.tilt}) scale(${sx} ${sy}) translate(-300 -540)`}>
        {/* 足 */}
        <ellipse cx={248} cy={528} rx={42} ry={22} fill={INK} />
        <ellipse cx={352} cy={528} rx={42} ry={22} fill={INK} />
        {/* 体：白に、右下へ薄い陰 */}
        <ellipse cx={300} cy={355} rx={165} ry={175} fill={SHADE} />
        <g clipPath={`url(#${id}-body)`}>
          <ellipse cx={284} cy={336} rx={158} ry={168} fill="white" />
        </g>
        {/* 腕（体の前） */}
        <Arm side={-1} angle={pose.armL} />
        <Arm side={1} angle={pose.armR} />
        {/* 頭の録画の赤い丸と、小さな光 */}
        {!hideDot && (
          <>
            <circle cx={300} cy={168} r={26} fill={RED} />
            <circle cx={292} cy={160} r={7} fill="#F59A92" />
          </>
        )}
        {/* ほっぺ */}
        <ellipse cx={222} cy={382} rx={24} ry={13} fill={SKY} opacity={0.75} />
        <ellipse cx={378} cy={382} rx={24} ry={13} fill={SKY} opacity={0.75} />
        {/* 目 */}
        {eyes === 'open' && (
          <>
            <ellipse cx={252 + lookX} cy={338} rx={15} ry={21} fill={INK} />
            <ellipse cx={348 + lookX} cy={338} rx={15} ry={21} fill={INK} />
            <circle cx={247 + lookX} cy={330} r={5} fill="white" />
            <circle cx={343 + lookX} cy={330} r={5} fill="white" />
          </>
        )}
        {eyes === 'focus' && (
          <>
            <ellipse cx={252 + lookX} cy={344} rx={15} ry={13} fill={INK} />
            <ellipse cx={348 + lookX} cy={344} rx={15} ry={13} fill={INK} />
            <rect x={232} y={324} width={40} height={10} rx={5} fill="white" />
            <rect x={328} y={324} width={40} height={10} rx={5} fill="white" />
          </>
        )}
        {eyes === 'closed' && (
          <>
            <path d="M236 342 Q252 354 268 342" stroke={INK} strokeWidth={8} strokeLinecap="round" fill="none" />
            <path d="M332 342 Q348 354 364 342" stroke={INK} strokeWidth={8} strokeLinecap="round" fill="none" />
          </>
        )}
        {eyes === 'happy' && (
          <>
            <path d="M236 346 Q252 326 268 346" stroke={INK} strokeWidth={8} strokeLinecap="round" fill="none" />
            <path d="M332 346 Q348 326 364 346" stroke={INK} strokeWidth={8} strokeLinecap="round" fill="none" />
          </>
        )}
        {/* 口 */}
        {pose.mouth === 'small' && <ellipse cx={300} cy={378} rx={7} ry={4} fill={INK} />}
        {pose.mouth === 'open' && <ellipse cx={300} cy={384} rx={13} ry={16} fill={INK} />}
        {pose.mouth === 'smile' && <path d="M286 374 Q300 392 314 374 Z" fill={INK} />}
      </g>
    </svg>
  );
};

// 見本（文字なし）
export const MochiSheet: React.FC = () => {
  const names = ['idle', 'focus', 'stretch', 'sleepy', 'happy', 'wave'];
  return (
    <div style={{ width: '100%', height: '100%', backgroundColor: '#F3F6F9', display: 'flex', flexWrap: 'wrap', alignContent: 'center' }}>
      {names.map((name) => (
        <div key={name} style={{ width: '50%', height: 560, padding: 50, boxSizing: 'border-box' }}>
          <Mochi pose={MOCHI_POSES[name]} id={name} />
        </div>
      ))}
    </div>
  );
};
