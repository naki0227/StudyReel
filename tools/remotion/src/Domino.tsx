import React from 'react';
import { AbsoluteFill, Img, spring, staticFile, useCurrentFrame, useVideoConfig } from 'remotion';
import { AdLang, AdLangContext, GlassBlur, RecordingScreen, StatusBar, UI, UI_JP, UI_MINCHO, UI_SANS, UI_SERIF, useCopy, useUIFonts } from './AppUI';
import data from './domino-data.json';

// 「4日目のドミノ」（2027年 新年の広告）。3D（tools/blender/ad）のコマの上に、文字と画面を重ねる。
//   DominoScreen：3D のスマホに貼る画面（1080×2340）。DominoAd：完成形（1080×1920・30fps）
// 3D のコマは tools/pv/ad2/<場面>_<ja|en>/0000.jpg〜 に置く（git に入れない）

const A = data.a, C = data.c, E = data.e;
const B_LEN = data.recLen;
const C0 = A.end + B_LEN;             // 本編の始まり
const D0 = C0 + C.full + 1;           // Vlog の全画面
const D_LEN = data.vlogLen;
const E0 = D0 + D_LEN;
export const DOMINO_FRAMES = E0 + E.end;
const STOP = A.press + 86;            // 録画を止める
const REC_LAST = 112;
// 録画の何コマ目を見せるか。飛び込んだ後は少し早回しにして、書き終わりと「止める」を合わせる
const recIndex = (g: number) => Math.min(REC_LAST, Math.round(g <= A.full ? g - A.press : A.full - A.press + (g - A.full) * 1.16));
const VLOG_LAST = data.vlog.length - 1;

const clamp01 = (v: number) => Math.min(1, Math.max(0, v));
const mix = (a: number, b: number, t: number) => a + (b - a) * t;
const lin = (f: number, s: number, d: number) => clamp01((f - s) / d);
const easeIn = (t: number, p = 3) => Math.pow(clamp01(t), p);
const easeOut = (t: number, p = 3) => 1 - Math.pow(1 - clamp01(t), p);
const easeIO = (t: number, p = 2) => { const x = clamp01(t); return x < 0.5 ? Math.pow(2 * x, p) / 2 : 1 - Math.pow(2 - 2 * x, p) / 2; };
const pad4 = (n: number) => String(Math.round(n)).padStart(4, '0');

// 下見用：draft に置き場所（例 'lo'）を入れると、粗いコマ（1つおき）で流れだけを確かめられる
const DraftContext = React.createContext<string | undefined>(undefined);
const RootContext = React.createContext('ad2');   // 完成形は、色を整えたコマ（ad2g）。画面の部品に貼るぶんは素のまま
const Frame: React.FC<{ dir: string; i: number; style?: React.CSSProperties }> = ({ dir, i, style }) => {
  const draft = React.useContext(DraftContext);
  const root = React.useContext(RootContext);
  const at = draft && !/^(rec|days)/.test(dir) ? Math.floor(i / 2) * 2 : i;
  return (
  <Img src={staticFile(`${draft ? root.replace('ad2', draft) : root}/${dir}/${pad4(at)}.jpg`)} style={{ position: 'absolute', width: '100%', height: '100%', objectFit: 'cover', ...style }} />
  );
};

const useBounce = () => {
  const { fps } = useVideoConfig();
  return (frame: number, at: number, damping = 13, stiffness = 200, mass = 0.6) => spring({ frame: frame - at, fps, config: { damping, stiffness, mass } });
};

// ---------------------------------------------------------------- 画面

const timerText = (p: number) => {
  if (p < 0) return '00:00';
  const secs = Math.min(8700, Math.floor(p / 14 + 8700 * easeIn(p / 85, 2.6)));
  if (secs < 3600) return `${String(Math.floor(secs / 60)).padStart(2, '0')}:${String(secs % 60).padStart(2, '0')}`;
  return `${Math.floor(secs / 3600)}:${String(Math.floor(secs / 60) % 60).padStart(2, '0')}:${String(secs % 60).padStart(2, '0')}`;
};

// 録画の画面。g は動画全体のコマ。inset：画面の上下が画角からはみ出すぶん、部品を内側へ寄せる
const UNDER = 450 / 210;   // 全画面では、部品の下端を 1680 に。SNS の説明文に「止める」ボタンが隠れない
export const Rec: React.FC<{ g: number; inset: number; lang: AdLang; uiOpacity?: number }> = ({ g, inset, lang, uiOpacity = 1 }) => {
  const bounce = useBounce();
  const H = 2340;
  const p = g - A.press;
  const recording = p >= 0;
  const press = recording && p < 40 ? 1.6 * (1 - bounce(g, A.press + 2, 9, 260)) : g >= STOP ? (1 - bounce(g, STOP + 3, 9, 260)) * bounce(g, STOP - 2, 20, 500) : 0;
  const img = <Frame dir={`rec_${lang}`} i={Math.max(0, recIndex(g))} />;
  return (
    <div style={{ position: 'absolute', width: 1080, height: H, overflow: 'hidden', background: '#D8CDBF' }}>
      {img}
      <div style={{ position: 'absolute', left: 0, top: inset, width: 1080, height: H - inset * (1 + UNDER), opacity: uiOpacity }}>
        <RecordingScreen height={H - inset * (1 + UNDER)} recording={recording} timer={timerText(p)} press={press} ripple={lin(p, -1, 17)} morph={recording ? bounce(g, A.press, 12, 240) : 0} blink={Math.floor(g / 10) % 2 === 0} bare />
      </div>
    </div>
  );
};

const VLOG_VIDEO = { x: 138, y: 400, w: 804, h: 1429 };
const MONTH_EN = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
const hours = (min: number, lang: AdLang) => (lang === 'ja' ? `${min >= 60 ? `${Math.floor(min / 60)}時間` : ''}${min % 60 ? `${min % 60}分` : ''}` : `${min >= 60 ? `${Math.floor(min / 60)}h ` : ''}${min % 60 ? `${min % 60}m` : ''}`.trim());
const VIDEO_SHADOW = '0 0 32px rgba(30,38,48,0.55), 0 2px 14px rgba(30,38,48,0.72), 0 1px 4px rgba(30,38,48,0.60)';   // 白い本の上でも読めるように

// 4日目の札の日付。ほかの札（atlas.py の label）と同じ書体・同じ大きさ。全画面のうちに出て、そのまま札の字になる
const ClipLabel: React.FC<{ scrim?: number; text?: number }> = ({ scrim = 1, text = 1 }) => (
  <div style={{ position: 'absolute', inset: 0 }}><div style={{ position: 'absolute', inset: 0, opacity: scrim, background: 'linear-gradient(rgba(30,38,48,0.36), rgba(30,38,48,0) 40%)' }} /><div style={{ position: 'absolute', inset: 0, opacity: text, color: 'white', lineHeight: 'normal', fontWeight: 600 }}>
    <div style={{ position: 'absolute', left: 85, top: 40, fontFamily: UI_MINCHO, fontSize: 250 }}>1/4</div>
    <div style={{ position: 'absolute', left: 95, top: 350, fontFamily: UI_SERIF, fontSize: 145 }}>{`${Math.floor(DAY4_MIN / 60)}h ${DAY4_MIN % 60}m`}</div>
  </div></div>
);
const DAY4_MIN = 145;     // cardinfo.minutes(3)

// できた1年の Vlog の1コマ（1080×1920）。始めに題、あとは左上に月とその月の合計、右上に日付、下に帯、右下に透かし
export const VlogFrame: React.FC<{ v: number; lang: AdLang }> = ({ v, lang }) => {
  const i = Math.min(VLOG_LAST, Math.max(0, Math.round(v)));
  const m = data.vlog[i];
  const ja = lang === 'ja';
  const total = hours(data.total, lang);
  const title = i < data.title;
  return (
    <div style={{ position: 'absolute', width: 1080, height: 1920, overflow: 'hidden', fontFamily: UI_JP, color: 'white' }}>
      <Frame dir={`vlog_${lang}`} i={i} style={title ? { filter: 'blur(26px) brightness(0.82)', transform: 'scale(1.08)' } : undefined} />
      {title ? (
        <div style={{ position: 'absolute', left: 0, right: 0, top: 830, textAlign: 'center', textShadow: VIDEO_SHADOW }}>
          <div style={{ fontSize: 96, fontWeight: 700 }}>{ja ? '今年の勉強' : 'This year’s study'}</div>
          <div style={{ marginTop: 14, fontSize: 54, fontWeight: 500 }}>{ja ? `合計 ${total}` : `${total} total`}</div>
        </div>
      ) : <>
        <div style={{ position: 'absolute', left: 65, top: 192, textShadow: VIDEO_SHADOW }}>
          <div style={{ fontSize: 54, fontWeight: 700, lineHeight: 1.25, letterSpacing: 1 }}>{ja ? `${m.m}月` : MONTH_EN[m.m - 1]}</div>
          <div style={{ marginTop: 9, fontSize: 35, fontWeight: 600 }}>{hours(m.total, lang)}</div>
        </div>
        <div style={{ position: 'absolute', right: 65, top: 192, fontSize: 54, fontWeight: 700, lineHeight: 1.25, letterSpacing: 1, textShadow: VIDEO_SHADOW, fontVariantNumeric: 'tabular-nums' }}>{m.m}/{m.d}</div>
        <div style={{ position: 'absolute', left: 0, right: 0, top: 1399, display: 'flex', justifyContent: 'center' }}>
          <div style={{ padding: '18px 39px', borderRadius: 60, background: 'rgba(0,0,0,0.45)', fontSize: 46, fontWeight: 500, lineHeight: 1.2, whiteSpace: 'nowrap' }}>{ja ? `今年 ${total} · ${data.streak}日連続` : `This year ${total} · ${data.streak}-day streak`}</div>
        </div>
      </>}
      <div style={{ position: 'absolute', right: 54, bottom: 50, fontFamily: UI_SERIF, fontWeight: 600, fontSize: 42, opacity: 0.85, textShadow: VIDEO_SHADOW }}>StudyReel</div>
    </div>
  );
};

const TABS = { ja: ['今日', '今週', '先週', '今月', '先月', '今年'], en: ['Today', 'This week', 'Last week', 'This month', 'Last month', 'This year'] };
const THUMB_DAYS = [3, 4, 5, 9, 16, 23];

// 「Vlog・SNS用の動画」。f は本編のコマ
const VlogSheet: React.FC<{ f: number; v: number; lang: AdLang; corner?: number; week?: React.ReactNode }> = ({ f, v, lang, corner, week }) => {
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
        {TABS[lang].map((t, i) => (week && i === 5 ? `${t} Pro` : t)).map((t, i) => <div key={t} style={{ flex: 1, borderRadius: 19, background: i === (week ? 1 : 5) ? 'white' : undefined, boxShadow: i === (week ? 1 : 5) ? '0 3px 10px rgba(0,0,0,0.08)' : undefined, display: 'flex', alignItems: 'center', justifyContent: 'center', fontFamily: UI_JP, fontWeight: 500, fontSize: lang === 'en' ? 24 : 32, color: UI.ink, whiteSpace: 'nowrap' }}>{t}</div>)}
      </div>
      {!done && <>
        <div style={{ position: 'absolute', left: 54, right: 54, top: 420, display: 'flex', justifyContent: 'space-between', alignItems: 'baseline' }}>
          <span style={{ fontFamily: UI_MINCHO, fontWeight: 600, fontSize: 64, color: UI.ink }}>{c.yearsStudy}</span>
          <span style={{ fontFamily: UI_JP, fontSize: 34, color: UI.sub }}>{c.clips(data.clips, hours(data.total, lang))}</span>
        </div>
        <div style={{ position: 'absolute', left: 54, right: 0, top: 530, height: 170, overflow: 'hidden', display: 'flex', gap: 22 }}>
          {THUMB_DAYS.map((d) => <div key={d} style={{ position: 'relative', flex: '0 0 auto', width: 264, height: 165, borderRadius: 22, overflow: 'hidden' }}><Frame dir={`days_${lang}`} i={d} style={{ objectPosition: '50% 52%' }} /></div>)}
        </div>
        <div style={{ position: 'absolute', left: 54, right: 54, top: 744, height: 700, borderRadius: 40, background: 'white' }}>
          <div style={{ ...label, top: 38 }}>{c.orientation}</div>
          <Seg items={c.orientations} y={88} />
          <div style={{ ...label, top: 206 }}>{c.length}</div>
          <Seg items={c.lengths} y={256} />
          <div style={{ ...label, top: 374 }}>{c.clipText}</div>
          <div style={{ position: 'absolute', left: 48, top: 424, display: 'flex', gap: 14 }}>{c.clipTextItems.map((t) => <Chip key={t} on>✓ {t}</Chip>)}</div>
          <div style={{ ...label, top: 530 }}>{c.bgm}</div>
          <div style={{ position: 'absolute', left: 48, top: 580, display: 'flex', gap: 14 }}><Chip>{c.none}</Chip><Chip on>Morning</Chip></div>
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
        <div style={{ position: 'absolute', left: VLOG_VIDEO.x, top: VLOG_VIDEO.y, width: VLOG_VIDEO.w, height: VLOG_VIDEO.h, borderRadius: 44 * (corner ?? 1 - easeIO(lin(f, C.full - 12, 11))), overflow: 'hidden', transform: `scale(${mix(0.9, 1, appear)})`, background: UI.ink }}>
          <div style={{ position: 'absolute', transform: `scale(${VLOG_VIDEO.w / 1080})`, transformOrigin: '0 0' }}>{week ?? <VlogFrame v={v} lang={lang} />}</div>
        </div>
        <div style={{ position: 'absolute', left: 54, right: 54, top: 1862, height: 138, borderRadius: 999, background: UI.deep, color: 'white', display: 'flex', alignItems: 'center', justifyContent: 'center', gap: 18, fontFamily: UI_JP, fontWeight: 700, fontSize: 46 }}>
          <svg viewBox="0 0 40 40" width={50} height={50} fill="none" stroke="white" strokeWidth={3} strokeLinecap="round" strokeLinejoin="round"><path d="M20 5 v20 M13 12 l7 -7 l7 7" /><path d="M12 18 h-3 v16 h22 v-16 h-3" /></svg>
          {c.share}
        </div>
        {!week && <div style={{ position: 'absolute', left: 60, right: 60, top: 2018, height: 82, display: 'flex', alignItems: 'center', justifyContent: 'space-between', fontFamily: UI_JP, fontSize: 38, color: UI.ink }}>
          {c.hashtags}
          <div style={{ width: 134, height: 80, borderRadius: 40, background: UI.acc, position: 'relative' }}><div style={{ position: 'absolute', right: 6, top: 6, width: 68, height: 68, borderRadius: 34, background: 'white', boxShadow: '0 3px 8px rgba(0,0,0,0.15)' }} /></div>
        </div>}
        <div style={{ position: 'absolute', left: 54, right: 54, top: week ? 2030 : 2120, display: 'flex', gap: 28 }}>
          {[c.saveToPhotos, c.startOver].map((t) => <div key={t} style={{ flex: 1, height: 116, borderRadius: 999, background: UI.soft, color: UI.deep, display: 'flex', alignItems: 'center', justifyContent: 'center', fontFamily: UI_JP, fontWeight: 500, fontSize: 40 }}>{t}</div>)}
        </div>
      </>}
    </div>
  );
};

// できあがった1年の Vlog の画面（めくるノートの広告で使う）
export const VlogDone: React.FC<{ v: number; lang: AdLang; week?: React.ReactNode }> = ({ v, lang, week }) => <VlogSheet week={week} f={C.end + 60} v={v} lang={lang} corner={1} />;
export const REC_PRESS = A.press;

// 3D のスマホに貼る画面。a：冒頭（0〜）、c：本編の「押す」10コマ前から、e：最後
export const screenFrames = { a: A.end, c: C.end - (C.press - 10) + 1, e: E.end };
export const DominoScreen: React.FC<{ part: 'a' | 'c' | 'e'; lang?: AdLang; draft?: string }> = ({ part, lang = 'ja', draft }) => {
  useUIFonts();
  const n = useCurrentFrame();
  const f = n + C.press - 10;
  const back = easeIO(lin(n, E.back - 8, 12));
  return (
    <DraftContext.Provider value={draft}><AdLangContext.Provider value={lang}>
      <AbsoluteFill style={{ background: 'black' }}>
        {part === 'a' && <Rec g={n} inset={210 * easeIO(lin(n, A.full - 15, 14))} lang={lang} />}
        {part === 'c' && <VlogSheet f={f} v={f - C.result} lang={lang} />}
        {part === 'e' && <>
          <VlogSheet f={C.end + 60} v={C.full + 1 - C.result + D_LEN + n} lang={lang} corner={easeIO(lin(n, 3, 9))} />
          {back > 0 && <div style={{ position: 'absolute', inset: 0, transform: `translateY(${(1 - back) * 2340}px)`, borderRadius: 60, overflow: 'hidden' }}><Rec g={0} inset={0} lang={lang} /></div>}
        </>}
      </AbsoluteFill>
    </AdLangContext.Provider></DraftContext.Provider>
  );
};

// ---------------------------------------------------------------- ことば（ドミノのように立ち、前へ倒れて去る）

// 見出しは、アプリや札の日付と同じ明朝。極太ゴシックは朝の光の中で強すぎた（2Dの広告とは分ける）
const FACE = {
  ja: { family: UI_MINCHO, track: 0.01 },
  en: { family: UI_SERIF, track: -0.012 },
};
const WORD_INK = '#2A435E';   // アイコンの字に近い、濃い青

const Words: React.FC<{ f: number; at: number; out: number; x: number; y: number; size: number; lang: AdLang; children: string; color?: string; stagger?: number; instant?: boolean; align?: 'left' | 'center'; shadow?: string; tracking?: number; keep?: number; from?: number; quick?: boolean }> =
  ({ f, at, out, x, y, size, lang, children, color = WORD_INK, stagger = 1.1, instant, align = 'left', shadow, tracking, keep = 0, from = 0, quick }) => {
    const bounce = useBounce();
    if (f < at || (f > out + 16 && !keep)) return null;
    const chars = Array.from(children);
    const face = FACE[lang];
    return (
      <div style={{ position: 'absolute', left: align === 'center' ? 0 : x, width: align === 'center' ? 1080 : undefined, top: y, display: 'flex', justifyContent: align === 'center' ? 'center' : undefined, perspective: 900, whiteSpace: 'pre' }}>
        <div style={{ display: 'flex', fontFamily: face.family, fontVariantNumeric: 'lining-nums', fontWeight: 600, fontSize: size, lineHeight: 1.16, color, letterSpacing: tracking ?? size * face.track, textShadow: shadow }}>
          {chars.map((ch, i) => {
            const s = instant ? 1 : bounce(f, at + Math.max(0, i - from) * stagger, 19, 190, 0.7);   // 紙がすっと立つ。弾ませない
            const fall = i < keep ? 0 : easeIn((f - out - (i - keep) * (quick ? 0.25 : 0.5)) / (quick ? 6 : 7), 2);
            const rx = instant && fall === 0 ? 0 : mix(88, 0, s) - 90 * fall;
            return <span key={i} style={{ display: 'inline-block', transformOrigin: '50% 88%', transform: `rotateX(${rx}deg)`, opacity: i < from ? 0 : clamp01(Math.min(s * 4, (1 - fall) * 3)), marginRight: ch === '、' || ch === '。' ? -size * 0.42 : 0 }}>{ch}</span>;
          })}
        </div>
      </div>
    );
  };

const T = {
  ja: {
    hook: ['今年こそ、', '勉強する。'], day3: '3日目。', day4: '4日目。', lapse: ['勉強が、', 'タイムラプスに。'], reel: '1年が、1本になる。', free: ['1年のVlogも、', '無料。'],
    end: ['今年は、', '4日目がある。'], keep: 2, app: 'スタディリール', store: 'App Store で無料', note: '一部の機能は有料（Pro）',
  },
  en: {
    hook: ['This year,', 'I’ll study.'], day3: 'Day 3.', day4: 'Day 4.', lapse: ['Your study,', 'time-lapsed.'], reel: 'One year. One reel.', free: ['The whole year.', 'Free.'],
    end: ['This year', 'has a day 4.'], keep: 9, app: 'StudyReel', store: 'Free on the App Store', note: 'Some features require Pro',
  },
};

const HOOK = { x: 84, y: 236 };
const SIZE = { ja: [104, 126], en: [124, 154] } as const;   // 2行のことば：上は小さく、下は大きく
const lineY = (i: number, lang: AdLang) => HOOK.y + i * (lang === 'ja' ? 138 : 140);

const SearchCard: React.FC<{ f: number; lang: AdLang }> = ({ f, lang }) => {
  const bounce = useBounce();
  const at = E.turn + 28;
  const out = E.back - 11;   // 積み木が動き出す前に消し終える
  const s = bounce(f, at, 17, 170, 0.8);
  if (f < at) return null;
  const gone = easeIn((f - out) / 8, 2);
  const word = Array.from(T[lang].app);
  const typeAt = at + 5;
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
      <div style={{ marginTop: 30, textAlign: 'center', fontFamily: FACE[lang].family, fontWeight: 600, fontSize: lang === 'ja' ? 66 : 74, color: WORD_INK, opacity: store, transform: `translateY(${(1 - store) * 26}px)` }}>{T[lang].store}</div>
      <div style={{ marginTop: 10, textAlign: 'center', fontFamily: UI_JP, fontWeight: 500, fontSize: 33, color: 'rgba(42,67,94,0.86)', opacity: store }}>{T[lang].note}</div>
    </div>
  );
};

// ---------------------------------------------------------------- 完成形

export const DominoAd: React.FC<{ lang?: AdLang; clean?: boolean; draft?: string }> = ({ lang = 'ja', clean = false, draft }) => {
  useUIFonts();
  const g = useCurrentFrame();
  const t = T[lang];
  const ja = lang === 'ja';
  const c = g - C0, d = g - D0, e = g - E0;
  const inA = g < A.end + 4, inB = g >= A.end && g < C0 + 5, inC = g >= C0 - 7 && g < D0 + 3, inD = g >= D0 && g < E0 + 3, inE = g >= E0;

  // 録画：飛び込んだ勢いのまま少し寄って落ち着き、止めたら画面の部品だけが消える
  const b = g - A.end;
  const settle = easeOut(b / 22, 3);
  const ui = 1 - lin(g, STOP + 3, 5);
  const label = easeOut(lin(g, STOP + 8, 7), 2);
  // 縦 2340 の画面いっぱいの映像（くぐった勢いで、もう少しだけ寄る）→ 引きはじめ、だんだん速く。9:16 の映像ちょうどになった所で、そのまま 3D の引きへ
  const cover = mix((2340 / 1920) * (1 + 0.06 * settle), 1, Math.pow(lin(b, 8, data.recLen - 8), 1.7));
  return (
    <RootContext.Provider value="ad2g"><DraftContext.Provider value={draft}><AbsoluteFill style={{ background: UI.paper, overflow: 'hidden' }}>
      {inC && <Frame dir={`c_${lang}`} i={Math.max(0, Math.min(c, C.full))} />}
      {inA && <Frame dir={`a_${lang}`} i={Math.min(g, A.end - 1)} />}
      {inB && (
        // 札の角丸が先に現れて、全画面の映像が「札の面」だったと分かる → 3D の札へ
        <AbsoluteFill style={{ opacity: Math.min(lin(b, -1, 2), 1 - lin(g, C0, 2)), overflow: 'hidden', borderRadius: 100 * easeIO(lin(g, C0 - 7, 7)) }}>
          <div style={{ position: 'absolute', inset: 0 }}>
            <div style={{ position: 'absolute', inset: 0, transform: `scale(${cover})` }}><Frame dir={`rec_${lang}`} i={recIndex(g)} /></div>
          </div>
          <AdLangContext.Provider value={lang}>
            <div style={{ position: 'absolute', left: 0, top: 0, width: 1080, height: 1920, opacity: ui, transform: `scale(${1 + 0.015 * settle})` }}>
              <RecOverlay g={g} lang={lang} />
            </div>
          </AdLangContext.Provider>
          {ui < 1 && <ClipLabel scrim={1 - ui} text={label} />}
        </AbsoluteFill>
      )}
      {inE && <Frame dir={`e_${lang}`} i={Math.min(e, E.end - 1)} />}
      {inD && <AbsoluteFill style={{ opacity: Math.min(lin(d, -1, 2), 1 - lin(e, -1, 3)), transform: `scale(${1 + 0.05 * easeOut(d / 16, 2.4) * (1 - easeIO(lin(d, 20, D_LEN - 22), 1.6))})` }}><VlogFrame v={d + (C.full + 1 - C.result)} lang={lang} /></AbsoluteFill>}

      {!clean && <>
        {/* 冒頭：ぶつかった衝撃で、言葉も奥へ倒れる */}
        {t.hook.map((w, i) => <Words key={w} f={g} at={0} out={A.stop - 2 + i} x={HOOK.x} y={lineY(i, lang)} size={SIZE[lang][i]} lang={lang} instant quick>{w}</Words>)}
        <Words f={g} at={A.stop + 4} out={A.slip - 8} x={HOOK.x} y={HOOK.y - (ja ? 6 : 20)} size={ja ? 140 : 176} lang={lang} stagger={0.5} quick>{t.day3}</Words>
        {/* 録画 */}
        {t.lapse.map((w, i) => <Words key={w} f={g} at={A.end + 10 + i * 8} out={STOP - 6 + i * 2} x={84} y={502 + i * (ja ? 156 : 146)} size={ja ? 120 : 156} lang={lang} shadow="0 0 40px rgba(255,255,255,0.95), 0 0 14px rgba(255,255,255,0.75)">{w}</Words>)}
        {/* 4日目 */}
        <Words f={c} at={C.hit5 - 1} out={C.hit5 + 46} x={HOOK.x} y={HOOK.y - 20} size={ja ? 232 : 300} lang={lang} stagger={0.8}>{t.day4}</Words>
        {/* 渦 */}
        <Words f={c} at={C.top - 12} out={C.slow - 10} x={0} align="center" y={232} size={ja ? 112 : 122} lang={lang} stagger={0.9}>{t.reel}</Words>
        <ReelCount c={c} lang={lang} />
        {/* 引き → 最後 */}
        {t.free.map((w, i) => <Words key={w} f={e} at={11 + i * 5} out={E.turn - 1 + i} x={HOOK.x} y={lineY(i, lang)} size={i ? (ja ? 176 : 210) : SIZE[lang][0]} lang={lang} stagger={0.6} quick>{w}</Words>)}
        {t.end.map((w, i) => <Words key={w} f={e} at={E.turn + 8 + i * 4} out={E.back - 6 + i} x={HOOK.x} y={lineY(i, lang)} size={i ? (ja ? 118 : 150) : SIZE[lang][0]} lang={lang} stagger={0.7} keep={i ? 0 : t.keep} quick>{w}</Words>)}
        <SearchCard f={e} lang={lang} />
        {/* くり返しの継ぎ目：「今年」だけを残して、残りの字が入れ替わる → 0コマ目 */}
        {t.hook.map((w, i) => <Words key={w} f={e} at={E.back + 2 + i * 2} out={9999} x={HOOK.x} y={lineY(i, lang)} size={SIZE[lang][i]} lang={lang} stagger={0.5} from={i ? 0 : t.keep}>{w}</Words>)}
      </>}
    </AbsoluteFill></DraftContext.Provider></RootContext.Provider>
  );
};

// ホームの「2027年の Reel ◯日分」。空色の札（撮った日）が倒れた時だけ増える
const ReelCount: React.FC<{ c: number; lang: AdLang }> = ({ c, lang }) => {
  const at = C.top + 6, out = C.slow - 8;
  if (c < at || c > out + 10) return null;
  const front = data.front[Math.max(0, Math.min(C.end, c))];
  const full = data.count[data.count.length - 1];
  const n = Math.round(mix(data.count[Math.min(365, Math.floor(front) + 1)], full, easeIO(lin(c, out - 50, 39))));   // 消える前に247日まで数え切り、読める間だけ止める
  const num = <span style={{ fontWeight: 600, fontSize: 72, color: UI.deep, display: 'inline-block', minWidth: 118, textAlign: 'center', margin: '0 6px' }}>{n}</span>;
  return (
    <div style={{ position: 'absolute', left: 0, right: 0, top: 384, textAlign: 'center', fontFamily: FACE[lang].family, fontVariantNumeric: 'lining-nums', fontWeight: 600, fontSize: lang === 'ja' ? 42 : 50, color: WORD_INK, opacity: Math.min(lin(c, at, 6), 1 - lin(c, out, 8)) }}>
      {lang === 'ja' ? <>2027年の Reel{num}日分</> : <>Your 2027 Reel{num}days</>}
    </div>
  );
};

// 4日目の札の絵（3D の札に貼る。全画面の映像の最後のコマと同じ）
export const DominoDay4: React.FC<{ lang?: AdLang }> = ({ lang = 'ja' }) => {
  useUIFonts();
  return <AbsoluteFill><Frame dir={`rec_${lang}`} i={REC_LAST} /><ClipLabel /></AbsoluteFill>;
};

// 録画の画面の部品だけ（映像は別に描く）
const RecOverlay: React.FC<{ g: number; lang: AdLang }> = ({ g }) => {
  const bounce = useBounce();
  const press = g >= STOP - 2 ? bounce(g, STOP - 2, 20, 500) * (1 - bounce(g, STOP + 3, 9, 260)) : 0;
  return (
    <GlassBlur.Provider value={false}><div style={{ position: 'absolute', inset: 0 }}>
      <RecordingScreen height={2340 - 210 * (1 + UNDER)} recording timer={timerText(g - A.press)} press={press} morph={1} blink={Math.floor(g / 10) % 2 === 0} bare air={easeIO(lin(g, A.full + 1, 22))} />
    </div></GlassBlur.Provider>
  );
};
