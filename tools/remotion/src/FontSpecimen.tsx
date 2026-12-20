import React, { useEffect, useState } from 'react';
import { AbsoluteFill, continueRender, delayRender, staticFile } from 'remotion';

// 広告の文字の候補を並べる（太くて縦長に見える書体）。フォントは tools/pv/fonts に置く（Google Fonts、OFL）
const FACES: { family: string; file: string; weight?: string; stretch?: string }[] = [
  { family: 'Anton', file: 'Anton-Regular.ttf' },
  { family: 'Bebas Neue', file: 'BebasNeue-Regular.ttf' },
  { family: 'Oswald', file: 'Oswald[wght].ttf', weight: '200 700' },
  { family: 'Barlow Condensed', file: 'BarlowCondensed-ExtraBold.ttf' },
  { family: 'Archivo', file: 'Archivo[wdth,wght].ttf', weight: '100 900', stretch: '62% 125%' },
  { family: 'Dela Gothic One', file: 'DelaGothicOne-Regular.ttf' },
  { family: 'Noto Sans JP', file: 'NotoSansJP[wght].ttf', weight: '100 900' },
  { family: 'M PLUS 1', file: 'MPLUS1[wght].ttf', weight: '100 900' },
];

const useFonts = () => {
  const [handle] = useState(() => delayRender('fonts'));
  useEffect(() => {
    Promise.all(
      FACES.map((f) => {
        const face = new FontFace(f.family, `url(${staticFile(`fonts/${f.file}`)})`, {
          weight: f.weight ?? '400',
          stretch: f.stretch ?? '100%',
        });
        return face.load().then((loaded) => document.fonts.add(loaded));
      }),
    ).then(() => continueRender(handle));
  }, [handle]);
};

const LATIN: { label: string; style: React.CSSProperties }[] = [
  { label: 'A  Anton', style: { fontFamily: 'Anton' } },
  { label: 'B  Bebas Neue', style: { fontFamily: 'Bebas Neue' } },
  { label: 'C  Oswald Bold', style: { fontFamily: 'Oswald', fontWeight: 700 } },
  { label: 'D  Barlow Condensed ExtraBold', style: { fontFamily: 'Barlow Condensed' } },
  { label: 'E  Archivo Black（幅 62%）', style: { fontFamily: 'Archivo', fontWeight: 900, fontStretch: '62%' } },
];

// 日本語は縦長の太い書体が少ないので、横を縮めて縦長に見せる
const JAPANESE: { label: string; style: React.CSSProperties }[] = [
  { label: '1  Noto Sans JP Black（横 82%）', style: { fontFamily: 'Noto Sans JP', fontWeight: 900, transform: 'scaleX(0.82)' } },
  { label: '2  M PLUS 1 Black（横 82%）', style: { fontFamily: 'M PLUS 1', fontWeight: 900, transform: 'scaleX(0.82)' } },
  { label: '3  Dela Gothic One（横 80%）', style: { fontFamily: 'Dela Gothic One', transform: 'scaleX(0.8)' } },
];

export const FontSpecimen: React.FC = () => {
  useFonts();
  return (
    <AbsoluteFill style={{ backgroundColor: '#C6F432', padding: '70px 60px', color: '#111', fontFamily: 'Helvetica, Arial, sans-serif' }}>
      {LATIN.map((row) => (
        <div key={row.label} style={{ marginBottom: 26 }}>
          <div style={{ fontSize: 26, fontWeight: 700, opacity: 0.6 }}>{row.label}</div>
          <div style={{ fontSize: 150, lineHeight: 1, textTransform: 'uppercase', ...row.style }}>ONE REEL. 365</div>
        </div>
      ))}
      <div style={{ height: 30 }} />
      {JAPANESE.map((row) => (
        <div key={row.label} style={{ marginBottom: 26 }}>
          <div style={{ fontSize: 26, fontWeight: 700, opacity: 0.6 }}>{row.label}</div>
          <div style={{ fontSize: 150, lineHeight: 1.05, transformOrigin: '0 50%', whiteSpace: 'nowrap', ...row.style }}>撮る。隠す。365日</div>
        </div>
      ))}
    </AbsoluteFill>
  );
};
