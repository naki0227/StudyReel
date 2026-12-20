import React from 'react';
import { AbsoluteFill, OffthreadVideo, spring, staticFile, useCurrentFrame, useVideoConfig } from 'remotion';
import { GRASS, GRASS_LEVEL, grassLevel, RecordingScreen, StatusBar, UI, UI_JP, UI_MINCHO, UI_SANS, UI_SERIF, useUIFonts } from './AppUI';

// 広告の試作5（キャラクターなし）：アプリの機能をひと通り見せる。縦 1080×1920・60fps・21秒
// アプリの画面6枚（録画・受験仲間・目標・共有カード・Vlog・1年の草）を1枚の大きな面に並べ、
// 重さのあるカメラが画面から画面へ移る（移るときは少し引いて隣が見え、また寄る）。最後に全部を引いて見せてロゴ
// 動きのルールは MOTION.md

export const PROTO5_FRAMES = 1260;

const W = 1080;
const H = 1920;
const INK = UI.ink;
const RED = UI.red;

type Feel = { damping: number; stiffness: number; mass: number };
const SNAPPY: Feel = { damping: 12, stiffness: 190, mass: 0.7 };
const BOUNCY: Feel = { damping: 9, stiffness: 220, mass: 0.6 };
const HEAVY: Feel = { damping: 24, stiffness: 80, mass: 1.5 };
const SOFT: Feel = { damping: 30, stiffness: 110, mass: 1 };

const clamp01 = (v: number) => Math.min(1, Math.max(0, v));
const mix = (a: number, b: number, t: number) => a + (b - a) * t;
const lin = (f: number, s: number, d: number) => clamp01((f - s) / d);
const easeIn = (t: number) => t * t * t;
const easeOut = (t: number) => 1 - Math.pow(1 - t, 4);
const useSpring = () => {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  return (start: number, duration: number, feel: Feel) => spring({ frame: frame - start, fps, config: feel, durationInFrames: duration });
};

// ---- 画面の置き場所（大きな面の上の座標） ----
const GAP = 240;
const SPOT = {
  rec: { x: 0, y: 0 },
  buddies: { x: W + GAP, y: 0 },
  goal: { x: W + GAP, y: H + GAP },
  share: { x: 0, y: H + GAP },
  vlog: { x: 0, y: 2 * (H + GAP) },
  year: { x: W + GAP, y: 2 * (H + GAP) },
};
type SpotName = keyof typeof SPOT;

// カメラ：画面ごとに止まる時刻。移るときは重いばねで、途中で少し引く
const STOPS: { at: number; spot: SpotName }[] = [
  { at: 0, spot: 'rec' },
  { at: 290, spot: 'buddies' },
  { at: 450, spot: 'goal' },
  { at: 590, spot: 'share' },
  { at: 740, spot: 'vlog' },
  { at: 900, spot: 'year' },
];
const MOVE = 46;
const OVERVIEW_AT = 1064;

const useCamera = () => {
  const frame = useCurrentFrame();
  const s = useSpring();
  // いまの区間
  let i = 0;
  for (let k = 0; k < STOPS.length; k++) if (frame >= STOPS[k].at - MOVE) i = k;
  const from = SPOT[STOPS[Math.max(0, i - 1)].spot];
  const to = SPOT[STOPS[i].spot];
  const t = i === 0 ? 1 : s(STOPS[i].at - MOVE, MOVE, HEAVY);
  // 移る途中で少し引く（隣の画面が見える）
  const dip = i === 0 ? 0 : Math.sin(Math.PI * clamp01(t)) * 0.42;
  let cx = mix(from.x, to.x, t) + W / 2;
  let cy = mix(from.y, to.y, t) + H / 2;
  let scale = Math.exp(Math.log(1) - dip);
  // 最後：全部を見せるまで引く（速く引き始めて、ゆっくり止まる）
  const over = easeOut(lin(frame, OVERVIEW_AT, 80));
  if (over > 0) {
    const allW = 2 * W + GAP;
    const allH = 3 * H + 2 * GAP;
    const fit = Math.min((W - 120) / allW, (H - 520) / allH);
    cx = mix(cx, allW / 2, over);
    cy = mix(cy, allH / 2, over);
    scale = Math.exp(mix(Math.log(scale), Math.log(fit), over));
  }
  // 止まっている間も、ほんの少し漂う
  const drift = 1 + 0.004 * Math.sin(frame / 50);
  return { cx, cy, scale: scale * drift, over };
};

// 画面の外枠（アプリの1画面）
const Screen: React.FC<{ spot: SpotName; children: React.ReactNode; bg?: string }> = ({ spot, children, bg = UI.paper }) => (
  <div style={{ position: 'absolute', left: SPOT[spot].x, top: SPOT[spot].y, width: W, height: H, borderRadius: 90, overflow: 'hidden', background: bg, boxShadow: '0 60px 140px rgba(46,58,70,0.18)' }}>
    {children}
  </div>
);

const Card: React.FC<{ style?: React.CSSProperties; children: React.ReactNode }> = ({ style, children }) => (
  <div style={{ position: 'absolute', left: 54, right: 54, background: UI.card, borderRadius: 40, boxShadow: '0 10px 40px rgba(46,58,70,0.06)', ...style }}>{children}</div>
);

const NavTitle: React.FC<{ left?: string; title: string }> = ({ left, title }) => (
  <div style={{ position: 'absolute', left: 0, right: 0, top: 150, height: 90, display: 'flex', alignItems: 'center', justifyContent: 'center', fontFamily: UI_JP, fontWeight: 700, fontSize: 44, color: INK }}>
    {left && <div style={{ position: 'absolute', left: 54, padding: '14px 30px', borderRadius: 999, background: UI.card, fontWeight: 500, fontSize: 36 }}>{left}</div>}
    {title}
  </div>
);

// ---- 1. 録画（赤い丸 → 録画ボタン → 押す → 時間が加速 → 顔にモザイク） ----
const RecScreen: React.FC = () => {
  const frame = useCurrentFrame();
  const s = useSpring();
  const pop = s(0, 30, BOUNCY);
  const pull = s(26, 60, HEAVY);
  const zoom = Math.pow(4.2, 1 - pull);
  const press = s(92, 8, SNAPPY) * (1 - s(100, 14, BOUNCY));
  const recording = frame >= 100;
  const morph = s(100, 20, BOUNCY);
  const build = easeIn(lin(frame, 104, 60));
  const secs = recording ? Math.floor(Math.pow((frame - 100) / 60, 3) * 3 * 3600 + (frame - 100) / 6) : 0;
  const timer = recording ? `${Math.floor(Math.min(secs, 10799) / 3600)}:${String(Math.floor(Math.min(secs, 10799) / 60) % 60).padStart(2, '0')}:${String(Math.min(secs, 10799) % 60).padStart(2, '0')}` : '00:00';
  // モザイクのスイッチ（右上から下りてくる）→ オン → 顔にモザイクがぽんと乗る
  const toggleIn = s(150, 22, SNAPPY);
  const toggleOn = s(170, 14, SNAPPY);
  const mosaic = s(176, 26, BOUNCY);
  const BUTTON_Y = H - 130 - 98;
  return (
    <div style={{ position: 'absolute', inset: 0, transformOrigin: `540px ${BUTTON_Y}px`, transform: `translateY(${(960 - BUTTON_Y) * (1 - pull)}px) scale(${zoom * (1 + 0.04 * build)})` }}>
      <RecordingScreen height={H} recording={recording} timer={timer} press={press} morph={morph} blink={Math.floor(frame / 15) % 2 === 0}>
        <div style={{ position: 'absolute', inset: 0, opacity: interpolateOpacity(pull) }}>
          <OffthreadVideo src={staticFile('assets/study-timelapse.mp4')} muted style={{ position: 'absolute', width: '100%', height: '100%', objectFit: 'cover' }} />
          <div style={{ position: 'absolute', inset: 0, opacity: clamp01(mosaic * 1.3), transform: `scale(${mix(1.03, 1, mosaic)})` }}>
            <OffthreadVideo src={staticFile('assets/study-timelapse-mosaic.mp4')} muted style={{ position: 'absolute', width: '100%', height: '100%', objectFit: 'cover' }} />
          </div>
        </div>
      </RecordingScreen>
      {/* 頭の上：「顔にモザイク」のスイッチ */}
      <div style={{ position: 'absolute', left: 120, right: 120, top: 560, padding: '30px 40px', borderRadius: 36, background: 'rgba(255,255,255,0.94)', display: 'flex', alignItems: 'center', justifyContent: 'space-between', fontFamily: UI_JP, fontWeight: 500, fontSize: 40, color: INK, opacity: toggleIn * (1 - lin(frame, 214, 10)), transform: `translateY(${(1 - toggleIn) * -80}px) scale(${mix(0.9, 1, toggleIn)})`, boxShadow: '0 20px 50px rgba(0,0,0,0.18)' }}>
        顔にモザイク
        <div style={{ width: 128, height: 76, borderRadius: 38, background: toggleOn > 0.5 ? UI.acc : '#E3E9EF', position: 'relative' }}>
          <div style={{ position: 'absolute', top: 6, left: mix(6, 58, toggleOn), width: 64, height: 64, borderRadius: 32, background: 'white', boxShadow: '0 3px 8px rgba(0,0,0,0.2)' }} />
        </div>
      </div>
      {/* 引き始めるまでは、紙の白の上に赤い丸だけ */}
      <div style={{ position: 'absolute', inset: -2000, background: UI.paper, opacity: 1 - clamp01(pull * 2.5) }} />
      {/* 最初の赤い丸（録画ボタンの中に重なる） */}
      {pull < 0.4 && <div style={{ position: 'absolute', left: 540 - 78, top: BUTTON_Y - 78, width: 156, height: 156, borderRadius: 78, background: RED, transform: `scale(${pop})` }} />}
    </div>
  );
};
const interpolateOpacity = (pull: number) => clamp01(pull * 3);

// ---- 2. 受験仲間（今勉強している友達・スタンプ・今日の順位） ----
const BUDDIES = [
  { name: 'はると', time: '1時間12分経過', icon: '✏️' },
  { name: 'みお', time: '25分経過', icon: '📘' },
];
const RANK = [
  { name: 'はると', min: 152 },
  { name: 'ゆう（自分）', min: 95 },
  { name: 'みお', min: 64 },
  { name: 'そうた', min: 40 },
];
const BuddiesScreen: React.FC<{ base: number }> = ({ base }) => {
  const frame = useCurrentFrame();
  const s = useSpring();
  const stamp = s(base + 70, 26, BOUNCY);
  return (
    <Screen spot="buddies">
      <StatusBar color={INK} />
      <NavTitle title="受験仲間" />
      <Card style={{ top: 290, padding: '36px 44px' }}>
        <div style={{ fontFamily: UI_SERIF, fontStyle: 'italic', fontSize: 40, color: UI.sub }}>studying now ✦</div>
        {BUDDIES.map((b, i) => {
          const r = s(base + 10 + i * 8, 26, SNAPPY);
          return (
            <div key={b.name} style={{ display: 'flex', alignItems: 'center', gap: 26, marginTop: 30, opacity: r, transform: `translateX(${(1 - r) * 120}px)` }}>
              <div style={{ width: 84, height: 84, borderRadius: 42, background: UI.soft, display: 'flex', alignItems: 'center', justifyContent: 'center', fontSize: 40 }}>{b.icon}</div>
              <div style={{ fontFamily: UI_JP, fontWeight: 500, fontSize: 42, color: INK, flex: 1 }}>{b.name}
                <span style={{ display: 'inline-block', width: 16, height: 16, borderRadius: 8, background: '#5BC98A', marginLeft: 16, opacity: Math.floor(frame / 20) % 2 ? 1 : 0.4 }} />
              </div>
              <div style={{ fontFamily: UI_JP, fontSize: 38, color: INK }}>{b.time}</div>
            </div>
          );
        })}
      </Card>
      {/* スタンプが飛ぶ */}
      <div style={{ position: 'absolute', right: 120, top: 360, fontSize: 110, transform: `translate(${(1 - stamp) * -200}px, ${(1 - stamp) * 200}px) scale(${stamp}) rotate(${(1 - stamp) * -40}deg)`, opacity: clamp01(stamp * 2) }}>👏</div>
      <Card style={{ top: 760, padding: '30px 44px' }}>
        <div style={{ display: 'flex', background: UI.paper, borderRadius: 999, padding: 8, fontFamily: UI_JP, fontSize: 36, color: INK }}>
          <div style={{ flex: 1, textAlign: 'center', padding: 16, borderRadius: 999, background: 'white' }}>今日</div>
          <div style={{ flex: 1, textAlign: 'center', padding: 16 }}>今週</div>
        </div>
        {RANK.map((r, i) => {
          const grow = s(base + 30 + i * 7, 34, SOFT);
          return (
            <div key={r.name} style={{ marginTop: 34 }}>
              <div style={{ display: 'flex', justifyContent: 'space-between', fontFamily: UI_JP, fontSize: 38, color: INK }}>
                <span><span style={{ fontFamily: UI_SERIF, fontSize: 46, marginRight: 22, color: UI.deep }}>{i + 1}</span>{r.name}</span>
                <span style={{ fontVariantNumeric: 'tabular-nums' }}>{`${Math.floor((r.min * grow) / 60)}時間${Math.round(r.min * grow) % 60}分`}</span>
              </div>
              <div style={{ height: 14, borderRadius: 7, background: UI.line, marginTop: 14 }}>
                <div style={{ width: `${(r.min / 152) * 100 * grow}%`, height: '100%', borderRadius: 7, background: i === 1 ? UI.deep : UI.acc }} />
              </div>
            </div>
          );
        })}
      </Card>
    </Screen>
  );
};

// ---- 3. 目標（D-日数がめくれて 56 に止まる。勉強時間と過去問の点が伸びる） ----
const GoalScreen: React.FC<{ base: number }> = ({ base }) => {
  const frame = useCurrentFrame();
  const s = useSpring();
  // 日数：だんだん遅くなって 56 に止まる
  const count = easeOut(lin(frame, base, 60));
  const days = Math.round(mix(120, 56, count));
  const land = s(base + 60, 22, BOUNCY);
  const hours = s(base + 30, 40, SOFT);
  const score = s(base + 44, 40, SOFT);
  return (
    <Screen spot="goal">
      <StatusBar color={INK} />
      <div style={{ position: 'absolute', left: 54, top: 160, fontFamily: UI_MINCHO, fontWeight: 600, fontSize: 70, color: INK }}>StudyReel</div>
      <Card style={{ top: 300, height: 860, padding: '44px 50px', boxSizing: 'border-box' }}>
        <div style={{ display: 'flex', justifyContent: 'space-between', fontFamily: UI_SERIF, fontStyle: 'italic', fontSize: 40, color: UI.sub }}><span>my goal ✦</span><span style={{ fontStyle: 'normal', fontFamily: UI_SANS, fontSize: 32 }}>1/5(火)</span></div>
        <div style={{ display: 'flex', alignItems: 'baseline', justifyContent: 'space-between', marginTop: 20 }}>
          <div style={{ fontFamily: UI_MINCHO, fontWeight: 600, color: UI.deep, lineHeight: 1 }}>
            <span style={{ fontSize: 70 }}>D-</span>
            <span style={{ fontSize: 200, display: 'inline-block', fontVariantNumeric: 'tabular-nums', transform: `scale(${mix(1.12, 1, land)})`, transformOrigin: 'left bottom' }}>{days}</span>
          </div>
          <div style={{ fontFamily: UI_MINCHO, fontWeight: 600, fontSize: 60, color: INK }}>TOEIC 800点</div>
        </div>
        {[
          { label: '勉強時間', value: `${Math.round(10 + 96 * hours)} / 300時間`, w: (10 + 96 * hours) / 300 },
          { label: '過去問の最高点', value: `${Math.round(600 + 115 * score)} / 800点`, w: (600 + 115 * score) / 800 },
        ].map((row) => (
          <div key={row.label} style={{ marginTop: 56 }}>
            <div style={{ display: 'flex', justifyContent: 'space-between', fontFamily: UI_JP, fontSize: 36, color: UI.sub }}><span>{row.label}</span><span style={{ color: INK, fontSize: 44, fontVariantNumeric: 'tabular-nums' }}>{row.value}</span></div>
            <div style={{ height: 16, borderRadius: 8, background: UI.line, marginTop: 16 }}><div style={{ width: `${row.w * 100}%`, height: '100%', borderRadius: 8, background: UI.acc }} /></div>
          </div>
        ))}
        <div style={{ display: 'flex', gap: 20, marginTop: 70 }}>
          {['＋ 点数を記録', '過去問', 'カードで共有'].map((b) => <div key={b} style={{ flex: 1, textAlign: 'center', padding: '24px 0', borderRadius: 999, background: UI.soft, color: UI.deep, fontFamily: UI_JP, fontSize: 32 }}>{b}</div>)}
        </div>
      </Card>
      <div style={{ position: 'absolute', left: 54, right: 54, top: 1230, display: 'flex', justifyContent: 'space-between', alignItems: 'baseline', fontFamily: UI_JP, color: INK }}>
        <span style={{ fontSize: 40 }}>今日 <span style={{ fontFamily: UI_SANS, fontWeight: 600, fontSize: 64 }}>2h 25m</span></span>
        <span style={{ fontSize: 34, color: UI.sub }}>目標 3h 00m</span>
      </div>
    </Screen>
  );
};

// ---- 4. 共有カード（今週の勉強時間が数え上がる、曜日の棒が伸びる） ----
const WEEK_BARS = [0.55, 0.3, 0.8, 0.15, 0.45, 0.2, 0.65];
const ShareScreen: React.FC<{ base: number }> = ({ base }) => {
  const frame = useCurrentFrame();
  const s = useSpring();
  const total = easeOut(lin(frame, base, 70));
  const minutes = Math.round(345 * total);
  const post = s(base + 92, 24, SNAPPY);
  return (
    <Screen spot="share">
      <StatusBar color={INK} />
      <NavTitle left="閉じる" title="共有する" />
      <Card style={{ top: 300, height: 1220, padding: '48px 54px', boxSizing: 'border-box', transform: `translateY(${-40 * post}px) rotate(${-2 * post}deg) scale(${1 - 0.03 * post})` }}>
        <div style={{ display: 'flex', justifyContent: 'space-between', fontFamily: UI_MINCHO, fontWeight: 600, fontSize: 40, color: UI.deep }}><span>StudyReel</span><span style={{ fontFamily: UI_SANS, fontWeight: 400, fontSize: 30, color: UI.sub }}>1月3日 – 1月9日</span></div>
        <div style={{ marginTop: 60, fontFamily: UI_JP, fontSize: 36, color: UI.sub }}>今週の勉強</div>
        <div style={{ fontFamily: UI_MINCHO, fontWeight: 600, fontSize: 150, color: INK, lineHeight: 1.1, fontVariantNumeric: 'tabular-nums' }}>{Math.floor(minutes / 60)}<span style={{ fontSize: 70 }}>時間</span>{minutes % 60}<span style={{ fontSize: 70 }}>分</span></div>
        <div style={{ fontFamily: UI_JP, fontSize: 36, color: INK, opacity: lin(frame, base + 60, 14) }}>6日勉強しました</div>
        <div style={{ display: 'flex', alignItems: 'flex-end', justifyContent: 'space-between', height: 360, marginTop: 60, padding: '0 20px' }}>
          {WEEK_BARS.map((v, i) => {
            const g = s(base + 14 + i * 6, 30, SNAPPY);
            return (
              <div key={i} style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 14 }}>
                <div style={{ width: 50, height: 300, borderRadius: 25, background: UI.line, display: 'flex', alignItems: 'flex-end', overflow: 'hidden' }}>
                  <div style={{ width: '100%', height: `${v * 100 * g}%`, borderRadius: 25, background: UI.acc }} />
                </div>
                <div style={{ fontFamily: UI_JP, fontSize: 28, color: UI.sub }}>{'日月火水木金土'[i]}</div>
              </div>
            );
          })}
        </div>
        {[['数学', '3時間35分'], ['物理', '1時間20分'], ['英語', '50分']].map(([sub, t], i) => (
          <div key={sub} style={{ display: 'flex', justifyContent: 'space-between', fontFamily: UI_JP, fontSize: 36, color: INK, marginTop: 22, opacity: lin(frame, base + 40 + i * 6, 12) }}><span>{sub}</span><span>{t}</span></div>
        ))}
      </Card>
      <div style={{ position: 'absolute', left: 54, right: 54, top: 1620, padding: '34px 0', borderRadius: 999, background: UI.deep, color: 'white', textAlign: 'center', fontFamily: UI_JP, fontWeight: 500, fontSize: 40, transform: `scale(${1 - 0.06 * s(base + 84, 8, SNAPPY) * (1 - s(base + 92, 16, BOUNCY))})` }}>画像で共有</div>
    </Screen>
  );
};

// ---- 5. Vlog（今日 → 今週 → 今月 → 今年 と切り替わり、「Vlogを作る」を押す） ----
const PERIODS = ['今日', '今週', '今月', '今年'];
const THUMBS = ['assets/tl-morning-mosaic.jpg', 'assets/ev-night-mosaic.jpg', 'assets/ev-morning-mosaic.jpg', 'assets/ev-stretch-mosaic.jpg', 'assets/photo-home-day-mosaic.jpg'];
const VlogScreen: React.FC<{ base: number }> = ({ base }) => {
  const frame = useCurrentFrame();
  const s = useSpring();
  // 切り替わり：だんだん速く
  const switches = [base + 14, base + 40, base + 58, base + 70];
  const idx = switches.reduce((acc, at, i) => (frame >= at ? i : acc), 0);
  const slide = s(switches[idx], 12, SNAPPY);
  const prevIdx = Math.max(0, idx - 1);
  const pillX = mix(prevIdx, idx, slide);
  const counts = [1, 7, 31, 365];
  const press = s(base + 96, 8, SNAPPY) * (1 - s(base + 104, 16, BOUNCY));
  const thumbsShown = counts[idx];
  return (
    <Screen spot="vlog">
      <StatusBar color={INK} />
      <NavTitle left="閉じる" title="Vlog" />
      <div style={{ position: 'absolute', left: 54, right: 54, top: 300, height: 96, borderRadius: 999, background: UI.line, padding: 8, boxSizing: 'border-box' }}>
        <div style={{ position: 'absolute', top: 8, bottom: 8, left: `calc(8px + ${pillX} * (100% - 16px) / 4)`, width: 'calc((100% - 16px) / 4)', borderRadius: 999, background: 'white', boxShadow: '0 4px 12px rgba(0,0,0,0.08)' }} />
        <div style={{ position: 'relative', display: 'flex', height: '100%' }}>
          {PERIODS.map((p) => <div key={p} style={{ flex: 1, display: 'flex', alignItems: 'center', justifyContent: 'center', fontFamily: UI_JP, fontWeight: 500, fontSize: 36, color: INK }}>{p}</div>)}
        </div>
      </div>
      <div style={{ position: 'absolute', left: 54, right: 54, top: 450, display: 'flex', justifyContent: 'space-between', alignItems: 'baseline' }}>
        <span style={{ fontFamily: UI_MINCHO, fontWeight: 600, fontSize: 60, color: INK }}>{PERIODS[idx]}の勉強</span>
        <span style={{ fontFamily: UI_JP, fontSize: 32, color: UI.sub, fontVariantNumeric: 'tabular-nums' }}>{thumbsShown}日分</span>
      </div>
      {/* サムネイル：期間が長くなるほど小さく、たくさん並ぶ */}
      <div style={{ position: 'absolute', left: 54, right: 54, top: 560, height: 700, display: 'flex', flexWrap: 'wrap', gap: idx >= 3 ? 3 : 10, alignContent: 'flex-start', overflow: 'hidden' }}>
        {Array.from({ length: Math.min(thumbsShown, 365) }, (_, i) => {
          const size = [460, 230, 132, 44][idx];
          const pop = clamp01((frame - switches[idx] - i * (idx >= 3 ? 0.02 : 0.6)) / 8);
          return <div key={i} style={{ width: size, height: size * 1.3, borderRadius: idx >= 3 ? 4 : 18, backgroundImage: `url(${staticFile(THUMBS[i % THUMBS.length])})`, backgroundSize: 'cover', backgroundPosition: 'center', transform: `scale(${mix(0.6, 1, easeOut(pop))})`, opacity: pop }} />;
        })}
      </div>
      <div style={{ position: 'absolute', left: 54, right: 54, top: 1330, fontFamily: UI_JP, fontSize: 32, color: UI.sub }}>BGM</div>
      <div style={{ position: 'absolute', left: 54, right: 54, top: 1390, display: 'flex', gap: 16 }}>
        {['なし', 'Morning', 'Coffee Time', 'Lo-fi Study'].map((b, i) => <div key={b} style={{ padding: '20px 30px', borderRadius: 999, background: i === 3 ? UI.deep : 'white', color: i === 3 ? 'white' : INK, fontFamily: UI_SANS, fontSize: 32 }}>{b}</div>)}
      </div>
      <div style={{ position: 'absolute', left: 54, right: 54, top: 1580, padding: '36px 0', borderRadius: 999, background: UI.deep, color: 'white', textAlign: 'center', fontFamily: UI_JP, fontWeight: 500, fontSize: 42, transform: `scale(${1 - 0.06 * press})` }}>Vlogを作る</div>
    </Screen>
  );
};

// ---- 6. 1年の草（左から埋まる・勉強した日数が数え上がる） ----
const YearScreen: React.FC<{ base: number }> = ({ base }) => {
  const frame = useCurrentFrame();
  const fill = easeIn(lin(frame, base, 70));
  const weeks = fill * GRASS.cols;
  const days = Math.round(fill * 247);
  // 53 列がカードの中（横 1080 − 余白）に収まる大きさ。15px だとはみ出した
  const cell = 12;
  const gap = 3;
  return (
    <Screen spot="year">
      <StatusBar color={INK} />
      <Card style={{ top: 420, height: 980, padding: '56px 56px', boxSizing: 'border-box' }}>
        <div style={{ display: 'flex', justifyContent: 'space-between' }}>
          <span style={{ fontFamily: UI_MINCHO, fontWeight: 600, fontSize: 46, color: UI.deep }}>StudyReel</span>
          <span style={{ fontFamily: UI_SANS, fontSize: 36, color: UI.sub }}>2027</span>
        </div>
        <div style={{ marginTop: 120, fontFamily: UI_JP, fontSize: 38, color: UI.sub }}>勉強した日</div>
        <div style={{ fontFamily: UI_MINCHO, fontWeight: 600, fontSize: 210, color: INK, lineHeight: 1.05, fontVariantNumeric: 'tabular-nums' }}>{days}<span style={{ fontSize: 80 }}>日</span></div>
        <div style={{ display: 'flex', gap, marginTop: 80 }}>
          {Array.from({ length: GRASS.cols }, (_, w) => (
            <div key={w} style={{ display: 'flex', flexDirection: 'column', gap }}>
              {Array.from({ length: 7 }, (_, d) => {
                const on = w < weeks;
                return <div key={d} style={{ width: cell, height: cell, borderRadius: 3.5, background: on ? GRASS_LEVEL[grassLevel(w, d)] : GRASS_LEVEL[0], transform: `scale(${on ? mix(1.5, 1, clamp01(weeks - w)) : 0.85})` }} />;
              })}
            </div>
          ))}
        </div>
      </Card>
    </Screen>
  );
};

export const Proto5: React.FC = () => {
  useUIFonts();
  const frame = useCurrentFrame();
  const s = useSpring();
  const cam = useCamera();
  const logo = s(OVERVIEW_AT + 70, 40, SOFT);
  return (
    <AbsoluteFill style={{ background: '#E6ECF2', overflow: 'hidden' }}>
      <div style={{ position: 'absolute', left: 0, top: 0, transformOrigin: '0 0', transform: `translate(${W / 2 - cam.cx * cam.scale}px, ${(H / 2 - cam.cy * cam.scale) - 200 * cam.over}px) scale(${cam.scale})` }}>
        <Screen spot="rec" bg="#1E2630"><RecScreen /></Screen>
        <BuddiesScreen base={STOPS[1].at - 10} />
        <GoalScreen base={STOPS[2].at - 6} />
        <ShareScreen base={STOPS[3].at - 6} />
        <VlogScreen base={STOPS[4].at - 6} />
        <YearScreen base={STOPS[5].at - 6} />
      </div>
      {/* 最後：ロゴ */}
      <div style={{ position: 'absolute', left: 0, right: 0, bottom: 230, textAlign: 'center', opacity: logo, transform: `translateY(${(1 - logo) * 40}px)` }}>
        <div style={{ display: 'inline-flex', alignItems: 'center', gap: 26 }}>
          <div style={{ width: 50, height: 50, borderRadius: 25, background: '#E8463A', transform: `scale(${logo})` }} />
          <div style={{ fontFamily: UI_MINCHO, fontWeight: 600, fontSize: 130, color: INK }}>StudyReel</div>
        </div>
      </div>
      {frame < 0 ? null : null}
    </AbsoluteFill>
  );
};
