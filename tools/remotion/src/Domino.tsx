import React from 'react';
import { AbsoluteFill, Img, spring, staticFile, useCurrentFrame, useVideoConfig } from 'remotion';
import { JAPANESE, JAPANESE_SQUEEZE, LATIN, useAdFonts } from './adFonts';
import { AdLang, AdLangContext, RecordingScreen, StatusBar, UI, UI_JP, UI_MINCHO, UI_SANS, UI_SERIF, useCopy, useUIFonts } from './AppUI';
import data from './domino-data.json';

// 「4日目のドミノ」（2027年 新年の広告）。3D（tools/blender/ad）のコマの上に、文字と画面を重ねる。
//   DominoScreen：3D のスマホに貼る画面（1080×2340）。DominoAd：完成形（1080×1920・30fps）
// 3D のコマは tools/pv/ad2/<場面>_<ja|en>/0000.jpg〜 に置く（git に入れない）

const A = data.a, C = data.c, E = data.e;
const B_LEN = 88;
const C0 = A.end + B_LEN;             // 本編の始まり
const D0 = C0 + C.full + 1;           // Vlog の全画面
const D_LEN = 75;
const E0 = D0 + D_LEN;
export const DOMINO_FRAMES = E0 + E.end;
const STOP = A.press + 86;            // 録画を止める
const REC_LAST = 112;
const VLOG_LAST = data.vlog.length - 1;

const clamp01 = (v: number) => Math.min(1, Math.max(0, v));
const mix = (a: number, b: number, t: number) => a + (b - a) * t;
const lin = (f: number, s: number, d: number) => clamp01((f - s) / d);
const easeIn = (t: number, p = 3) => Math.pow(clamp01(t), p);
const easeOut = (t: number, p = 3) => 1 - Math.pow(1 - clamp01(t), p);
const easeIO = (t: number, p = 2) => { const x = clamp01(t); return x < 0.5 ? Math.pow(2 * x, p) / 2 : 1 - Math.pow(2 - 2 * x, p) / 2; };
const pad4 = (n: number) => String(Math.round(n)).padStart(4, '0');

const Frame: React.FC<{ dir: string; i: number; style?: React.CSSProperties }> = ({ dir, i, style }) => (
  <Img src={staticFile(`ad2/${dir}/${pad4(i)}.jpg`)} style={{ position: 'absolute', width: '100%', height: '100%', objectFit: 'cover', ...style }} />
);

const useBounce = () => {
  const { fps } = useVideoConfig();
  return (frame: number, at: number, damping = 13, stiffness = 200, mass = 0.6) => spring({ frame: frame - at, fps, config: { damping, stiffness, mass } });
};

// ---------------------------------------------------------------- 画面

const timerText = (p: number) => {
  if (p < 0) return '00:00';
  const secs = Math.min(8700, Math.floor(p / 14 + 8700 * easeIn(p / 82, 2.6)));
  return `${Math.floor(secs / 3600)}:${String(Math.floor(secs / 60) % 60).padStart(2, '0')}:${String(secs % 60).padStart(2, '0')}`;
};

// 録画の画面。g は動画全体のコマ。inset：画面の上下が画角からはみ出すぶん、部品を内側へ寄せる
const Rec: React.FC<{ g: number; inset: number; lang: AdLang; uiOpacity?: number }> = ({ g, inset, lang, uiOpacity = 1 }) => {
  const bounce = useBounce();
  const H = 2340;
  const p = g - A.press;
  const recording = p >= 0;
  const press = recording && p < 40 ? 1.6 * (1 - bounce(g, A.press + 2, 9, 260)) : g >= STOP ? (1 - bounce(g, STOP + 3, 9, 260)) * bounce(g, STOP - 2, 20, 500) : 0;
  const img = <Frame dir={`rec_${lang}`} i={Math.min(REC_LAST, Math.max(0, p))} />;
  return (
    <div style={{ position: 'absolute', width: 1080, height: H, overflow: 'hidden', background: '#D8CDBF' }}>
      {img}
      <div style={{ position: 'absolute', left: 0, top: inset, width: 1080, height: H - inset * 2, opacity: uiOpacity }}>
        <RecordingScreen height={H - inset * 2} recording={recording} timer={timerText(p)} press={press} morph={recording ? bounce(g, A.press, 12, 240) : 0} blink={Math.floor(g / 10) % 2 === 0}>
          <div style={{ position: 'absolute', left: 0, top: -inset, width: 1080, height: H }}>{img}</div>
        </RecordingScreen>
      </div>
    </div>
  );
};

const VLOG_VIDEO = { x: 138, y: 400, w: 804, h: 1429 };
const WEEK_JA = '日月火水木金土';
const WEEK_EN = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
const SUBJECT_JA = ['数学', '英語', '物理', '数学', '日本史', '化学', '英語', '古文'];
const SUBJECT_EN = ['Math', 'English', 'Physics', 'Math', 'History', 'Chemistry', 'English', 'Classics'];

// できた Vlog の1コマ（1080×1920）。文字の位置・大きさ・透かしはアプリの書き出し（WeeklyVlogMaker）と同じ
const VlogFrame: React.FC<{ v: number; lang: AdLang }> = ({ v, lang }) => {
  const i = Math.min(VLOG_LAST, Math.max(0, Math.round(v)));
  const m = data.vlog[i];
  const hm = lang === 'ja' ? `${m.min >= 60 ? `${Math.floor(m.min / 60)}時間` : ''}${m.min % 60 ? `${m.min % 60}分` : ''}` : `${m.min >= 60 ? `${Math.floor(m.min / 60)}h ` : ''}${m.min % 60}m`;
  const shadow = '0 2px 14px rgba(30,38,48,0.55), 0 1px 3px rgba(30,38,48,0.35)';
  return (
    <div style={{ position: 'absolute', width: 1080, height: 1920, overflow: 'hidden', fontFamily: UI_JP, color: 'white' }}>
      <Frame dir="vlog" i={i} />
      <div style={{ position: 'absolute', left: 65, top: 192, fontSize: 54, fontWeight: 700, textShadow: shadow, lineHeight: 1.25, fontVariantNumeric: 'tabular-nums' }}>{lang === 'ja' ? `${m.m}/${m.d}(${WEEK_JA[m.w]})` : `${WEEK_EN[m.w]}, ${m.m}/${m.d}`}</div>
      <div style={{ position: 'absolute', left: 65, top: 268, fontSize: 35, fontWeight: 500, textShadow: shadow }}>{(lang === 'ja' ? SUBJECT_JA : SUBJECT_EN)[m.page]} · {hm}</div>
      <div style={{ position: 'absolute', left: 0, right: 0, top: 1399, display: 'flex', justifyContent: 'center' }}>
        <div style={{ padding: '18px 39px', borderRadius: 60, background: 'rgba(0,0,0,0.45)', fontSize: 48, fontWeight: 500, lineHeight: 1.2 }}>{lang === 'ja' ? '今年 155時間20分' : 'This year 155h 20m'}</div>
      </div>
      <div style={{ position: 'absolute', right: 54, bottom: 50, fontFamily: UI_SERIF, fontWeight: 600, fontSize: 42, opacity: 0.85, textShadow: shadow }}>StudyReel</div>
    </div>
  );
};

const TABS = { ja: ['今日', '今週', '先週', '今月', '先月', '今年'], en: ['Today', 'This week', 'Last week', 'This month', 'Last month', 'This year'] };
const THUMB_DAYS = [3, 4, 5, 9, 16, 23];

// 「Vlog・SNS用の動画」。f は本編のコマ
const VlogSheet: React.FC<{ f: number; v: number; lang: AdLang }> = ({ f, v, lang }) => {
  const c = useCopy();
  const bounce = useBounce();
  const making = f >= C.press + 3;
  const done = f >= C.result;
  const appear = bounce(f, C.result, 16, 170);
  const tap = f >= C.press - 1 ? 1 - bounce(f, C.press + 1, 9, 260) : 0;
  const progress = easeIn(lin(f, C.press + 3, C.result - C.press - 4), 1.7);
  const label: React.CSSProperties = { position: 'absolute', left: 48, fontFamily: UI_JP, fontSize: 34, color: UI.sub };
  const Seg: React.FC<{ items: string[]; y: number }> = ({ items, y }) => (
    <div style={{ position: 'absolute', left: 48, right: 48, top: y, height: 86, borderRadius: 24, background: UI.line, padding: 6, boxSizing: 'border-box', display: 'flex' }}>
      {items.map((t, i) => <div key={t} style={{ flex: 1, borderRadius: 18, background: i === 0 ? 'white' : undefined, boxShadow: i === 0 ? '0 3px 10px rgba(0,0,0,0.08)' : undefined, display: 'flex', alignItems: 'center', justifyContent: 'center', fontFamily: UI_JP, fontWeight: 500, fontSize: 34, color: UI.ink }}>{t}</div>)}
    </div>
  );
  const Chip: React.FC<{ on?: boolean; children: React.ReactNode }> = ({ on, children }) => (
    <div style={{ padding: '17px 33px', borderRadius: 999, background: on ? UI.deep : UI.soft, color: on ? 'white' : UI.ink, fontFamily: UI_JP, fontWeight: 500, fontSize: 36, whiteSpace: 'nowrap' }}>{children}</div>
  );
  return (
    <div style={{ position: 'absolute', width: 1080, height: 2340, overflow: 'hidden', background: '#AEB7C0' }}>
      <StatusBar />
      <div style={{ position: 'absolute', left: 0, right: 0, top: 150, height: 2300, borderRadius: '56px 56px 0 0', background: UI.paper }} />
      <div style={{ position: 'absolute', left: 54, top: 186, padding: '10px 0', fontFamily: UI_JP, fontWeight: 500, fontSize: 40, color: UI.ink }}>{c.close}</div>
      <div style={{ position: 'absolute', left: 0, right: 0, top: 192, textAlign: 'center', fontFamily: UI_JP, fontWeight: 700, fontSize: 44, color: UI.ink }}>{c.vlogTitle}</div>
      <div style={{ position: 'absolute', left: 54, right: 54, top: 284, height: 90, borderRadius: 24, background: UI.line, padding: 6, boxSizing: 'border-box', display: 'flex' }}>
        {TABS[lang].map((t, i) => <div key={t} style={{ flex: 1, borderRadius: 19, background: i === 5 ? 'white' : undefined, boxShadow: i === 5 ? '0 3px 10px rgba(0,0,0,0.08)' : undefined, display: 'flex', alignItems: 'center', justifyContent: 'center', fontFamily: UI_JP, fontWeight: 500, fontSize: lang === 'en' ? 24 : 32, color: UI.ink, whiteSpace: 'nowrap' }}>{t}</div>)}
      </div>
      {!done && <>
        <div style={{ position: 'absolute', left: 54, right: 54, top: 420, display: 'flex', justifyContent: 'space-between', alignItems: 'baseline' }}>
          <span style={{ fontFamily: UI_MINCHO, fontWeight: 600, fontSize: 64, color: UI.ink }}>{c.yearsStudy}</span>
          <span style={{ fontFamily: UI_JP, fontSize: 34, color: UI.sub }}>{c.clips(247, lang === 'ja' ? '155時間20分' : '155h 20m')}</span>
        </div>
        <div style={{ position: 'absolute', left: 54, right: 0, top: 530, height: 170, overflow: 'hidden', display: 'flex', gap: 22 }}>
          {THUMB_DAYS.map((d) => <div key={d} style={{ position: 'relative', flex: '0 0 auto', width: 264, height: 165, borderRadius: 22, overflow: 'hidden' }}><Frame dir="days" i={d} style={{ objectPosition: '50% 52%' }} /></div>)}
        </div>
        <div style={{ position: 'absolute', left: 54, right: 54, top: 750, height: 660, borderRadius: 40, background: 'white' }}>
          <div style={{ ...label, top: 38 }}>{c.orientation}</div>
          <Seg items={c.orientations} y={88} />
          <div style={{ ...label, top: 206 }}>{c.length}</div>
          <Seg items={c.lengths} y={256} />
          <div style={{ ...label, top: 374 }}>{c.clipText}</div>
          <div style={{ position: 'absolute', left: 48, top: 424, display: 'flex', gap: 14 }}>{c.clipTextItems.map((t) => <Chip key={t} on>✓ {t}</Chip>)}</div>
          <div style={{ ...label, top: 530 }}>{c.bgm}</div>
          <div style={{ position: 'absolute', left: 48, top: 574, display: 'flex', gap: 14 }}><Chip>{c.none}</Chip><Chip on>Morning</Chip></div>
        </div>
        {!making ? (
          <div style={{ position: 'absolute', left: 54, right: 54, top: 1480, height: 156, borderRadius: 999, background: UI.deep, color: 'white', display: 'flex', alignItems: 'center', justifyContent: 'center', fontFamily: UI_JP, fontWeight: 700, fontSize: 52, transform: `scale(${1 - 0.05 * tap})` }}>{c.makeVlog}</div>
        ) : (
          <div style={{ position: 'absolute', left: 54, right: 54, top: 1510 }}>
            <div style={{ height: 16, borderRadius: 8, background: UI.line }}><div style={{ width: `${progress * 100}%`, height: '100%', borderRadius: 8, background: UI.deep }} /></div>
            <div style={{ display: 'flex', justifyContent: 'space-between', marginTop: 24, fontFamily: UI_JP, fontSize: 36, color: UI.sub }}><span>{c.making}</span><span style={{ color: UI.deep }}>{c.cancel}</span></div>
          </div>
        )}
      </>}
      {done && <>
        <div style={{ position: 'absolute', left: VLOG_VIDEO.x, top: VLOG_VIDEO.y, width: VLOG_VIDEO.w, height: VLOG_VIDEO.h, borderRadius: 44 * (1 - easeIO(lin(f, C.full - 12, 11))), overflow: 'hidden', transform: `scale(${mix(0.9, 1, appear)})`, background: UI.ink }}>
          <div style={{ position: 'absolute', transform: `scale(${VLOG_VIDEO.w / 1080})`, transformOrigin: '0 0' }}><VlogFrame v={v} lang={lang} /></div>
        </div>
        <div style={{ position: 'absolute', left: 54, right: 54, top: 1870, height: 143, borderRadius: 999, background: UI.deep, color: 'white', display: 'flex', alignItems: 'center', justifyContent: 'center', gap: 18, fontFamily: UI_JP, fontWeight: 700, fontSize: 46 }}>
          <svg viewBox="0 0 40 40" width={50} height={50} fill="none" stroke="white" strokeWidth={3} strokeLinecap="round" strokeLinejoin="round"><path d="M20 5 v20 M13 12 l7 -7 l7 7" /><path d="M12 18 h-3 v16 h22 v-16 h-3" /></svg>
          {c.share}
        </div>
        <div style={{ position: 'absolute', left: 54, right: 54, top: 2052, display: 'flex', gap: 28 }}>
          {[c.saveToPhotos, c.startOver].map((t) => <div key={t} style={{ flex: 1, height: 121, borderRadius: 999, background: UI.soft, color: UI.deep, display: 'flex', alignItems: 'center', justifyContent: 'center', fontFamily: UI_JP, fontWeight: 500, fontSize: 40 }}>{t}</div>)}
        </div>
      </>}
    </div>
  );
};

// 3D のスマホに貼る画面。a：冒頭（0〜）、c：本編の「押す」10コマ前から、e：最後
export const screenFrames = { a: A.end, c: C.end - (C.press - 10) + 1, e: E.end };
export const DominoScreen: React.FC<{ part: 'a' | 'c' | 'e'; lang?: AdLang }> = ({ part, lang = 'ja' }) => {
  useUIFonts();
  const n = useCurrentFrame();
  const f = n + C.press - 10;
  const back = easeIO(lin(n, 34, 12));
  return (
    <AdLangContext.Provider value={lang}>
      <AbsoluteFill style={{ background: 'black' }}>
        {part === 'a' && <Rec g={n} inset={210 * easeIO(lin(n, A.full - 15, 14))} lang={lang} />}
        {part === 'c' && <VlogSheet f={f} v={f - C.result} lang={lang} />}
        {part === 'e' && <>
          <VlogSheet f={C.end + 60} v={VLOG_LAST} lang={lang} />
          {back > 0 && <div style={{ opacity: back }}><Rec g={0} inset={0} lang={lang} /></div>}
        </>}
      </AbsoluteFill>
    </AdLangContext.Provider>
  );
};

// ---------------------------------------------------------------- ことば（ドミノのように立ち、前へ倒れて去る）

const Words: React.FC<{ f: number; at: number; out: number; x: number; y: number; size: number; lang: AdLang; children: string; color?: string; stagger?: number; instant?: boolean; align?: 'left' | 'center'; shadow?: string; tracking?: number }> =
  ({ f, at, out, x, y, size, lang, children, color = UI.ink, stagger = 1.1, instant, align = 'left', shadow, tracking }) => {
    const bounce = useBounce();
    if (f < at || f > out + 14) return null;
    const ja = lang === 'ja';
    const chars = Array.from(children);
    return (
      <div style={{ position: 'absolute', left: align === 'center' ? 0 : x, width: align === 'center' ? 1080 : undefined, top: y, display: 'flex', justifyContent: align === 'center' ? 'center' : undefined, perspective: 900, whiteSpace: 'pre' }}>
        <div style={{ display: 'flex', fontFamily: ja ? JAPANESE : LATIN, fontWeight: ja ? 900 : 400, fontSize: size, lineHeight: 1.12, color, letterSpacing: tracking ?? (ja ? -size * 0.02 : size * 0.005), transform: ja ? `scaleX(${JAPANESE_SQUEEZE})` : undefined, transformOrigin: align === 'center' ? '50% 0' : '0 0', textShadow: shadow }}>
          {chars.map((ch, i) => {
            const s = instant ? 1 : bounce(f, at + i * stagger, 13, 210, 0.6);
            const fall = easeIn((f - out - i * 0.5) / 7, 2);
            const rx = instant && fall === 0 ? 0 : mix(88, 0, s) - 90 * fall;
            return <span key={i} style={{ display: 'inline-block', transformOrigin: '50% 88%', transform: `rotateX(${rx}deg)`, opacity: clamp01(Math.min(s * 4, (1 - fall) * 3)), marginRight: ja && (ch === '、' || ch === '。') ? -size * 0.42 : 0 }}>{ch}</span>;
          })}
        </div>
      </div>
    );
  };

// 「1日目 → 2日目 → 3日目」：数字だけがドミノのように倒れて替わる
const dayText = (n: number, lang: AdLang, dot = false) => (lang === 'ja' ? { pre: '', n: String(n), post: `日目${dot ? '。' : ''}` } : { pre: 'DAY ', n: String(n), post: dot ? '.' : '' });
const DayFlip: React.FC<{ f: number; marks: [number, number][]; out: number; x: number; y: number; size: number; lang: AdLang; instant?: boolean; dot?: boolean }> = ({ f, marks, out, x, y, size, lang, instant, dot }) => {
  const bounce = useBounce();
  if (f < marks[0][0] || f > out + 14) return null;
  const k = marks.reduce((acc, [at], i) => (f >= at ? i : acc), 0);
  const ja = lang === 'ja';
  const cur = dayText(marks[k][1], lang, dot);
  const prev = k > 0 ? dayText(marks[k - 1][1], lang, dot) : null;
  const s = k === 0 && instant ? 1 : bounce(f, marks[k][0], 12, 230, 0.55);
  const fall = easeIn((f - out) / 8, 2);
  return (
    <div style={{ position: 'absolute', left: x, top: y, perspective: 900, transformOrigin: '0 88%' }}>
      <div style={{ display: 'flex', alignItems: 'baseline', fontFamily: ja ? JAPANESE : LATIN, fontWeight: ja ? 900 : 400, fontSize: size, lineHeight: 1.12, color: UI.ink, transform: `${ja ? `scaleX(${JAPANESE_SQUEEZE}) ` : ''}rotateX(${-90 * fall}deg)`, transformOrigin: '0 88%', opacity: clamp01((1 - fall) * 3), whiteSpace: 'pre', letterSpacing: ja ? -size * 0.02 : 0 }}>
        <span>{cur.pre}</span>
        <span style={{ position: 'relative', display: 'inline-block', fontSize: ja ? size * 1.22 : size, transformOrigin: '50% 88%', transform: `rotateX(${mix(88, 0, s)}deg)`, opacity: clamp01(s * 4), fontVariantNumeric: 'tabular-nums' }}>{cur.n}</span>
        {prev && s < 0.98 && f - marks[k][0] < 8 && <span style={{ position: 'absolute', left: ja ? 0 : undefined, marginLeft: ja ? 0 : size * 1.42, fontSize: ja ? size * 1.22 : size, transformOrigin: '50% 88%', transform: `rotateX(${-90 * easeIn((f - marks[k][0]) / 6, 1.5)}deg)`, opacity: 1 - lin(f, marks[k][0] + 3, 4) }}>{prev.n}</span>}
        <span>{cur.post}</span>
      </div>
    </div>
  );
};

const T = {
  ja: {
    hook: '今年こそ、勉強する。', stops: 'いつも、ここで止まる。', easy: ['立てて、', '押すだけ。'], reel: ['1年が、', '1本になる。'], free: ['1年のVlogも、', '無料。'],
    end: ['今年は、', '4日目がある。'], app: 'スタディリール', store: 'App Store で無料', note: '一部の機能は有料（Pro）',
  },
  en: {
    hook: "THIS YEAR, I'LL STUDY.", stops: 'IT ALWAYS STOPS HERE.', easy: ['STAND IT UP.', 'HIT RECORD.'], reel: ['ONE YEAR.', 'ONE REEL.'], free: ['THE WHOLE YEAR.', 'FREE.'],
    end: ['THIS YEAR HAS', 'A DAY 4.'], app: 'StudyReel', store: 'Free on the App Store', note: 'Some features require Pro',
  },
};

const HOOK = { x: 84, y: 236 };

const SearchCard: React.FC<{ f: number; lang: AdLang }> = ({ f, lang }) => {
  const bounce = useBounce();
  const at = E.turn + 6;
  const out = E.back - 2;
  const s = bounce(f, at, 17, 170, 0.8);
  if (f < at) return null;
  const gone = easeIn((f - out) / 8, 2);
  const word = Array.from(T[lang].app);
  const typeAt = at + 9;
  const per = lang === 'ja' ? 2.4 : 1.9;
  const n = Math.max(0, Math.min(word.length, Math.floor((f - typeAt) / per)));
  const typed = n === word.length;
  const store = bounce(f, typeAt + word.length * per + 3, 15, 190);
  return (
    <div style={{ position: 'absolute', left: 0, right: 0, top: 1196, opacity: (1 - gone) * clamp01(s * 2), transform: `translateY(${(1 - s) * 70 + gone * 40}px)` }}>
      <div style={{ margin: '0 auto', width: 760, height: 124, borderRadius: 62, background: 'rgba(255,255,255,0.96)', boxShadow: '0 24px 60px rgba(46,58,70,0.20), 0 2px 8px rgba(46,58,70,0.08)', display: 'flex', alignItems: 'center', gap: 26, padding: '0 46px', boxSizing: 'border-box' }}>
        <svg viewBox="0 0 40 40" width={54} height={54} fill="none" stroke={UI.sub} strokeWidth={4} strokeLinecap="round"><circle cx={17} cy={17} r={11} /><path d="M26 26 L35 35" /></svg>
        <div style={{ fontFamily: lang === 'ja' ? UI_JP : UI_SANS, fontWeight: lang === 'ja' ? 700 : 600, fontSize: 60, color: UI.ink, letterSpacing: lang === 'ja' ? 0 : -1 }}>
          {word.slice(0, n).join('')}
          <span style={{ display: 'inline-block', width: 5, height: 62, marginLeft: 6, verticalAlign: '-10px', background: UI.deep, opacity: typed && Math.floor(f / 13) % 2 ? 0 : 1 }} />
        </div>
      </div>
      <div style={{ marginTop: 30, textAlign: 'center', fontFamily: lang === 'ja' ? UI_JP : UI_SANS, fontWeight: 700, fontSize: 56, color: UI.ink, opacity: store, transform: `translateY(${(1 - store) * 26}px)` }}>{T[lang].store}</div>
      <div style={{ marginTop: 10, textAlign: 'center', fontFamily: UI_JP, fontWeight: 500, fontSize: 27, color: 'rgba(46,58,70,0.62)', opacity: store }}>{T[lang].note}</div>
    </div>
  );
};

// ---------------------------------------------------------------- 完成形

export const DominoAd: React.FC<{ lang?: AdLang; clean?: boolean }> = ({ lang = 'ja', clean = false }) => {
  useAdFonts();
  useUIFonts();
  const g = useCurrentFrame();
  const t = T[lang];
  const ja = lang === 'ja';
  const c = g - C0, d = g - D0, e = g - E0;
  const inA = g < A.end + 4, inB = g >= A.end && g < C0 + 5, inC = g >= C0 && g < D0 + 3, inD = g >= D0 && g < E0 + 3, inE = g >= E0;

  // 録画：飛び込んだ勢いのまま少し寄って落ち着き、止めたら画面の部品だけが消える
  const b = g - A.end;
  const settle = 1 - easeOut(b / 26, 3);
  const grow = 1 + 0.035 * easeIO(b / B_LEN, 1.6);
  const ui = 1 - lin(g, STOP + 6, 8);
  const label = easeOut(lin(g, STOP + 9, 10), 2);
  // 縦 2340 の画面いっぱいの映像 → 9:16 の映像ちょうど
  const cover = mix(2340 / 1920, 1, easeOut(lin(b, 0, 46), 3));
  const day = Math.min(365, Math.floor((data.front[Math.max(0, Math.min(C.end, c))] ?? 0) + 1));

  return (
    <AbsoluteFill style={{ background: UI.paper, overflow: 'hidden' }}>
      {inC && <Frame dir={`c_${lang}`} i={Math.min(c, C.full)} />}
      {inA && <Frame dir={`a_${lang}`} i={Math.min(g, A.end - 1)} />}
      {inB && (
        <AbsoluteFill style={{ opacity: Math.min(lin(b, -1, 4), 1 - lin(g, C0, 4)) }}>
          <div style={{ position: 'absolute', inset: 0, transform: `scale(${mix(grow, 1, easeIO(lin(g, STOP + 4, 16)))})` }}>
            <div style={{ position: 'absolute', inset: 0, transform: `scale(${cover})` }}><Frame dir={`rec_${lang}`} i={Math.min(REC_LAST, g - A.press)} /></div>
          </div>
          <AdLangContext.Provider value={lang}>
            <div style={{ position: 'absolute', left: 0, top: 0, width: 1080, height: 1920, opacity: ui, transform: `scale(${1 + 0.02 * settle})` }}>
              <RecOverlay g={g} lang={lang} />
            </div>
          </AdLangContext.Provider>
          {label > 0 && <Img src={staticFile('ad2/label003.png')} style={{ position: 'absolute', width: 1080, height: 1920, opacity: label }} />}
        </AbsoluteFill>
      )}
      {inE && <Frame dir={`e_${lang}`} i={Math.min(e, E.end - 1)} />}
      {inD && <AbsoluteFill style={{ opacity: Math.min(lin(d, -1, 3), 1 - lin(e, -1, 3)) }}><VlogFrame v={d + (C.full + 1 - C.result)} lang={lang} /></AbsoluteFill>}

      {!clean && <>
        {/* 冒頭 */}
        <Words f={g} at={0} out={A.stop + 1} x={HOOK.x} y={HOOK.y} size={ja ? 112 : 112} lang={lang} instant>{t.hook}</Words>
        <DayFlip f={g} marks={[[0, 1], [A.h2, 2], [A.h3, 3]]} out={A.press + 2} x={HOOK.x} y={HOOK.y + (ja ? 128 : 142)} size={ja ? 158 : 190} lang={lang} instant />
        <Words f={g} at={A.stop + 7} out={A.press + 1} x={HOOK.x} y={HOOK.y} size={ja ? 106 : 112} lang={lang} stagger={0.7}>{t.stops}</Words>
        {/* 録画 */}
        {t.easy.map((w, i) => <Words key={w} f={g} at={A.end + 12 + i * 11} out={STOP - 8 + i * 2} x={84} y={560 + i * (ja ? 178 : 186)} size={ja ? 176 : 178} lang={lang} color="white" shadow="0 6px 40px rgba(46,58,70,0.45), 0 2px 8px rgba(46,58,70,0.30)">{w}</Words>)}
        {/* 4日目 */}
        <DayFlip f={c} marks={[[12, 3]]} out={C.tip + 7} x={HOOK.x} y={HOOK.y} size={ja ? 158 : 190} lang={lang} />
        <DayFlip f={c} marks={[[C.hit5 - 1, 4]]} out={C.hit5 + 34} x={HOOK.x} y={HOOK.y - 20} size={ja ? 236 : 300} lang={lang} dot />
        {c >= C.hit5 + 42 && c < C.rise + 8 && (
          <div style={{ position: 'absolute', left: HOOK.x, top: HOOK.y, fontFamily: ja ? JAPANESE : LATIN, fontWeight: ja ? 900 : 400, fontSize: ja ? 118 : 140, lineHeight: 1.12, color: UI.ink, transform: ja ? `scaleX(${JAPANESE_SQUEEZE})` : undefined, transformOrigin: '0 0', opacity: Math.min(lin(c, C.hit5 + 42, 5), 1 - lin(c, C.rise, 8)), fontVariantNumeric: 'tabular-nums', whiteSpace: 'pre' }}>
            {ja ? <><span style={{ fontSize: 158 }}>{day}</span>日目</> : `DAY ${day}`}
          </div>
        )}
        {/* 渦 */}
        {t.reel.map((w, i) => <Words key={w} f={c} at={C.top - 6 + i * 10} out={C.slow - 4 + i * 2} x={0} align="center" y={236 + i * (ja ? 0 : 0) + i * 176} size={ja ? 164 : 178} lang={lang}>{w}</Words>)}
        {/* 引き → 最後 */}
        {t.free.map((w, i) => <Words key={w} f={e} at={8 + i * 6} out={E.turn - 1 + i} x={HOOK.x} y={HOOK.y + i * (ja ? 134 : 150)} size={i ? (ja ? 176 : 210) : (ja ? 116 : 128)} lang={lang} stagger={0.7}>{w}</Words>)}
        {t.end.map((w, i) => <Words key={w} f={e} at={E.turn + 9 + i * 7} out={E.back - 4 + i} x={HOOK.x} y={HOOK.y + i * (ja ? 134 : 150)} size={i ? (ja ? 166 : 210) : (ja ? 116 : 128)} lang={lang} stagger={0.8}>{w}</Words>)}
        <SearchCard f={e} lang={lang} />
        {/* くり返しの継ぎ目：冒頭のことばが立ち上がったところで、0コマ目へ */}
        <Words f={e} at={E.end - 13} out={9999} x={HOOK.x} y={HOOK.y} size={112} lang={lang} stagger={0.35}>{t.hook}</Words>
        <DayFlip f={e} marks={[[E.end - 11, 1]]} out={9999} x={HOOK.x} y={HOOK.y + (ja ? 128 : 142)} size={ja ? 158 : 190} lang={lang} />
      </>}
    </AbsoluteFill>
  );
};

// 録画の画面の部品だけ（映像は別に描く）
const RecOverlay: React.FC<{ g: number; lang: AdLang }> = ({ g }) => {
  const bounce = useBounce();
  const press = g >= STOP - 2 ? bounce(g, STOP - 2, 20, 500) * (1 - bounce(g, STOP + 3, 9, 260)) : 0;
  return (
    <div style={{ position: 'absolute', inset: 0 }}>
      <RecordingScreen height={1920} recording timer={timerText(g - A.press)} press={press} morph={1} blink={Math.floor(g / 10) % 2 === 0} bare />
    </div>
  );
};
