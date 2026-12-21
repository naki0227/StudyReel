import React from 'react';
import { AbsoluteFill, OffthreadVideo, spring, staticFile, useCurrentFrame, useVideoConfig } from 'remotion';
import { AdLang, AdLangContext, GRASS_LEVEL, grassLevel, RecordingScreen, StatusBar, UI, UI_JP, UI_MINCHO, UI_SANS, UI_SERIF, useCopy, useUIFonts } from './AppUI';

// 広告の試作7（キャラクターなし）：アプリの本当の流れに沿ってつなぐ。縦 1080×1920・60fps・20秒
// 試作6へのダメ出し：部品が別の場所へ飛んでいくだけで次につながって見えない／モザイクのマスに寄って画面が肌色で埋まる演出が合わない
// → アプリの中で実際に起きる画面の動きを、気持ちよく見せる。部品は画面の同じ場所にとどまり、次の画面がそのまわりに組み上がる
// 1. 録画（赤い丸 → 録画ボタン → 録画 → 顔にモザイク）
// 2. 停止 → 録画画面がそのまま縮んで、ホームの「撮った日」のいちばん上のカードに。ホームがまわりに広がる
// 3. ホームを上へ：目標の「D-56」と今日の「2h 25m」
// 4. 「共有する」→ 共有のシートが下からせり上がる。「2h 25m」がシートの数字に → 今週に切り替えて 5時間45分
// 5. シートを閉じて、撮った日のカードが寄り集まり、Vlog の1本に → 今日・今週・今月・今年（1 → 7 → 31 → 365）
// 6. 365 マスが1年の草に → 言葉とロゴ

export const PROTO7_FRAMES = 1320;

const W = 1080;
const H = 1920;
const INK = UI.ink;
const RED = UI.red;

type Feel = { damping: number; stiffness: number; mass: number };
const SNAPPY: Feel = { damping: 14, stiffness: 210, mass: 0.6 };
const BOUNCY: Feel = { damping: 9, stiffness: 240, mass: 0.55 };
const HEAVY: Feel = { damping: 26, stiffness: 90, mass: 1.4 };
const SHEET: Feel = { damping: 22, stiffness: 170, mass: 0.9 };   // iOS のシートに近い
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
const box = (r: Rect): React.CSSProperties => ({ position: 'absolute', left: r.x, top: r.y, width: r.w, height: r.h });

const T = {
  pull: 24, press: 88, rec: 96, toggle: 136, mosaic: 160,
  stop: 204, shrink: 214, home: 222,
  scrollTop: 276, tapShare: 368, sheet: 378, week: 440,
  sheetDown: 520, vlogTap: 556, vlogSheet: 566,
  vlog: 680, week2: 760, month: 800, year: 828,
  grass: 880, words: 1000, icon: 1076,
};

// ---- ホームの中の位置（ホームの上端からの y。スクロールで全体が動く） ----
const HOME = {
  goal: { x: 54, y: 290, w: 972, h: 520 },
  today: { y: 860 },
  shareLink: { x: 760, y: 1000, w: 260, h: 60 },
  books: { y: 1110 },
  month: { y: 1440 },
  rows: (i: number) => ({ dateX: 70, card: { x: 250, y: 1510 + i * 520, w: 776, h: 470 } }),
};
const ROWS = 5;
// スクロール量（ホームの y から画面の y を引く量）
const SCROLL_FIRST = HOME.rows(0).card.y - 640;   // 撮った日のいちばん上が画面の真ん中あたり
// 3.0 のホームには、今日の勉強時間の上に「Vlogを作る」がある。そのぶん下の部品をずらす
const V3_BUTTON = { y: HOME.today.y, h: 110 };
const homeOffset = (edition: AdEdition) => (edition === 'v3' ? V3_BUTTON.h + 40 : 0);

const THUMBS = ['assets/tl-morning-mosaic.jpg', 'assets/ev-night-mosaic.jpg', 'assets/ev-morning-mosaic.jpg', 'assets/ev-stretch-mosaic.jpg', 'assets/photo-home-day-mosaic.jpg'];
const WEEK = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
const DAY_MIN = [145, 50, 98, 72, 120];

// edition：v3 は 3.0 が出てから流す版。pre3 は 3.0 の前に流す版
// （日本のストアの名前がスタディリールになるのは 3.0 から。今月・今年の Vlog が無料になるのも 3.0 から）
export type AdEdition = 'v3' | 'pre3';
const EditionContext = React.createContext<AdEdition>('v3');

export const Proto7: React.FC<{ lang?: AdLang; edition?: AdEdition }> = ({ lang = 'ja', edition = 'v3' }) => {
  useUIFonts();
  const frame = useCurrentFrame();
  return (
    <AdLangContext.Provider value={lang}>
    <EditionContext.Provider value={edition}>
    <AbsoluteFill style={{ background: UI.paper, overflow: 'hidden' }}>
      {frame >= T.home - 4 && frame < T.vlog + 30 && <Home />}
      {frame < T.shrink + 60 && <Recording />}
      {frame >= T.tapShare && frame < T.sheetDown + 40 && <ShareSheet />}
      {edition === 'v3' && frame >= T.vlogSheet - 4 && frame < T.grass + 10 && <VlogSheet><VlogScreen /></VlogSheet>}
      {edition === 'v3' && frame >= T.grass - 10 && <Year />}
      {/* 3.0 の前：有料の「今年の Vlog」と1年の草は出さない。今月のあと、1本の Vlog に戻して共有するところを見せる */}
      {edition === 'pre3' && frame >= T.vlogSheet - 4 && frame < PRE3_POST + 100 && <VlogSheet><VlogScreen /></VlogSheet>}
      {edition === 'pre3' && frame >= PRE3_POST && <PostPre3 />}
    </AbsoluteFill>
    </EditionContext.Provider>
    </AdLangContext.Provider>
  );
};

const useScroll = () => {
  const frame = useCurrentFrame();
  const s = useSpring();
  const toTop = s(T.scrollTop, 60, HEAVY);
  const off = homeOffset(React.useContext(EditionContext));
  return mix(SCROLL_FIRST + off, 0, toTop) + (frame < 0 ? 0 : 0);
};

// ---- 1〜2. 録画 → 停止 → ホームのカードに縮む ----
const Recording: React.FC = () => {
  const c = useCopy();
  const frame = useCurrentFrame();
  const s = useSpring();
  const pop = s(0, 28, BOUNCY);
  const pull = s(T.pull, 58, HEAVY);
  const press = s(T.press, 8, SNAPPY) * (1 - s(T.rec, 14, BOUNCY));
  const stopPress = s(T.stop, 6, SNAPPY) * (1 - s(T.stop + 6, 12, BOUNCY));
  const recording = frame >= T.rec;
  const morph = s(T.rec, 18, BOUNCY);
  const secs = recording ? Math.min(8700, Math.floor(Math.pow(clamp01((frame - T.rec) / 90), 3) * 8700 + (frame - T.rec) / 6)) : 0;
  const timer = recording ? `${Math.floor(secs / 3600)}:${String(Math.floor(secs / 60) % 60).padStart(2, '0')}:${String(secs % 60).padStart(2, '0')}` : '00:00';
  const toggleIn = s(T.toggle, 20, SNAPPY);
  const toggleOn = s(T.toggle + 16, 12, SNAPPY);
  const mosaic = s(T.mosaic, 24, BOUNCY);
  const BUTTON_Y = H - 130 - 98;
  // 停止 → いちばん上のカードへ（行き過ぎない重めのばね）。中の映像は動画のまま
  const shrink = s(T.shrink, 44, SOFT);
  const card = HOME.rows(0).card;
  const target: Rect = { x: card.x, y: card.y - SCROLL_FIRST, w: card.w, h: card.h };
  const r = mixRect({ x: 0, y: 0, w: W, h: H }, target, shrink);
  const uiFade = 1 - lin(shrink, 0, 0.35);
  const open = Math.pow(4.2, 1 - pull);
  return (
    <div style={{ ...box(r), borderRadius: mix(0, 34, shrink), overflow: 'hidden', boxShadow: shrink > 0.05 ? '0 30px 70px rgba(46,58,70,0.18)' : undefined }}>
      <div style={{ position: 'absolute', left: (r.w - W) / 2, top: (r.h - H) / 2, width: W, height: H, transform: `scale(${Math.max(r.w / W, r.h / H)})`, transformOrigin: '50% 50%' }}>
        <div style={{ position: 'absolute', inset: 0, transformOrigin: `540px ${BUTTON_Y}px`, transform: `translateY(${(960 - BUTTON_Y) * (1 - pull)}px) scale(${open})` }}>
          <RecordingScreen height={H} recording={recording} timer={timer} press={recording ? stopPress : press} morph={morph} blink={Math.floor(frame / 15) % 2 === 0}>
            <div style={{ position: 'absolute', inset: 0 }}>
              <OffthreadVideo src={staticFile('assets/study-timelapse.mp4')} muted style={{ position: 'absolute', width: '100%', height: '100%', objectFit: 'cover' }} />
              <div style={{ position: 'absolute', inset: 0, opacity: clamp01(mosaic * 1.3) }}>
                <OffthreadVideo src={staticFile('assets/study-timelapse-mosaic.mp4')} muted style={{ position: 'absolute', width: '100%', height: '100%', objectFit: 'cover' }} />
              </div>
            </div>
          </RecordingScreen>
          {/* 縮み始めたら、録画の飾り（ボタンやタイマー）は消えて映像だけが残る */}
          {shrink > 0 && (
            <div style={{ position: 'absolute', inset: 0, opacity: 1 - uiFade }}>
              <OffthreadVideo src={staticFile('assets/study-timelapse-mosaic.mp4')} muted style={{ position: 'absolute', width: '100%', height: '100%', objectFit: 'cover' }} />
            </div>
          )}
          <div style={{ position: 'absolute', left: 120, right: 120, top: 980, padding: '30px 40px', borderRadius: 36, background: 'rgba(255,255,255,0.95)', display: 'flex', alignItems: 'center', justifyContent: 'space-between', fontFamily: UI_JP, fontWeight: 500, fontSize: 40, color: INK, opacity: toggleIn * (1 - lin(frame, T.mosaic + 30, 10)), transform: `translateY(${(1 - toggleIn) * 60}px) scale(${mix(0.9, 1, toggleIn)})`, boxShadow: '0 20px 50px rgba(0,0,0,0.18)' }}>
            {c.faceMosaic}
            <div style={{ width: 128, height: 76, borderRadius: 38, background: toggleOn > 0.5 ? UI.acc : '#E3E9EF', position: 'relative' }}>
              <div style={{ position: 'absolute', top: 6, left: mix(6, 58, toggleOn), width: 64, height: 64, borderRadius: 32, background: 'white', boxShadow: '0 3px 8px rgba(0,0,0,0.2)' }} />
            </div>
          </div>
          <div style={{ position: 'absolute', inset: -2000, background: UI.paper, opacity: 1 - clamp01(pull * 2.5) }} />
          {pull < 0.4 && <div style={{ position: 'absolute', left: 540 - 78, top: BUTTON_Y - 78, width: 156, height: 156, borderRadius: 78, background: RED, transform: `scale(${pop})` }} />}
        </div>
      </div>
      {/* カードになったら、時間の札 */}
      <div style={{ position: 'absolute', right: 22, bottom: 22, padding: '8px 20px', borderRadius: 999, background: 'rgba(30,38,48,0.55)', color: 'white', fontFamily: UI_SANS, fontWeight: 600, fontSize: 30, opacity: lin(shrink, 0.7, 0.3) }}>2h 25m</div>
    </div>
  );
};

// ---- 3〜5. ホーム ----
const Home: React.FC = () => {
  const c = useCopy();
  const frame = useCurrentFrame();
  const s = useSpring();
  const appear = s(T.home, 34, SOFT);
  const scroll = useScroll();
  // 目標の日数：画面に入ってきたら、だんだんゆっくりめくれて 56 に止まる
  const count = easeOut(lin(frame, T.scrollTop + 10, 60));
  const days = Math.round(mix(90, 56, count));
  const land = s(T.scrollTop + 70, 20, BOUNCY);
  const today = Math.round(145 * easeOut(lin(frame, T.scrollTop + 20, 56)));
  const bar = s(T.scrollTop + 26, 50, SOFT);
  const tap = s(T.tapShare, 6, SNAPPY) * (1 - s(T.tapShare + 6, 12, BOUNCY));
  // 共有のシートが出ているあいだ、ホームは少し奥へ（iOS のシート）
  const sheet = s(T.sheet, 30, SHEET) * (1 - s(T.sheetDown, 26, SHEET));
  const edition = React.useContext(EditionContext);
  const off = homeOffset(edition);
  const gather = 0;
  // Vlog を開く：3.0 前は右上の Vlog のアイコン、3.0 はホームの「Vlogを作る」を押す
  const vlogTap = s(T.vlogTap, 6, SNAPPY) * (1 - s(T.vlogTap + 6, 12, BOUNCY));
  const vlogSheet = s(T.vlogSheet, 30, SHEET);
  const ring = edition === 'pre3' ? clamp01((frame - (T.vlogTap - 16)) / 10) * (1 - lin(frame, T.vlogSheet + 4, 10)) : 0;
  return (
    <AbsoluteFill style={{ opacity: appear, transform: `scale(${mix(1.06, 1, appear) * (1 - 0.06 * Math.max(sheet, vlogSheet))})`, borderRadius: 60 * Math.max(sheet, vlogSheet), overflow: 'hidden', background: UI.paper, filter: Math.max(sheet, vlogSheet) > 0 ? `brightness(${1 - 0.25 * Math.max(sheet, vlogSheet)})` : undefined }}>
      <div style={{ position: 'absolute', left: 0, right: 0, top: -scroll }}>
        <div style={{ position: 'absolute', left: 54, top: 150, fontFamily: UI_MINCHO, fontWeight: 600, fontSize: 72, color: INK }}>StudyReel</div>
        <div style={{ position: 'absolute', right: 54, top: 166, display: 'flex', gap: 34 }}>
          {[0, 1, 2, 3].map((i) => (
            <div key={i} style={{ position: 'relative', width: 56, height: 56, transform: i === 0 ? `scale(${1 - 0.15 * vlogTap})` : undefined }}>
              {/* 3.0 前：押す前に Vlog のアイコンを丸で示す */}
              {i === 0 && ring > 0 && <div style={{ position: 'absolute', inset: -18, borderRadius: 46, border: `5px solid ${UI.deep}`, opacity: ring, transform: `scale(${mix(1.4, 1, easeOut(ring))})` }} />}
              <HeaderIcon kind={i} />
            </div>
          ))}
          <div style={{ width: 64, height: 64, marginTop: -6, borderRadius: 32, background: UI.soft, color: UI.deep, fontSize: 50, lineHeight: '60px', textAlign: 'center' }}>＋</div>
        </div>
        {/* 目標のカード */}
        <div style={{ ...box(HOME.goal), background: UI.card, borderRadius: 40, boxShadow: '0 10px 40px rgba(46,58,70,0.06)' }}>
          <div style={{ position: 'absolute', left: 50, right: 50, top: 40, display: 'flex', justifyContent: 'space-between', fontFamily: UI_SERIF, fontStyle: 'italic', fontSize: 40, color: UI.sub }}><span>{c.myGoal}</span><span style={{ fontStyle: 'normal', fontFamily: UI_SANS, fontSize: 32 }}>{c.goalDate}</span></div>
          <div style={{ position: 'absolute', left: 46, top: 100, fontFamily: UI_MINCHO, fontWeight: 600, color: UI.deep, lineHeight: 1 }}>
            <span style={{ fontSize: 70 }}>D-</span>
            <span style={{ fontSize: 190, display: 'inline-block', fontVariantNumeric: 'tabular-nums', transform: `scale(${mix(1.12, 1, land)})`, transformOrigin: 'left bottom' }}>{days}</span>
          </div>
          <div style={{ position: 'absolute', right: 50, top: 170, fontFamily: UI_MINCHO, fontWeight: 600, fontSize: 64, color: INK }}>{c.goalName}</div>
          {[{ l: c.studyTime, v: c.hours(Math.round(10 + 96 * bar), 300), w: (10 + 96 * bar) / 300, y: 320 }, { l: c.bestScore, v: c.points(Math.round(600 + 115 * bar), 800), w: (600 + 115 * bar) / 800, y: 410 }].map((row) => (
            <div key={row.l} style={{ position: 'absolute', left: 50, right: 50, top: row.y }}>
              <div style={{ display: 'flex', justifyContent: 'space-between', fontFamily: UI_JP, fontSize: 32, color: UI.sub }}><span>{row.l}</span><span style={{ color: INK, fontSize: 40, fontVariantNumeric: 'tabular-nums' }}>{row.v}</span></div>
              <div style={{ height: 14, borderRadius: 7, background: UI.line, marginTop: 12 }}><div style={{ width: `${row.w * 100}%`, height: '100%', borderRadius: 7, background: UI.acc }} /></div>
            </div>
          ))}
        </div>
        {/* 3.0：今日の勉強時間の上の「Vlogを作る」 */}
        {edition === 'v3' && (
          <div style={{ position: 'absolute', left: 54, right: 54, top: V3_BUTTON.y, height: V3_BUTTON.h, borderRadius: 999, background: UI.deep, color: 'white', display: 'flex', alignItems: 'center', justifyContent: 'center', gap: 20, fontFamily: UI_JP, fontWeight: 700, fontSize: 42, transform: `scale(${1 - 0.05 * vlogTap})` }}>
            <svg viewBox="0 0 40 40" width={50} height={50} fill="none" stroke="white" strokeWidth={2.6} strokeLinejoin="round"><rect x={9} y={13} width={22} height={18} rx={3} /><path d="M12 9 h16 M15 5 h10" strokeLinecap="round" /></svg>
            {c.makeVlog}
          </div>
        )}
        <div style={{ position: 'absolute', left: 0, right: 0, top: off }}>
        {/* 今日・今週・共有する */}
        <div style={{ position: 'absolute', left: 54, right: 54, top: HOME.today.y, display: 'flex', justifyContent: 'space-between', alignItems: 'baseline', fontFamily: UI_JP, color: INK }}>
          <span style={{ fontSize: 44 }}>{c.today} <TodayTime minutes={today} hidden={frame >= T.sheet && frame < T.sheetDown + 12} /></span>
          <span style={{ fontSize: 34, color: UI.sub }}>{c.goal} 3h 00m</span>
        </div>
        <div style={{ position: 'absolute', left: 54, right: 54, top: HOME.today.y + 100, height: 10, borderRadius: 5, background: UI.line }}><div style={{ width: `${(today / 180) * 100}%`, height: '100%', borderRadius: 5, background: UI.acc }} /></div>
        <div style={{ position: 'absolute', left: 54, top: HOME.today.y + 140, fontFamily: UI_JP, fontSize: 34, color: UI.sub }}>{c.thisWeekShort} 5h 45m</div>
        <div style={{ ...box(HOME.shareLink), display: 'flex', alignItems: 'center', justifyContent: 'flex-end', gap: 12, fontFamily: UI_JP, fontSize: 36, color: UI.deep, transform: `scale(${1 - 0.1 * tap})`, transformOrigin: 'right center' }}>⇪ {c.share}</div>
        {/* 教材 */}
        <div style={{ position: 'absolute', left: 54, top: HOME.books.y, fontFamily: UI_JP, fontSize: 34, color: UI.sub }}>{c.materials}</div>
        <div style={{ position: 'absolute', left: 54, top: HOME.books.y + 60, display: 'flex', gap: 26 }}>
          {['#D9A441', '#3F8C76', '#D9534F', '#3E5FA8'].map((c, i) => <div key={i} style={{ width: 150, height: 196, borderRadius: 10, background: c, boxShadow: '0 6px 14px rgba(0,0,0,0.12)' }} />)}
        </div>
        <div style={{ position: 'absolute', left: 54, top: HOME.month.y, fontFamily: UI_SANS, fontSize: 36, color: UI.sub }}>2027.01</div>
        {/* 撮った日：いちばん上は、録画から縮んできたカード（Recording が描く）。Vlog に寄り集まるときは Vlog が描く */}
        {Array.from({ length: ROWS }, (_, i) => {
          const row = HOME.rows(i);
          const d = new Date(2027, 0, 9 - i);
          return (
            <React.Fragment key={i}>
              <div style={{ position: 'absolute', left: row.dateX, top: row.card.y + 10 }}>
                <div style={{ fontFamily: UI_MINCHO, fontWeight: 600, fontSize: 72, color: INK, lineHeight: 1 }}>{d.getDate()}</div>
                <div style={{ fontFamily: UI_SERIF, fontStyle: 'italic', fontSize: 34, color: UI.sub }}>{WEEK[d.getDay()]}</div>
              </div>
              {i === 0 && frame >= T.shrink + 58 && gather < 0.02 && (
                <div style={{ ...box(row.card), borderRadius: 34, overflow: 'hidden', background: INK }}>
                  <OffthreadVideo src={staticFile('assets/study-timelapse-mosaic.mp4')} muted style={{ width: '100%', height: '100%', objectFit: 'cover' }} />
                  <div style={{ position: 'absolute', right: 22, bottom: 22, padding: '8px 20px', borderRadius: 999, background: 'rgba(30,38,48,0.55)', color: 'white', fontFamily: UI_SANS, fontWeight: 600, fontSize: 30 }}>2h 25m</div>
                </div>
              )}
              {i > 0 && gather < 0.02 && (
                <div style={{ ...box(row.card), borderRadius: 34, overflow: 'hidden', backgroundImage: `url(${staticFile(THUMBS[i % THUMBS.length])})`, backgroundSize: 'cover', backgroundPosition: 'center 30%' }}>
                  <div style={{ position: 'absolute', right: 22, bottom: 22, padding: '8px 20px', borderRadius: 999, background: 'rgba(30,38,48,0.55)', color: 'white', fontFamily: UI_SANS, fontWeight: 600, fontSize: 30 }}>{`${Math.floor(DAY_MIN[i] / 60) ? `${Math.floor(DAY_MIN[i] / 60)}h ` : ''}${DAY_MIN[i] % 60}m`}</div>
                </div>
              )}
            </React.Fragment>
          );
        })}
        </div>
      </div>
      <StatusBar color={INK} />
    </AbsoluteFill>
  );
};

// ホームの右上のアイコン（SF Symbols の film.stack・chart.bar・calendar・gearshape に寄せた線）
const HeaderIcon: React.FC<{ kind: number }> = ({ kind }) => (
  <svg viewBox="0 0 40 40" width={56} height={56} fill="none" stroke={UI.sub} strokeWidth={2.2} strokeLinecap="round" strokeLinejoin="round">
    {kind === 0 && <><rect x={8} y={14} width={24} height={19} rx={3} /><path d="M11 10 h18 M14 6 h12" /></>}
    {kind === 1 && <><path d="M8 33 h24" /><rect x={10} y={20} width={5} height={13} rx={1} /><rect x={18} y={13} width={5} height={20} rx={1} /><rect x={26} y={24} width={5} height={9} rx={1} /></>}
    {kind === 2 && <><rect x={7} y={9} width={26} height={24} rx={4} /><path d="M7 16 h26 M14 5 v6 M26 5 v6" /></>}
    {kind === 3 && <><circle cx={20} cy={20} r={5} /><path d="M20 6 v4 M20 30 v4 M6 20 h4 M30 20 h4 M10 10 l3 3 M27 27 l3 3 M10 30 l3 -3 M27 13 l3 -3" /></>}
  </svg>
);

// Vlog のシート（iOS のシートの形）。中身は画面の座標で描く
const VlogSheet: React.FC<{ children: React.ReactNode }> = ({ children }) => {
  const frame = useCurrentFrame();
  const s = useSpring();
  const c = useCopy();
  const edition = React.useContext(EditionContext);
  const up = s(T.vlogSheet, 30, SHEET);
  const top = 110;
  const y = mix(H, top, up);
  const fade = edition === 'v3' ? lin(frame, T.grass - 6, 14) : lin(frame, PRE3_POST + 76, 20);
  return (
    <AbsoluteFill style={{ transform: `translateY(${y - top}px)` }}>
      <div style={{ position: 'absolute', left: 0, right: 0, top, height: H, background: UI.paper, borderRadius: '56px 56px 0 0', boxShadow: '0 -20px 60px rgba(0,0,0,0.14)', opacity: 1 - fade }}>
        <div style={{ position: 'absolute', left: '50%', top: 18, width: 90, height: 10, marginLeft: -45, borderRadius: 5, background: '#C9D2DB' }} />
        <div style={{ position: 'absolute', left: 54, top: 50, padding: '14px 30px', borderRadius: 999, background: UI.card, fontFamily: UI_JP, fontWeight: 500, fontSize: 36, color: INK }}>{c.close}</div>
        <div style={{ position: 'absolute', left: 0, right: 0, top: 62, textAlign: 'center', fontFamily: UI_JP, fontWeight: 700, fontSize: 44, color: INK }}>{c.vlogTitle}</div>
      </div>
      {children}
    </AbsoluteFill>
  );
};

const TodayTime: React.FC<{ minutes: number; hidden: boolean }> = ({ minutes, hidden }) => (
  <span style={{ fontFamily: UI_SANS, fontWeight: 600, fontSize: 70, fontVariantNumeric: 'tabular-nums', opacity: hidden ? 0 : 1 }}>{Math.floor(minutes / 60)}h {String(minutes % 60).padStart(2, '0')}m</span>
);

// ---- 4. 共有のシート ----
const SHEET_TOP = 300;
const ShareSheet: React.FC = () => {
  const c = useCopy();
  const frame = useCurrentFrame();
  const s = useSpring();
  const up = s(T.sheet, 30, SHEET);
  const down = s(T.sheetDown, 26, SHEET);
  const y = mix(H, SHEET_TOP, up) + (H - SHEET_TOP) * down;
  // 「2h 25m」がホームの位置から、シートの数字の位置へ。途中で「2時間25分」の形に
  const fly = s(T.sheet + 4, 34, SNAPPY);
  const homeNum = { x: 54 + 100, y: HOME.today.y - 2 + homeOffset(React.useContext(EditionContext)), size: 70 };
  // シートのカード（上端 SHEET_TOP + 260）の「今週の勉強」（カードの 150）の下に置く
  const sheetNum = { x: 116, y: SHEET_TOP + 260 + 205, size: 160 };
  const weekT = s(T.week, 14, SNAPPY);
  const roll = easeOut(lin(frame, T.week, 50));
  const minutes = Math.round(mix(145, 345, roll));
  const numX = mix(homeNum.x, sheetNum.x, fly);
  const numY = mix(homeNum.y, sheetNum.y, fly) + (H - SHEET_TOP) * down;
  const numSize = mix(homeNum.size, sheetNum.size, fly);
  const bars = [0.55, 0.3, 0.95, 0.15, 0.45, 0.2, 0.65];
  return (
    <AbsoluteFill>
      <div style={{ position: 'absolute', left: 0, right: 0, top: y, height: H, background: UI.paper, borderRadius: '56px 56px 0 0', boxShadow: '0 -20px 60px rgba(0,0,0,0.12)' }}>
        <div style={{ position: 'absolute', left: '50%', top: 18, width: 90, height: 10, marginLeft: -45, borderRadius: 5, background: '#C9D2DB' }} />
        <div style={{ position: 'absolute', left: 0, right: 0, top: 50, textAlign: 'center', fontFamily: UI_JP, fontWeight: 700, fontSize: 44, color: INK }}>{c.shareTitle}</div>
        {/* 今日・今週・先週 */}
        <div style={{ position: 'absolute', left: 54, right: 54, top: 140, height: 90, borderRadius: 999, background: UI.line, padding: 8, boxSizing: 'border-box' }}>
          <div style={{ position: 'absolute', top: 8, bottom: 8, left: `calc(8px + ${weekT} * (100% - 16px) / 3)`, width: 'calc((100% - 16px) / 3)', borderRadius: 999, background: 'white' }} />
          <div style={{ position: 'relative', display: 'flex', height: '100%' }}>
            {c.tabs.map((p) => <div key={p} style={{ flex: 1, display: 'flex', alignItems: 'center', justifyContent: 'center', fontFamily: UI_JP, fontWeight: 500, fontSize: 36, color: INK }}>{p}</div>)}
          </div>
        </div>
        {/* カード */}
        <div style={{ position: 'absolute', left: 54, right: 54, top: 260, height: 1180, background: UI.card, borderRadius: 40 }}>
          <div style={{ position: 'absolute', left: 60, right: 60, top: 50, display: 'flex', justifyContent: 'space-between', fontFamily: UI_MINCHO, fontWeight: 600, fontSize: 40, color: UI.deep }}><span>StudyReel</span><span style={{ fontFamily: UI_SANS, fontWeight: 400, fontSize: 30, color: UI.sub }}>{weekT > 0.5 ? '1/3 – 1/9' : '1/9'}</span></div>
          <div style={{ position: 'absolute', left: 64, top: 150, fontFamily: UI_JP, fontSize: 36, color: UI.sub }}>{weekT > 0.5 ? c.weeksStudy : c.todaysStudy}</div>
          <div style={{ position: 'absolute', left: 54, right: 54, top: 560, height: 360, display: 'flex', alignItems: 'flex-end', justifyContent: 'space-between', padding: '0 20px' }}>
            {bars.map((v, i) => {
              const g = weekT > 0 ? s(T.week + 6 + i * 4, 26, BOUNCY) : 0;
              const todayBar = i === 6 ? s(T.sheet + 30, 26, BOUNCY) * 0.65 : 0;
              const hgt = Math.max(v * g, i === 6 ? todayBar : 0);
              return (
                <div key={i} style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 14 }}>
                  <div style={{ width: 56, height: 300, borderRadius: 28, background: UI.line, display: 'flex', alignItems: 'flex-end', overflow: 'hidden' }}><div style={{ width: '100%', height: `${hgt * 100}%`, borderRadius: 28, background: i === 6 ? UI.deep : UI.acc }} /></div>
                  <div style={{ fontFamily: UI_JP, fontSize: 28, color: UI.sub }}>{c.weekdays[i]}</div>
                </div>
              );
            })}
          </div>
          {c.subjects.map(([sub, t], i) => (
            <div key={sub} style={{ position: 'absolute', left: 64, right: 64, top: 960 + i * 64, display: 'flex', justifyContent: 'space-between', fontFamily: UI_JP, fontSize: 36, color: INK, opacity: lin(frame, T.week + 20 + i * 5, 10) }}><span>{sub}</span><span>{t}</span></div>
          ))}
        </div>
      </div>
      {/* 飛んでくる数字（ホームの「2h 25m」→ シートの「2時間25分」→ 今週の「5時間45分」） */}
      <div style={{ position: 'absolute', left: numX, top: numY, fontFamily: fly < 0.5 ? UI_SANS : UI_MINCHO, fontWeight: 600, fontSize: numSize, color: INK, lineHeight: 1.1, fontVariantNumeric: 'tabular-nums', whiteSpace: 'nowrap' }}>
        {fly < 0.5
          ? `${Math.floor(145 / 60)}h ${String(145 % 60).padStart(2, '0')}m`
          : (() => { const t = c.hm(Math.floor(minutes / 60), minutes % 60); return <>{t.h}<span style={{ fontSize: numSize * 0.45 }}>{t.hu}</span>{t.m}<span style={{ fontSize: numSize * 0.45 }}>{t.mu}</span></>; })()}
      </div>
    </AbsoluteFill>
  );
};

// ---- 5. 撮った日が寄り集まって Vlog → 今日・今週・今月・今年 ----
const THUMB: Rect = { x: 240, y: 470, w: 600, h: 1066 };
const TILE_AREA = { x: 80, y: 470, w: 920 };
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

// 3.0 の前のアプリの Vlog の期間：今日・今週・先週・今月・先月・今年（今年は Pro）
const PRE3_TABS = { ja: ['今日', '今週', '先週', '今月', '先月', '今年 Pro'], en: ['Today', 'This week', 'Last week', 'This month', 'Last month', 'This year Pro'] };
const PRE3_PICK = [0, 1, 3];   // 今日 → 今週 → 今月
// 3.0 のアプリも同じ6つ（今年も無料なので Pro は付かない）
const V3_TABS = { ja: ['今日', '今週', '先週', '今月', '先月', '今年'], en: ['Today', 'This week', 'Last week', 'This month', 'Last month', 'This year'] };
const V3_PICK = [0, 1, 3, 5];   // 今日 → 今週 → 今月 → 今年

const Vlog: React.FC = () => {
  const c = useCopy();
  const edition = React.useContext(EditionContext);
  const lang = React.useContext(AdLangContext);
  const tabs = edition === 'pre3' ? PRE3_TABS[lang] : V3_TABS[lang];
  const pick = edition === 'pre3' ? PRE3_PICK : V3_PICK;
  const tabIndex = (i: number) => pick[Math.min(i, pick.length - 1)];
  const frame = useCurrentFrame();
  const s = useSpring();
  const marks = [T.vlog, T.week2, T.month, T.year];
  const idx = Math.max(0, marks.reduce((acc, at, i) => (frame >= at ? i : acc), 0));
  const t = idx <= 0 ? 1 : s(marks[idx], 14, SNAPPY);
  const pill = s(T.vlogSheet + 10, 22, SNAPPY);
  const leave = lin(frame, T.grass - 6, 12);
  const n = COUNTS[idx];
  const prevN = COUNTS[Math.max(0, idx - 1)];
  return (
    <AbsoluteFill>
      <div style={{ position: 'absolute', left: 80, right: 80, top: 280, height: 110, borderRadius: 999, background: UI.line, padding: 10, boxSizing: 'border-box', opacity: pill * (1 - leave), transform: `translateY(${(1 - pill) * -60}px)` }}>
        <div style={{ position: 'absolute', top: 10, bottom: 10, left: `calc(10px + ${mix(tabIndex(Math.max(0, idx - 1)), tabIndex(idx), t)} * (100% - 20px) / ${tabs.length})`, width: `calc((100% - 20px) / ${tabs.length})`, borderRadius: 999, background: 'white', boxShadow: '0 4px 14px rgba(0,0,0,0.08)' }} />
        <div style={{ position: 'relative', display: 'flex', height: '100%' }}>
          {tabs.map((p) => <div key={p} style={{ flex: 1, display: 'flex', alignItems: 'center', justifyContent: 'center', fontFamily: UI_JP, fontWeight: 700, fontSize: tabs.length > 4 ? (lang === 'en' ? 22 : 30) : 42, color: INK, whiteSpace: 'nowrap' }}>{p}</div>)}
        </div>
      </div>
      {Array.from({ length: n }, (_, i) => {
        if (frame >= T.grass - 10) return null;
        const to = tileRect(i, n);
        const parent = Math.min(prevN - 1, Math.floor((i * prevN) / n));
        const from = idx === 0 ? THUMB : tileRect(parent, prevN);
        const delay = n === 365 ? (i % 19) * 0.004 + Math.floor(i / 19) * 0.006 : i * 0.03;
        const r = mixRect(from, to, clamp01(t * (1 + delay * 8) - delay * 8));
        return (
          <div key={`${n}-${i}`} style={{ ...box(r), borderRadius: n === 365 ? 5 : n === 31 ? 14 : 30, overflow: 'hidden', background: UI.deep, boxShadow: n === 1 ? '0 30px 70px rgba(46,58,70,0.18)' : undefined }}>
            {n === 1 ? (
              <OffthreadVideo src={staticFile('assets/study-timelapse-mosaic.mp4')} muted startFrom={80} style={{ width: '100%', height: '100%', objectFit: 'cover' }} />
            ) : (
              <div style={{ width: '100%', height: '100%', backgroundImage: `url(${staticFile(THUMBS[i % THUMBS.length])})`, backgroundSize: 'cover', backgroundPosition: 'center' }} />
            )}
          </div>
        );
      })}
      <div style={{ position: 'absolute', right: 90, top: 1740, fontFamily: UI_MINCHO, fontWeight: 600, fontSize: 64, color: INK, opacity: pill * (1 - leave), fontVariantNumeric: 'tabular-nums' }}>{c.days(n).n}<span style={{ fontSize: 36 }}>{c.days(n).u}</span></div>
    </AbsoluteFill>
  );
};

// ---- 5'. Vlog の画面（アプリと同じ並び）：期間のタブ → 今週の勉強とサムネイル → 設定のカード → 「Vlogを作る」→ 作っています → できた動画と「共有する」 ----
const PRE3_POST = 786;                    // 3.0 前：「共有する」を押す
const VT = { week: 600, month: 632, year: 660, makePre3: 662, makeV3: 688 };
const RESULT: Rect = { x: 300, y: 400, w: 480, h: 853 };
const RESULT_SHARE: Rect = { x: 54, y: 1300, w: 972, h: 150 };
const CARD_Y = 740;
const videoCell = (d: number): Rect => {
  // できた1年の Vlog を 15×25 に割ったマス（ここから草へ飛ぶ）
  const cols = 15;
  const w = RESULT.w / cols;
  const h = RESULT.h / 25;
  return { x: RESULT.x + (d % cols) * w, y: RESULT.y + Math.floor(d / cols) * h, w, h };
};

const Seg: React.FC<{ items: string[]; selected: number; y: number; font?: number }> = ({ items, selected, y, font = 34 }) => (
  <div style={{ position: 'absolute', left: 48, right: 48, top: y, height: 84, borderRadius: 22, background: UI.line, padding: 6, boxSizing: 'border-box', display: 'flex' }}>
    {items.map((it, i) => (
      <div key={it} style={{ flex: 1, display: 'flex', alignItems: 'center', justifyContent: 'center', borderRadius: 18, background: i === selected ? 'white' : 'transparent', boxShadow: i === selected ? '0 3px 8px rgba(0,0,0,0.08)' : undefined, fontFamily: UI_JP, fontWeight: 500, fontSize: font, color: INK, whiteSpace: 'nowrap' }}>{it}</div>
    ))}
  </div>
);

const Chip: React.FC<{ on: boolean; children: React.ReactNode; pro?: boolean }> = ({ on, children, pro }) => (
  <div style={{ display: 'flex', alignItems: 'center', gap: 8, padding: '18px 32px', borderRadius: 999, background: on ? UI.deep : UI.soft, color: on ? 'white' : INK, fontFamily: UI_JP, fontWeight: 500, fontSize: 34, whiteSpace: 'nowrap' }}>
    {children}{pro && <span style={{ fontSize: 22, fontWeight: 800, opacity: 0.6 }}>PRO</span>}
  </div>
);

const VlogScreen: React.FC = () => {
  const frame = useCurrentFrame();
  const s = useSpring();
  const c = useCopy();
  const edition = React.useContext(EditionContext);
  const lang = React.useContext(AdLangContext);
  const tabs = edition === 'pre3' ? PRE3_TABS[lang] : V3_TABS[lang];
  // 選ぶ期間：今日 → 今週 → 今月（3.0 は → 今年）。だんだん速く
  const marks = edition === 'pre3' ? [0, VT.week, VT.month] : [0, VT.week, VT.month, VT.year];
  const picks = edition === 'pre3' ? [0, 1, 3] : [0, 1, 3, 5];
  const step = marks.reduce((acc, at, i) => (frame >= at ? i : acc), 0);
  const tab = picks[step];
  const counts = [2, 7, 31, 247];
  const minutes = [145, 345, 1854, 9320][step];
  const headline = [c.todaysStudy, c.weeksStudy, c.monthsStudy, c.yearsStudy][step];
  const swap = step === 0 ? 1 : s(marks[step], 14, SNAPPY);
  // 「Vlogを作る」→ 作っています（加速）→ できた
  const makeAt = edition === 'pre3' ? VT.makePre3 : VT.makeV3;
  const tap = s(makeAt, 6, SNAPPY) * (1 - s(makeAt + 6, 12, BOUNCY));
  const making = frame >= makeAt + 8;
  const progress = easeIn(lin(frame, makeAt + 8, 50));
  const resultAt = makeAt + 60;
  const done = s(resultAt, 26, SOFT);
  const shareTap = edition === 'pre3' ? s(PRE3_POST, 6, SNAPPY) * (1 - s(PRE3_POST + 6, 12, BOUNCY)) : 0;
  const before = 1 - lin(frame, resultAt - 4, 8);
  const hm = c.hm(Math.floor(minutes / 60), minutes % 60);
  // サムネイルは横に流れる（数が増えるほど、たくさん流れる）
  const thumbW = 288;
  const total = counts[step];
  const scroll = Math.max(0, total * (thumbW + 24) - 972) * easeOut(lin(frame, marks[step], 26));
  return (
    <AbsoluteFill>
      {/* 期間のタブ（アプリと同じ6つ） */}
      <div style={{ position: 'absolute', left: 54, right: 54, top: 260, height: 96, borderRadius: 26, background: UI.line, padding: 7, boxSizing: 'border-box' }}>
        <div style={{ position: 'absolute', top: 7, bottom: 7, left: `calc(7px + ${mix(step === 0 ? tab : picks[step - 1], tab, swap)} * (100% - 14px) / ${tabs.length})`, width: `calc((100% - 14px) / ${tabs.length})`, borderRadius: 20, background: 'white', boxShadow: '0 3px 10px rgba(0,0,0,0.08)' }} />
        <div style={{ position: 'relative', display: 'flex', height: '100%' }}>
          {tabs.map((p) => <div key={p} style={{ flex: 1, display: 'flex', alignItems: 'center', justifyContent: 'center', fontFamily: UI_JP, fontWeight: 500, fontSize: lang === 'en' ? 22 : 30, color: INK, whiteSpace: 'nowrap' }}>{p}</div>)}
        </div>
      </div>
      {/* 作る前：今週の勉強・サムネイル・設定・ボタン */}
      <div style={{ position: 'absolute', inset: 0, opacity: before, transform: `translateY(${(1 - before) * 40}px)` }}>
        <div style={{ position: 'absolute', left: 54, right: 54, top: 400, display: 'flex', justifyContent: 'space-between', alignItems: 'baseline' }}>
          <span style={{ fontFamily: UI_MINCHO, fontWeight: 600, fontSize: 66, color: INK }}>{headline}</span>
          <span style={{ fontFamily: UI_JP, fontSize: 34, color: UI.sub, fontVariantNumeric: 'tabular-nums' }}>{c.clips(counts[step], `${hm.h}${hm.hu}${hm.m}${hm.mu}`)}</span>
        </div>
        <div style={{ position: 'absolute', left: 54, right: 54, top: 510, height: 180, overflow: 'hidden' }}>
          <div style={{ display: 'flex', gap: 24, transform: `translateX(${-scroll}px)` }}>
            {Array.from({ length: Math.min(total, 40) }, (_, i) => (
              <div key={i} style={{ flex: '0 0 auto', width: thumbW, height: 180, borderRadius: 24, backgroundImage: `url(${staticFile(THUMBS[i % THUMBS.length])})`, backgroundSize: 'cover', backgroundPosition: 'center 35%' }} />
            ))}
          </div>
        </div>
        <div style={{ position: 'absolute', left: 54, right: 54, top: CARD_Y, height: 690, borderRadius: 40, background: 'white' }}>
          <div style={{ position: 'absolute', left: 48, top: 40, fontFamily: UI_JP, fontSize: 34, color: UI.sub }}>{c.orientation}</div>
          <Seg items={c.orientations} selected={0} y={90} />
          <div style={{ position: 'absolute', left: 48, top: 210, fontFamily: UI_JP, fontSize: 34, color: UI.sub }}>{c.length}</div>
          <Seg items={c.lengths} selected={0} y={260} />
          <div style={{ position: 'absolute', left: 48, top: 380, fontFamily: UI_JP, fontSize: 34, color: UI.sub }}>{c.clipText}</div>
          <div style={{ position: 'absolute', left: 48, top: 430, display: 'flex', gap: 14 }}>
            {c.clipTextItems.map((t) => <Chip key={t} on>✓ {t}</Chip>)}
          </div>
          <div style={{ position: 'absolute', left: 48, top: 540, fontFamily: UI_JP, fontSize: 34, color: UI.sub }}>{c.bgm}</div>
          <div style={{ position: 'absolute', left: 48, top: 590, display: 'flex', gap: 14, width: 1200 }}>
            <Chip on={false}>{c.none}</Chip>
            <Chip on={false}>Morning</Chip>
            <Chip on={false} pro>Coffee Time</Chip>
            <Chip on>Lo-fi Study</Chip>
          </div>
        </div>
        {!making ? (
          <div style={{ position: 'absolute', left: 54, right: 54, top: 1480, height: 156, borderRadius: 999, background: UI.deep, color: 'white', display: 'flex', alignItems: 'center', justifyContent: 'center', fontFamily: UI_JP, fontWeight: 700, fontSize: 48, transform: `scale(${1 - 0.05 * tap})` }}>{c.makeVlog}</div>
        ) : (
          <div style={{ position: 'absolute', left: 54, right: 54, top: 1500 }}>
            <div style={{ height: 14, borderRadius: 7, background: UI.line }}><div style={{ width: `${progress * 100}%`, height: '100%', borderRadius: 7, background: UI.deep }} /></div>
            <div style={{ display: 'flex', justifyContent: 'space-between', marginTop: 22, fontFamily: UI_JP, fontSize: 34, color: UI.sub }}><span>{c.making}</span><span style={{ color: UI.deep }}>{c.cancel}</span></div>
          </div>
        )}
      </div>
      {/* できた：動画と「共有する」「写真に保存」「作り直す」 */}
      {frame >= resultAt - 4 && (
        <div style={{ position: 'absolute', inset: 0, opacity: clamp01(done * 1.5) }}>
          {(edition === 'v3' || frame < PRE3_POST) && (
            <div style={{ ...box(RESULT), borderRadius: 36, overflow: 'hidden', background: INK, transform: `scale(${mix(0.92, 1, done)})`, boxShadow: '0 30px 70px rgba(46,58,70,0.18)' }}>
              <OffthreadVideo src={staticFile('assets/study-timelapse-mosaic.mp4')} muted startFrom={120} style={{ width: '100%', height: '100%', objectFit: 'cover' }} />
            </div>
          )}
          <div style={{ ...box(RESULT_SHARE), borderRadius: 999, background: UI.deep, color: 'white', display: 'flex', alignItems: 'center', justifyContent: 'center', gap: 18, fontFamily: UI_JP, fontWeight: 700, fontSize: 46, transform: `scale(${1 - 0.05 * shareTap})`, opacity: edition === 'v3' ? 1 - lin(frame, T.grass - 30, 14) : 1 }}>
            <svg viewBox="0 0 40 40" width={50} height={50} fill="none" stroke="white" strokeWidth={3} strokeLinecap="round" strokeLinejoin="round"><path d="M20 5 v20 M13 12 l7 -7 l7 7" /><path d="M12 18 h-3 v16 h22 v-16 h-3" /></svg>
            {c.share}
          </div>
          <div style={{ position: 'absolute', left: 54, right: 54, top: 1480, display: 'flex', gap: 24, opacity: edition === 'v3' ? 1 - lin(frame, T.grass - 30, 14) : 1 }}>
            {[c.saveToPhotos, c.startOver].map((t) => <div key={t} style={{ flex: 1, height: 130, borderRadius: 999, background: UI.soft, color: UI.deep, display: 'flex', alignItems: 'center', justifyContent: 'center', fontFamily: UI_JP, fontWeight: 500, fontSize: 38 }}>{t}</div>)}
          </div>
        </div>
      )}
    </AbsoluteFill>
  );
};

// ---- 6. 1年の草 → 言葉とロゴ ----
// カードの中：見出し → 「勉強した日」→ 数字 → 草。草はカードの下の余白と同じだけ数字から離す
const YEAR_CARD: Rect = { x: 80, y: 600, w: 920, h: 660 };
const GRID = { x: 540 - (53 * 15 - 3) / 2, y: 1080, cell: 12, step: 15 };
const gridRect = (d: number): Rect => ({ x: GRID.x + Math.floor(d / 7) * GRID.step, y: GRID.y + (d % 7) * GRID.step, w: GRID.cell, h: GRID.cell });

// 最後：1年のカードが縮んで、そのままアプリのアイコンに。名前 → 検索窓に「スタディリール」→ App Store で無料
const ICON: Rect = { x: 390, y: 590, w: 300, h: 300 };

const Year: React.FC = () => {
  const c = useCopy();
  const frame = useCurrentFrame();
  const s = useSpring();
  const card = s(T.grass + 10, 30, SOFT);
  const days = Math.round(easeOut(lin(frame, T.grass + 10, 70)) * 247);
  const words = s(T.words, 34, SOFT);
  const words2 = s(T.words + 12, 34, SOFT);
  const settle = s(T.words - 20, 40, HEAVY);
  // カード → アイコン：正方形に変わりながら縮み、アイコンの絵に替わる
  const toIcon = s(T.icon, 42, SOFT);
  const cardH = mix(YEAR_CARD.h, YEAR_CARD.w, toIcon);
  const settledScale = mix(1, 0.92, settle);
  const iconScale = ICON.w / (YEAR_CARD.w * 0.92);
  const name = s(T.icon + 34, 30, SOFT);
  const bar = s(T.icon + 50, 30, SNAPPY);
  const typed = Math.max(0, Math.min(c.search.length, Math.floor((frame - (T.icon + 70)) / 5) + 1));
  const free = s(T.icon + 116, 30, BOUNCY);
  const caret = frame < T.icon + 70 + c.search.length * 5 + 20 ? Math.floor(frame / 16) % 2 === 0 : false;
  // カードの中心（930）を、アイコンの中心（620）へ
  const moveY = ((ICON.y + ICON.h / 2) - (768 + (930 - 768) * 0.92 - 160)) / 0.92;
  return (
    <AbsoluteFill>
      <div style={{ position: 'absolute', inset: 0, transform: `translateY(${-160 * settle}px) scale(${settledScale})`, transformOrigin: '50% 40%' }}>
        <div style={{ position: 'absolute', inset: 0, transformOrigin: '540px 930px', transform: `translateY(${moveY * toIcon}px) scale(${mix(1, iconScale, toIcon)})` }}>
          <div style={{ position: 'absolute', left: YEAR_CARD.x, top: 930 - cardH / 2, width: YEAR_CARD.w, height: cardH, background: UI.card, borderRadius: mix(48, 67 / (iconScale * 0.92), toIcon), boxShadow: '0 40px 90px rgba(46,58,70,0.14)', opacity: card, transform: `translateY(${(1 - card) * 40}px)` }}>
            <div style={{ position: 'absolute', inset: 0, opacity: 1 - clamp01(toIcon * 2.5) }}>
              <div style={{ position: 'absolute', left: 64, right: 64, top: 56, display: 'flex', justifyContent: 'space-between' }}>
                <span style={{ fontFamily: UI_MINCHO, fontWeight: 600, fontSize: 48, color: UI.deep }}>StudyReel</span>
                <span style={{ fontFamily: UI_SANS, fontSize: 38, color: UI.sub }}>2027</span>
              </div>
              <div style={{ position: 'absolute', left: 64, top: 170, fontFamily: UI_JP, fontSize: 40, color: UI.sub }}>{c.studyDays}</div>
              <div style={{ position: 'absolute', left: 58, top: 210, fontFamily: UI_MINCHO, fontWeight: 600, fontSize: 210, color: INK, lineHeight: 1.05, fontVariantNumeric: 'tabular-nums' }}>{days}<span style={{ fontSize: 80 }}>{c.daysUnit}</span></div>
            </div>
          </div>
          {Array.from({ length: 365 }, (_, d) => {
            const week = Math.floor(d / 7);
            const go = easeOut(clamp01((frame - T.grass - week * 0.9) / 34));
            const r = mixRect(videoCell(d), gridRect(d), go);
            return (
              <div key={d} style={{ ...box(r), borderRadius: mix(5, 3, go), overflow: 'hidden', background: GRASS_LEVEL[grassLevel(week, d % 7)], opacity: 1 - clamp01(toIcon * 2.5) }}>
                <div style={{ width: '100%', height: '100%', backgroundImage: `url(${staticFile(THUMBS[d % THUMBS.length])})`, backgroundSize: 'cover', backgroundPosition: 'center', opacity: 1 - clamp01(go * 1.6) }} />
              </div>
            );
          })}
        </div>
      </div>
      {/* アプリのアイコン（本物） */}
      {toIcon > 0.4 && (
        <div style={{ ...box(ICON), borderRadius: 67, overflow: 'hidden', boxShadow: '0 30px 70px rgba(46,58,70,0.2)', opacity: lin(toIcon, 0.45, 0.4) }}>
          <div style={{ width: '100%', height: '100%', backgroundImage: `url(${staticFile('assets/app-icon.png')})`, backgroundSize: 'cover' }} />
        </div>
      )}
      <div style={{ position: 'absolute', left: 0, right: 0, top: 1150, textAlign: 'center', fontFamily: 'Anton, sans-serif', color: INK, fontSize: 150, lineHeight: 1.02, opacity: 1 - lin(frame, T.icon, 14) }}>
        <div style={{ opacity: words, transform: `translateY(${(1 - words) * 50}px)` }}>ONE YEAR.</div>
        <div style={{ opacity: words2, transform: `translateY(${(1 - words2) * 50}px)` }}>ONE REEL.</div>
      </div>
      {/* 名前 */}
      <div style={{ position: 'absolute', left: 0, right: 0, top: ICON.y + ICON.h + 50, textAlign: 'center', fontFamily: UI_JP, fontWeight: 700, fontSize: 64, color: INK, opacity: name, transform: `translateY(${(1 - name) * 30}px)` }}>{c.appName}</div>
      {/* 検索窓：1文字ずつ打ち込まれる */}
      <div style={{ position: 'absolute', left: 110, right: 110, top: ICON.y + ICON.h + 190, height: 120, borderRadius: 34, background: 'white', boxShadow: '0 16px 40px rgba(46,58,70,0.1)', display: 'flex', alignItems: 'center', gap: 22, padding: '0 36px', boxSizing: 'border-box', opacity: bar, transform: `translateY(${(1 - bar) * 40}px) scale(${mix(0.94, 1, bar)})` }}>
        <svg width={50} height={50} viewBox="0 0 40 40" fill="none" stroke={UI.sub} strokeWidth={4} strokeLinecap="round"><circle cx={17} cy={17} r={11} /><path d="M25 25 L34 34" /></svg>
        <span style={{ fontFamily: UI_JP, fontWeight: 500, fontSize: 52, color: INK }}>{c.search.slice(0, frame >= T.icon + 70 ? typed : 0)}</span>
        <span style={{ width: 4, height: 60, marginLeft: -16, background: UI.deep, opacity: caret ? 1 : 0 }} />
      </div>
      {/* App Store で無料 */}
      <div style={{ position: 'absolute', left: 0, right: 0, top: ICON.y + ICON.h + 380, textAlign: 'center', opacity: clamp01(free * 1.5) }}>
        <div style={{ display: 'inline-block', padding: '30px 70px', borderRadius: 999, background: INK, color: 'white', fontFamily: UI_JP, fontWeight: 700, fontSize: 52, transform: `scale(${mix(0.7, 1, free)})` }}>{c.free}</div>
      </div>
    </AbsoluteFill>
  );
};

// ---- 3.0 の前の版：今月の Vlog → 1本に戻る → 共有ボタン → 共有のシート → 「トーク」で友達に送る → 返事 → アイコン → 名前・検索・App Store ----
// 実在のアプリ（LINE・Instagram など）のロゴや画面は描かない（商標のため）。送り先はどのアプリか分からない形と言葉にする
const SHARE_COPY = {
  ja: { dests: ['トーク', '投稿', 'ストーリー', '保存', 'その他'], title: 'Vlog', len: '0:30', friend: 'はると', reply: 'え、毎日撮ってるの？すご！' },
  en: { dests: ['Chat', 'Post', 'Story', 'Save', 'More'], title: 'Vlog', len: '0:30', friend: 'Haruto', reply: 'Wait, you film every day? Wow!' },
};

// 送り先のアイコン（線の形だけ。実在のアプリには似せない）
const DestIcon: React.FC<{ i: number }> = ({ i }) => {
  const bg = [UI.acc, '#E8B7A8', '#B9C9A8', '#E3E9EF', '#E3E9EF'][i];
  const stroke = i >= 3 ? INK : 'white';
  const d = [
    <path key="a" d="M10 12 h20 a4 4 0 0 1 4 4 v9 a4 4 0 0 1 -4 4 h-11 l-6 5 v-5 h-3 a4 4 0 0 1 -4 -4 v-9 a4 4 0 0 1 4 -4 z" />,
    <><rect key="b" x={7} y={10} width={26} height={20} rx={3} /><path d="M9 27 l8 -8 l6 6 l4 -4 l5 5" /><circle cx={27} cy={15} r={2} fill={stroke} /></>,
    <path key="c" d="M20 7 l3 9 l9 3 l-9 3 l-3 9 l-3 -9 l-9 -3 l9 -3 z" />,
    <><path key="d" d="M20 8 v16 M13 18 l7 7 l7 -7" /><path d="M10 30 h20" /></>,
    <><circle key="e" cx={12} cy={20} r={2} fill={stroke} /><circle cx={20} cy={20} r={2} fill={stroke} /><circle cx={28} cy={20} r={2} fill={stroke} /></>,
  ][i];
  return (
    <div style={{ width: 132, height: 132, borderRadius: 32, background: bg, display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
      <svg viewBox="0 0 40 40" width={76} height={76} fill="none" stroke={stroke} strokeWidth={2.6} strokeLinecap="round" strokeLinejoin="round">{d}</svg>
    </div>
  );
};

const ShareIcon: React.FC<{ size: number; color: string }> = ({ size, color }) => (
  <svg viewBox="0 0 40 40" width={size} height={size} fill="none" stroke={color} strokeWidth={3} strokeLinecap="round" strokeLinejoin="round">
    <path d="M20 5 v20 M13 12 l7 -7 l7 7" /><path d="M12 18 h-3 v16 h22 v-16 h-3" />
  </svg>
);

const BUBBLE: Rect = { x: 470, y: 760, w: 440, h: 782 };   // チャットの自分の吹き出し（動画）

const PostPre3: React.FC = () => {
  const frame = useCurrentFrame();
  const s = useSpring();
  const lang = React.useContext(AdLangContext);
  const sc = SHARE_COPY[lang];
  const base = useCopy();
  const c = { ...base, appName: 'StudyReel', search: 'StudyReel' };   // 日本のストアの名前がスタディリールになるのは 3.0 から
  const Y = PRE3_POST;
  const videoIn = 1;
  // 共有ボタン → シート
  const sheetUp = s(Y + 18, 30, SHEET);
  const tileTap = s(Y + 64, 6, SNAPPY) * (1 - s(Y + 70, 12, BOUNCY));
  const sheetDown = s(Y + 76, 24, SHEET);
  // トーク：動画が吹き出しに縮む → 返事 → 拍手の反応
  const chat = s(Y + 76, 28, SOFT);
  const reply = s(Y + 124, 26, BOUNCY);
  const clap = s(Y + 160, 24, BOUNCY);
  // アイコンへ（吹き出しの動画から）
  const toIcon = s(T.icon, 42, SOFT);
  const afterIcon = lin(frame, T.icon, 14);
  const name = s(T.icon + 34, 30, SOFT);
  const bar = s(T.icon + 50, 30, SNAPPY);
  const typed = Math.max(0, Math.min(c.search.length, Math.floor((frame - (T.icon + 70)) / 5) + 1));
  const free = s(T.icon + 116, 30, BOUNCY);
  const caret = frame < T.icon + 70 + c.search.length * 5 + 20 ? Math.floor(frame / 16) % 2 === 0 : false;

  const videoRect = mixRect(mixRect(RESULT, BUBBLE, chat), ICON, toIcon);
  const sheetY = mix(H, 980, sheetUp) + (H - 980) * sheetDown;
  return (
    <AbsoluteFill>
      {/* チャットの画面（トークを押したら出る） */}
      <AbsoluteFill style={{ background: '#EEF3F8', opacity: chat * (1 - afterIcon) }}>
        <StatusBar color={INK} />
        <div style={{ position: 'absolute', left: 0, right: 0, top: 130, height: 120, display: 'flex', alignItems: 'center', justifyContent: 'center', fontFamily: UI_JP, fontWeight: 700, fontSize: 46, color: INK, borderBottom: `2px solid ${UI.line}`, background: 'white' }}>
          <span style={{ position: 'absolute', left: 50, fontSize: 60, color: UI.deep }}>‹</span>{sc.friend}
        </div>
        {/* 友達の返事 */}
        <div style={{ position: 'absolute', left: 60, top: 1600, display: 'flex', alignItems: 'flex-end', gap: 18, opacity: clamp01(reply * 2), transform: `translateY(${(1 - reply) * 40}px) scale(${mix(0.8, 1, reply)})`, transformOrigin: 'left bottom' }}>
          <div style={{ width: 90, height: 90, borderRadius: 45, background: '#CFE0F0', display: 'flex', alignItems: 'center', justifyContent: 'center', fontFamily: UI_MINCHO, fontWeight: 600, fontSize: 44, color: UI.deep }}>{sc.friend.slice(0, 1)}</div>
          <div style={{ maxWidth: 680, padding: '28px 36px', borderRadius: 40, borderBottomLeftRadius: 10, background: 'white', fontFamily: UI_JP, fontWeight: 500, fontSize: 44, color: INK, boxShadow: '0 8px 24px rgba(46,58,70,0.08)' }}>{sc.reply}</div>
        </div>
      </AbsoluteFill>

      {/* 1本の Vlog（シートの後ろ → 吹き出し → アイコン） */}
      {frame >= Y && (
        <div style={{ ...box(videoRect), borderRadius: mix(mix(44, 40, chat), 67, toIcon), borderBottomRightRadius: mix(mix(44, 12, chat), 67, toIcon), overflow: 'hidden', background: UI.deep, opacity: videoIn, boxShadow: '0 30px 70px rgba(46,58,70,0.2)', filter: sheetUp > 0 && chat < 0.5 ? `brightness(${1 - 0.25 * sheetUp * (1 - sheetDown)})` : undefined }}>
          <OffthreadVideo src={staticFile('assets/study-timelapse-mosaic.mp4')} muted startFrom={120} style={{ width: '100%', height: '100%', objectFit: 'cover', opacity: 1 - lin(toIcon, 0.45, 0.35) }} />
          <div style={{ position: 'absolute', inset: 0, backgroundImage: `url(${staticFile('assets/app-icon.png')})`, backgroundSize: 'cover', backgroundPosition: 'center', opacity: lin(toIcon, 0.45, 0.4) }} />
        </div>
      )}
      {/* 吹き出しへの拍手の反応（動画の吹き出しより手前に） */}
      <div style={{ position: 'absolute', left: BUBBLE.x - 40, top: BUBBLE.y + BUBBLE.h - 60, width: 110, height: 110, borderRadius: 55, background: 'white', boxShadow: '0 10px 26px rgba(46,58,70,0.18)', display: 'flex', alignItems: 'center', justifyContent: 'center', transform: `scale(${clap})`, opacity: clamp01(clap * 2) * (1 - afterIcon) }}>
          <ClapMini />
      </div>
      {/* 共有のシート（iOS の形。送り先は実在のアプリに似せない） */}
      {frame >= Y + 14 && frame < Y + 110 && (
        <div style={{ position: 'absolute', left: 0, right: 0, top: sheetY, height: H, background: '#F7F9FB', borderRadius: '56px 56px 0 0', boxShadow: '0 -20px 60px rgba(0,0,0,0.14)' }}>
          <div style={{ position: 'absolute', left: '50%', top: 18, width: 90, height: 10, marginLeft: -45, borderRadius: 5, background: '#C9D2DB' }} />
          <div style={{ position: 'absolute', left: 60, top: 60, display: 'flex', alignItems: 'center', gap: 28 }}>
            <div style={{ width: 90, height: 150, borderRadius: 16, backgroundImage: `url(${staticFile(THUMBS[1])})`, backgroundSize: 'cover', backgroundPosition: 'center' }} />
            <div>
              <div style={{ fontFamily: UI_JP, fontWeight: 700, fontSize: 44, color: INK }}>{sc.title}</div>
              <div style={{ fontFamily: UI_SANS, fontSize: 34, color: UI.sub }}>{sc.len}</div>
            </div>
          </div>
          <div style={{ position: 'absolute', left: 50, right: 50, top: 270, display: 'flex', justifyContent: 'space-between' }}>
            {sc.dests.map((d, i) => {
              const pop = s(Y + 26 + i * 4, 22, BOUNCY);
              return (
                <div key={d} style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 16, transform: `scale(${mix(0.6, 1, pop) * (i === 0 ? 1 - 0.1 * tileTap : 1)})`, opacity: clamp01(pop * 2) }}>
                  <DestIcon i={i} />
                  <div style={{ fontFamily: UI_JP, fontSize: 30, color: INK }}>{d}</div>
                </div>
              );
            })}
          </div>
        </div>
      )}
      {/* 名前・検索窓・App Store で無料 */}
      <div style={{ position: 'absolute', left: 0, right: 0, top: ICON.y + ICON.h + 50, textAlign: 'center', fontFamily: UI_JP, fontWeight: 700, fontSize: 64, color: INK, opacity: name, transform: `translateY(${(1 - name) * 30}px)` }}>{c.appName}</div>
      <div style={{ position: 'absolute', left: 110, right: 110, top: ICON.y + ICON.h + 190, height: 120, borderRadius: 34, background: 'white', boxShadow: '0 16px 40px rgba(46,58,70,0.1)', display: 'flex', alignItems: 'center', gap: 22, padding: '0 36px', boxSizing: 'border-box', opacity: bar, transform: `translateY(${(1 - bar) * 40}px) scale(${mix(0.94, 1, bar)})` }}>
        <svg width={50} height={50} viewBox="0 0 40 40" fill="none" stroke={UI.sub} strokeWidth={4} strokeLinecap="round"><circle cx={17} cy={17} r={11} /><path d="M25 25 L34 34" /></svg>
        <span style={{ fontFamily: UI_JP, fontWeight: 500, fontSize: 52, color: INK }}>{c.search.slice(0, frame >= T.icon + 70 ? typed : 0)}</span>
        <span style={{ width: 4, height: 60, marginLeft: -16, background: UI.deep, opacity: caret ? 1 : 0 }} />
      </div>
      <div style={{ position: 'absolute', left: 0, right: 0, top: ICON.y + ICON.h + 380, textAlign: 'center', opacity: clamp01(free * 1.5) }}>
        <div style={{ display: 'inline-block', padding: '30px 70px', borderRadius: 999, background: INK, color: 'white', fontFamily: UI_JP, fontWeight: 700, fontSize: 52, transform: `scale(${mix(0.7, 1, free)})` }}>{c.free}</div>
      </div>
    </AbsoluteFill>
  );
};

// 拍手（アプリのスタンプ「おつかれ」の線のアイコンと同じ形）
const ClapMini: React.FC = () => (
  <svg viewBox="0 0 40 40" width={64} height={64} fill="none" stroke={UI.deep} strokeWidth={3} strokeLinecap="round" strokeLinejoin="round">
    <path d="M14 30 L8 21 A2.5 2.5 0 0 1 12 18 L16 23" />
    <path d="M16 23 L11 13 A2.5 2.5 0 0 1 15.5 11 L20 19" />
    <path d="M20 19 L17 10 A2.5 2.5 0 0 1 21.5 8.5 L26 20 L27 16 A2.5 2.5 0 0 1 31.5 17 L30 26 A9 9 0 0 1 14 30" />
    <path d="M30 6 L31 3 M34 9 L37 8 M33 13 L36 14" />
  </svg>
);
