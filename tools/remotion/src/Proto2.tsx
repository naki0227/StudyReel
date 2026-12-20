import React from 'react';
import { AbsoluteFill, Img, OffthreadVideo, Sequence, interpolate, spring, staticFile, useCurrentFrame, useVideoConfig } from 'remotion';
import { CameraMotionBlur } from '@remotion/motion-blur';
import { LATIN, SERIF, SERIF_JA, useAdFonts } from './adFonts';

// 広告の動きの試作2（縦 1080×1920・60fps）。試作1へのダメ出しを入れたもの：
// - 緩急：「加速して、加速して、バーン」。止まっている所を作らず、次の山へ向けて勢いをためる
// - カードは最後に残る6枚よりずっと多く下から流し、減速して6枚がピタッと止まる。少し間を置いて、1枚がファっと広がる
// - 日付は加速しながらめくれていき、その勢いのままカメラが大きく引いて、その日が「1年の草」の1マスだったと分かる
//   （最初は「365」がバーンと入る形にしたが、暗い背景とフラッシュ・揺れはアプリの雰囲気に合わなかった）
// 流れ：赤い丸 → 録画ボタン（カメラが引く）→ 押す → 時間が加速 → 画面がカードになって上へはじかれる
//       → カードが下から大量に流れて6枚で止まる → 1枚が全画面に → 日付が加速 → 引いて1年の草 → ONE YEAR. ONE REEL. → ロゴ

export const PROTO2_FRAMES = 820;

const RED = '#E8463A';
const INK = '#2E3A46';
const PAPER = '#F3F6F9';
const W = 1080;
const H = 1920;

type Feel = { damping: number; stiffness: number; mass: number };
const SNAPPY: Feel = { damping: 13, stiffness: 180, mass: 0.8 };  // 軽い物：きびきび、少し弾む
const HEAVY: Feel = { damping: 24, stiffness: 80, mass: 1.5 };    // カメラ：重く動き出して、静かに止まる
const SOFT: Feel = { damping: 30, stiffness: 110, mass: 1 };      // 行き過ぎない（ファっと広がる）

const clamp01 = (v: number) => Math.min(1, Math.max(0, v));
const mix = (a: number, b: number, t: number) => a + (b - a) * t;
const lin = (frame: number, start: number, duration: number) => clamp01((frame - start) / duration);
// 加速だけ（だんだん速く）。勢いを次の場面へ渡すときに使う
const easeIn = (t: number) => t * t * t;
// 速く入って、だんだん遅く（流れてきた物が止まるとき）
const easeOut = (t: number) => 1 - Math.pow(1 - t, 4);

const useSpring = () => {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  return (start: number, duration: number, feel: Feel) =>
    spring({ frame: frame - start, fps, config: feel, durationInFrames: duration });
};

const BUTTON = { x: 540, y: 1660 };
const PHOTOS = [
  'assets/tl-morning-mosaic.jpg',
  'assets/ev-night-mosaic.jpg',
  'assets/ev-morning-mosaic.jpg',
  'assets/ev-stretch-mosaic.jpg',
  'assets/photo-home-day-mosaic.jpg',
];

// ---- カードの流れ ----
const CARD_W = 420;
const CARD_H = 520;
const COLS = 2;
const ROWS = 14;                 // 流すカードは 28 枚。最後の3行（6枚）が画面に残る
const ROW_H = 620;
const CHOSEN = ROWS * COLS - 3;  // 残る6枚のうち、真ん中の右

const finalSpot = (i: number) => {
  const row = Math.floor(i / COLS);
  const col = i % COLS;
  const shownRow = row - (ROWS - 3); // 0,1,2 が画面に残る行
  return {
    x: W / 2 + (col === 0 ? -235 : 235) - CARD_W / 2,
    y: 340 + shownRow * ROW_H + (col === 1 ? 60 : 0) - CARD_H / 2,
    rotate: (col === 0 ? -1 : 1) * (2 + (row % 3)),
  };
};

const cardDate = (i: number) => {
  const d = new Date(2026, 10, 20 + i);
  return `${d.getMonth() + 1}/${d.getDate()}`;
};

// ---- 日付の加速：めくれる間隔がだんだん短くなる ----
const COUNT_START = 338;
const FLIP_TIMES: { at: number; day: number }[] = (() => {
  const result: { at: number; day: number }[] = [];
  let t = COUNT_START;
  let gap = 16;
  let k = 0;
  while (gap >= 1 && result.length < 60) {
    result.push({ at: Math.round(t), day: k });
    t += gap;
    gap *= 0.84;
    k += 1;
  }
  // 日は二乗で進める（最初はゆっくり 1/1, 1/2…、最後は一気に 12 月まで）
  const n = result.length;
  return result.map((r, i) => ({ at: r.at, day: Math.round(364 * Math.pow(i / (n - 1), 2.2)) }));
})();
// めくれ終わり。ここから引く
const SLAM_AT = FLIP_TIMES[FLIP_TIMES.length - 1].at + 4;

const dayLabel = (dayOfYear: number) => {
  const d = new Date(2026, 0, 1 + dayOfYear);
  return `${d.getMonth() + 1}/${d.getDate()}`;
};

export const Proto2: React.FC = () => {
  useAdFonts();
  const frame = useCurrentFrame();
  const s = useSpring();

  // A. 赤い丸がぽんと出る
  const pop = s(0, 34, SNAPPY);
  // B. カメラが録画ボタンから引く（大きさは対数で）
  const pull = s(30, 66, HEAVY);
  const zoom = Math.pow(4.2, 1 - pull);
  // C. 押す：少し縮んで（ため）、丸から四角へ
  const press = s(96, 10, SNAPPY);
  const release = s(106, 24, SNAPPY);
  const squash = 1 - 0.16 * press + 0.16 * release;
  const recordingFrom = 106;
  // D. 録画が始まると、時間が加速し、カメラがじわじわ寄っていく（加速だけ。止めない）
  const build = easeIn(lin(frame, 110, 70));
  // E. 画面がカードに縮んで、上へはじかれる（下からの流れと同じ向きの勢い）
  const shrink = s(170, 22, SNAPPY);
  const flick = easeIn(lin(frame, 186, 22));

  const seconds = frame < recordingFrom ? 0 : Math.floor(Math.pow((frame - recordingFrom) / 70, 3) * 3600 + (frame - recordingFrom) / 6);
  const timer = `${String(Math.floor(seconds / 3600)).padStart(1, '0')}:${String(Math.floor(seconds / 60) % 60).padStart(2, '0')}:${String(seconds % 60).padStart(2, '0')}`;

  const recScale = zoom * (1 + 0.05 * build) * mix(1, CARD_W / W, shrink);
  const recY = (H / 2 - BUTTON.y) * (1 - pull) - flick * 2300;
  const recRadius = mix(60 * (1 - pull), 36 / (CARD_W / W), shrink);
  const recVisible = frame < 215;

  return (
    <AbsoluteFill style={{ backgroundColor: PAPER, overflow: 'hidden', fontFamily: LATIN }}>
      {/* 録画の画面（あとでカードになる） */}
      {recVisible && (
        <AbsoluteFill
          style={{
            transformOrigin: `${BUTTON.x}px ${shrink > 0.001 ? H / 2 : BUTTON.y}px`,
            transform: `translateY(${recY}px) scale(${recScale}) rotateZ(${-3 * shrink}deg)`,
          }}
        >
          <AbsoluteFill style={{ borderRadius: recRadius, overflow: 'hidden', backgroundColor: INK, opacity: interpolate(pull, [0, 0.35], [0, 1], { extrapolateRight: 'clamp' }), boxShadow: shrink > 0 ? '0 60px 120px rgba(46,58,70,0.3)' : undefined }}>
            <OffthreadVideo src={staticFile('assets/study-timelapse-mosaic.mp4')} muted style={{ width: '100%', height: '100%', objectFit: 'cover' }} />
            <div style={{ position: 'absolute', right: 70, top: 150, display: 'flex', alignItems: 'center', gap: 16, color: 'white', fontSize: 84, letterSpacing: -2, textShadow: '0 4px 20px rgba(0,0,0,0.25)', fontVariantNumeric: 'tabular-nums' }}>
              <div style={{ width: 22, height: 22, borderRadius: 11, backgroundColor: RED, opacity: frame >= recordingFrom && Math.floor(frame / 24) % 2 === 0 ? 1 : 0.25 }} />
              {timer}
            </div>
          </AbsoluteFill>
          <div style={{ position: 'absolute', left: BUTTON.x - 105, top: BUTTON.y - 105, width: 210, height: 210, borderRadius: 105, border: '10px solid white', boxSizing: 'border-box', opacity: interpolate(pull, [0.15, 0.5], [0, 1], { extrapolateLeft: 'clamp', extrapolateRight: 'clamp' }) * (1 - shrink), transform: `scale(${mix(0.8, 1, pull)})` }} />
          <div
            style={{
              position: 'absolute',
              left: BUTTON.x - 80,
              top: BUTTON.y - 80,
              width: 160,
              height: 160,
              backgroundColor: RED,
              borderRadius: mix(80, 26, release),
              transform: `scale(${pop * squash * mix(1, 0.52, release)})`,
              opacity: 1 - shrink,
              boxShadow: '0 10px 30px rgba(232,70,58,0.35)',
            }}
          />
        </AbsoluteFill>
      )}

      {/* カードが下から大量に流れてきて、6枚で止まる。速いところには残像 */}
      <Sequence from={190} durationInFrames={190} layout="none">
        <CameraMotionBlur samples={8} shutterAngle={200}>
          <CardStream />
        </CameraMotionBlur>
      </Sequence>

      {/* 1枚がファっと広がって全画面に。日付が加速して、365 がバーン */}
      <Sequence from={300} layout="none">
        <Finale />
      </Sequence>
    </AbsoluteFill>
  );
};

// Sequence の中なので frame は 0 から（全体の 190 から）
const CardStream: React.FC = () => {
  const frame = useCurrentFrame();
  const s = useSpring();
  // 流れ：速く入って、減速（easeOut）。最後に軽く行き過ぎて戻る（SNAPPY のばねを足す）
  const travel = easeOut(lin(frame, 0, 92));
  const settle = s(84, 30, SNAPPY);
  const total = (ROWS - 3) * ROW_H + H; // 最初はいちばん下の行も画面の下にいる
  // 止まる直前に少しだけ行き過ぎて（上へ）、戻る。つなぎ目で位置が飛ばないよう 0 から始まる形
  const u = lin(frame, 78, 34);
  const overshoot = 44 * Math.sin(Math.PI * u) * (1 - u);
  const offset = (1 - travel) * total - overshoot;
  // 選ばれたカードが広がり始めたら、ほかは外へ散る（Finale が 300 から）
  const scatter = easeIn(lin(frame, 112, 26));

  return (
    <AbsoluteFill style={{ perspective: 2000 }}>
      <AbsoluteFill style={{ transform: `rotateX(${mix(14, 0, settle)}deg)`, transformOrigin: '540px 1200px' }}>
        {Array.from({ length: ROWS * COLS }, (_, i) => {
          if (i === CHOSEN && frame >= 110) return null; // ここから先は Finale が描く
          const spot = finalSpot(i);
          const y = spot.y + offset;
          if (y > H + 100 || y < -CARD_H - 200) return null;
          const away = spot.x < W / 2 - CARD_W / 2 ? -1 : 1;
          return (
            <div
              key={i}
              style={{
                position: 'absolute',
                left: spot.x + away * 700 * scatter,
                top: y + 200 * scatter,
                width: CARD_W,
                height: CARD_H,
                borderRadius: 36,
                overflow: 'hidden',
                backgroundColor: INK,
                boxShadow: '0 30px 60px rgba(46,58,70,0.22)',
                transform: `rotateZ(${spot.rotate * (0.6 + 0.4 * settle)}deg) scale(${1 - 0.15 * scatter})`,
                opacity: 1 - scatter,
              }}
            >
              <Img src={staticFile(PHOTOS[i % PHOTOS.length])} style={{ width: '100%', height: '100%', objectFit: 'cover' }} />
              <div style={{ position: 'absolute', left: 28, top: 24, color: 'white', fontSize: 46, textShadow: '0 3px 14px rgba(0,0,0,0.35)' }}>{cardDate(i)}</div>
            </div>
          );
        })}
      </AbsoluteFill>
    </AbsoluteFill>
  );
};

// ---- 1年の草：365日のマス（縦長の小さな Reel）。最後にカメラが引くと、その日がこの中の1マスだったと分かる ----
// マスは「動画と同じ大きさ（1080×1920）」で並べて、カメラ（全体の倍率）を小さくしていく。小さな物を拡大するとぼやけるため
const GRID_COLS = 19;
const GRID_GAP = 168;
const CELL_SCALE = 45 / W;                       // 引ききったときのマスの幅は 45px
const GRID_W = (GRID_COLS * W + (GRID_COLS - 1) * GRID_GAP) * CELL_SCALE;
const GRID_ROWS = Math.ceil(365 / GRID_COLS);
const GRID_H = (GRID_ROWS * H + (GRID_ROWS - 1) * GRID_GAP) * CELL_SCALE;
const GRID_X = (W - GRID_W) / 2;
const GRID_Y = (H - GRID_H) / 2;
const cellOrigin = (day: number) => ({ x: (day % GRID_COLS) * (W + GRID_GAP), y: Math.floor(day / GRID_COLS) * (H + GRID_GAP) });
// 撮った日（7割くらい）。決まった並びにする
const studied = (day: number) => ((day * 7919) % 100) < 72;
const TARGET_DAY = (() => {
  const d = new Date(2026, 10, 20 + CHOSEN);
  return Math.round((d.getTime() - new Date(2026, 0, 1).getTime()) / 86400000);
})();

const SKY = 'rgba(158,195,226,';   // アプリの空色（ThemeColor.sky）

// Sequence の中なので frame は 0 から（全体の 300 から）
const Finale: React.FC = () => {
  const frame = useCurrentFrame();
  const global = frame + 300;
  const s = useSpring();
  // ファっと：行き過ぎない、重めのばね。広がりながら少し明るくなる
  const expand = s(0, 50, SOFT);
  const spot = finalSpot(CHOSEN);
  const x = mix(spot.x, 0, expand);
  const y = mix(spot.y, 0, expand);
  const w = mix(CARD_W, W, expand);
  const h = mix(CARD_H, H, expand);
  const bloom = Math.sin(Math.PI * clamp01(expand)) * 0.18;

  // 日付のめくれ（だんだん速く）
  const flipIndex = FLIP_TIMES.reduce((acc, f, i) => (global >= f.at ? i : acc), -1);
  const flip = flipIndex >= 0 ? FLIP_TIMES[flipIndex] : null;
  const sinceFlip = flip ? global - flip.at : 0;
  const released = global >= SLAM_AT;
  const counting = flipIndex >= 0 && !released;
  const photo = flip ? PHOTOS[flipIndex % PHOTOS.length] : null;

  // 引き：めくれの勢いのまま、速く引き始めて、だんだんゆっくり止まる（easeOut。行き過ぎない）。大きさは対数で
  const pull = easeOut(lin(global, SLAM_AT, 110));
  const drift = 1 + 0.004 * Math.sin(global / 45) * pull;
  const scale = Math.exp(mix(0, Math.log(CELL_SCALE), pull)) * drift;
  const origin = cellOrigin(TARGET_DAY);
  const endX = GRID_X + origin.x * CELL_SCALE;
  const endY = GRID_Y + origin.y * CELL_SCALE;
  const tx = mix(0, endX, pull) - origin.x * scale;
  const ty = mix(0, endY, pull) - origin.y * scale;
  const cellRadius = mix(0, 9 / CELL_SCALE, pull);

  // 引ききったら、紙の白をうっすら重ねて言葉を出す。そのあとロゴ（アプリと同じ見た目）
  const veil = s(SLAM_AT - 300 + 104, 40, SOFT);
  const line1 = s(SLAM_AT - 300 + 116, 36, SOFT);
  const line2 = s(SLAM_AT - 300 + 128, 36, SOFT);
  const LOGO_AT = SLAM_AT - 300 + 230;
  const wordsOut = s(LOGO_AT - 14, 30, SOFT);
  const logo = s(LOGO_AT, 44, SOFT);
  const tagline = s(LOGO_AT + 14, 44, SOFT);

  return (
    <AbsoluteFill>
      {!released && (
        <div
          style={{
            position: 'absolute',
            left: x,
            top: y,
            width: w,
            height: h,
            borderRadius: mix(36, 0, expand),
            overflow: 'hidden',
            backgroundColor: INK,
            transform: `rotateZ(${spot.rotate * (1 - expand)}deg)`,
          }}
        >
          {photo && counting ? (
            <Img src={staticFile(photo)} style={{ width: '100%', height: '100%', objectFit: 'cover' }} />
          ) : (
            <OffthreadVideo src={staticFile('assets/study-timelapse-mosaic.mp4')} muted startFrom={90} style={{ width: '100%', height: '100%', objectFit: 'cover' }} />
          )}
          <AbsoluteFill style={{ backgroundColor: 'white', opacity: bloom }} />
          <div style={{ position: 'absolute', left: mix(28, 64, expand), top: mix(24, 150, expand), color: 'white', fontSize: mix(46, 76, expand), textShadow: '0 3px 14px rgba(0,0,0,0.35)' }}>
            {cardDate(CHOSEN)}
          </div>
        </div>
      )}

      {/* 1年の草 */}
      {released && (
        <AbsoluteFill style={{ backgroundColor: PAPER }}>
          <div style={{ position: 'absolute', left: 0, top: 0, transformOrigin: '0 0', transform: `translate(${tx}px, ${ty}px) scale(${scale})` }}>
            {Array.from({ length: 365 }, (_, day) => {
              const o = cellOrigin(day);
              // 画面の外のマスは描かない
              const sx = tx + o.x * scale;
              const sy = ty + o.y * scale;
              if (sx > W || sy > H || sx + W * scale < 0 || sy + H * scale < 0) return null;
              const isTarget = day === TARGET_DAY;
              const has = isTarget || studied(day);
              return (
                <div key={day} style={{ position: 'absolute', left: o.x, top: o.y, width: W, height: H, borderRadius: cellRadius, overflow: 'hidden', backgroundColor: has ? INK : '#E3E9EF' }}>
                  {isTarget ? (
                    <OffthreadVideo src={staticFile('assets/study-timelapse-mosaic.mp4')} muted startFrom={90 + (SLAM_AT - 300)} style={{ width: '100%', height: '100%', objectFit: 'cover' }} />
                  ) : has ? (
                    <>
                      <Img src={staticFile(PHOTOS[day % PHOTOS.length])} style={{ width: '100%', height: '100%', objectFit: 'cover' }} />
                      {/* 勉強した量で空色の濃さを変える（アプリの草と同じ考え） */}
                      <AbsoluteFill style={{ backgroundColor: `${SKY}${0.15 + ((day * 31) % 5) * 0.09})` }} />
                    </>
                  ) : null}
                </div>
              );
            })}
          </div>

          {/* 言葉とロゴ */}
          <AbsoluteFill style={{ backgroundColor: PAPER, opacity: 0.88 * veil }} />
          <AbsoluteFill style={{ alignItems: 'center', justifyContent: 'center', opacity: 1 - wordsOut, transform: `translateY(${-60 * wordsOut}px)` }}>
            <div style={{ color: INK, fontSize: 230, lineHeight: 1.02, opacity: line1, transform: `translateY(${(1 - line1) * 50}px)` }}>ONE YEAR.</div>
            <div style={{ color: INK, fontSize: 230, lineHeight: 1.02, opacity: line2, transform: `translateY(${(1 - line2) * 50}px)` }}>ONE REEL.</div>
          </AbsoluteFill>
          <AbsoluteFill style={{ alignItems: 'center', justifyContent: 'center', opacity: logo, transform: `translateY(${(1 - logo) * 40}px)` }}>
            <div style={{ display: 'flex', alignItems: 'center', gap: 26 }}>
              <div style={{ width: 54, height: 54, borderRadius: 27, backgroundColor: RED, transform: `scale(${logo})` }} />
              <div style={{ color: INK, fontSize: 132, fontFamily: SERIF, fontWeight: 600, letterSpacing: 1 }}>StudyReel</div>
            </div>
            <div style={{ color: '#8E9AA6', fontSize: 46, fontFamily: SERIF_JA, marginTop: 26, opacity: tagline, transform: `translateY(${(1 - tagline) * 20}px)` }}>1年の勉強を、1本の Reel に。</div>
          </AbsoluteFill>
        </AbsoluteFill>
      )}

      {/* 右上：日付が加速してめくれる */}
      {counting && flip && (
        <div style={{ position: 'absolute', right: 64, top: 130, color: 'white', fontSize: 170, lineHeight: 1, textShadow: '0 3px 14px rgba(0,0,0,0.35)', fontVariantNumeric: 'tabular-nums', transform: `translateY(${(1 - clamp01(sinceFlip / 4)) * -30}px)`, opacity: 0.6 + 0.4 * clamp01(sinceFlip / 3) }}>
          {dayLabel(flip.day)}
        </div>
      )}
    </AbsoluteFill>
  );
};
