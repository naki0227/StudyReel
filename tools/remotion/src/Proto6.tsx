import React from 'react';
import { AbsoluteFill, OffthreadVideo, spring, staticFile, useCurrentFrame, useVideoConfig } from 'remotion';
import { GRASS_LEVEL, grassLevel, RecordingScreen, UI, UI_JP, UI_MINCHO, UI_SANS, UI_SERIF, useUIFonts } from './AppUI';

// 広告の試作6（キャラクターなし）：場面を「部品の引き継ぎ」でつなぐ。縦 1080×1920・60fps・20秒
// 試作5へのダメ出し：画面を並べてカメラが順に見て回るだけ（スライドショー）・同じ動きのくり返し・UI が枠の中で生きていない・ずっとふわふわ
// → 前の場面の部品が、次の場面の部品になる。画面の枠は最初の録画だけ。部品は紙の白の上に大きく、少し傾けて奥行き
// 1. 録画 → 顔にモザイク
// 2. モザイクの1マスに一気に寄る → マスが丸くなって、受験仲間のアイコンに
// 3. 「おつかれ」のスタンプが飛んでくる → 横に伸びて、目標の勉強時間の棒に
// 4. 「D-56」が前へ → 転がって、共有カードの「5時間45分」に
// 5. いちばん高い棒が上へ伸びる → 縦長になって Vlog の動画に
// 6. 今日 → 今週 → 今月 → 今年（1 → 7 → 31 → 365 マスに分かれる。だんだん速く）
// 7. 365 マスが波のように飛んで、1年の草のマスに → 言葉とロゴ

export const PROTO6_FRAMES = 1200;

const W = 1080;
const H = 1920;
const INK = UI.ink;
const RED = UI.red;

type Feel = { damping: number; stiffness: number; mass: number };
const SNAPPY: Feel = { damping: 13, stiffness: 210, mass: 0.6 };
const BOUNCY: Feel = { damping: 9, stiffness: 240, mass: 0.55 };
const HEAVY: Feel = { damping: 24, stiffness: 80, mass: 1.5 };
const SOFT: Feel = { damping: 30, stiffness: 120, mass: 1 };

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
type Rect = { x: number; y: number; w: number; h: number };
const mixRect = (a: Rect, b: Rect, t: number): Rect => ({ x: mix(a.x, b.x, t), y: mix(a.y, b.y, t), w: mix(a.w, b.w, t), h: mix(a.h, b.h, t) });
const boxStyle = (r: Rect): React.CSSProperties => ({ position: 'absolute', left: r.x, top: r.y, width: r.w, height: r.h });

// 拍手の線のアイコン（アプリのスタンプ「おつかれ」と同じ hands.clap に寄せる）
const ClapIcon: React.FC<{ size: number; color: string }> = ({ size, color }) => (
  <svg viewBox="0 0 40 40" width={size} height={size} fill="none" stroke={color} strokeWidth={3} strokeLinecap="round" strokeLinejoin="round">
    <path d="M14 30 L8 21 A2.5 2.5 0 0 1 12 18 L16 23" />
    <path d="M16 23 L11 13 A2.5 2.5 0 0 1 15.5 11 L20 19" />
    <path d="M20 19 L17 10 A2.5 2.5 0 0 1 21.5 8.5 L26 20 L27 16 A2.5 2.5 0 0 1 31.5 17 L30 26 A9 9 0 0 1 14 30" />
    <path d="M30 6 L31 3 M34 9 L37 8 M33 13 L36 14" />
  </svg>
);

// 紙の白の上の、少し傾いた白いカード
const Card3D: React.FC<{ rect: Rect; tiltX?: number; tiltY?: number; opacity?: number; children?: React.ReactNode; style?: React.CSSProperties }> = ({ rect, tiltX = 0, tiltY = 0, opacity = 1, children, style }) => (
  <div style={{ ...boxStyle(rect), background: UI.card, borderRadius: 48, boxShadow: '0 40px 90px rgba(46,58,70,0.14)', transform: `perspective(2200px) rotateX(${tiltX}deg) rotateY(${tiltY}deg)`, opacity, ...style }}>{children}</div>
);

// ---- 時刻表 ----
const T = {
  pull: 24, press: 88, rec: 96, toggle: 136, mosaic: 160,
  dive: 196,                 // モザイクの1マスへ寄る
  buddies: 236, stamp: 300, stretch: 360,
  goal: 376, flip: 386, toNumber: 504, share: 532,
  barUp: 660, vlog: 700, week: 748, month: 792, year: 822,
  grass: 870, words: 1000, logo: 1076,
};

// 部品の位置
const FACE = { x: 600, y: 610 };                                  // モザイクの顔のあたり（録画画面の座標）
const AVATAR: Rect = { x: 150, y: 640, w: 130, h: 130 };          // 受験仲間の1人目のアイコン
const BUDDY_CARD: Rect = { x: 80, y: 520, w: 920, h: 520 };
const STAMP: Rect = { x: 610, y: 560, w: 340, h: 116 };
const GOAL_CARD: Rect = { x: 80, y: 560, w: 920, h: 760 };
const GOAL_BAR: Rect = { x: 140, y: 1076, w: 800, h: 22 };
const SHARE_CARD: Rect = { x: 80, y: 360, w: 920, h: 1240 };
const BAR_AREA = { x: 160, y: 900, w: 760, h: 380 };
const THUMB: Rect = { x: 240, y: 480, w: 600, h: 1066 };
const TILE_AREA = { x: 80, y: 460, w: 920 };
const YEAR_CARD: Rect = { x: 80, y: 600, w: 920, h: 760 };
const GRID = { x: 540 - (53 * 15 - 3) / 2, y: 1040, cell: 12, step: 15 };

const WEEK_BARS = [0.55, 0.3, 0.95, 0.15, 0.45, 0.2, 0.65];
const TALL = 2;
const THUMBS = ['assets/tl-morning-mosaic.jpg', 'assets/ev-night-mosaic.jpg', 'assets/ev-morning-mosaic.jpg', 'assets/ev-stretch-mosaic.jpg', 'assets/photo-home-day-mosaic.jpg'];

export const Proto6: React.FC = () => {
  useUIFonts();
  const frame = useCurrentFrame();
  return (
    <AbsoluteFill style={{ background: UI.paper, overflow: 'hidden' }}>
      {frame < T.buddies && <Recording />}
      {frame >= T.dive && frame < T.goal + 30 && <Buddies />}
      {frame >= T.stretch && frame < T.share + 30 && <Goal />}
      {frame >= T.toNumber && frame < T.vlog + 20 && <Share />}
      {frame >= T.barUp && frame < T.grass + 140 && <Vlog />}
      {frame >= T.grass - 10 && <Year />}
    </AbsoluteFill>
  );
};

// ---- 1〜2. 録画 → モザイク → 1マスへ寄る ----
const Recording: React.FC = () => {
  const frame = useCurrentFrame();
  const s = useSpring();
  const pop = s(0, 28, BOUNCY);
  const pull = s(T.pull, 58, HEAVY);
  const press = s(T.press, 8, SNAPPY) * (1 - s(T.rec, 14, BOUNCY));
  const recording = frame >= T.rec;
  const morph = s(T.rec, 18, BOUNCY);
  const secs = recording ? Math.min(10799, Math.floor(Math.pow((frame - T.rec) / 60, 3) * 3 * 3600 + (frame - T.rec) / 6)) : 0;
  const timer = recording ? `${Math.floor(secs / 3600)}:${String(Math.floor(secs / 60) % 60).padStart(2, '0')}:${String(secs % 60).padStart(2, '0')}` : '00:00';
  const toggleIn = s(T.toggle, 20, SNAPPY);
  const toggleOn = s(T.toggle + 16, 12, SNAPPY);
  const mosaic = s(T.mosaic, 24, BOUNCY);
  const BUTTON_Y = H - 130 - 98;
  // 寄る：加速だけ（ためて、一気に）。顔の1マスへ
  const dive = easeIn(lin(frame, T.dive, 36));
  const diveScale = Math.exp(mix(0, Math.log(22), dive));
  const open = Math.pow(4.2, 1 - pull);
  return (
    <AbsoluteFill style={{ transformOrigin: `${FACE.x}px ${FACE.y}px`, transform: `scale(${diveScale})` }}>
      <div style={{ position: 'absolute', inset: 0, transformOrigin: `540px ${BUTTON_Y}px`, transform: `translateY(${(960 - BUTTON_Y) * (1 - pull)}px) scale(${open})` }}>
        <RecordingScreen height={H} recording={recording} timer={timer} press={press} morph={morph} blink={Math.floor(frame / 15) % 2 === 0}>
          <div style={{ position: 'absolute', inset: 0 }}>
            <OffthreadVideo src={staticFile('assets/study-timelapse.mp4')} muted style={{ position: 'absolute', width: '100%', height: '100%', objectFit: 'cover' }} />
            <div style={{ position: 'absolute', inset: 0, opacity: clamp01(mosaic * 1.3) }}>
              <OffthreadVideo src={staticFile('assets/study-timelapse-mosaic.mp4')} muted style={{ position: 'absolute', width: '100%', height: '100%', objectFit: 'cover' }} />
            </div>
          </div>
        </RecordingScreen>
        <div style={{ position: 'absolute', left: 120, right: 120, top: 980, padding: '30px 40px', borderRadius: 36, background: 'rgba(255,255,255,0.95)', display: 'flex', alignItems: 'center', justifyContent: 'space-between', fontFamily: UI_JP, fontWeight: 500, fontSize: 40, color: INK, opacity: toggleIn * (1 - lin(frame, T.dive - 10, 8)), transform: `translateY(${(1 - toggleIn) * 60}px) scale(${mix(0.9, 1, toggleIn)})`, boxShadow: '0 20px 50px rgba(0,0,0,0.18)' }}>
          顔にモザイク
          <div style={{ width: 128, height: 76, borderRadius: 38, background: toggleOn > 0.5 ? UI.acc : '#E3E9EF', position: 'relative' }}>
            <div style={{ position: 'absolute', top: 6, left: mix(6, 58, toggleOn), width: 64, height: 64, borderRadius: 32, background: 'white', boxShadow: '0 3px 8px rgba(0,0,0,0.2)' }} />
          </div>
        </div>
        <div style={{ position: 'absolute', inset: -2000, background: UI.paper, opacity: 1 - clamp01(pull * 2.5) }} />
        {pull < 0.4 && <div style={{ position: 'absolute', left: 540 - 78, top: BUTTON_Y - 78, width: 156, height: 156, borderRadius: 78, background: RED, transform: `scale(${pop})` }} />}
      </div>
      {/* 寄った先のマス（モザイクの色の正方形） */}
      {frame >= T.dive && <div style={{ position: 'absolute', left: FACE.x - 40, top: FACE.y - 40, width: 80, height: 80, background: '#E7C8B4', opacity: lin(frame, T.dive + 4, 10) }} />}
    </AbsoluteFill>
  );
};

// ---- 2〜3. 受験仲間（マス → アイコン、スタンプ） ----
const Buddies: React.FC = () => {
  const frame = useCurrentFrame();
  const s = useSpring();
  // 画面いっぱいのマス（モザイクの色）→ 色が空色に、角が丸くなって、アイコンの位置へ縮む
  const fill = lin(frame, T.dive + 14, 10);            // 寄りきる前に、画面をマスの色で埋める（寄った先のマスが画面からはみ出さないうちに）
  const shrink = s(T.buddies, 30, SNAPPY);
  const full: Rect = { x: -40, y: -40, w: W + 80, h: H + 80 };
  const icon = mixRect(full, AVATAR, shrink);
  const radius = mix(0, AVATAR.w / 2, shrink);
  const color = shrink < 0.3 ? '#E7C8B4' : '#CFE0F0';
  const card = s(T.buddies + 10, 28, SOFT);
  const row2 = s(T.buddies + 26, 22, SNAPPY);
  const stamp = s(T.stamp, 26, BOUNCY);
  // スタンプが横に伸びて、目標の棒になる。カードは下へ落ちる
  const stretch = s(T.stretch, 24, SNAPPY);
  const drop = easeIn(lin(frame, T.stretch, 24));
  const minutes = 72 + Math.floor(lin(frame, T.buddies, 140) * 8);
  const stampRect = mixRect(STAMP, GOAL_BAR, stretch);
  return (
    <AbsoluteFill>
      {frame < T.buddies + 12 && <div style={{ position: 'absolute', inset: 0, background: '#E7C8B4', opacity: fill * (1 - lin(frame, T.buddies, 10)) }} />}
      <div style={{ position: 'absolute', inset: 0, transform: `translateY(${drop * 900}px) rotate(${drop * 6}deg)`, opacity: 1 - drop }}>
        <Card3D rect={BUDDY_CARD} tiltX={mix(12, 4, card)} tiltY={-6 + 3 * Math.sin(frame / 60)} opacity={card} style={{ transformOrigin: '50% 0%' }}>
          <div style={{ position: 'absolute', left: 70, top: 50, fontFamily: UI_SERIF, fontStyle: 'italic', fontSize: 44, color: UI.sub }}>studying now ✦</div>
          <div style={{ position: 'absolute', left: 230, top: 150, fontFamily: UI_JP, fontWeight: 700, fontSize: 52, color: INK }}>はると<span style={{ display: 'inline-block', width: 18, height: 18, borderRadius: 9, background: '#5BC98A', marginLeft: 18, opacity: Math.floor(frame / 20) % 2 ? 1 : 0.4 }} /></div>
          <div style={{ position: 'absolute', left: 230, top: 222, fontFamily: UI_JP, fontSize: 40, color: UI.sub, fontVariantNumeric: 'tabular-nums' }}>{Math.floor(minutes / 60)}時間{minutes % 60}分経過</div>
          <div style={{ position: 'absolute', left: 70, right: 70, top: 330, height: 2, background: UI.line }} />
          <div style={{ position: 'absolute', left: 70, top: 370, display: 'flex', alignItems: 'center', gap: 34, opacity: row2, transform: `translateX(${(1 - row2) * 120}px)` }}>
            <div style={{ width: 110, height: 110, borderRadius: 55, background: '#F2DCD6' }} />
            <div>
              <div style={{ fontFamily: UI_JP, fontWeight: 700, fontSize: 48, color: INK }}>みお</div>
              <div style={{ fontFamily: UI_JP, fontSize: 38, color: UI.sub }}>25分経過</div>
            </div>
          </div>
        </Card3D>
      </div>
      {/* アイコン（マスから変わったもの） */}
      <div style={{ ...boxStyle(icon), borderRadius: radius, background: color, opacity: 1 - drop, transform: `translateY(${drop * 900}px)` }}>
        {shrink > 0.6 && <div style={{ position: 'absolute', inset: 0, display: 'flex', alignItems: 'center', justifyContent: 'center', fontFamily: UI_MINCHO, fontWeight: 600, fontSize: 60, color: UI.deep, opacity: lin(shrink, 0.6, 0.4) }}>は</div>}
      </div>
      {/* スタンプ「おつかれ」：右上から飛んできて、ぽんと貼り付く → 横に伸びて棒に */}
      {frame >= T.stamp && (
        <div style={{ ...boxStyle(stampRect), borderRadius: mix(58, 11, stretch), background: stretch > 0.2 ? UI.acc : 'white', boxShadow: stretch > 0.2 ? undefined : '0 20px 50px rgba(46,58,70,0.2)', display: 'flex', alignItems: 'center', justifyContent: 'center', gap: 18,
          transform: `translate(${(1 - stamp) * 300}px, ${(1 - stamp) * -500}px) rotate(${(1 - stamp) * 30 - 6 * (1 - stretch)}deg) scale(${frame < T.stretch ? mix(0.4, 1, stamp) : 1})`, opacity: clamp01(stamp * 3) }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: 18, opacity: 1 - lin(stretch, 0, 0.3) }}>
            <ClapIcon size={64} color={UI.deep} />
            <span style={{ fontFamily: UI_JP, fontWeight: 700, fontSize: 48, color: UI.deep }}>おつかれ</span>
          </div>
        </div>
      )}
    </AbsoluteFill>
  );
};

// ---- 3〜4. 目標（棒のまわりにカードが組み上がる。D-120 → D-56） ----
const Goal: React.FC = () => {
  const frame = useCurrentFrame();
  const s = useSpring();
  const card = s(T.goal, 26, SOFT);
  const count = easeOut(lin(frame, T.flip, 70));
  const days = Math.round(mix(120, 56, count));
  const land = s(T.flip + 70, 20, BOUNCY);
  const hours = s(T.goal + 10, 60, SOFT);
  const score = s(T.goal + 30, 50, SOFT);
  // 「56」が前へ飛び出す（重いカメラのように、速く動き出して止まる）→ 共有カードの数字へ
  const out = easeIn(lin(frame, T.toNumber, 20));
  const leave = lin(frame, T.toNumber, 16);
  return (
    <AbsoluteFill>
      <Card3D rect={GOAL_CARD} tiltX={mix(-10, 3, card)} tiltY={4 * Math.sin(frame / 70)} opacity={card * (1 - leave)}>
        <div style={{ position: 'absolute', left: 60, right: 60, top: 50, display: 'flex', justifyContent: 'space-between', fontFamily: UI_SERIF, fontStyle: 'italic', fontSize: 44, color: UI.sub }}><span>my goal ✦</span><span style={{ fontStyle: 'normal', fontFamily: UI_SANS, fontSize: 34 }}>1/5</span></div>
        <div style={{ position: 'absolute', right: 60, top: 220, fontFamily: UI_MINCHO, fontWeight: 600, fontSize: 64, color: INK, opacity: lin(frame, T.goal + 10, 12) }}>TOEIC 800点</div>
        <div style={{ position: 'absolute', left: 60, top: 470, fontFamily: UI_JP, fontSize: 38, color: UI.sub }}>勉強時間</div>
        <div style={{ position: 'absolute', right: 60, top: 460, fontFamily: UI_JP, fontSize: 48, color: INK, fontVariantNumeric: 'tabular-nums' }}>{Math.round(10 + 96 * hours)} / 300時間</div>
        <div style={{ position: 'absolute', left: 60, top: 600, fontFamily: UI_JP, fontSize: 38, color: UI.sub }}>過去問の最高点</div>
        <div style={{ position: 'absolute', right: 60, top: 590, fontFamily: UI_JP, fontSize: 48, color: INK, fontVariantNumeric: 'tabular-nums' }}>{Math.round(600 + 115 * score)} / 800点</div>
        <div style={{ position: 'absolute', left: 60, right: 60, top: 670, height: 22, borderRadius: 11, background: UI.line }}><div style={{ width: `${((600 + 115 * score) / 800) * 100}%`, height: '100%', borderRadius: 11, background: UI.acc }} /></div>
      </Card3D>
      {/* 勉強時間の棒（スタンプから伸びたもの）の、まだ伸びていないところ */}
      <div style={{ ...boxStyle(GOAL_BAR), borderRadius: 11, background: UI.line, opacity: card * (1 - leave), zIndex: -1 }} />
      <div style={{ position: 'absolute', left: GOAL_BAR.x, top: GOAL_BAR.y, height: GOAL_BAR.h, width: GOAL_BAR.w * mix(1, (10 + 96 * hours) / 300, clamp01(card * 2)), borderRadius: 11, background: UI.acc, opacity: 1 - leave }} />
      {/* D-56 */}
      <div style={{ position: 'absolute', left: 140, top: 640, fontFamily: UI_MINCHO, fontWeight: 600, color: UI.deep, lineHeight: 1, opacity: card * (1 - lin(frame, T.toNumber + 14, 10)),
        transformOrigin: '30% 60%', transform: `translate(${out * 260}px, ${out * -40}px) scale(${mix(1, 1.6, out)})` }}>
        <span style={{ fontSize: 80, opacity: 1 - out }}>D-</span>
        <span style={{ fontSize: 240, display: 'inline-block', fontVariantNumeric: 'tabular-nums', transform: `scale(${mix(1.14, 1, land)})`, transformOrigin: 'left bottom' }}>{days}</span>
      </div>
    </AbsoluteFill>
  );
};

// ---- 4〜5. 共有カード（数字が転がって 5時間45分、棒が伸びる → いちばん高い棒が上へ） ----
const Share: React.FC = () => {
  const frame = useCurrentFrame();
  const s = useSpring();
  const card = s(T.share - 4, 28, SNAPPY);
  // 数字：56 から 0 へ転がり落ちて、5時間45分まで数え上がる
  const roll = easeOut(lin(frame, T.share, 64));
  const minutes = Math.round(345 * roll);
  const drop = easeIn(lin(frame, T.barUp + 6, 26));
  const barUp = s(T.barUp, 34, SNAPPY);
  const barW = 64;
  const gap = (BAR_AREA.w - barW * 7) / 6;
  return (
    <AbsoluteFill>
      <div style={{ position: 'absolute', inset: 0, transform: `translateY(${drop * 1200}px) rotate(${-drop * 8}deg)`, opacity: 1 - drop }}>
        <Card3D rect={SHARE_CARD} tiltX={mix(14, 2, card)} tiltY={-3 * Math.sin(frame / 60)} opacity={card} style={{ transformOrigin: '50% 30%' }}>
          <div style={{ position: 'absolute', left: 64, right: 64, top: 56, display: 'flex', justifyContent: 'space-between', fontFamily: UI_MINCHO, fontWeight: 600, fontSize: 44, color: UI.deep }}><span>StudyReel</span><span style={{ fontFamily: UI_SANS, fontWeight: 400, fontSize: 32, color: UI.sub }}>1/3 – 1/9</span></div>
          <div style={{ position: 'absolute', left: 64, top: 170, fontFamily: UI_JP, fontSize: 40, color: UI.sub }}>今週の勉強</div>
          <div style={{ position: 'absolute', left: 60, top: 220, fontFamily: UI_MINCHO, fontWeight: 600, fontSize: 170, color: INK, lineHeight: 1.1, fontVariantNumeric: 'tabular-nums' }}>{Math.floor(minutes / 60)}<span style={{ fontSize: 76 }}>時間</span>{minutes % 60}<span style={{ fontSize: 76 }}>分</span></div>
          {[['数学', '3時間35分'], ['物理', '1時間20分'], ['英語', '50分']].map(([sub, t], i) => (
            <div key={sub} style={{ position: 'absolute', left: 64, right: 64, top: 960 + i * 70, display: 'flex', justifyContent: 'space-between', fontFamily: UI_JP, fontSize: 40, color: INK, opacity: lin(frame, T.share + 50 + i * 5, 10) }}><span>{sub}</span><span>{t}</span></div>
          ))}
        </Card3D>
        {/* 曜日の棒：カードの上に立ち上がる */}
        {WEEK_BARS.map((v, i) => {
          if (i === TALL && frame >= T.barUp) return null;
          const g = s(T.share + 14 + i * 5, 26, BOUNCY);
          const h = BAR_AREA.h * v * g;
          return <div key={i} style={{ position: 'absolute', left: BAR_AREA.x + i * (barW + gap), top: BAR_AREA.y + BAR_AREA.h - h, width: barW, height: h, borderRadius: 32, background: i === TALL ? UI.deep : UI.acc, opacity: card }} />;
        })}
      </div>
      {/* いちばん高い棒が上へ伸びて、縦長の Vlog の枠になる */}
      {(() => {
        const g = s(T.share + 14 + TALL * 5, 26, BOUNCY);
        const h = BAR_AREA.h * WEEK_BARS[TALL] * g;
        const bar: Rect = { x: BAR_AREA.x + TALL * (barW + gap), y: BAR_AREA.y + BAR_AREA.h - h, w: barW, h };
        const r = mixRect(bar, THUMB, barUp);
        return <div style={{ ...boxStyle(r), borderRadius: mix(32, 44, barUp), background: UI.deep, opacity: card }} />;
      })()}
    </AbsoluteFill>
  );
};

// ---- 5〜6. Vlog（今日 → 今週 → 今月 → 今年。分かれて増える） ----
const PERIODS = ['今日', '今週', '今月', '今年'];
const COUNTS = [1, 7, 31, 365];
const tileLayout = (n: number) => {
  if (n === 1) return { cols: 1, w: THUMB.w, h: THUMB.h, x0: THUMB.x, y0: THUMB.y, gap: 0 };
  const cols = n === 7 ? 4 : n === 31 ? 6 : 19;
  const gap = n === 365 ? 4 : 14;
  const w = (TILE_AREA.w - gap * (cols - 1)) / cols;
  return { cols, w, h: w * 1.4, x0: TILE_AREA.x, y0: TILE_AREA.y, gap };
};
const tileRect = (i: number, n: number): Rect => {
  const L = tileLayout(n);
  return { x: L.x0 + (i % L.cols) * (L.w + L.gap), y: L.y0 + Math.floor(i / L.cols) * (L.h + L.gap), w: L.w, h: L.h };
};
const gridRect = (d: number): Rect => ({ x: GRID.x + Math.floor(d / 7) * GRID.step, y: GRID.y + (d % 7) * GRID.step, w: GRID.cell, h: GRID.cell });

const usePeriod = () => {
  const frame = useCurrentFrame();
  const s = useSpring();
  const marks = [T.vlog, T.week, T.month, T.year];
  const idx = marks.reduce((acc, at, i) => (frame >= at ? i : acc), 0);
  const t = idx === 0 ? 1 : s(marks[idx], 14, SNAPPY);
  return { idx, t };
};

const Vlog: React.FC = () => {
  const frame = useCurrentFrame();
  const s = useSpring();
  const { idx, t } = usePeriod();
  const pill = s(T.vlog, 22, SNAPPY);
  const leave = lin(frame, T.grass - 6, 12);
  const n = COUNTS[idx];
  const prevN = COUNTS[Math.max(0, idx - 1)];
  return (
    <AbsoluteFill>
      {/* 期間の切り替え */}
      <div style={{ position: 'absolute', left: 80, right: 80, top: 280, height: 110, borderRadius: 999, background: UI.line, padding: 10, boxSizing: 'border-box', opacity: pill * (1 - leave), transform: `translateY(${(1 - pill) * -60}px)` }}>
        <div style={{ position: 'absolute', top: 10, bottom: 10, left: `calc(10px + ${mix(Math.max(0, idx - 1), idx, t)} * (100% - 20px) / 4)`, width: 'calc((100% - 20px) / 4)', borderRadius: 999, background: 'white', boxShadow: '0 4px 14px rgba(0,0,0,0.08)' }} />
        <div style={{ position: 'relative', display: 'flex', height: '100%' }}>
          {PERIODS.map((p) => <div key={p} style={{ flex: 1, display: 'flex', alignItems: 'center', justifyContent: 'center', fontFamily: UI_JP, fontWeight: 700, fontSize: 42, color: INK }}>{p}</div>)}
        </div>
      </div>
      {/* 動画・マス：前の数から分かれて増える（新しいマスは、親のマスの位置から出てくる） */}
      {Array.from({ length: n }, (_, i) => {
        if (frame >= T.grass - 10) return null;
        const to = tileRect(i, n);
        const parent = Math.min(prevN - 1, Math.floor((i * prevN) / n));
        const from = idx === 0 ? THUMB : tileRect(parent, prevN);
        const delay = n === 365 ? (i % 19) * 0.004 + Math.floor(i / 19) * 0.006 : i * 0.03;
        const r = mixRect(from, to, clamp01(t * (1 + delay * 8) - delay * 8));
        const isVideo = n === 1;
        return (
          <div key={`${n}-${i}`} style={{ ...boxStyle(r), borderRadius: n === 365 ? 5 : n === 31 ? 14 : 30, overflow: 'hidden', background: UI.deep }}>
            {isVideo ? (
              <OffthreadVideo src={staticFile('assets/study-timelapse-mosaic.mp4')} muted startFrom={80} style={{ width: '100%', height: '100%', objectFit: 'cover', opacity: lin(frame, T.vlog - 10, 14) }} />
            ) : (
              <div style={{ width: '100%', height: '100%', backgroundImage: `url(${staticFile(THUMBS[i % THUMBS.length])})`, backgroundSize: 'cover', backgroundPosition: 'center' }} />
            )}
          </div>
        );
      })}
      {/* 日数 */}
      <div style={{ position: 'absolute', right: 90, top: 1740, fontFamily: UI_MINCHO, fontWeight: 600, fontSize: 64, color: INK, opacity: pill * (1 - leave), fontVariantNumeric: 'tabular-nums' }}>{n}<span style={{ fontSize: 36 }}>日分</span></div>
    </AbsoluteFill>
  );
};

// ---- 6〜7. 365 マスが波のように飛んで、1年の草へ → 言葉とロゴ ----
const Year: React.FC = () => {
  const frame = useCurrentFrame();
  const s = useSpring();
  const card = s(T.grass + 10, 30, SOFT);
  const days = Math.round(easeOut(lin(frame, T.grass + 10, 70)) * 247);
  const words = s(T.words, 34, SOFT);
  const words2 = s(T.words + 12, 34, SOFT);
  const logo = s(T.logo, 40, SOFT);
  const settle = s(T.words - 20, 40, HEAVY);
  return (
    <AbsoluteFill>
      <div style={{ position: 'absolute', inset: 0, transform: `translateY(${-160 * settle}px) scale(${mix(1, 0.92, settle)})`, transformOrigin: '50% 40%' }}>
        <Card3D rect={YEAR_CARD} tiltX={mix(-12, 6, card)} opacity={card}>
          <div style={{ position: 'absolute', left: 64, right: 64, top: 56, display: 'flex', justifyContent: 'space-between' }}>
            <span style={{ fontFamily: UI_MINCHO, fontWeight: 600, fontSize: 48, color: UI.deep }}>StudyReel</span>
            <span style={{ fontFamily: UI_SANS, fontSize: 38, color: UI.sub }}>2027</span>
          </div>
          <div style={{ position: 'absolute', left: 64, top: 170, fontFamily: UI_JP, fontSize: 40, color: UI.sub }}>勉強した日</div>
          <div style={{ position: 'absolute', left: 58, top: 210, fontFamily: UI_MINCHO, fontWeight: 600, fontSize: 210, color: INK, lineHeight: 1.05, fontVariantNumeric: 'tabular-nums' }}>{days}<span style={{ fontSize: 80 }}>日</span></div>
        </Card3D>
        {/* マス：Vlog の 365 マスの位置から、草の位置へ（列ごとに少しずつ遅れて、波のように） */}
        {Array.from({ length: 365 }, (_, d) => {
          const week = Math.floor(d / 7);
          const go = easeOut(clamp01((frame - T.grass - week * 0.9) / 34));
          const r = mixRect(tileRect(d, 365), gridRect(d), go);
          const level = grassLevel(week, d % 7);
          return (
            <div key={d} style={{ ...boxStyle(r), borderRadius: mix(5, 3, go), overflow: 'hidden', background: GRASS_LEVEL[level] }}>
              <div style={{ width: '100%', height: '100%', backgroundImage: `url(${staticFile(THUMBS[d % THUMBS.length])})`, backgroundSize: 'cover', backgroundPosition: 'center', opacity: 1 - clamp01(go * 1.6) }} />
            </div>
          );
        })}
      </div>
      <div style={{ position: 'absolute', left: 0, right: 0, top: 1300, textAlign: 'center', fontFamily: 'Anton, sans-serif', color: INK, fontSize: 150, lineHeight: 1.02 }}>
        <div style={{ opacity: words * (1 - logo), transform: `translateY(${(1 - words) * 50}px)` }}>ONE YEAR.</div>
        <div style={{ opacity: words2 * (1 - logo), transform: `translateY(${(1 - words2) * 50}px)` }}>ONE REEL.</div>
      </div>
      <div style={{ position: 'absolute', left: 0, right: 0, top: 1420, textAlign: 'center', opacity: logo, transform: `translateY(${(1 - logo) * 40}px)` }}>
        <div style={{ display: 'inline-flex', alignItems: 'center', gap: 26 }}>
          <div style={{ width: 50, height: 50, borderRadius: 25, background: '#E8463A', transform: `scale(${logo})` }} />
          <div style={{ fontFamily: UI_MINCHO, fontWeight: 600, fontSize: 130, color: INK }}>StudyReel</div>
        </div>
      </div>
    </AbsoluteFill>
  );
};
