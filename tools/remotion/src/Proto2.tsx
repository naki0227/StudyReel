import React from 'react';
import { AbsoluteFill, Img, OffthreadVideo, Sequence, interpolate, spring, staticFile, useCurrentFrame, useVideoConfig } from 'remotion';
import { CameraMotionBlur } from '@remotion/motion-blur';

// 広告の動きの試作2（縦 1080×1920・60fps）。試作1へのダメ出しを入れたもの：
// - 緩急：「加速して、加速して、バーン」。止まっている所を作らず、次の山へ向けて勢いをためる
// - カードは最後に残る6枚よりずっと多く下から流し、減速して6枚がピタッと止まる。少し間を置いて、1枚がファっと広がる
// - 日付は加速しながらめくれていき、その勢いのまま「365」がバーンと入る
// 流れ：赤い丸 → 録画ボタン（カメラが引く）→ 押す → 時間が加速 → 画面がカードになって上へはじかれる
//       → カードが下から大量に流れて6枚で止まる → 1枚が全画面に → 日付が加速 → 365

export const PROTO2_FRAMES = 540;

const RED = '#E8463A';
const INK = '#2E3A46';
const PAPER = '#F3F6F9';
const W = 1080;
const H = 1920;

type Feel = { damping: number; stiffness: number; mass: number };
const SNAPPY: Feel = { damping: 13, stiffness: 180, mass: 0.8 };  // 軽い物：きびきび、少し弾む
const HEAVY: Feel = { damping: 24, stiffness: 80, mass: 1.5 };    // カメラ：重く動き出して、静かに止まる
const SOFT: Feel = { damping: 30, stiffness: 110, mass: 1 };      // 行き過ぎない（ファっと広がる）
const SLAM: Feel = { damping: 9, stiffness: 260, mass: 0.7 };     // 大きく行き過ぎて、すぐ収まる（バーン）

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
const CARD_H = 746;
const COLS = 2;
const ROWS = 14;                 // 流すカードは 28 枚。最後の3行（6枚）が画面に残る
const ROW_H = 560;
const CHOSEN = ROWS * COLS - 3;  // 残る6枚のうち、真ん中の右

const finalSpot = (i: number) => {
  const row = Math.floor(i / COLS);
  const col = i % COLS;
  const shownRow = row - (ROWS - 3); // 0,1,2 が画面に残る行
  return {
    x: W / 2 + (col === 0 ? -235 : 235) - CARD_W / 2,
    y: 330 + shownRow * ROW_H + (col === 1 ? 120 : 0) - CARD_H / 2 + 200,
    rotate: (col === 0 ? -1 : 1) * (2 + (row % 3)),
  };
};

const cardDate = (i: number) => {
  const d = new Date(2026, 10, 20 + i);
  return `${d.getMonth() + 1}/${d.getDate()}`;
};

// ---- 日付の加速：めくれる間隔がだんだん短くなる ----
const COUNT_START = 372;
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
const SLAM_AT = FLIP_TIMES[FLIP_TIMES.length - 1].at + 4;

const dayLabel = (dayOfYear: number) => {
  const d = new Date(2026, 0, 1 + dayOfYear);
  return `${d.getMonth() + 1}/${d.getDate()}`;
};

export const Proto2: React.FC = () => {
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
    <AbsoluteFill style={{ backgroundColor: PAPER, overflow: 'hidden', fontFamily: 'Helvetica, Arial, sans-serif' }}>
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
            <div style={{ position: 'absolute', right: 70, top: 150, display: 'flex', alignItems: 'center', gap: 16, color: 'white', fontSize: 84, fontWeight: 800, letterSpacing: -2, textShadow: '0 4px 20px rgba(0,0,0,0.25)', fontVariantNumeric: 'tabular-nums' }}>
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
              <div style={{ position: 'absolute', left: 28, top: 24, color: 'white', fontSize: 46, fontWeight: 800, textShadow: '0 3px 14px rgba(0,0,0,0.35)' }}>{cardDate(i)}</div>
            </div>
          );
        })}
      </AbsoluteFill>
    </AbsoluteFill>
  );
};

// Sequence の中なので frame は 0 から（全体の 300 から）
const Finale: React.FC = () => {
  const frame = useCurrentFrame();
  const global = frame + 300;
  const s = useSpring();
  // ファっと：行き過ぎない、重めのばね。広がりながら少し明るくなる
  const expand = s(0, 50, SOFT);
  const spot = finalSpot(CHOSEN);
  // CardStream と同じ傾き（止まったあとは 0）。位置は止まった所から
  const x = mix(spot.x, 0, expand);
  const y = mix(spot.y, 0, expand);
  const w = mix(CARD_W, W, expand);
  const h = mix(CARD_H, H, expand);
  const bloom = Math.sin(Math.PI * clamp01(expand)) * 0.18;

  // 日付のめくれ
  const flipIndex = FLIP_TIMES.reduce((acc, f, i) => (global >= f.at ? i : acc), -1);
  const flip = flipIndex >= 0 ? FLIP_TIMES[flipIndex] : null;
  const sinceFlip = flip ? global - flip.at : 0;
  const counting = flipIndex >= 0 && global < SLAM_AT;
  // めくれるたびに背景の写真も替える（加速して見える）
  const photo = flip ? PHOTOS[flipIndex % PHOTOS.length] : null;

  // バーン
  const slam = s(SLAM_AT - 300, 40, SLAM);
  const afterSlam = global >= SLAM_AT;
  const flash = afterSlam ? Math.max(0, 1 - (global - SLAM_AT) / 12) : 0;
  const shakeT = global - SLAM_AT;
  const shake = afterSlam && shakeT < 18 ? (1 - shakeT / 18) * 18 : 0;
  const shakeX = shake * Math.sin(shakeT * 2.7);
  const shakeY = shake * Math.cos(shakeT * 3.3);

  return (
    <AbsoluteFill style={{ transform: `translate(${shakeX}px, ${shakeY}px)` }}>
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
        {afterSlam && <AbsoluteFill style={{ backgroundColor: INK, opacity: 0.45 * slam }} />}
        {/* 左上：その日 */}
        {!afterSlam && (
          <div style={{ position: 'absolute', left: mix(28, 64, expand), top: mix(24, 150, expand), color: 'white', fontSize: mix(46, 76, expand), fontWeight: 800, textShadow: '0 3px 14px rgba(0,0,0,0.35)' }}>
            {cardDate(CHOSEN)}
          </div>
        )}
      </div>

      {/* 右上：日付が加速してめくれる */}
      {counting && flip && (
        <div style={{ position: 'absolute', right: 64, top: 150, color: 'white', fontSize: 76, fontWeight: 800, textShadow: '0 3px 14px rgba(0,0,0,0.35)', fontVariantNumeric: 'tabular-nums', transform: `translateY(${(1 - clamp01(sinceFlip / 4)) * -18}px)`, opacity: 0.6 + 0.4 * clamp01(sinceFlip / 3) }}>
          {dayLabel(flip.day)}
        </div>
      )}

      {/* 365 */}
      {afterSlam && (
        <AbsoluteFill style={{ alignItems: 'center', justifyContent: 'center' }}>
          <div style={{ color: 'white', fontSize: 360, fontWeight: 900, letterSpacing: -14, lineHeight: 1, transform: `scale(${mix(2.4, 1, slam)})`, textShadow: '0 10px 60px rgba(0,0,0,0.35)' }}>365</div>
          <div style={{ color: 'white', fontSize: 54, fontWeight: 800, letterSpacing: 12, marginTop: 10, opacity: s(SLAM_AT - 300 + 14, 30, SOFT), transform: `translateY(${(1 - s(SLAM_AT - 300 + 14, 30, SOFT)) * 30}px)` }}>DAYS, ONE REEL</div>
        </AbsoluteFill>
      )}
      <AbsoluteFill style={{ backgroundColor: 'white', opacity: flash }} />
    </AbsoluteFill>
  );
};
