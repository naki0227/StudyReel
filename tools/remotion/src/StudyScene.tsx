import React from 'react';

// 広告の絵：机で勉強している高校生（顔はあとでモザイクで隠す）。1080×1920 の縦の1枚を SVG で描く。
// 線は黒ではなく、それぞれの色を少し濃くした色。光は左の窓から、机の右に暖かいライト。
// 動かすところ（頭の傾き・腕・目・口・湯気など）は props で決める

export type ScenePose = {
  headTilt: number;     // 頭の傾き（度）
  headY: number;        // 頭の上下（px）
  bodyLean: number;     // 体の傾き（度）
  writeT: number;       // 鉛筆を動かす（0〜1 をくり返す）
  eyes: 'open' | 'down' | 'closed' | 'smile';
  mouth: 'neutral' | 'open' | 'smile';
  rightArmUp: number;   // 右腕を上げる（0：書いている、1：頭の上で伸び）
  leftArmUp: number;    // 左腕を上げる
};

export const DEFAULT_POSE: ScenePose = {
  headTilt: -4,
  headY: 0,
  bodyLean: 0,
  writeT: 0,
  eyes: 'down',
  mouth: 'neutral',
  rightArmUp: 0,
  leftArmUp: 0,
};

const C = {
  wallTop: '#EEF2F6',
  wallBottom: '#E3E9EF',
  ink: '#2E3A46',
  skin: '#F9DCC8',
  skinShade: '#EFC1A6',
  skinLine: '#D79C7F',
  hair: '#2B3441',
  hairShine: '#4B5A6E',
  hoodie: '#A9CAE6',
  hoodieShade: '#86ADD3',
  hoodieLine: '#6E95BD',
  hoodieLight: '#C7DDF0',
  wood: '#E8D6BC',
  woodDark: '#D5BD9B',
  woodLine: '#C2A57F',
  paper: '#FFFFFF',
  paperShade: '#E9EEF3',
  rule: '#C9D6E2',
  mug: '#F4F1EC',
  red: '#E8463A',
  lampWarm: '#FFE6B8',
};

const mix = (a: number, b: number, t: number) => a + (b - a) * t;

// 袖（肩→肘→手首）。肩側を太く、手首側を少し細くして、下側に影、肘にしわ
const Sleeve: React.FC<{ points: [number, number][]; width: number }> = ({ points, width }) => {
  const segs = points.slice(1).map((p, i) => [points[i], p] as const);
  return (
    <g>
      {segs.map(([a, b], i) => {
        const w0 = width * (i === 0 ? 1 : 0.9);
        const w1 = width * (i === 0 ? 0.9 : 0.78);
        const dx = b[0] - a[0];
        const dy = b[1] - a[1];
        const len = Math.hypot(dx, dy) || 1;
        const nx = -dy / len;
        const ny = dx / len;
        const d = `M${a[0] + nx * w0 / 2} ${a[1] + ny * w0 / 2} L${b[0] + nx * w1 / 2} ${b[1] + ny * w1 / 2} A ${w1 / 2} ${w1 / 2} 0 0 1 ${b[0] - nx * w1 / 2} ${b[1] - ny * w1 / 2} L${a[0] - nx * w0 / 2} ${a[1] - ny * w0 / 2} A ${w0 / 2} ${w0 / 2} 0 0 1 ${a[0] + nx * w0 / 2} ${a[1] + ny * w0 / 2} Z`;
        const shade = `M${a[0] - nx * w0 * 0.25} ${a[1] - ny * w0 * 0.25} L${b[0] - nx * w1 * 0.25} ${b[1] - ny * w1 * 0.25}`;
        return (
          <g key={i}>
            <path d={d} fill={C.hoodie} stroke={C.hoodieLine} strokeWidth={6} strokeLinejoin="round" />
            <path d={shade} stroke={C.hoodieShade} strokeWidth={w0 * 0.42} strokeLinecap="round" opacity={0.7} />
            <path d={`M${a[0] + nx * w0 * 0.28} ${a[1] + ny * w0 * 0.28} L${b[0] + nx * w1 * 0.28} ${b[1] + ny * w1 * 0.28}`} stroke={C.hoodieLight} strokeWidth={w0 * 0.14} strokeLinecap="round" opacity={0.8} />
          </g>
        );
      })}
      {/* 肘のしわ */}
      {points.length > 2 && (
        <path d={`M${points[1][0] - 22} ${points[1][1] - 10} q 18 -14 36 2 M${points[1][0] - 14} ${points[1][1] + 12} q 14 -10 28 0`} stroke={C.hoodieLine} strokeWidth={5} fill="none" strokeLinecap="round" opacity={0.7} />
      )}
    </g>
  );
};

// 手：袖口（少しふくらんだリブ）から出る、親指つきのやわらかい形
const Hand: React.FC<{ x: number; y: number; r?: number; rotate?: number; flip?: boolean }> = ({ x, y, r = 44, rotate = 0, flip = false }) => (
  <g transform={`translate(${x} ${y}) rotate(${rotate}) scale(${flip ? -1 : 1} 1)`}>
    <path d={`M${-r * 0.8} ${-r * 0.1} C ${-r * 0.95} ${r * 0.75} ${r * 0.7} ${r * 0.95} ${r * 0.85} ${r * 0.1} C ${r * 0.9} ${-r * 0.3} ${-r * 0.7} ${-r * 0.5} ${-r * 0.8} ${-r * 0.1} Z`} fill={C.skin} stroke={C.skinLine} strokeWidth={5} />
    <path d={`M${r * 0.55} ${-r * 0.1} C ${r * 1.05} ${-r * 0.05} ${r * 1.0} ${r * 0.45} ${r * 0.62} ${r * 0.42}`} fill={C.skin} stroke={C.skinLine} strokeWidth={5} />
    <path d={`M${-r * 0.3} ${r * 0.32} q ${r * 0.2} ${r * 0.12} ${r * 0.42} 0`} stroke={C.skinLine} strokeWidth={4} fill="none" strokeLinecap="round" opacity={0.6} />
    <rect x={-r * 0.95} y={-r * 0.75} width={r * 1.9} height={r * 0.6} rx={r * 0.28} fill={C.hoodieShade} stroke={C.hoodieLine} strokeWidth={5} />
    {[-0.55, -0.2, 0.15, 0.5].map((k) => <line key={k} x1={r * k} x2={r * k} y1={-r * 0.68} y2={-r * 0.22} stroke={C.hoodieLine} strokeWidth={3} opacity={0.5} />)}
  </g>
);

const Eye: React.FC<{ cx: number; cy: number; state: ScenePose['eyes']; flip?: boolean }> = ({ cx, cy, state, flip }) => {
  const s = flip ? -1 : 1;
  if (state === 'closed' || state === 'down') {
    // 下を向いている・閉じている：まつげの線だけ
    const dip = state === 'down' ? 10 : 16;
    return (
      <g>
        <path d={`M${cx - 38} ${cy} Q${cx} ${cy + dip} ${cx + 38} ${cy}`} stroke={C.hair} strokeWidth={9} fill="none" strokeLinecap="round" />
        <path d={`M${cx + s * 34} ${cy - 2} l${s * 12} ${-6}`} stroke={C.hair} strokeWidth={7} strokeLinecap="round" />
      </g>
    );
  }
  if (state === 'smile') {
    return <path d={`M${cx - 36} ${cy + 8} Q${cx} ${cy - 26} ${cx + 36} ${cy + 8}`} stroke={C.hair} strokeWidth={10} fill="none" strokeLinecap="round" />;
  }
  return (
    <g>
      <ellipse cx={cx} cy={cy} rx={34} ry={44} fill="url(#iris)" />
      <ellipse cx={cx} cy={cy + 6} rx={16} ry={22} fill="#1E1714" />
      <circle cx={cx - 11} cy={cy - 16} r={11} fill="white" />
      <circle cx={cx + 12} cy={cy + 18} r={5} fill="white" opacity={0.85} />
      <path d={`M${cx - 42} ${cy - 30} Q${cx} ${cy - 58} ${cx + 42} ${cy - 30}`} stroke={C.hair} strokeWidth={10} fill="none" strokeLinecap="round" />
      <path d={`M${cx + s * 38} ${cy - 34} l${s * 14} ${-8}`} stroke={C.hair} strokeWidth={7} strokeLinecap="round" />
    </g>
  );
};

export const StudyScene: React.FC<{ pose?: Partial<ScenePose>; time?: number; faceHidden?: number }> = ({ pose: partial, time = 0, faceHidden = 0 }) => {
  const pose = { ...DEFAULT_POSE, ...partial };
  const headCx = 540;
  const headCy = 850 + pose.headY;
  // 書く手：小さく左右に動く
  const pencilX = 640 + Math.sin(pose.writeT * Math.PI * 2) * 22;
  const pencilY = 1395 + Math.cos(pose.writeT * Math.PI * 4) * 6;
  // 右腕（画面の右）：書く → 伸び
  const rUp = pose.rightArmUp;
  const rShoulder: [number, number] = [735, 1150];
  const rElbow: [number, number] = [mix(850, 800, rUp), mix(1400, 760, rUp)];
  const rWrist: [number, number] = [mix(pencilX + 40, 640, rUp), mix(pencilY - 20, 470, rUp)];
  const lUp = pose.leftArmUp;
  const lShoulder: [number, number] = [345, 1150];
  const lElbow: [number, number] = [mix(220, 290, lUp), mix(1410, 760, lUp)];
  const lWrist: [number, number] = [mix(420, 440, lUp), mix(1470, 470, lUp)];
  const steam = (time % 120) / 120;

  return (
    <svg viewBox="0 0 1080 1920" width="100%" height="100%">
      <defs>
        <linearGradient id="wall" x1="0" y1="0" x2="0" y2="1">
          <stop offset="0" stopColor={C.wallTop} />
          <stop offset="1" stopColor={C.wallBottom} />
        </linearGradient>
        <linearGradient id="window" x1="0" y1="0" x2="1" y2="1">
          <stop offset="0" stopColor="#FFFFFF" />
          <stop offset="1" stopColor="#DDEBF6" />
        </linearGradient>
        <linearGradient id="desk" x1="0" y1="0" x2="0" y2="1">
          <stop offset="0" stopColor={C.wood} />
          <stop offset="1" stopColor={C.woodDark} />
        </linearGradient>
        <radialGradient id="skinGrad" cx="0.45" cy="0.4" r="0.7">
          <stop offset="0" stopColor="#FCE7D9" />
          <stop offset="0.7" stopColor={C.skin} />
          <stop offset="1" stopColor={C.skinShade} />
        </radialGradient>
        <linearGradient id="iris" x1="0" y1="0" x2="0" y2="1">
          <stop offset="0" stopColor="#2A201C" />
          <stop offset="1" stopColor="#7A5A45" />
        </linearGradient>
        <radialGradient id="blush" cx="0.5" cy="0.5" r="0.5">
          <stop offset="0" stopColor="#F4A3A0" stopOpacity="0.7" />
          <stop offset="1" stopColor="#F4A3A0" stopOpacity="0" />
        </radialGradient>
        <linearGradient id="hoodieGrad" x1="0" y1="0" x2="1" y2="1">
          <stop offset="0" stopColor={C.hoodieLight} />
          <stop offset="0.45" stopColor={C.hoodie} />
          <stop offset="1" stopColor={C.hoodieShade} />
        </linearGradient>
        <radialGradient id="lampGlow" cx="0.5" cy="0.5" r="0.5">
          <stop offset="0" stopColor={C.lampWarm} stopOpacity="0.9" />
          <stop offset="1" stopColor={C.lampWarm} stopOpacity="0" />
        </radialGradient>
        <radialGradient id="windowLight" cx="0.5" cy="0.5" r="0.5">
          <stop offset="0" stopColor="#FFFFFF" stopOpacity="0.8" />
          <stop offset="1" stopColor="#FFFFFF" stopOpacity="0" />
        </radialGradient>
        <filter id="soft" x="-30%" y="-30%" width="160%" height="160%">
          <feGaussianBlur stdDeviation="14" />
        </filter>
        <filter id="softer" x="-50%" y="-50%" width="200%" height="200%">
          <feGaussianBlur stdDeviation="30" />
        </filter>
      </defs>

      {/* 壁と窓 */}
      <rect width="1080" height="1920" fill="url(#wall)" />
      <g>
        <rect x={70} y={250} width={330} height={560} rx={18} fill="url(#window)" stroke="#D3DDE7" strokeWidth={14} />
        <line x1={235} y1={250} x2={235} y2={810} stroke="#D3DDE7" strokeWidth={12} />
        <line x1={70} y1={520} x2={400} y2={520} stroke="#D3DDE7" strokeWidth={12} />
        {/* 窓の外の木の影 */}
        <ellipse cx={150} cy={700} rx={70} ry={50} fill="#CFE3D6" opacity={0.7} />
        <ellipse cx={330} cy={740} rx={60} ry={40} fill="#D6E8DC" opacity={0.6} />
      </g>
      {/* 本棚（右奥） */}
      <g opacity={0.9}>
        <rect x={780} y={330} width={250} height={16} rx={6} fill={C.woodLine} />
        {[0, 1, 2, 3, 4, 5].map((i) => (
          <rect key={i} x={800 + i * 36} y={230 - (i % 2) * 14} width={28} height={100 + (i % 2) * 14} rx={4}
            fill={['#9EC3E2', '#E8B7A8', '#B9C9A8', '#E6D3A3', '#A8B6C8', '#D9A6B8'][i]} />
        ))}
      </g>
      {/* 窓からの光 */}
      <ellipse cx={300} cy={1000} rx={420} ry={520} fill="url(#windowLight)" opacity={0.6} />

      {/* フードの後ろ側と体 */}
      <g transform={`rotate(${pose.bodyLean} 540 1300)`}>
        <path d="M330 1060 C 380 990 700 990 750 1060 L 720 1110 C 640 1070 440 1070 360 1110 Z" fill={C.hoodieShade} stroke={C.hoodieLine} strokeWidth={6} />
        <path d="M250 1320 C 250 1150 350 1065 540 1065 C 730 1065 830 1150 830 1320 Z" fill="url(#hoodieGrad)" stroke={C.hoodieLine} strokeWidth={7} />
        {/* 首 */}
        <path d={`M505 ${1030 + pose.headY * 0.3} L505 1075 L575 1075 L575 ${1030 + pose.headY * 0.3} Z`} fill={C.skinShade} />
        {/* 襟ぐりとひも */}
        <path d="M455 1072 C 490 1110 590 1110 625 1072" fill="none" stroke={C.hoodieLine} strokeWidth={7} strokeLinecap="round" />
        <path d="M500 1098 C 498 1150 494 1180 492 1210" stroke="#F4F7FA" strokeWidth={8} strokeLinecap="round" fill="none" />
        <path d="M580 1098 C 582 1150 586 1180 588 1210" stroke="#F4F7FA" strokeWidth={8} strokeLinecap="round" fill="none" />
        <rect x={485} y={1205} width={14} height={26} rx={5} fill="#D5DEE7" />
        <rect x={581} y={1205} width={14} height={26} rx={5} fill="#D5DEE7" />
      </g>

      {/* 頭 */}
      <g transform={`rotate(${pose.headTilt} ${headCx} ${headCy + 180})`}>
        {/* 後ろ髪 */}
        <path d={`M${headCx - 255} ${headCy + 40} C ${headCx - 290} ${headCy - 230} ${headCx - 120} ${headCy - 330} ${headCx} ${headCy - 330} C ${headCx + 130} ${headCy - 330} ${headCx + 290} ${headCy - 230} ${headCx + 255} ${headCy + 40} C ${headCx + 250} ${headCy + 120} ${headCx + 210} ${headCy + 160} ${headCx + 170} ${headCy + 170} L ${headCx - 170} ${headCy + 170} C ${headCx - 210} ${headCy + 160} ${headCx - 250} ${headCy + 120} ${headCx - 255} ${headCy + 40} Z`} fill={C.hair} />
        {/* 耳 */}
        <ellipse cx={headCx - 205} cy={headCy + 40} rx={34} ry={46} fill={C.skin} stroke={C.skinLine} strokeWidth={5} />
        <ellipse cx={headCx + 205} cy={headCy + 40} rx={34} ry={46} fill={C.skin} stroke={C.skinLine} strokeWidth={5} />
        {/* 顔 */}
        <path d={`M${headCx - 210} ${headCy - 10} C ${headCx - 210} ${headCy - 200} ${headCx - 110} ${headCy - 250} ${headCx} ${headCy - 250} C ${headCx + 110} ${headCy - 250} ${headCx + 210} ${headCy - 200} ${headCx + 210} ${headCy - 10} C ${headCx + 210} ${headCy + 120} ${headCx + 110} ${headCy + 205} ${headCx} ${headCy + 205} C ${headCx - 110} ${headCy + 205} ${headCx - 210} ${headCy + 120} ${headCx - 210} ${headCy - 10} Z`} fill="url(#skinGrad)" stroke={C.skinLine} strokeWidth={6} />
        {/* ほっぺ */}
        <ellipse cx={headCx - 120} cy={headCy + 95} rx={62} ry={36} fill="url(#blush)" />
        <ellipse cx={headCx + 120} cy={headCy + 95} rx={62} ry={36} fill="url(#blush)" />
        {/* 目・眉・口 */}
        <Eye cx={headCx - 88} cy={headCy + 30} state={pose.eyes} flip />
        <Eye cx={headCx + 88} cy={headCy + 30} state={pose.eyes} />
        <path d={`M${headCx - 125} ${headCy - 60} Q${headCx - 88} ${headCy - 75} ${headCx - 52} ${headCy - 62}`} stroke={C.hair} strokeWidth={8} fill="none" strokeLinecap="round" opacity={0.8} />
        <path d={`M${headCx + 52} ${headCy - 62} Q${headCx + 88} ${headCy - 75} ${headCx + 125} ${headCy - 60}`} stroke={C.hair} strokeWidth={8} fill="none" strokeLinecap="round" opacity={0.8} />
        <path d={`M${headCx - 6} ${headCy + 78} q 6 6 12 0`} stroke={C.skinLine} strokeWidth={5} fill="none" strokeLinecap="round" />
        {pose.mouth === 'neutral' && <path d={`M${headCx - 18} ${headCy + 130} Q${headCx} ${headCy + 138} ${headCx + 18} ${headCy + 130}`} stroke="#B5695A" strokeWidth={7} fill="none" strokeLinecap="round" />}
        {pose.mouth === 'smile' && <path d={`M${headCx - 30} ${headCy + 120} Q${headCx} ${headCy + 158} ${headCx + 30} ${headCy + 120} Z`} fill="#B5695A" />}
        {pose.mouth === 'open' && <ellipse cx={headCx} cy={headCy + 135} rx={20} ry={26} fill="#9E5546" />}
        {/* 前髪：丸みのある毛束。毛先の間は上へゆるく切れ込む */}
        <path d={(() => {
          const x = (v: number) => headCx + v;
          const y = (v: number) => headCy + v;
          const tips: [number, number][] = [[218, -30], [160, -95], [92, -70], [22, -118], [-48, -82], [-118, -112], [-178, -66], [-222, -20]];
          let d = `M${x(-232)} ${y(-40)} C ${x(-245)} ${y(-250)} ${x(-95)} ${y(-305)} ${x(15)} ${y(-295)} C ${x(170)} ${y(-288)} ${x(250)} ${y(-190)} ${x(236)} ${y(-20)}`;
          let prev: [number, number] = [236, -20];
          for (const tip of tips) {
            const cx = (prev[0] + tip[0]) / 2;
            const cy = Math.min(prev[1], tip[1]) - 70;
            d += ` Q ${x(cx)} ${y(cy)} ${x(tip[0])} ${y(tip[1])}`;
            prev = tip;
          }
          return d + ' Z';
        })()} fill={C.hair} />
        {/* 横の髪（耳の前に下りる） */}
        <path d={`M${headCx - 236} ${headCy - 60} C ${headCx - 250} ${headCy + 30} ${headCx - 238} ${headCy + 110} ${headCx - 205} ${headCy + 150} C ${headCx - 205} ${headCy + 80} ${headCx - 200} ${headCy + 10} ${headCx - 190} ${headCy - 50} Z`} fill={C.hair} />
        <path d={`M${headCx + 236} ${headCy - 60} C ${headCx + 250} ${headCy + 30} ${headCx + 238} ${headCy + 110} ${headCx + 205} ${headCy + 150} C ${headCx + 205} ${headCy + 80} ${headCx + 200} ${headCy + 10} ${headCx + 190} ${headCy - 50} Z`} fill={C.hair} />
        {/* 前髪の落とす影（おでこ） */}
        <path d={`M${headCx - 190} ${headCy - 70} Q ${headCx} ${headCy - 40} ${headCx + 190} ${headCy - 70}`} stroke={C.skinShade} strokeWidth={22} fill="none" opacity={0.45} strokeLinecap="round" />
        {/* 髪のつや */}
        <path d={`M${headCx - 150} ${headCy - 230} C ${headCx - 80} ${headCy - 265} ${headCx + 40} ${headCy - 270} ${headCx + 120} ${headCy - 235}`} stroke={C.hairShine} strokeWidth={16} fill="none" strokeLinecap="round" opacity={0.9} />
        {/* 頭の赤いヘアピン（録画のしるし） */}
        <g transform={`translate(${headCx + 150} ${headCy - 205}) rotate(-25)`}>
          <rect x={-34} y={-11} width={68} height={22} rx={11} fill={C.red} />
          <rect x={-26} y={-6} width={22} height={6} rx={3} fill="#F27A70" />
        </g>
        {/* 顔のモザイク（0〜1） */}
        {faceHidden > 0 && (
          <g opacity={Math.min(1, faceHidden * 1.4)} transform={`translate(${headCx} ${headCy + 20}) scale(${0.6 + 0.4 * faceHidden}) translate(${-headCx} ${-(headCy + 20)})`}>
            {Array.from({ length: 30 }, (_, i) => {
              const col = i % 6;
              const row = Math.floor(i / 6);
              const shades = ['#F3D2BE', '#E9C0A9', '#F7DCCB', '#D9B39E', '#EECBB6', '#3A3F4A', '#C79A86'];
              const pick = row === 0 ? (col % 2 ? 5 : 0) : (i * 5 + row) % 5;
              return <rect key={i} x={headCx - 190 + col * 64} y={headCy - 140 + row * 64} width={64} height={64} fill={shades[pick]} />;
            })}
          </g>
        )}
      </g>

      {/* ライトの暖かい光 */}
      <ellipse cx={860} cy={1330} rx={380} ry={200} fill="url(#lampGlow)" opacity={0.7} />

      {/* 机 */}
      <rect x={0} y={1300} width={1080} height={620} fill="url(#desk)" />
      <rect x={0} y={1300} width={1080} height={12} fill="#F1E4D0" />
      {/* 木目 */}
      {[1420, 1560, 1700, 1830].map((y, i) => (
        <path key={y} d={`M0 ${y} C 300 ${y - 18 + i * 4} 700 ${y + 22} 1080 ${y - 6}`} stroke={C.woodLine} strokeWidth={3} fill="none" opacity={0.35} />
      ))}

      {/* 机の上の影 */}
      <ellipse cx={560} cy={1500} rx={330} ry={60} fill="#B79C78" opacity={0.35} filter="url(#soft)" />

      {/* ノート（開いた2ページ） */}
      <g transform="translate(540 1470) rotate(-3)">
        <path d="M-300 -110 L0 -95 L0 120 L-290 105 Z" fill={C.paper} stroke={C.rule} strokeWidth={5} />
        <path d="M0 -95 L300 -110 L290 105 L0 120 Z" fill="#FBFCFD" stroke={C.rule} strokeWidth={5} />
        <path d="M0 -95 L0 120" stroke={C.paperShade} strokeWidth={14} />
        {[0, 1, 2, 3, 4].map((i) => (
          <g key={i}>
            <path d={`M-270 ${-60 + i * 38} L-30 ${-50 + i * 38}`} stroke={C.rule} strokeWidth={4} />
            <path d={`M30 ${-50 + i * 38} L265 ${-60 + i * 38}`} stroke={C.rule} strokeWidth={4} />
          </g>
        ))}
        {/* 書いた字 */}
        {[0, 1, 2].map((i) => (
          <path key={i} d={`M-250 ${-68 + i * 38} q 20 -10 40 0 t 40 0 t 40 0 t 40 0 t 40 0`} stroke="#5B6876" strokeWidth={4} fill="none" opacity={0.75} />
        ))}
        <path d={`M50 -30 q 20 -10 40 0 t 40 0 t 40 0`} stroke="#5B6876" strokeWidth={4} fill="none" opacity={0.75} />
      </g>

      {/* マグ（左）と湯気 */}
      <g transform="translate(170 1380)">
        <ellipse cx={0} cy={110} rx={95} ry={22} fill="#B79C78" opacity={0.35} filter="url(#soft)" />
        <path d="M-75 -60 L-70 95 C -68 115 68 115 70 95 L75 -60 Z" fill={C.mug} stroke="#D9D3CB" strokeWidth={6} />
        <ellipse cx={0} cy={-60} rx={75} ry={20} fill="#8C6A52" stroke="#D9D3CB" strokeWidth={6} />
        <path d="M75 -20 C 130 -20 130 60 72 60" stroke="#D9D3CB" strokeWidth={14} fill="none" strokeLinecap="round" />
        <rect x={-74} y={10} width={148} height={22} fill={C.hoodie} opacity={0.8} />
        {[0, 1].map((i) => {
          const t = (steam + i * 0.5) % 1;
          return <path key={i} d={`M${-20 + i * 36} ${-90 - t * 120} c -22 -30 22 -50 0 -80`} stroke="white" strokeWidth={10} fill="none" strokeLinecap="round" opacity={0.7 * Math.sin(Math.PI * t)} />;
        })}
      </g>

      {/* 本の山（右） */}
      <g transform="translate(910 1320)">
        <ellipse cx={0} cy={150} rx={130} ry={24} fill="#B79C78" opacity={0.35} filter="url(#soft)" />
        <rect x={-120} y={70} width={230} height={60} rx={8} fill="#9EC3E2" stroke="#7FA6CB" strokeWidth={5} />
        <rect x={-105} y={15} width={210} height={56} rx={8} fill="#E8B7A8" stroke="#CF9A8A" strokeWidth={5} />
        <rect x={-125} y={-35} width={220} height={52} rx={8} fill="#F4F1EC" stroke="#D9D3CB" strokeWidth={5} />
      </g>

      {/* 腕と手（机の上） */}
      <Sleeve points={[lShoulder, lElbow, lWrist]} width={110} />
      <Hand x={lWrist[0] + 30} y={lWrist[1] + 6} rotate={mix(-75, 160, lUp)} flip />
      <Sleeve points={[rShoulder, rElbow, rWrist]} width={110} />
      {rUp < 0.5 && (
        <g transform={`translate(${pencilX} ${pencilY}) rotate(-35)`}>
          <rect x={-9} y={-150} width={18} height={150} rx={5} fill="#F2C14E" stroke="#C99A2E" strokeWidth={4} />
          <path d="M-9 0 L9 0 L0 26 Z" fill="#F3D9B1" />
          <path d="M-3 18 L3 18 L0 26 Z" fill={C.ink} />
          <rect x={-9} y={-168} width={18} height={20} rx={4} fill="#E8A3A0" />
        </g>
      )}
      <Hand x={rWrist[0] - 30} y={rWrist[1] + 10} rotate={mix(70, 200, rUp)} />
    </svg>
  );
};

export const StudySceneStill: React.FC = () => <StudyScene />;
