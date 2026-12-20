import React from 'react';
import { AbsoluteFill, Img, OffthreadVideo, interpolate, spring, staticFile, useCurrentFrame, useVideoConfig } from 'remotion';

// 広告の動きの試作（縦 1080×1920・60fps・6秒）。
// physics=true：ばね（加速して、少し行き過ぎて戻る）。physics=false：同じ場面を等速で動かす（見比べ用）。
// 流れ：赤い丸が出る → 録画ボタンになってカメラが引く → 押すと録画が始まる → 画面が奥へ倒れて、1日ずつの記録のカードが流れてくる
//       → 1枚に寄ると全画面のタイムラプスになる → 右上のカレンダーの札がめくれる

export const PROTO_FRAMES = 360;

const RED = '#E8463A';
const INK = '#2E3A46';
const PAPER = '#F3F6F9';

// 0→1 の進み具合。ばね（重さ・硬さ・減衰）か、等速か
type Feel = { damping: number; stiffness: number; mass: number };
const SNAPPY: Feel = { damping: 14, stiffness: 170, mass: 0.8 };   // 軽い物：きびきび、少し弾む
const HEAVY: Feel = { damping: 22, stiffness: 90, mass: 1.4 };     // カメラ：重く、ゆっくり動き出して静かに止まる
const SOFT: Feel = { damping: 26, stiffness: 120, mass: 1 };       // 行き過ぎない

const useProgress = (physics: boolean) => {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  return (start: number, duration: number, feel: Feel = SOFT) => {
    if (!physics) {
      return interpolate(frame, [start, start + duration], [0, 1], { extrapolateLeft: 'clamp', extrapolateRight: 'clamp' });
    }
    return spring({ frame: frame - start, fps, config: feel, durationInFrames: duration });
  };
};

const mix = (a: number, b: number, t: number) => a + (b - a) * t;

// 録画ボタンの位置（画面の座標）
const BUTTON = { x: 540, y: 1660 };

const DAYS = [
  { date: '12/9', src: 'assets/tl-morning-mosaic.jpg' },
  { date: '12/10', src: 'assets/ev-night-mosaic.jpg' },
  { date: '12/11', src: 'assets/ev-morning-mosaic.jpg' },
  { date: '12/12', src: 'assets/ev-stretch-mosaic.jpg' },
  { date: '12/13', src: 'assets/ev-morning-mosaic.jpg' },
  { date: '12/14', src: 'assets/photo-home-day-mosaic.jpg' },
];
const CHOSEN = 2;

const CARD_W = 400;
const CARD_H = 711;
// カードの並び（2列）。真ん中の面（倒した平面）の上の位置
const cardSpot = (i: number) => ({
  x: 540 + (i % 2 === 0 ? -220 : 220) - CARD_W / 2,
  y: 960 + (Math.floor(i / 2) - 1) * 780 + (i % 2 === 0 ? 0 : 260) - CARD_H / 2,
});

export const Proto: React.FC<{ physics: boolean }> = ({ physics }) => {
  const frame = useCurrentFrame();
  const p = useProgress(physics);
  // 止まっている間も、ほんの少し漂わせる（ばねの版だけ）
  const drift = physics ? Math.sin(frame / 40) : 0;

  // A. 赤い丸がぽんと出る
  const pop = p(0, 36, SNAPPY);
  // B. カメラが録画ボタンから引く（大きさは対数で動かすと、寄り・引きの速さが均一に見える）
  const pull = p(34, 70, HEAVY);
  const zoom = Math.pow(4.2, 1 - pull);
  // C. 押す：少し縮んで（ため）、丸から角の丸い四角へ
  const press = p(108, 10, SNAPPY);
  const release = p(118, 26, SNAPPY);
  const squash = 1 - 0.14 * press + 0.14 * release;
  const morph = release;
  const recording = frame >= 118;
  // D. 画面が奥へ倒れて、カードが下から時間差で流れてくる
  const tilt = p(158, 60, HEAVY);
  // E. 真ん中のカードに寄って、全画面になる
  const expand = p(238, 56, HEAVY);
  // F. カレンダーの札
  const badgeIn = p(282, 26, SNAPPY);

  // 録画の画面（世界）。倒れると、奥へ引いて上へ逃げる
  const worldScale = zoom * mix(1, 0.62, tilt) * (1 + 0.006 * drift);
  const worldRotate = 58 * tilt;
  const worldY = -760 * tilt + (960 - BUTTON.y) * (1 - pull);
  const worldOpacity = 1 - interpolate(expand, [0, 0.4], [0, 1], { extrapolateRight: 'clamp' });

  const seconds = recording ? Math.floor((frame - 118) / 6) : 0;
  const timer = `${String(Math.floor(seconds / 60)).padStart(2, '0')}:${String(seconds % 60).padStart(2, '0')}`;

  return (
    <AbsoluteFill style={{ backgroundColor: PAPER, perspective: 1800, overflow: 'hidden', fontFamily: 'Helvetica, Arial, sans-serif' }}>
      {/* 録画の画面 */}
      <AbsoluteFill
        style={{
          transformOrigin: `${BUTTON.x}px ${tilt > 0 ? 960 : BUTTON.y}px`,
          transform: `translateY(${worldY}px) scale(${worldScale}) rotateX(${worldRotate}deg)`,
          opacity: worldOpacity,
        }}
      >
        <AbsoluteFill style={{ borderRadius: 60 * (1 - pull) + 44 * tilt, overflow: 'hidden', backgroundColor: INK, opacity: interpolate(pull, [0, 0.35], [0, 1], { extrapolateRight: 'clamp' }) }}>
          <OffthreadVideo src={staticFile('assets/study-timelapse-mosaic.mp4')} muted style={{ width: '100%', height: '100%', objectFit: 'cover' }} />
          {/* 右上の時間 */}
          <div style={{ position: 'absolute', right: 70, top: 150, display: 'flex', alignItems: 'center', gap: 16, color: 'white', fontSize: 92, fontWeight: 800, letterSpacing: -2, textShadow: '0 4px 20px rgba(0,0,0,0.25)' }}>
            <div style={{ width: 22, height: 22, borderRadius: 11, backgroundColor: RED, opacity: recording && Math.floor(frame / 30) % 2 === 0 ? 1 : 0.25 }} />
            {timer}
          </div>
        </AbsoluteFill>
        {/* 録画ボタン：外の輪と、中の赤い丸（これが最初の赤い丸） */}
        <div style={{ position: 'absolute', left: BUTTON.x - 105, top: BUTTON.y - 105, width: 210, height: 210, borderRadius: 105, border: '10px solid white', boxSizing: 'border-box', opacity: interpolate(pull, [0.15, 0.5], [0, 1], { extrapolateLeft: 'clamp', extrapolateRight: 'clamp' }), transform: `scale(${mix(0.8, 1, pull)})` }} />
        <div
          style={{
            position: 'absolute',
            left: BUTTON.x - 80,
            top: BUTTON.y - 80,
            width: 160,
            height: 160,
            backgroundColor: RED,
            borderRadius: mix(80, 26, morph),
            transform: `scale(${pop * squash * mix(1, 0.52, morph)})`,
            boxShadow: '0 10px 30px rgba(232,70,58,0.35)',
          }}
        />
      </AbsoluteFill>

      {/* 1日ずつの記録のカード。倒した平面の上を、下から流れてくる */}
      <AbsoluteFill style={{ transformStyle: 'preserve-3d', transform: `rotateX(${mix(42, 0, expand)}deg) translateY(${mix(120, 0, expand)}px)`, transformOrigin: '540px 960px' }}>
        {DAYS.map((day, i) => {
          const rise = p(170 + i * 7, 58, physics ? SNAPPY : SOFT);
          const spot = cardSpot(i);
          const isChosen = i === CHOSEN;
          // 選んだカードは全画面へ。ほかは外へ散って消える
          const x = isChosen ? mix(spot.x, 0, expand) : spot.x + (spot.x < 300 ? -500 : 500) * expand;
          const y = (isChosen ? mix(spot.y, 0, expand) : spot.y + 300 * expand) + (1 - rise) * 1500;
          const w = isChosen ? mix(CARD_W, 1080, expand) : CARD_W;
          const h = isChosen ? mix(CARD_H, 1920, expand) : CARD_H;
          const opacity = rise <= 0.001 ? 0 : isChosen ? 1 : 1 - expand;
          return (
            <div
              key={day.date}
              style={{
                position: 'absolute',
                left: x,
                top: y,
                width: w,
                height: h,
                borderRadius: mix(36, 0, isChosen ? expand : 0),
                overflow: 'hidden',
                opacity,
                boxShadow: '0 30px 60px rgba(46,58,70,0.25)',
                backgroundColor: INK,
                zIndex: isChosen ? 2 : 1,
                transform: `rotateZ(${(i % 2 === 0 ? -1 : 1) * 3 * (1 - (isChosen ? expand : 0)) * rise}deg)`,
              }}
            >
              {isChosen && expand > 0.02 ? (
                <OffthreadVideo src={staticFile('assets/study-timelapse-mosaic.mp4')} muted startFrom={60} style={{ width: '100%', height: '100%', objectFit: 'cover' }} />
              ) : (
                <Img src={staticFile(day.src)} style={{ width: '100%', height: '100%', objectFit: 'cover' }} />
              )}
              <div style={{ position: 'absolute', left: mix(28, 64, isChosen ? expand : 0), top: mix(24, 150, isChosen ? expand : 0), color: 'white', fontSize: mix(44, 76, isChosen ? expand : 0), fontWeight: 800, textShadow: '0 3px 14px rgba(0,0,0,0.35)' }}>
                {day.date}
              </div>
            </div>
          );
        })}
      </AbsoluteFill>

      {/* カレンダーの札：1 → 7 → 30 → 365 とめくれる */}
      <CalendarBadge enter={badgeIn} physics={physics} />
    </AbsoluteFill>
  );
};

const FLIPS = [
  { at: 296, value: '1' },
  { at: 312, value: '7' },
  { at: 326, value: '30' },
  { at: 338, value: '365' },
];

const CalendarBadge: React.FC<{ enter: number; physics: boolean }> = ({ enter, physics }) => {
  const frame = useCurrentFrame();
  const p = useProgress(physics);
  if (enter <= 0.001) return null;
  const current = [...FLIPS].reverse().find((f) => frame >= f.at) ?? FLIPS[0];
  const flip = p(current.at, 12, SNAPPY);
  return (
    <div
      style={{
        position: 'absolute',
        right: 64,
        top: 150,
        width: 210,
        borderRadius: 30,
        overflow: 'hidden',
        backgroundColor: 'white',
        boxShadow: '0 20px 40px rgba(0,0,0,0.25)',
        transformOrigin: '100% 0%',
        transform: `translateY(${(1 - enter) * -260}px) scale(${mix(0.6, 1, enter)})`,
      }}
    >
      <div style={{ backgroundColor: RED, color: 'white', fontSize: 34, fontWeight: 800, textAlign: 'center', padding: '8px 0' }}>DAY</div>
      <div style={{ height: 150, display: 'flex', alignItems: 'center', justifyContent: 'center', perspective: 400 }}>
        <div style={{ color: INK, fontSize: current.value.length > 2 ? 92 : 112, fontWeight: 900, letterSpacing: -3, transformOrigin: '50% 0%', transform: `rotateX(${(1 - flip) * -90}deg)` }}>
          {current.value}
        </div>
      </div>
    </div>
  );
};
