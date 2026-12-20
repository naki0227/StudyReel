import { useEffect, useState } from 'react';
import { continueRender, delayRender, staticFile } from 'remotion';

// 広告の文字：英字は Anton、日本語は Noto Sans JP Black（横 82% に縮めて縦長に見せる）。
// フォントは tools/pv/fonts に置く（git に入れない。Google Fonts の ofl/anton と ofl/notosansjp）
export const LATIN = 'Anton, "Noto Sans JP", sans-serif';
export const JAPANESE = '"Noto Sans JP", sans-serif';
export const JAPANESE_SQUEEZE = 0.82;
// 最後のロゴの場面だけは、アプリと同じ静かな明朝・セリフ体
export const SERIF = '"Cormorant Garamond", serif';
export const SERIF_JA = '"Shippori Mincho", serif';

export const useAdFonts = () => {
  const [handle] = useState(() => delayRender('ad fonts'));
  useEffect(() => {
    const faces = [
      new FontFace('Anton', `url(${staticFile('fonts/Anton-Regular.ttf')})`),
      new FontFace('Noto Sans JP', `url(${staticFile('fonts/NotoSansJP[wght].ttf')})`, { weight: '100 900' }),
      new FontFace('Cormorant Garamond', `url(${staticFile('fonts/CormorantGaramond[wght].ttf')})`, { weight: '300 700' }),
      new FontFace('Shippori Mincho', `url(${staticFile('fonts/ShipporiMincho-SemiBold.ttf')})`),
    ];
    Promise.all(faces.map((face) => face.load().then((loaded) => document.fonts.add(loaded)))).then(() => continueRender(handle));
  }, [handle]);
};
