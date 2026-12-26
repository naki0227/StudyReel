// 2027年 新年の広告「めくるノート」。会社サイト（company-web）の紹介動画と同じ動きの言葉で作る：
// 白い地に、物はひとつ（ノート）。落ちて、開いて、めくれて、紙から画面が立ち上がる。字もシールも、ばねで弾む。
// すべて時刻 t（秒）だけで決まる。3日目のあと、4日目のページがめくれきらずに戻る → スマホが飛び出して次へ進む。
import React, { useEffect, useState } from 'react';
import { AbsoluteFill, continueRender, delayRender, Img, staticFile, useCurrentFrame, useVideoConfig } from 'remotion';
import { AdLang, AdLangContext, GlassBlur, useUIFonts } from './AppUI';
import { Rec, REC_PRESS, VlogDone } from './Domino';
import data from './domino-data.json';
import times from './flip-data.json';

const clamp = (x: number) => Math.min(1, Math.max(0, x));
const mix = (a: number, b: number, p: number) => a + (b - a) * p;
const at = (t: number, a: number, d: number) => clamp((t - a) / d);
const inOut = (p: number) => (p < 0.5 ? 4 * p ** 3 : 1 - (2 - 2 * p) ** 3 / 2);
const out = (p: number) => 1 - (1 - p) ** 4;
const into = (p: number) => p ** 3;
const spring = (t: number, f = 2.2, d = 6) => (t <= 0 ? 0 : 1 - Math.exp(-d * t) * Math.cos(2 * Math.PI * f * t));

const INK = [31, 45, 61];
// 会社サイトの多色はプロダクトの色分け。StudyReel はひとつのアプリなので、空色の濃淡だけ（赤は録画ボタンだけ）
const HOTS = [[94, 155, 208], [140, 190, 228], [62, 124, 184], [120, 176, 220], [78, 140, 198]];
const rgb = (a: number[], b: number[], p: number) => `rgb(${a.map((x, i) => Math.round(mix(x, b[i], p))).join(',')})`;
const PAGE = { white: '#FFFFFF', film: '#EAF3FB', see: '#DDECF8', grow: '#EAF3FB', vlog: '#D3E6F6' };
const COVER = '#5E9BD0';
const FONT = 'Montserrat, "Noto Sans JP", sans-serif';

const COPY = {
  ja: {
    year: '2027', vow: ['今年こそ、', '勉強する。'], days: ['1日目', '2日目', '3日目'], quit: '三日坊主？',
    film: ['4日目は、', '撮ってみる。'], filmSub: '勉強が、タイムラプスになる',
    see: ['見える。'], seeSub: '今日も今週も、勉強した時間が残る', seeTag: '2h 25m',
    grow: ['のびが、', 'わかる。'], growSub: '過去問の点数も、グラフに', growTag: '+105点',
    year1: ['1年つづくと、'], month: (m: number) => `${m}月`, vlog: ['1本のVlogに。'], vlogSub: '1年のVlogも、無料', vlogTag: '無料',
    app: 'スタディリール', store: 'App Store で無料', note: '一部の機能は有料（Pro）',
  },
  en: {
    year: '2027', vow: ['This year,', 'I’ll study.'], days: ['Day 1', 'Day 2', 'Day 3'], quit: 'Giving up?',
    film: ['Day 4:', 'film it.'], filmSub: 'Your study becomes a time-lapse',
    see: ['See it', 'add up.'], seeSub: 'Every hour, today and this week', seeTag: '2h 25m',
    grow: ['Watch it', 'grow.'], growSub: 'Practice test scores on a graph', growTag: '+105',
    year1: ['Keep going', 'for a year…'], month: (m: number) => ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'][m - 1], vlog: ['…and it’s', 'one vlog.'], vlogSub: 'Your year in a vlog, free', vlogTag: 'Free',
    app: 'StudyReel', store: 'Free on the App Store', note: 'Some features require Pro',
  },
};

// 1年ぶんの紙：各月の最初の場面（vlog の何コマ目か）
const MONTHS = Array.from({ length: 12 }, (_, i) => ({ m: i + 1, v: data.vlog.findIndex((x) => x.m === i + 1) }));

// ---------------------------------------------------------------- 時刻（秒）
const FLIP = times;
export const FLIP_FRAMES = Math.round(FLIP.total * 60);

const W = 940, H = 800, X = 70, SPINE = 950;

// ---------------------------------------------------------------- 字とシール

// 字が1つずつ、紙の行から跳ね上がる。色つきで出て、墨の色に落ち着く
const Rise: React.FC<{ t: number; at: number; lines: string[]; size: number; step?: number; ink?: number[]; hot?: number[][]; wobble?: number; align?: 'left' | 'center' }> = ({ t, at: start, lines, size, step = 0.045, ink = INK, hot = HOTS, wobble, align = 'left' }) => {
  let n = 0;
  return (
    <div style={{ fontFamily: FONT, fontWeight: 800, fontSize: size, lineHeight: 1.16, letterSpacing: '-0.025em', whiteSpace: 'pre', textAlign: align }}>
      {lines.map((line, l) => (
        <div key={l}>{Array.from(line).map((c, i) => {
          const k = n++, u = t - start - k * step, p = spring(u, 1.9, 7);
          const w = wobble === undefined ? 0 : t - wobble - i * 0.09;
          const j = w > 0 ? Math.exp(-0.5 * w) : 0;
          return <span key={i} style={{ display: 'inline-block', transformOrigin: '50% 90%', opacity: clamp(u / 0.05), color: rgb(hot[k % hot.length], ink, at(u, 0.5, 0.35)), transform: `translateY(${(1 - p) * size * 0.4 - (w > 0 ? size * 0.2 * j * Math.abs(Math.sin(w * 7)) : 0)}px) rotate(${w > 0 ? 7 * j * Math.sin(w * 7) * (i % 2 ? 1 : -1) : 0}deg) scale(${mix(0.3, 1, p)})`, marginRight: /[、。]/.test(c) && i === Array.from(line).length - 1 ? '-0.5em' : 0 }}>{c}</span>;
        })}</div>
      ))}
    </div>
  );
};

// 会社サイトのシールの絵（company-web の illustrations.tsx）
const DRAW = {
  study: { tint: '#a9c6ec', box: 96, d: <><path className="f-s ln" d="M52 66l34 10-5 14-34-10z" /><path className="ln-w" d="M56 74l2 1M66 77l2 1M76 80l2 1" /><circle className="f-w ln" cx="40" cy="42" r="30" />{[[40, 25], [57, 42], [40, 59], [23, 42]].map(([x, y]) => <circle key={`${x}${y}`} className="f-s ln" cx={x} cy={y} r="7" />)}<circle className="f-o ln" cx="40" cy="42" r="5" /><circle className="f-o ln" cx="80" cy="16" r="6" /></> },
  pencil: { tint: '#b9d8f0', box: 64, d: <><path className="f-o ln" d="M12 46l28-28 8 8-28 28-11 3z" /><path className="f-w ln" d="M40 18l5-5a3 3 0 0 1 4 0l4 4a3 3 0 0 1 0 4l-5 5" /><path className="ln" d="M17 41l8 8" /></> },
  book: { tint: '#a9c6ec', box: 96, d: <><path className="f-w ln" d="M48 26C38 17 24 15 10 18v54c14-3 28-1 38 8z" /><path className="f-w ln" d="M48 26c10-9 24-11 38-8v54c-14-3-28-1-38 8z" /><path className="ln" d="M20 33c6 0 12 1 17 4M20 45c6 0 12 1 17 4M20 57c5 0 9 1 13 3" /><path className="f-o ln" d="M61 37l15 7-15 12z" /></> },
  mug: { tint: '#c6dff3', box: 64, d: <><path className="f-s ln" d="M12 24h32v20a10 10 0 0 1-10 10H22a10 10 0 0 1-10-10z" /><path className="ln" d="M44 30h4a6 6 0 0 1 0 12h-4" /><path className="ln-s" d="M22 8c-3 4 3 6 0 10M32 8c-3 4 3 6 0 10" /></> },
  leaf: { tint: '#a3cbea', box: 64, d: <><path className="f-s ln" d="M12 52C12 26 28 12 54 10c0 26-16 42-42 42z" /><path className="ln" d="M12 52L40 24" /></> },
};
const CSS = `
.stk svg { position:absolute; inset:0; width:100%; height:100%; overflow:visible }
.stk .ink { --ink: color-mix(in srgb, var(--st) 34%, #17171f); --in: color-mix(in srgb, var(--st) 52%, #fff); --deep: color-mix(in srgb, var(--st) 72%, #1d2a4a) }
.stk .ink .ln, .stk .ink .ln-s, .stk .ink .ln-w { fill:none; stroke:var(--ink); stroke-width:var(--sw); stroke-linecap:round; stroke-linejoin:round }
.stk .ink .ln-w, .stk .ink .f-w.ln-w { stroke:var(--in) }
.stk .ink .f-s, .stk .ink .f-w { fill:var(--in) } .stk .ink .f-o { fill:var(--deep) }
.stk .cut * { fill:var(--c); stroke:var(--c); stroke-width:calc(var(--sw) * 3.3); stroke-linecap:round; stroke-linejoin:round }`;

// 置いた所でふくらむ。低い時は横に、高い時は縦に、ゼリーのように
const swell = (u: number, gone = 0) => {
  const s = spring(u, 2.1, 6.2) * (1 - gone), j = u > 0 ? Math.exp(-5.5 * u) * Math.sin(2 * Math.PI * 2.1 * u) * 0.22 : 0;
  return { show: s > 0.02, transform: `scale(${s * (1 + j)}, ${s * (1 - j)})` };
};
const Sticker: React.FC<{ id: keyof typeof DRAW; u: number; gone?: number; x: number; y: number; size: number; turn?: number }> = ({ id, u, gone = 0, x, y, size, turn = 0 }) => {
  const s = swell(u, gone);
  if (!s.show) return null;
  const { d, tint, box } = DRAW[id], vb = `0 0 ${box} ${box}`;
  const cut = (c: string, style?: React.CSSProperties) => <svg viewBox={vb} style={style}><g className="cut" style={{ '--c': c } as React.CSSProperties}>{d}</g></svg>;
  return (
    <div className="stk" style={{ position: 'absolute', left: x - size / 2, top: y - size / 2, width: size, height: size, transform: s.transform, '--st': tint, '--sw': `${(4.6 * box) / 96}px` } as React.CSSProperties}>
      <div style={{ position: 'absolute', inset: 0, opacity: 0.17, filter: 'blur(5px)', transform: `translate(9px,15px) rotate(${turn}deg)` }}>{cut('#000')}</div>
      <div style={{ position: 'absolute', inset: 0, transform: `rotate(${turn}deg)` }}>
        {cut(`color-mix(in srgb, ${tint} 74%, #000)`, { transform: 'translate(2px,4px)' })}
        {cut(tint, { filter: 'url(#puff)' })}
        <svg viewBox={vb}><g className="ink">{d}</g></svg>
      </div>
    </div>
  );
};
// 数字や言葉のシール
const Tag: React.FC<{ text: string; u: number; gone?: number; x: number; y: number; turn: number; color: string }> = ({ text, u, gone = 0, x, y, turn, color }) => {
  const s = swell(u, gone);
  if (!s.show) return null;
  return (
    <div style={{ position: 'absolute', left: x, top: y, transform: `translate(-50%, -50%) rotate(${turn}deg) ${s.transform}` }}>
      <div style={{ padding: '20px 40px 22px', borderRadius: 999, background: color, color: 'white', fontFamily: FONT, fontWeight: 800, fontSize: 74, lineHeight: 1, letterSpacing: '-0.02em', whiteSpace: 'nowrap', border: '8px solid white', boxShadow: '9px 16px 26px rgba(20,45,75,.24)' }}>{text}</div>
    </div>
  );
};

// ---------------------------------------------------------------- 画面

// 紙から立ち上がる。始めは紙に寝ていて、起き上がりきって少し行き過ぎる
const Stand: React.FC<{ u: number; gone: number; x: number; bottom: number; w: number; h: number; turn?: number; scale?: number; dx?: number; children: React.ReactNode }> = ({ u, gone, x, bottom, w, h, turn = 0, dx = 0, scale = 1, children }) => {
  const p = spring(u, 1.35, 6.4) * (1 - gone);
  if (u <= 0 || p < 0.01) return null;
  return (
    <div style={{ position: 'absolute', left: x - w / 2, top: bottom - h, width: w, height: h, transformOrigin: '50% 100%', opacity: clamp(u / 0.05) * (1 - at(gone, 0.7, 0.3)), transform: `perspective(1800px) translate(${dx * p}px, ${(1 - p) * 120}px) rotate(${turn * p}deg) rotateX(${(1 - clamp(p)) * 78}deg) scale(${mix(0.5, 1, p) * scale})` }}>{children}</div>
  );
};
const SHOT = 'inset 0 0 0 1px rgba(0,0,0,.06), 16px 30px 56px rgba(20,45,75,.24)';
const Shot: React.FC<{ src: string }> = ({ src }) => <Img src={staticFile(`assets/flip/${src}-600.webp`)} style={{ width: '100%', height: '100%', objectFit: 'cover', borderRadius: 54, boxShadow: `0 0 0 1px rgba(0,0,0,.07), ${SHOT}`, background: 'white' }} />;
const PW = 486, PK = PW / 1080, PH = 2340 * PK;
const Phone: React.FC<{ children: React.ReactNode }> = ({ children }) => (
  <div style={{ position: 'absolute', inset: -11, borderRadius: 77, background: '#17202B', boxShadow: '16px 30px 56px rgba(20,45,75,.30)' }}>
    <div style={{ position: 'absolute', inset: 11, borderRadius: 66, overflow: 'hidden', background: 'white' }}>
      <div style={{ position: 'absolute', width: 1080, height: 2340, transformOrigin: '0 0', transform: `scale(${PK})` }}>{children}</div>
    </div>
  </div>
);

// ---------------------------------------------------------------- 紙

const Page: React.FC<{ bg?: string; up?: boolean; children?: React.ReactNode }> = ({ bg = PAGE.white, up, children }) => (
  <div style={{ position: 'absolute', inset: 0, overflow: 'hidden', background: bg, borderRadius: up ? '26px 26px 0 0' : '0 0 26px 26px' }}>
    {children}
    <div style={{ position: 'absolute', inset: 0, background: `linear-gradient(${up ? 0 : 180}deg, rgba(20,45,75,.17), rgba(20,45,75,.03) 5%, transparent 13%)` }} />
  </div>
);
const Board: React.FC<{ up?: boolean; children?: React.ReactNode }> = ({ up, children }) => (
  <div style={{ position: 'absolute', left: -16, right: -16, top: up ? -16 : 0, bottom: up ? 0 : -16, background: COVER, borderRadius: up ? '38px 38px 0 0' : '0 0 38px 38px', overflow: 'hidden' }}>{children}</div>
);
// 角度 a（0＝下に寝ている、180＝上へめくりきった）
const Leaf: React.FC<{ a: number; z: number; front: React.ReactNode; back: React.ReactNode }> = ({ a, z, front, back }) => {
  const shade = Math.sin((a * Math.PI) / 180);
  return (
    <div style={{ position: 'absolute', inset: 0, zIndex: z, transformOrigin: '50% 0', transform: `rotateX(${a}deg)` }}>
      <div style={{ position: 'absolute', inset: 0, transform: a < 90 ? undefined : 'rotateX(180deg)', filter: shade > 0.02 ? `brightness(${1 - 0.065 * shade * (a < 90 ? 1 : 0.5)})` : undefined }}>{a < 90 ? front : back}</div>
    </div>
  );
};
const Rings: React.FC = () => (
  <div style={{ position: 'absolute', left: 0, right: 0, top: -25, height: 50, zIndex: 300, display: 'flex', justifyContent: 'space-between', padding: '0 58px' }}>
    {Array.from({ length: 13 }, (_, i) => <div key={i} style={{ width: 15, height: 50, borderRadius: 9, background: 'linear-gradient(90deg,#8FA3B6,#F6FAFD 45%,#9DB0C2)', boxShadow: '3px 4px 5px rgba(20,45,75,.25)' }} />)}
  </div>
);

const useFlipFonts = () => {
  const [handle] = useState(() => delayRender('flip fonts'));
  useEffect(() => {
    Promise.all([
      new FontFace('Montserrat', `url(${staticFile('fonts/Montserrat[wght].ttf')})`, { weight: '100 900' }),
      new FontFace('Noto Sans JP', `url(${staticFile('fonts/NotoSansJP[wght].ttf')})`, { weight: '100 900' }),
    ].map((f) => f.load().then((l) => document.fonts.add(l)))).then(() => continueRender(handle));
  }, [handle]);
};

export const FlipAd: React.FC<{ lang?: AdLang }> = ({ lang = 'ja' }) => {
  useUIFonts();
  useFlipFonts();
  const { fps } = useVideoConfig();
  const t = useCurrentFrame() / fps;
  const c = COPY[lang], ja = lang === 'ja', F = FLIP, en = ja ? '' : 'en-';

  const Head: React.FC<{ at: number; lines: string[]; sub?: string; size?: number }> = ({ at: s, lines, sub, size = 138 }) => {
    const q = out(at(t, s + 0.4, 0.45));
    return (
      <div style={{ position: 'absolute', left: 66, top: 84 }}>
        <Rise t={t} at={s} lines={lines} size={size} />
        {sub && <div style={{ marginTop: 24, fontFamily: FONT, fontWeight: 700, fontSize: ja ? 45 : 43, color: '#4A6078', whiteSpace: 'nowrap', opacity: q, transform: `translateX(${(1 - q) * -50}px)` }}>{sub}</div>}
      </div>
    );
  };
  const Day: React.FC<{ i: number; at: number }> = ({ i, at: s }) => <div style={{ position: 'absolute', inset: 0, display: 'grid', placeItems: 'center' }}><Rise t={t} at={s} lines={[c.days[i]]} size={ja ? 270 : 250} step={0.04} hot={[HOTS[[0, 1, 3][i]]]} align="center" /></div>;
  const sticker = (id: keyof typeof DRAW, from: number, till: number, turn: number) => <Sticker id={id} u={t - from} gone={into(at(t, till, 0.2))} x={W / 2} y={H / 2} size={400} turn={turn} />;
  const photo = (i: number) => {
    const m = MONTHS[i], v = i === 0 ? m.v + Math.min(13, Math.max(0, Math.floor((t - F.year - 0.3) * 13))) : m.v + 1;
    return <Page><Img src={staticFile(`ad2/vlog_${lang}/${String(v).padStart(4, '0')}.jpg`)} style={{ position: 'absolute', left: 26, top: 34, width: W - 52, height: H - 60, objectFit: 'cover', objectPosition: '50% 38%', borderRadius: 16 }} /></Page>;
  };
  const month = (i: number) => <Page up><div style={{ position: 'absolute', inset: 0, display: 'grid', placeItems: 'center', fontFamily: FONT, fontWeight: 800, fontSize: ja ? 330 : 320, letterSpacing: '-0.04em', color: `rgb(${HOTS[i % 5].join(',')})` }}>{c.month(i + 1)}</div></Page>;

  // 4日目のページ：70度まで持ち上がって、力が抜けて、ぱたんと戻る
  const f = t - F.fail;
  const lift = f < 0 ? 0 : f < 0.42 ? 62 * out(f / 0.42) : f < 0.72 ? 62 * (1 - into((f - 0.42) / 0.3)) : 9 * Math.exp(-9 * (f - 0.72)) * Math.abs(Math.sin((f - 0.72) * 17));
  const turn = (from: number, d: number) => 180 * inOut(at(t, from, d));

  // 紙の並び：front は下に寝ている時、back はめくった後
  const leaves: { a: number; front: React.ReactNode; back: React.ReactNode }[] = [
    { a: turn(F.open, 0.85),
      front: <Board><div style={{ position: 'absolute', left: 0, right: 0, bottom: 0, top: 0, background: 'linear-gradient(180deg, rgba(20,45,75,.28), rgba(20,45,75,.05) 6%, transparent 14%)' }} />
        <div style={{ position: 'absolute', left: 0, right: 0, top: 118, textAlign: 'center', fontFamily: FONT, fontWeight: 800, fontSize: 300, lineHeight: 1, letterSpacing: '-0.04em', color: 'white' }}>{c.year}</div>
        <div style={{ position: 'absolute', left: 0, right: 0, top: 452 }}><Rise t={t} at={0.5} lines={c.vow} size={ja ? 112 : 108} step={0.035} ink={[255, 255, 255]} hot={[[190, 222, 247], [214, 235, 252], [170, 210, 242]]} align="center" /></div></Board>,
      back: <Board up><div style={{ position: 'absolute', inset: '16px 16px 0' }}><Page up><Day i={0} at={F.open + 0.5} /></Page></div></Board> },
    { a: turn(F.turns[0], 0.6), front: <Page>{sticker('pencil', F.open + 0.65, F.turns[0] - 0.1, -8)}</Page>, back: <Page up><Day i={1} at={F.turns[0] + 0.32} /></Page> },
    { a: turn(F.turns[1], 0.55), front: <Page>{sticker('book', F.turns[0] + 0.32, F.turns[1] - 0.1, 7)}</Page>, back: <Page up><Day i={2} at={F.turns[1] + 0.3} /></Page> },
    { a: t < F.push ? lift : turn(F.push, 0.72),
      front: <Page>{sticker('mug', F.turns[1] + 0.32, F.fail + 0.5, -6)}<div style={{ position: 'absolute', inset: 0, display: 'grid', placeItems: 'center' }}><Rise t={t} at={F.quit} lines={[c.quit]} size={ja ? 178 : 148} step={0.055} wobble={F.quit + 0.55} align="center" /></div></Page>,
      back: <Page up bg={PAGE.film}><Head at={F.film + 0.4} lines={c.film} sub={c.filmSub} /></Page> },
    { a: turn(F.see, 0.7), front: <Page bg={PAGE.film} />, back: <Page up bg={PAGE.see}><Head at={F.see + 0.36} lines={c.see} sub={c.seeSub} size={ja ? 190 : 138} /></Page> },
    { a: turn(F.grow, 0.7), front: <Page bg={PAGE.see} />, back: <Page up bg={PAGE.grow}><Head at={F.grow + 0.36} lines={c.grow} sub={c.growSub} /></Page> },
    { a: turn(F.year, 0.7), front: <Page bg={PAGE.grow} />, back: <Page up><div style={{ position: 'absolute', inset: 0, display: 'grid', placeItems: 'center' }}><Rise t={t} at={F.year + 0.36} lines={c.year1} size={ja ? 128 : 140} align="center" /></div></Page> },
    ...MONTHS.map((_, i) => ({ a: turn(F.riff[i], mix(0.5, 0.3, i / 11)), front: photo(i), back: i < 11 ? month(i + 1) : <Page up bg={PAGE.vlog}><Head at={F.vlog + 0.02} lines={c.vlog} sub={c.vlogSub} size={ja ? 124 : 138} /></Page> })),
    { a: turn(F.shut, 0.72), front: <Board><div style={{ position: 'absolute', inset: '0 16px 16px' }}><Page bg={PAGE.vlog} /></div></Board>,
      back: <Board up><div style={{ position: 'absolute', inset: 0, background: 'linear-gradient(0deg, rgba(20,45,75,.28), rgba(20,45,75,.05) 6%, transparent 14%)' }} /><Img src={staticFile('assets/app-icon.png')} style={{ position: 'absolute', left: '50%', top: '50%', width: 400, height: 400, margin: '-205px 0 0 -200px', borderRadius: 92, boxShadow: '0 18px 44px rgba(20,45,75,.28)' }} /></Board> },
  ];
  // 見える紙だけを描く：動いている紙と、その下・上に見えている1枚ずつ
  const n = leaves.length, lastDone = leaves.reduce((m, l, i) => (l.a >= 180 ? i : m), -1);
  const firstRest = leaves.findIndex((l) => l.a <= 0), rest = firstRest < 0 ? n : firstRest;
  const visible = leaves.map((_, i) => i === 0 || i === n - 1 || (i >= lastDone && i <= rest));

  // ---- ノートが落ちて弾む。閉じている間は真ん中に、少し小さく傾いて置く
  const open = inOut(at(t, F.open, 1)), shut = inOut(at(t, F.shut, 0.85));
  const g = 5200, h1 = 900, t1 = Math.sqrt((2 * h1) / g) - 0.3, v2 = 0.3 * g * t1, d2 = (2 * v2) / g;
  let y = 0, squash = 0;
  if (t < t1) y = -(h1 - (g * (t + 0.3) ** 2) / 2);
  else if (t < t1 + d2) { const u = t - t1; y = -(v2 * u - (g * u * u) / 2); }
  const slap = (w: number, a: number) => { const u = t - w; if (u > 0) squash += a * Math.exp(-13 * u) * Math.cos(26 * u); };
  slap(t1, 0.07); slap(t1 + d2, 0.03); slap(F.fail + 0.72, 0.018); slap(F.shut + 0.6, 0.05);
  // 1年ぶんは、だんだん寄って、だんだん速く → Vlog で放す
  const push = Math.pow(at(t, F.riff[0] - 0.2, F.vlog - F.riff[0]), 1.6) * (1 - spring(t - F.vlog - 0.02, 0.9, 6));
  const breathe = 0.008 * Math.sin((t - 2) * 0.9) * open * (1 - shut);
  const closed = 1 - open + shut;
  const s = mix(1, 0.86, closed) + breathe + 0.13 * push;
  const shift = (1 - open) * -400 + shut * 170 - 90 * push;
  const tilt = (1 - open) * -4 + shut * -4 + (t < t1 ? (1 - t / t1) * -11 : 0);

  const film = t - F.film - 0.12, off = (x: number) => into(at(t, x - 0.17, 0.26));
  const e = t - F.end, word = Array.from(c.app), typeAt = 0.55, per = ja ? 0.075 : 0.06;
  const typed = Math.max(0, Math.min(word.length, Math.floor((e - typeAt) / per)));
  const bar = spring(e - 0.25, 1.6, 7), store = spring(e - typeAt - word.length * per - 0.12, 1.6, 7);
  const bob = (i: number) => Math.sin(t * 2.1 + i * 1.3) * 6 * clamp(e - 0.6);
  const RING: [keyof typeof DRAW, number, number, number][] = [['pencil', 150, 330, -12], ['book', 905, 300, 9], ['study', 180, 560 + 690, -9], ['mug', 545, 215, 5], ['leaf', 915, 1235, 10]];

  return (
    <AdLangContext.Provider value={lang}><GlassBlur.Provider value={false}>
      <AbsoluteFill style={{ background: '#FBFCFE' }}>
        <style>{CSS}</style>
        <svg width={0} height={0} style={{ position: 'absolute' }}><filter id="puff" x="-20%" y="-20%" width="140%" height="140%" colorInterpolationFilters="sRGB"><feGaussianBlur in="SourceAlpha" stdDeviation="3.2" result="b" /><feSpecularLighting in="b" surfaceScale="5" specularConstant=".55" specularExponent="16" lightingColor="#fff" result="l"><feDistantLight azimuth="235" elevation="48" /></feSpecularLighting><feComposite in="l" in2="SourceAlpha" operator="in" result="c" /><feComposite in="SourceGraphic" in2="c" operator="arithmetic" k1="0" k2="1" k3=".42" k4="0" /></filter></svg>
        <div style={{ position: 'absolute', left: X, top: SPINE, width: W, height: H, transformOrigin: '50% 0', perspective: 3000, perspectiveOrigin: '50% 0%', filter: 'drop-shadow(14px 28px 30px rgba(20,45,75,.18))', transform: `translateY(${y + shift}px) rotate(${tilt}deg) scale(${s * (1 + squash * 0.6)}, ${s * (1 - squash)})` }}>
          {leaves.map((l, i) => visible[i] && <Leaf key={i} a={l.a} z={l.a < 90 ? 100 - i : 100 + i} front={l.front} back={l.back} />)}
          <Rings />
          <div style={{ position: 'absolute', inset: 0, zIndex: 400 }}>
            <Stand u={film} gone={off(F.see)} x={W / 2 + 130} bottom={H - 14} w={PW} h={PH} turn={3}><Phone><Rec g={REC_PRESS + (t - F.press) * 30} inset={40} lang={lang} /></Phone></Stand>
            <Sticker id="study" u={film - 0.5} gone={off(F.see)} x={180} y={H - 200} size={270} turn={-9} />

            <Stand u={t - F.see - 0.52} gone={off(F.grow)} x={W / 2} bottom={H + 6} w={500} h={900} turn={8} dx={176} scale={0.94}><Shot src={`study-${en}3`} /></Stand>
            <Stand u={t - F.see - 0.38} gone={off(F.grow)} x={W / 2} bottom={H - 20} w={540} h={972} turn={-5} dx={-166}><Shot src={`study-${en}2`} /></Stand>
            <Tag text={c.seeTag} u={t - F.see - 0.85} gone={off(F.grow)} x={690} y={H - 10} turn={-6} color="#3E7CB8" />

            <Stand u={t - F.grow - 0.38} gone={off(F.year)} x={W / 2 + 110} bottom={H - 14} w={540} h={972} turn={4}><Shot src={`study-${en}1`} /></Stand>
            <Tag text={c.growTag} u={t - F.grow - 0.85} gone={off(F.year)} x={330} y={H - 270} turn={-9} color="#3E7CB8" />

            <Stand u={t - F.vlog - 0.1} gone={off(F.shut)} x={W / 2 + 110} bottom={H - 14} w={PW} h={PH} turn={3}><Phone><VlogDone v={Math.max(0, (t - F.vlog - 0.35) * 45)} lang={lang} /></Phone></Stand>
            <Tag text={c.vlogTag} u={t - F.vlog - 0.7} gone={off(F.shut)} x={300} y={H - 240} turn={-9} color="#3E7CB8" />
          </div>
        </div>

        {e > 0 && <>
          {RING.map(([id, x, yy, r], i) => <Sticker key={id} id={id} u={e - 0.05 - i * 0.1} x={x} y={yy + bob(i)} size={200} turn={r} />)}
          <div style={{ position: 'absolute', left: 0, right: 0, top: 1360, opacity: clamp((e - 0.25) / 0.1), transform: `translateY(${(1 - bar) * 90}px) scale(${mix(0.7, 1, bar)})` }}>
            <div style={{ margin: '0 auto', width: 800, height: 134, borderRadius: 67, background: 'white', boxShadow: '0 0 0 2px rgba(20,45,75,.07), 10px 22px 44px rgba(20,45,75,.16)', display: 'flex', alignItems: 'center', gap: 26, padding: '0 48px', boxSizing: 'border-box' }}>
              <svg viewBox="0 0 40 40" width={58} height={58} fill="none" stroke="#7C91A6" strokeWidth={4.4} strokeLinecap="round"><circle cx={17} cy={17} r={11} /><path d="M26 26 L35 35" /></svg>
              <div style={{ fontFamily: FONT, fontWeight: 700, fontSize: 66, color: `rgb(${INK.join(',')})`, whiteSpace: 'nowrap' }}>{word.slice(0, typed).join('')}<span style={{ display: 'inline-block', width: 5, height: 66, marginLeft: 6, verticalAlign: '-10px', background: COVER, opacity: typed === word.length && Math.floor(t / 0.45) % 2 ? 0 : 1 }} /></div>
            </div>
          </div>
          <div style={{ position: 'absolute', left: 0, right: 0, top: 1530, textAlign: 'center', fontFamily: FONT, opacity: clamp(store * 3), transform: `translateY(${(1 - store) * 40}px)` }}>
            <div style={{ fontWeight: 800, fontSize: 72, letterSpacing: '-0.02em', color: `rgb(${INK.join(',')})` }}>{c.store}</div>
            <div style={{ marginTop: 8, fontWeight: 500, fontSize: 32, color: '#5D7389' }}>{c.note}</div>
          </div>
        </>}
      </AbsoluteFill>
    </GlassBlur.Provider></AdLangContext.Provider>
  );
};
