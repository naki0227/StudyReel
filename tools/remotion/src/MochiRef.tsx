import React from 'react';
import { Mochi, MOCHI_POSES } from './Mochi';

// 3D モデルを作るための見本（Tripo などに渡す）。正面・斜め・横・後ろを、白い背景に1体ずつ。文字なし
const INK = '#2E3A46';
const RED = '#E8463A';
const SKY = '#9EC3E2';
const SHADE = '#E6ECF2';
const SHADE_DEEP = '#D5DEE7';

export type RefView = 'front' | 'three-quarter' | 'side' | 'back';

// 正面以外は、正面の形（体 rx165・ry175、頭の赤い丸、足、腕）に合わせて描く
const Body: React.FC<{ id: string }> = ({ id }) => (
  <>
    <defs>
      <clipPath id={`${id}-clip`}>
        <ellipse cx={300} cy={355} rx={165} ry={175} />
      </clipPath>
    </defs>
    <ellipse cx={300} cy={355} rx={165} ry={175} fill={SHADE} />
    <g clipPath={`url(#${id}-clip)`}>
      <ellipse cx={284} cy={336} rx={158} ry={168} fill="white" />
    </g>
  </>
);

const Shadow = () => <ellipse cx={300} cy={545} rx={140} ry={18} fill={SHADE_DEEP} opacity={0.9} />;

const ThreeQuarter: React.FC = () => (
  <svg viewBox="0 0 600 600" width="100%" height="100%">
    <Shadow />
    <ellipse cx={226} cy={528} rx={40} ry={22} fill={INK} />
    <ellipse cx={336} cy={530} rx={44} ry={22} fill={INK} />
    {/* 奥の腕（少し見える） */}
    <ellipse cx={142} cy={398} rx={22} ry={40} fill={SHADE_DEEP} />
    <Body id="tq" />
    <circle cx={330} cy={186} r={26} fill={RED} />
    <circle cx={322} cy={178} r={7} fill="#F59A92" />
    {/* 顔は右に寄る。奥の目は少し細く */}
    <ellipse cx={284} cy={340} rx={12} ry={20} fill={INK} />
    <ellipse cx={372} cy={338} rx={15} ry={21} fill={INK} />
    <circle cx={280} cy={332} r={4} fill="white" />
    <circle cx={367} cy={330} r={5} fill="white" />
    <ellipse cx={258} cy={382} rx={18} ry={12} fill={SKY} opacity={0.75} />
    <ellipse cx={404} cy={382} rx={22} ry={13} fill={SKY} opacity={0.75} />
    <ellipse cx={330} cy={378} rx={7} ry={4} fill={INK} />
    {/* 手前の腕 */}
    <ellipse cx={459} cy={402} rx={30} ry={48} fill={SHADE_DEEP} />
    <ellipse cx={457} cy={399} rx={26} ry={44} fill="white" />
  </svg>
);

const Side: React.FC = () => (
  <svg viewBox="0 0 600 600" width="100%" height="100%">
    <Shadow />
    <ellipse cx={330} cy={528} rx={52} ry={22} fill={INK} />
    {/* 横から見ると、体は前後に少し薄い */}
    <defs>
      <clipPath id="side-clip">
        <ellipse cx={300} cy={355} rx={150} ry={175} />
      </clipPath>
    </defs>
    <ellipse cx={300} cy={355} rx={150} ry={175} fill={SHADE} />
    <g clipPath="url(#side-clip)">
      <ellipse cx={288} cy={336} rx={144} ry={168} fill="white" />
    </g>
    <circle cx={312} cy={188} r={26} fill={RED} />
    <circle cx={305} cy={180} r={7} fill="#F59A92" />
    {/* 目と口は前（右）の縁に */}
    <ellipse cx={420} cy={338} rx={9} ry={20} fill={INK} />
    <ellipse cx={412} cy={384} rx={14} ry={11} fill={SKY} opacity={0.75} />
    <ellipse cx={446} cy={378} rx={4} ry={4} fill={INK} />
    {/* 腕（体の横の真ん中） */}
    <ellipse cx={306} cy={402} rx={30} ry={48} fill={SHADE_DEEP} />
    <ellipse cx={304} cy={399} rx={26} ry={44} fill="white" />
  </svg>
);

const Back: React.FC = () => (
  <svg viewBox="0 0 600 600" width="100%" height="100%">
    <Shadow />
    <ellipse cx={248} cy={528} rx={42} ry={22} fill={INK} />
    <ellipse cx={352} cy={528} rx={42} ry={22} fill={INK} />
    <Body id="back" />
    <circle cx={300} cy={184} r={26} fill={RED} />
    <circle cx={308} cy={176} r={7} fill="#F59A92" />
    {[-1, 1].map((side) => (
      <g key={side}>
        <ellipse cx={300 + side * 156} cy={401} rx={30} ry={48} fill={SHADE_DEEP} />
        <ellipse cx={300 + side * 154} cy={398} rx={26} ry={44} fill="white" />
      </g>
    ))}
  </svg>
);

export const MochiRef: React.FC<{ view: RefView }> = ({ view }) => (
  <div style={{ width: '100%', height: '100%', background: "#DCE1E7", display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
    <div style={{ width: '82%', height: '82%' }}>
      {view === 'front' && <Mochi pose={{ ...MOCHI_POSES.idle, armL: 8, armR: 8 }} id="ref" />}
      {view === 'three-quarter' && <ThreeQuarter />}
      {view === 'side' && <Side />}
      {view === 'back' && <Back />}
    </div>
  </div>
);
