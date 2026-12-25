import React, { createContext, useContext, useEffect, useState } from 'react';
import { continueRender, delayRender, staticFile } from 'remotion';

// 広告に出すアプリの画面（Remotion で描き直したもの）。実際のアプリと同じ並び・色・文字にする。
// 座標は横 1080 の画面で決める（スマホの枠に入れるときは scale で縮める）

// 広告の言語。画面の文字はアプリの日本語版・英語版（Localizable.strings）と同じ言葉にする
export type AdLang = 'ja' | 'en';
export const AdLangContext = createContext<AdLang>('ja');
const COPY = {
  ja: {
    ready: '開始前 · ストップウォッチ · タイムラプス', running: '録画中 · ストップウォッチ · タイムラプス', modes: ['タイムラプス', '全部録画', '録画なし'],
    faceMosaic: '顔にモザイク', myGoal: 'my goal ✦', goalDate: '1/5(火)', goalName: 'TOEIC 800点',
    studyTime: '勉強時間', hours: (a: number, b: number) => `${a} / ${b}時間`, bestScore: '過去問の最高点', points: (a: number, b: number) => `${a} / ${b}点`,
    today: '今日', goal: '目標', thisWeekShort: '今週', share: '共有する', materials: '教材',
    shareTitle: '共有する', tabs: ['今日', '今週', '先週'], todaysStudy: '今日の勉強', weeksStudy: '今週の勉強',
    weekdays: '日月火水木金土', subjects: [['数学', '3時間35分'], ['物理', '1時間20分'], ['英語', '50分']],
    hm: (h: number, m: number) => ({ h: `${h}`, hu: '時間', m: `${m}`, mu: '分' }),
    periods: ['今日', '今週', '今月', '今年'], days: (n: number) => ({ n: `${n}`, u: '日分' }),
    studyDays: '勉強した日', daysUnit: '日', appName: 'スタディリール', search: 'スタディリール', free: 'App Store で無料', makeVlog: 'Vlogを作る', close: '閉じる', vlogTitle: 'Vlog・SNS用の動画', monthsStudy: '今月の勉強', yearsStudy: '今年の勉強', clips: (n: number, t: string) => `${n}本 · 合計 ${t}`, orientation: '向き', orientations: ['縦向き', '横向き'], length: '長さ', lengths: ['おまかせ', '15秒', '30秒', '60秒'], clipText: '動画ごとに出す文字', clipTextItems: ['日付', '教科', '勉強時間'], bgm: 'BGM', none: 'なし', making: 'Vlogを作っています', cancel: 'キャンセル', saveToPhotos: '写真に保存', startOver: '作り直す', hashtags: 'ハッシュタグをつける', proNote: '一部の機能は有料（Pro）',
  },
  en: {
    ready: 'Ready · Stopwatch · Time-lapse', running: 'Recording · Stopwatch · Time-lapse', modes: ['Time-lapse', 'Full', 'Off'],
    faceMosaic: 'Face mosaic', myGoal: 'my goal ✦', goalDate: 'Tue 1/5', goalName: 'TOEIC 800',
    studyTime: 'Study time', hours: (a: number, b: number) => `${a} / ${b} h`, bestScore: 'Best past-paper score', points: (a: number, b: number) => `${a} / ${b}`,
    today: 'Today', goal: 'Goal', thisWeekShort: 'This week', share: 'Share', materials: 'Materials',
    shareTitle: 'Share', tabs: ['Today', 'This week', 'Last week'], todaysStudy: "Today's study", weeksStudy: "This week's study",
    weekdays: 'SMTWTFS', subjects: [['Math', '3h 35m'], ['Physics', '1h 20m'], ['English', '50m']],
    hm: (h: number, m: number) => ({ h: `${h}`, hu: 'h ', m: `${m}`, mu: 'm' }),
    periods: ['Today', 'Week', 'Month', 'Year'], days: (n: number) => ({ n: `${n}`, u: n === 1 ? ' day' : ' days' }),
    studyDays: 'Study days', daysUnit: ' days', appName: 'StudyReel', search: 'StudyReel', free: 'Free on the App Store', makeVlog: 'Make Vlog', close: 'Close', vlogTitle: 'Vlog & social video', monthsStudy: 'This month’s study', yearsStudy: 'This year’s study', clips: (n: number, t: string) => `${n} clips · ${t} total`, orientation: 'Orientation', orientations: ['Portrait', 'Landscape'], length: 'Length', lengths: ['Auto', '15s', '30s', '60s'], clipText: 'Text on each clip', clipTextItems: ['Date', 'Subject', 'Study time'], bgm: 'Music', none: 'None', making: 'Making your vlog…', cancel: 'Cancel', saveToPhotos: 'Save to Photos', startOver: 'Start over', hashtags: 'Add hashtags', proNote: 'Some features require Pro',
  },
};
export const useCopy = () => COPY[useContext(AdLangContext)];

export const UI = {
  paper: '#F3F6F9', card: '#FFFFFF', ink: '#2E3A46', sub: '#8E9AA6', line: '#E3E9EF',
  acc: '#9EC3E2', soft: '#E1EDF6', deep: '#5E8DB8', red: '#FF3B30',
};
export const UI_SANS = 'Inter, "Zen Kaku Gothic New", sans-serif';
export const UI_JP = '"Zen Kaku Gothic New", Inter, sans-serif';
export const UI_MINCHO = '"Shippori Mincho", serif';
export const UI_SERIF = '"Cormorant Garamond", serif';

export const useUIFonts = () => {
  const [handle] = useState(() => delayRender('ui fonts'));
  useEffect(() => {
    const faces = [
      new FontFace('Inter', `url(${staticFile('fonts/Inter[opsz,wght].ttf')})`, { weight: '100 900' }),
      new FontFace('Zen Kaku Gothic New', `url(${staticFile('fonts/ZenKakuGothicNew-Medium.ttf')})`, { weight: '500' }),
      new FontFace('Zen Kaku Gothic New', `url(${staticFile('fonts/ZenKakuGothicNew-Regular.ttf')})`, { weight: '400' }),
      new FontFace('Zen Kaku Gothic New', `url(${staticFile('fonts/ZenKakuGothicNew-Bold.ttf')})`, { weight: '700' }),
      new FontFace('Shippori Mincho', `url(${staticFile('fonts/ShipporiMincho-SemiBold.ttf')})`, { weight: '600' }),
      new FontFace('Shippori Mincho', `url(${staticFile('fonts/ShipporiMincho-Regular.ttf')})`, { weight: '400' }),
      new FontFace('Cormorant Garamond', `url(${staticFile('fonts/CormorantGaramond[wght].ttf')})`, { weight: '300 700' }),
      new FontFace('Cormorant Garamond', `url(${staticFile('fonts/CormorantGaramond-Italic[wght].ttf')})`, { weight: '300 700', style: 'italic' }),
      new FontFace('Anton', `url(${staticFile('fonts/Anton-Regular.ttf')})`),
    ];
    Promise.all(faces.map((f) => f.load().then((l) => document.fonts.add(l)))).then(() => continueRender(handle));
  }, [handle]);
};

// ---- アイコン（線のアイコン。SF Symbols に近い太さ） ----
const Icon: React.FC<{ d: React.ReactNode; size?: number; color?: string }> = ({ d, size = 40, color = 'white' }) => (
  <svg viewBox="0 0 40 40" width={size} height={size} fill="none" stroke={color} strokeWidth={3.4} strokeLinecap="round" strokeLinejoin="round">{d}</svg>
);
export const IconClose = (p: { size?: number; color?: string }) => <Icon {...p} d={<path d="M11 11 L29 29 M29 11 L11 29" />} />;
export const IconMusic = (p: { size?: number; color?: string }) => <Icon {...p} d={<><path d="M15 29 V11 L29 8 V25" /><circle cx={12} cy={29} r={4} fill={p.color ?? 'white'} /><circle cx={26} cy={25} r={4} fill={p.color ?? 'white'} /></>} />;
export const IconCup = (p: { size?: number; color?: string }) => <Icon {...p} d={<><path d="M9 15 H27 V24 A8 8 0 0 1 19 32 H17 A8 8 0 0 1 9 24 Z" /><path d="M27 18 H30 A3.5 3.5 0 0 1 30 25 H27" /><path d="M15 6 Q13 9 15 11 M21 6 Q19 9 21 11" /></>} />;
export const IconFlip = (p: { size?: number; color?: string }) => <Icon {...p} d={<><rect x={6} y={12} width={28} height={20} rx={4} /><path d="M15 12 L17 8 H23 L25 12" /><path d="M14 22 A6 6 0 0 1 25 19 M26 23 A6 6 0 0 1 15 25" /></>} />;
export const IconPause = (p: { size?: number; color?: string }) => <Icon {...p} d={<path d="M15 11 V29 M25 11 V29" />} />;
export const IconMoon = (p: { size?: number; color?: string }) => <Icon {...p} d={<path d="M27 25 A11 11 0 1 1 18 9 A8.5 8.5 0 0 0 27 25 Z" />} />;
export const IconRotate = (p: { size?: number; color?: string }) => <Icon {...p} d={<><rect x={12} y={12} width={16} height={22} rx={3} /><path d="M10 9 A10 10 0 0 1 26 6 L24 3 M26 6 L23 8" /></>} />;

// 半透明の親の中では背景のぼかしが効かず、丸いボタンが1コマで暗くなる。部品を薄れさせる場面では、ぼかしを切っておく
export const GlassBlur = React.createContext(true);
const Glass: React.FC<{ size?: number; children: React.ReactNode; style?: React.CSSProperties }> = ({ size = 92, children, style }) => (
  <div style={{ width: size, height: size, borderRadius: size / 2, background: 'rgba(255,255,255,0.24)', backdropFilter: React.useContext(GlassBlur) ? 'blur(12px)' : undefined, display: 'flex', alignItems: 'center', justifyContent: 'center', ...style }}>{children}</div>
);

// iPhone の状態バー
export const StatusBar: React.FC<{ color?: string }> = ({ color = 'white' }) => (
  <div style={{ position: 'absolute', left: 0, right: 0, top: 0, height: 140, display: 'flex', alignItems: 'center', justifyContent: 'space-between', padding: '24px 84px 0 110px', color, fontFamily: UI_SANS, fontWeight: 600, fontSize: 44 }}>
    <span>9:41</span>
    <span style={{ display: 'flex', alignItems: 'center', gap: 14 }}>
      <svg width={52} height={30} viewBox="0 0 52 30">{[0, 1, 2, 3].map((i) => <rect key={i} x={i * 13} y={22 - i * 7} width={9} height={8 + i * 7} rx={2.5} fill={color} />)}</svg>
      <svg width={66} height={32} viewBox="0 0 66 32"><rect x={1.5} y={1.5} width={56} height={29} rx={8} fill="none" stroke={color} strokeWidth={3} opacity={0.5} /><rect x={6} y={6} width={44} height={20} rx={5} fill={color} /><rect x={60} y={11} width={4} height={10} rx={2} fill={color} opacity={0.5} /></svg>
    </span>
  </div>
);

// ---- 録画画面 ----
// recording：撮っているか。press：録画ボタンを押しているときの縮み（0〜1）。morph：丸 → 四角（0〜1）
export const RecordingScreen: React.FC<{
  width?: number;
  height: number;
  recording: boolean;
  timer: string;
  press?: number;
  ripple?: number;   // 押した瞬間に広がる輪（0〜1）。広告の中だけの合図
  morph?: number;
  blink?: boolean;
  bare?: boolean;   // 映像を別に描くとき：背景を透明にする
  air?: number;     // 0〜1。ボタンより下の影を抜いて、明るくする（広告だけ）
  children?: React.ReactNode;
}> = ({ width = 1080, height, recording, timer, press = 0, ripple = 0, morph = 0, blink = true, bare = false, air = 0, children }) => {
  const c = useCopy();
  return (
  <div style={{ position: 'relative', width, height, overflow: bare ? 'visible' : 'hidden', background: bare ? undefined : '#1E2630', fontFamily: UI_JP }}>
    {children}
    <div style={{ position: 'absolute', left: 0, right: 0, top: -260, height: 780, background: 'linear-gradient(rgba(20,26,34,0.35), rgba(20,26,34,0.35) 33%, rgba(20,26,34,0))' }} />
    <div style={{ position: 'absolute', left: 0, right: 0, bottom: -760, height: 1380, background: `linear-gradient(rgba(20,26,34,0), rgba(20,26,34,${0.35 - 0.05 * air}) ${44.6 - 12 * air}%, rgba(20,26,34,${0.35 - 0.31 * air}) ${100 - 28 * air}%, rgba(20,26,34,${0.35 - 0.35 * air}))` }} />
    <StatusBar />
    {/* 左上のボタン */}
    <div style={{ position: 'absolute', left: 60, top: 170, display: 'flex', gap: 22 }}>
      <Glass><IconClose size={42} /></Glass>
      <Glass><IconMusic size={42} /></Glass>
      {!recording && <Glass><IconCup size={44} /></Glass>}
      <Glass><IconFlip size={44} /></Glass>
    </div>
    {/* 右上の時間 */}
    <div style={{ position: 'absolute', right: 64, top: 300, textAlign: 'right', color: 'white', textShadow: '0 4px 24px rgba(0,0,0,0.25)' }}>
      <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'flex-end', gap: 18, fontFamily: UI_SANS, fontWeight: 800, fontSize: 136, letterSpacing: -3, fontVariantNumeric: 'tabular-nums', lineHeight: 1 }}>
        <span style={{ width: 24, height: 24, borderRadius: 12, background: recording ? UI.red : 'rgba(255,255,255,0.6)', opacity: recording && !blink ? 0.3 : 1 }} />
        {timer}
      </div>
      <div style={{ fontSize: 34, marginTop: 12, opacity: 0.9 + 0.1 * air, fontWeight: air ? 500 : undefined, textShadow: air ? `0 1px 5px rgba(20,26,34,${0.45 * air}), 0 2px 16px rgba(20,26,34,${0.6 * air})` : undefined }}>{recording ? c.running : c.ready}</div>
    </div>
    {/* 下：撮り方の切り替えと録画ボタン */}
    {!recording && (
      <div style={{ position: 'absolute', left: 0, right: 0, bottom: 380, display: 'flex', justifyContent: 'center', gap: 18 }}>
        {c.modes.map((label, i) => (
          <div key={label} style={{ padding: '18px 34px', borderRadius: 999, fontSize: 34, fontWeight: 500, background: i === 0 ? 'white' : 'rgba(255,255,255,0.22)', color: i === 0 ? UI.ink : 'white', display: 'flex', alignItems: 'center', gap: 10 }}>{label}{i === 1 && <span style={{ fontFamily: UI_SANS, fontWeight: 800, fontSize: 20, letterSpacing: 1, padding: '3px 9px', borderRadius: 8, background: 'rgba(255,255,255,0.28)' }}>PRO</span>}</div>
        ))}
      </div>
    )}
    <div style={{ position: 'absolute', left: 0, right: 0, bottom: 130, display: 'flex', alignItems: 'center', justifyContent: 'center', gap: 120 }}>
      {recording && <Glass size={120}><IconPause size={50} /></Glass>}
      <div style={{ width: 196, height: 196, borderRadius: 98, border: '10px solid white', boxSizing: 'border-box', display: 'flex', alignItems: 'center', justifyContent: 'center', position: 'relative', transform: `scale(${1 - 0.08 * press})` }}>
        {ripple > 0 && ripple < 1 && [0, 0.28].map((lag) => {
          const r = Math.max(0, (ripple - lag) / (1 - lag));
          return <div key={lag} style={{ position: 'absolute', left: -10, top: -10, width: 196, height: 196, borderRadius: 98, boxSizing: 'border-box', border: `${26 * (1 - r) + 3}px solid ${UI.red}`, opacity: r > 0 ? (1 - r) * 0.95 : 0, transform: `scale(${1 + 2.4 * (1 - (1 - r) ** 2.4)})` }} />;
        })}
        <div style={{
          width: 156 - 82 * morph, height: 156 - 82 * morph, borderRadius: 78 - 60 * morph,
          background: recording ? 'white' : UI.red, transform: `scale(${1 - 0.12 * press})`,
          boxShadow: recording ? undefined : '0 8px 30px rgba(255,59,48,0.45)',
        }} />
      </div>
      {recording && <Glass size={120}><IconMoon size={50} /></Glass>}
    </div>
  </div>
);
};

// ---- ホームの「撮った日」の1行（日付 + サムネイル + 時間の札） ----
export const DayRow: React.FC<{ day: number; weekday: string; minutes: number; width?: number; children: React.ReactNode }> = ({ day, weekday, minutes, width = 420, children }) => {
  const h = width * 1.18;
  const label = minutes >= 60 ? `${Math.floor(minutes / 60)}h ${String(minutes % 60).padStart(2, '0')}m` : `${minutes}m`;
  return (
    <div style={{ width, height: h, borderRadius: 34, overflow: 'hidden', position: 'relative', background: UI.card }}>
      {children}
      <div style={{ position: 'absolute', left: 26, top: 22, color: 'white', textShadow: '0 2px 12px rgba(0,0,0,0.25)' }}>
        <div style={{ fontFamily: UI_MINCHO, fontWeight: 600, fontSize: 64, lineHeight: 1 }}>{day}</div>
        <div style={{ fontFamily: UI_SERIF, fontStyle: 'italic', fontSize: 30 }}>{weekday}</div>
      </div>
      <div style={{ position: 'absolute', right: 20, bottom: 20, padding: '6px 16px', borderRadius: 999, background: 'rgba(30,38,48,0.55)', color: 'white', fontFamily: UI_SANS, fontWeight: 600, fontSize: 26 }}>{label}</div>
    </div>
  );
};

// ---- 1年の草（アプリの年のカード）。53 週 × 7 日 ----
export const GRASS_LEVEL = ['#E3E9EF', 'rgba(158,195,226,.45)', 'rgba(158,195,226,.75)', UI.acc, UI.deep];
export const grassLevel = (week: number, day: number) => {
  const r = Math.abs(Math.sin(week * 12.9898 + day * 78.233) * 43758.5453) % 1;
  const trend = week / 52;
  if (r < 0.38 - trend * 0.2) return 0;
  return Math.min(4, 1 + Math.floor(r * 3 + trend * 1.6));
};
export const GRASS = { cell: 13, gap: 3.4, cols: 53 };
