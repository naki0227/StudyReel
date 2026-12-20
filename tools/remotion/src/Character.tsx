import React from 'react';
import { useAdFonts } from './adFonts';

// 広告のキャラクター（仮の名前：リル）。白くて丸い体、頭に録画の赤い丸（アプリの録画ボタンと同じ赤）、ほっぺは空色。
// 体・腕・目・口・持ち物を数で決めるので、ばねで滑らかに動かせる。viewBox は 1000×1000（机の手前まで）
export const RED = '#E8463A';
export const INK = '#2E3A46';
const SKY = '#9EC3E2';
const WOOD = '#EADCC6';

export type Eyes = 'open' | 'closed' | 'happy' | 'look';
export type Item = 'pen' | 'snack' | 'none';

export type Pose = {
  lean: number;      // 体の傾き（度）
  squash: number;    // 縦の伸び縮み（1 がふつう。0.9 でつぶれる、1.1 で伸びる）
  bodyY: number;     // 体の上下（px）
  armL: number;      // 左腕の角度（度。0 は下、90 は横、180 は上）
  armR: number;
  eyes: Eyes;
  mouth: 'smile' | 'o' | 'flat' | 'chew';
  item: Item;
  zzz: boolean;
  lookX: number;     // 目の向き（-1〜1）
};

export const POSES: Record<'write' | 'stretch' | 'think' | 'snack' | 'doze' | 'proud', Pose> = {
  write: { lean: 6, squash: 1, bodyY: 0, armL: -25, armR: -40, eyes: 'look', mouth: 'flat', item: 'pen', zzz: false, lookX: 0.4 },
  stretch: { lean: -4, squash: 1.12, bodyY: -30, armL: 170, armR: 170, eyes: 'closed', mouth: 'o', item: 'none', zzz: false, lookX: 0 },
  think: { lean: 0, squash: 0.94, bodyY: 14, armL: 150, armR: 150, eyes: 'closed', mouth: 'flat', item: 'none', zzz: false, lookX: 0 },
  snack: { lean: -3, squash: 1, bodyY: 0, armL: -20, armR: -135, eyes: 'happy', mouth: 'chew', item: 'snack', zzz: false, lookX: 0 },
  doze: { lean: 18, squash: 0.9, bodyY: 40, armL: -50, armR: -50, eyes: 'closed', mouth: 'flat', item: 'none', zzz: true, lookX: 0 },
  proud: { lean: 0, squash: 1.04, bodyY: -10, armL: 120, armR: -30, eyes: 'happy', mouth: 'smile', item: 'none', zzz: false, lookX: 0 },
};

// 2つのポーズのあいだ（数のところだけ混ぜる。目や持ち物は半分を過ぎたら切り替える）
export const blendPose = (a: Pose, b: Pose, t: number): Pose => {
  const m = (x: number, y: number) => x + (y - x) * t;
  const pick = <T,>(x: T, y: T) => (t < 0.5 ? x : y);
  return {
    lean: m(a.lean, b.lean),
    squash: m(a.squash, b.squash),
    bodyY: m(a.bodyY, b.bodyY),
    armL: m(a.armL, b.armL),
    armR: m(a.armR, b.armR),
    eyes: pick(a.eyes, b.eyes),
    mouth: pick(a.mouth, b.mouth),
    item: pick(a.item, b.item),
    zzz: pick(a.zzz, b.zzz),
    lookX: m(a.lookX, b.lookX),
  };
};

const Arm: React.FC<{ side: 'L' | 'R'; angle: number; item?: Item }> = ({ side, angle, item }) => {
  // 肩は体の縁の少し外。角度は正で外・上へ、負で内側（体の前）へ
  const sx = side === 'L' ? 245 : 755;
  const sy = 640;
  const deg = side === 'L' ? angle : -angle;
  return (
    <g transform={`rotate(${deg} ${sx} ${sy})`}>
      <rect x={sx - 34} y={sy - 10} width={68} height={170} rx={34} fill="white" stroke={INK} strokeWidth={14} />
      {item === 'pen' && <rect x={sx - 8} y={sy + 130} width={16} height={110} rx={6} fill={INK} transform={`rotate(${side === 'L' ? -25 : 25} ${sx} ${sy + 150})`} />}
      {item === 'snack' && (
        <g transform={`translate(${sx} ${sy + 175})`}>
          <circle r={46} fill="#E9B872" stroke={INK} strokeWidth={10} />
          <circle cx={-14} cy={-8} r={6} fill="#8A5A2B" />
          <circle cx={12} cy={10} r={6} fill="#8A5A2B" />
        </g>
      )}
    </g>
  );
};

export const Character: React.FC<{ pose: Pose; mosaic?: number; blink?: boolean; showDesk?: boolean; time?: number }> = ({ pose, mosaic = 0, blink = false, showDesk = true, time = 0 }) => {
  const eyes = blink && pose.eyes !== 'closed' ? 'closed' : pose.eyes;
  const eyeY = 540;
  const look = pose.lookX * 14;
  return (
    <svg viewBox="0 0 1000 1000" width="100%" height="100%" style={{ overflow: 'visible' }}>
      {/* 体（腕より後ろに描く腕もあるので、腕→体→顔の順） */}
      <g transform={`translate(0 ${pose.bodyY}) rotate(${pose.lean} 500 820) translate(500 820) scale(${1 / Math.sqrt(pose.squash)} ${pose.squash}) translate(-500 -820)`}>
        <path d="M500 300 C 690 300 780 440 780 600 C 780 760 670 830 500 830 C 330 830 220 760 220 600 C 220 440 310 300 500 300 Z" fill="white" stroke={INK} strokeWidth={14} />
        {/* 頭の赤い丸（録画のしるし） */}
        <circle cx={655} cy={338} r={36} fill={RED} stroke={INK} strokeWidth={10} />
        {/* ほっぺ */}
        <ellipse cx={360} cy={618} rx={38} ry={22} fill={SKY} opacity={0.8} />
        <ellipse cx={640} cy={618} rx={38} ry={22} fill={SKY} opacity={0.8} />
        {/* 目 */}
        {eyes === 'open' || eyes === 'look' ? (
          <>
            <ellipse cx={420 + look} cy={eyeY} rx={22} ry={30} fill={INK} />
            <ellipse cx={580 + look} cy={eyeY} rx={22} ry={30} fill={INK} />
            <circle cx={428 + look} cy={eyeY - 10} r={7} fill="white" />
            <circle cx={588 + look} cy={eyeY - 10} r={7} fill="white" />
          </>
        ) : eyes === 'happy' ? (
          <>
            <path d={`M392 ${eyeY + 12} Q420 ${eyeY - 22} 448 ${eyeY + 12}`} stroke={INK} strokeWidth={14} fill="none" strokeLinecap="round" />
            <path d={`M552 ${eyeY + 12} Q580 ${eyeY - 22} 608 ${eyeY + 12}`} stroke={INK} strokeWidth={14} fill="none" strokeLinecap="round" />
          </>
        ) : (
          <>
            <path d={`M394 ${eyeY} Q420 ${eyeY + 20} 446 ${eyeY}`} stroke={INK} strokeWidth={14} fill="none" strokeLinecap="round" />
            <path d={`M554 ${eyeY} Q580 ${eyeY + 20} 606 ${eyeY}`} stroke={INK} strokeWidth={14} fill="none" strokeLinecap="round" />
          </>
        )}
        {/* 口 */}
        {pose.mouth === 'smile' && <path d="M470 612 Q500 642 530 612" stroke={INK} strokeWidth={12} fill="none" strokeLinecap="round" />}
        {pose.mouth === 'o' && <ellipse cx={500} cy={628} rx={18} ry={22} fill={INK} />}
        {pose.mouth === 'flat' && <path d="M482 622 L518 622" stroke={INK} strokeWidth={12} strokeLinecap="round" />}
        {pose.mouth === 'chew' && <path d={`M476 ${616 + Math.sin(time / 3) * 6} Q500 ${636 - Math.sin(time / 3) * 6} 524 ${616 + Math.sin(time / 3) * 6}`} stroke={INK} strokeWidth={12} fill="none" strokeLinecap="round" />}
        <Arm side="L" angle={pose.armL} />
        <Arm side="R" angle={pose.armR} item={pose.item} />
        {/* 顔のモザイク（0〜1 で出てくる）。ブロックが弾んで乗る */}
        {mosaic > 0 && (
          <g transform={`translate(500 580) scale(${mosaic}) translate(-500 -580)`}>
            {Array.from({ length: 16 }, (_, i) => {
              const cx = i % 4;
              const cy = Math.floor(i / 4);
              const shades = ['#C9D3DC', '#B7C3CE', '#DCE3EA', '#A9B6C2', '#E6ECF1'];
              return <rect key={i} x={370 + cx * 65} y={470 + cy * 55} width={65} height={55} fill={shades[(i * 7) % 5]} />;
            })}
          </g>
        )}
      </g>
      {pose.zzz && (
        <g fill={INK} fontFamily="Anton, sans-serif">
          <text x={760} y={330 - (time % 60)} fontSize={70} opacity={0.8 - (time % 60) / 90}>z</text>
          <text x={820} y={250 - (time % 60)} fontSize={90} opacity={0.8 - (time % 60) / 90}>Z</text>
        </g>
      )}
      {/* 机とノート */}
      {showDesk && (
        <>
          <rect x={-200} y={800} width={1400} height={260} fill={WOOD} />
          <rect x={-200} y={800} width={1400} height={16} fill="#DCCBB1" />
          <g transform="rotate(-4 500 860)">
            <rect x={330} y={810} width={340} height={120} rx={8} fill="white" stroke={INK} strokeWidth={8} />
            {[0, 1, 2].map((i) => <line key={i} x1={360} x2={640} y1={845 + i * 28} y2={845 + i * 28} stroke="#C9D3DC" strokeWidth={6} />)}
          </g>
        </>
      )}
    </svg>
  );
};

// ポーズの見本（デザインの確認用）
export const CharacterSheet: React.FC = () => {
  useAdFonts();
  const names: (keyof typeof POSES)[] = ['write', 'stretch', 'think', 'snack', 'doze', 'proud'];
  const labels: Record<string, string> = { write: '書く', stretch: '伸び', think: '考える', snack: 'おやつ', doze: '寝落ち', proud: 'ドヤ' };
  return (
    <div style={{ width: '100%', height: '100%', backgroundColor: '#F3F6F9', display: 'flex', flexWrap: 'wrap', padding: 40, boxSizing: 'border-box' }}>
      {names.map((name) => (
        <div key={name} style={{ width: '50%', height: '25%', position: 'relative' }}>
          <div style={{ position: 'absolute', inset: 20 }}>
            <Character pose={POSES[name]} time={20} />
          </div>
          <div style={{ position: 'absolute', left: 30, top: 10, fontFamily: '"Noto Sans JP", sans-serif', fontWeight: 900, fontSize: 40, color: INK }}>{labels[name]}</div>
        </div>
      ))}
      <div style={{ width: '50%', height: '25%', position: 'relative' }}>
        <div style={{ position: 'absolute', inset: 20 }}>
          <Character pose={{ ...POSES.write, eyes: 'open', lookX: 0 }} mosaic={1} time={20} />
        </div>
        <div style={{ position: 'absolute', left: 30, top: 10, fontFamily: '"Noto Sans JP", sans-serif', fontWeight: 900, fontSize: 40, color: INK }}>モザイク</div>
      </div>
    </div>
  );
};
