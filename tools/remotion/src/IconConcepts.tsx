import React from 'react';

// アプリのアイコンの案（3.0 で入れ替えるか検討）。「勉強」と「撮る・Reel」の両方を、文字を使わずに形で伝える。
// 色はアプリと同じ：紙の白 #F3F6F9・空色 #9EC3E2 / #5E8DB8・墨 #2E3A46・録画の赤 #E8463A
const PAPER = '#F7F9FB';
const SKY = '#9EC3E2';
const SKY_SOFT = '#DCEAF6';
const DEEP = '#5E8DB8';
const INK = '#2E3A46';
const RED = '#E8463A';
const LINE = '#C9D6E2';

const Bg: React.FC<{ id: string; from?: string; to?: string }> = ({ id, from = '#EAF2FA', to = '#C9DDF0' }) => (
  <>
    <defs>
      <linearGradient id={id} x1="0" y1="0" x2="0.4" y2="1">
        <stop offset="0" stopColor={from} />
        <stop offset="1" stopColor={to} />
      </linearGradient>
    </defs>
    <rect width={1024} height={1024} fill={`url(#${id})`} />
  </>
);

// A：開いたノートに、録画の赤い丸
const A = () => (
  <svg viewBox="0 0 1024 1024">
    <Bg id="a" />
    <g transform="translate(512 560)">
      <path d="M-330 -210 Q-170 -250 0 -200 L0 230 Q-170 180 -330 220 Z" fill="white" />
      <path d="M330 -210 Q170 -250 0 -200 L0 230 Q170 180 330 220 Z" fill={PAPER} />
      <path d="M0 -200 L0 230" stroke={LINE} strokeWidth={8} />
      {[0, 1, 2, 3].map((i) => (
        <g key={i}>
          <path d={`M-270 ${-120 + i * 75} Q-150 ${-145 + i * 75} -50 ${-115 + i * 75}`} stroke={LINE} strokeWidth={10} fill="none" strokeLinecap="round" />
          <path d={`M50 ${-115 + i * 75} Q150 ${-145 + i * 75} 270 ${-120 + i * 75}`} stroke={LINE} strokeWidth={10} fill="none" strokeLinecap="round" />
        </g>
      ))}
    </g>
    <circle cx={790} cy={250} r={78} fill={RED} />
    <circle cx={770} cy={228} r={20} fill="#F59A92" />
  </svg>
);

// B：鉛筆の先が、再生ボタンの三角になっている
const B = () => (
  <svg viewBox="0 0 1024 1024">
    <Bg id="b" from="#F5F8FB" to="#DDE8F2" />
    <g transform="translate(512 512) rotate(-35)">
      <rect x={-430} y={-80} width={520} height={160} rx={18} fill={SKY} />
      <rect x={-430} y={-80} width={520} height={54} rx={18} fill="#B7D3EA" />
      <rect x={-500} y={-80} width={90} height={160} rx={30} fill="#F2B8B4" />
      <rect x={-420} y={-80} width={24} height={160} fill="#D5DEE7" />
      <path d="M90 -80 L330 0 L90 80 Z" fill="#F3E3C8" />
      <path d="M250 -27 L330 0 L250 27 Z" fill={INK} />
    </g>
    {/* 再生の三角（鉛筆の先の延長にある、白い三角） */}
    <circle cx={760} cy={300} r={74} fill={RED} />
  </svg>
);

// C：フィルムのコマの中に、机とノート
const C = () => (
  <svg viewBox="0 0 1024 1024">
    <Bg id="c" />
    <rect x={180} y={230} width={664} height={564} rx={70} fill={INK} />
    {[0, 1, 2, 3, 4].map((i) => (
      <g key={i}>
        <rect x={232 + i * 128} y={262} width={48} height={34} rx={10} fill={PAPER} opacity={0.85} />
        <rect x={232 + i * 128} y={728} width={48} height={34} rx={10} fill={PAPER} opacity={0.85} />
      </g>
    ))}
    <rect x={230} y={326} width={564} height={372} rx={30} fill={SKY_SOFT} />
    <rect x={230} y={560} width={564} height={138} fill="#E9DFD1" />
    <path d="M360 590 L512 570 L512 660 L360 680 Z" fill="white" />
    <path d="M664 590 L512 570 L512 660 L664 680 Z" fill={PAPER} />
    <rect x={640} y={420} width={90} height={110} rx={14} fill="white" />
    <circle cx={685} cy={455} r={18} fill={RED} />
  </svg>
);

// D：時計の文字盤がノートのページ。12時の位置が録画の赤い丸
const D = () => (
  <svg viewBox="0 0 1024 1024">
    <Bg id="d" from="#EEF4FA" to="#CFE0F0" />
    <circle cx={512} cy={540} r={330} fill="white" />
    {[0, 1, 2, 3, 4].map((i) => <path key={i} d={`M300 ${430 + i * 60} L724 ${430 + i * 60}`} stroke={SKY_SOFT} strokeWidth={10} strokeLinecap="round" />)}
    <path d="M512 540 L512 330" stroke={INK} strokeWidth={30} strokeLinecap="round" />
    <path d="M512 540 L650 610" stroke={DEEP} strokeWidth={30} strokeLinecap="round" />
    <circle cx={512} cy={540} r={26} fill={INK} />
    <circle cx={512} cy={160} r={70} fill={RED} />
  </svg>
);

// E：1年の草のマスが、再生ボタンの三角の形に並ぶ
const E = () => {
  const cells: React.ReactNode[] = [];
  const size = 74;
  const gap = 14;
  // 左の列ほど縦に長く、右へ行くほど短くして、再生の三角に見せる
  for (let col = 0; col < 7; col++) {
    const n = 7 - col;
    for (let i = 0; i < n; i++) {
      const y = 512 + (i - (n - 1) / 2) * (size + gap) - size / 2;
      const level = (col * 3 + i * 5) % 4;
      cells.push(<rect key={`${col}-${i}`} x={210 + col * (size + gap)} y={y} width={size} height={size} rx={16} fill={[SKY_SOFT, SKY, DEEP, '#7FA8CF'][level]} />);
    }
  }
  return (
    <svg viewBox="0 0 1024 1024">
      <rect width={1024} height={1024} fill={PAPER} />
      {cells}
      <circle cx={830} cy={200} r={62} fill={RED} />
    </svg>
  );
};

// F：スマホを台に立てて、机のノートを撮っている
const F = () => (
  <svg viewBox="0 0 1024 1024">
    <Bg id="f" />
    <rect x={0} y={660} width={1024} height={364} fill="#E9DFD1" />
    <path d="M150 760 L420 720 L440 840 L170 880 Z" fill="white" />
    {[0, 1, 2].map((i) => <path key={i} d={`M200 ${780 + i * 26} L400 ${750 + i * 26}`} stroke={LINE} strokeWidth={8} strokeLinecap="round" />)}
    <rect x={560} y={260} width={280} height={500} rx={50} fill={INK} />
    <rect x={580} y={282} width={240} height={456} rx={36} fill={SKY_SOFT} />
    <circle cx={700} cy={650} r={46} fill="white" />
    <circle cx={700} cy={650} r={34} fill={RED} />
    <rect x={680} y={760} width={40} height={60} fill="#C9D4DE" />
    <rect x={600} y={810} width={200} height={28} rx={14} fill="#C9D4DE" />
  </svg>
);

const CONCEPTS: { key: string; El: React.FC }[] = [
  { key: 'A', El: A }, { key: 'B', El: B }, { key: 'C', El: C }, { key: 'D', El: D }, { key: 'E', El: E }, { key: 'F', El: F },
];

const Icon: React.FC<{ El: React.FC; size: number }> = ({ El, size }) => (
  <div style={{ width: size, height: size, borderRadius: size * 0.2237, overflow: 'hidden', boxShadow: '0 6px 18px rgba(0,0,0,0.12)' }}>
    <El />
  </div>
);

// 一覧：大きい絵と、ホーム画面の大きさ（60pt 相当）を並べる
export const IconConceptsSheet: React.FC = () => (
  <div style={{ width: '100%', height: '100%', background: '#E8EDF2', padding: 60, boxSizing: 'border-box', display: 'flex', flexWrap: 'wrap', gap: 50, alignContent: 'flex-start', fontFamily: 'Inter, sans-serif' }}>
    {CONCEPTS.map(({ key, El }) => (
      <div key={key} style={{ width: 580, display: 'flex', alignItems: 'flex-end', gap: 30 }}>
        <div style={{ position: 'relative' }}>
          <Icon El={El} size={420} />
          <div style={{ position: 'absolute', left: -14, top: -14, width: 64, height: 64, borderRadius: 32, background: INK, color: 'white', fontSize: 36, fontWeight: 700, display: 'flex', alignItems: 'center', justifyContent: 'center' }}>{key}</div>
        </div>
        <div style={{ display: 'flex', flexDirection: 'column', gap: 20 }}>
          <Icon El={El} size={120} />
          <Icon El={El} size={60} />
        </div>
      </div>
    ))}
  </div>
);
