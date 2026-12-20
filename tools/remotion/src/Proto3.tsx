import React from 'react';
import { AbsoluteFill, Sequence, spring, useCurrentFrame, useVideoConfig } from 'remotion';
import { CameraMotionBlur } from '@remotion/motion-blur';
import { LATIN, SERIF, useAdFonts } from './adFonts';
import { Mochi, MOCHI_POSES, MochiPose } from './Mochi';

// 広告の試作3：キャラクター（Mochi・仮）で、言葉を使わずに伝える（縦 1080×1920・60fps・約14秒）
// 1. 赤い丸がぽんと出て、下から跳び上がってきたキャラクターの頭に落ちる（この赤い丸が録画のしるし）
// 2. スマホの台がすべり込み、キャラクターが録画ボタンを押す → カメラがスマホの画面に寄って、画面の中へ
// 3. 速回しの勉強：窓の外が昼→夕方→夜、時計がぐるぐる、ポーズがだんだん速く切り替わる（集中・伸び・眠い）
// 4. カメラを見ると、顔にモザイクがぽんと乗る。左右に逃げても、少し遅れて追いかけてくる
// 5. 画面がカードになって上へはじかれ、毎日のカードが大量に流れて6枚で止まる → 1枚が広がる
// 6. 日付が加速 → 一気に引いて1年の草（365マス）→ キャラクターが跳ねて、ロゴ
// 動きのルールは MOTION.md

export const PROTO3_FRAMES = 900;

const PAPER = '#F3F6F9';
const INK = '#2E3A46';
const RED = '#E8463A';
const LINE = '#E3E9EF';
const W = 1080;
const H = 1920;

type Feel = { damping: number; stiffness: number; mass: number };
const SNAPPY: Feel = { damping: 12, stiffness: 190, mass: 0.7 };
const BOUNCY: Feel = { damping: 8, stiffness: 220, mass: 0.6 };
const HEAVY: Feel = { damping: 24, stiffness: 80, mass: 1.5 };
const SOFT: Feel = { damping: 30, stiffness: 110, mass: 1 };

const clamp01 = (v: number) => Math.min(1, Math.max(0, v));
const mix = (a: number, b: number, t: number) => a + (b - a) * t;
const lin = (frame: number, start: number, duration: number) => clamp01((frame - start) / duration);
const easeIn = (t: number) => t * t * t;
const easeOut = (t: number) => 1 - Math.pow(1 - t, 4);

const useSpring = () => {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  return (start: number, duration: number, feel: Feel) => spring({ frame: frame - start, fps, config: feel, durationInFrames: duration });
};

const blend = (a: MochiPose, b: MochiPose, t: number): MochiPose => ({
  squash: mix(a.squash, b.squash, t),
  hop: mix(a.hop, b.hop, t),
  tilt: mix(a.tilt, b.tilt, t),
  armL: mix(a.armL, b.armL, t),
  armR: mix(a.armR, b.armR, t),
  look: mix(a.look, b.look, t),
  eyes: t < 0.5 ? a.eyes : b.eyes,
  mouth: t < 0.5 ? a.mouth : b.mouth,
});

// まばたき：ときどき2フレームだけ閉じる
const blinking = (frame: number, seed = 0) => (frame + seed * 37) % 170 < 5;

// キャラクターを置く（足元の位置と大きさで）
const Place: React.FC<{ x: number; y: number; size: number; children: React.ReactNode; style?: React.CSSProperties }> = ({ x, y, size, children, style }) => (
  <div style={{ position: 'absolute', left: x - size / 2, top: y - size * 0.9, width: size, height: size, ...style }}>{children}</div>
);

export const Proto3: React.FC = () => {
  useAdFonts();
  return (
    <AbsoluteFill style={{ backgroundColor: PAPER, overflow: 'hidden', fontFamily: LATIN }}>
      <Sequence durationInFrames={330} layout="none">
        <Intro />
      </Sequence>
      <Sequence from={180} durationInFrames={360} layout="none">
        <Timelapse />
      </Sequence>
      <Sequence from={520} durationInFrames={160} layout="none">
        <CameraMotionBlur samples={8} shutterAngle={200}>
          <CardStream />
        </CameraMotionBlur>
      </Sequence>
      <Sequence from={620} layout="none">
        <Finale />
      </Sequence>
    </AbsoluteFill>
  );
};

// ---- 1〜2：赤い丸 → キャラクター → スマホの録画ボタン ----
const PHONE = { x: 760, y: 1230, w: 300, h: 600 };

const Intro: React.FC = () => {
  const frame = useCurrentFrame();
  const s = useSpring();
  // 赤い丸がぽんと出る
  const pop = s(0, 30, BOUNCY);
  // キャラクターが下から跳び上がる。頂点で赤い丸が頭に落ちて、着地でつぶれる
  const rise = s(28, 34, SNAPPY);
  const charY = mix(H + 400, 1360, rise);
  // 赤い丸：画面の真ん中 → キャラクターの頭（重さを感じるよう、落ちるときは加速）
  const fall = easeIn(lin(frame, 52, 14));
  const size = 560;
  const headY = charY - size * 0.9 + size * (168 / 600);
  const headX = 400;
  const dotX = mix(540, headX, clamp01((frame - 40) / 26));
  const dotY = frame < 52 ? mix(960, 820, clamp01((frame - 30) / 22)) : mix(820, headY, fall);
  const landed = frame >= 66;
  const impact = s(66, 30, BOUNCY);
  const squash = landed ? mix(0.82, 1, impact) : 1;
  // スマホの台がすべり込む（右から）
  const phoneIn = s(84, 34, SNAPPY);
  // キャラクターがスマホのほうを向いて、腕を伸ばしてボタンを押す
  const reach = s(118, 18, SNAPPY);
  const press = s(132, 8, SNAPPY);
  const pressed = frame >= 136;
  const release = s(136, 20, BOUNCY);
  const happy = s(146, 20, BOUNCY);
  // カメラがスマホの画面に寄る（画面の中が次の場面）
  const zoom = easeIn(lin(frame, 168, 34));

  let pose: MochiPose = blend(MOCHI_POSES.idle, { ...MOCHI_POSES.idle, look: 0.8, tilt: 6, armR: 70 }, reach);
  pose = blend(pose, MOCHI_POSES.happy, happy * (1 - zoom));
  pose = { ...pose, squash: pose.squash * squash };

  const scale = Math.exp(mix(0, Math.log(4.2), zoom));
  const focusX = PHONE.x;
  const focusY = PHONE.y - PHONE.h / 2;
  const phoneX = mix(W + 300, PHONE.x, phoneIn);

  return (
    <AbsoluteFill style={{ transformOrigin: `${focusX}px ${focusY}px`, transform: `translate(${(540 - focusX) * zoom}px, ${(960 - focusY) * zoom}px) scale(${scale})`, opacity: 1 - lin(frame, 196, 10) }}>
      {/* 床の線 */}
      <div style={{ position: 'absolute', left: 0, right: 0, top: 1360, height: 2, backgroundColor: LINE }} />
      {/* キャラクター（頭の赤い丸は、着地までは別に描く） */}
      {frame >= 28 && (
        <Place x={headX} y={charY} size={size}>
          <Mochi pose={pose} id="intro" blink={blinking(frame)} hideDot={!landed} />
        </Place>
      )}
      {!landed && (
        <div style={{ position: 'absolute', left: dotX - 26 * (size / 600) * 2.2, top: dotY - 26 * (size / 600) * 2.2, width: 52 * (size / 600) * 2.2, height: 52 * (size / 600) * 2.2, borderRadius: '50%', backgroundColor: RED, transform: `scale(${pop * (frame < 52 ? 1 : mix(1, 1 / 2.2, fall))})` }} />
      )}
      {/* スマホと台 */}
      <div style={{ position: 'absolute', left: phoneX - PHONE.w / 2, top: PHONE.y - PHONE.h, width: PHONE.w, height: PHONE.h, transform: `rotate(${(1 - phoneIn) * 12}deg)`, transformOrigin: '50% 100%' }}>
        <div style={{ position: 'absolute', left: PHONE.w / 2 - 70, bottom: -20, width: 140, height: 40, borderRadius: 20, backgroundColor: '#D5DEE7' }} />
        <div style={{ position: 'absolute', left: PHONE.w / 2 - 14, bottom: 10, width: 28, height: 110, borderRadius: 14, backgroundColor: '#D5DEE7' }} />
        <div style={{ position: 'absolute', left: 20, top: 0, width: PHONE.w - 40, height: PHONE.h - 110, borderRadius: 44, backgroundColor: INK, padding: 12, boxSizing: 'border-box' }}>
          <div style={{ width: '100%', height: '100%', borderRadius: 34, backgroundColor: '#EAF1F7', position: 'relative', overflow: 'hidden' }}>
            {/* 画面の中：小さなキャラクター（カメラに映っている自分） */}
            <div style={{ position: 'absolute', left: 30, top: 120, width: 180, height: 180 }}>
              <Mochi pose={{ ...pose, armR: pose.armL, armL: pose.armR, look: -pose.look }} id="mirror" />
            </div>
            {/* 録画ボタン */}
            <div style={{ position: 'absolute', left: '50%', bottom: 26, width: 74, height: 74, marginLeft: -37, borderRadius: 37, border: '6px solid white', boxSizing: 'border-box', display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
              <div style={{ width: mix(54, 26, pressed ? release : 0), height: mix(54, 26, pressed ? release : 0), borderRadius: mix(27, 7, pressed ? release : 0), backgroundColor: RED, transform: `scale(${1 - 0.25 * press * (pressed ? 1 - release : 1)})` }} />
            </div>
            {pressed && <div style={{ position: 'absolute', right: 16, top: 16, width: 16, height: 16, borderRadius: 8, backgroundColor: RED, opacity: Math.floor(frame / 15) % 2 ? 1 : 0.3 }} />}
          </div>
        </div>
      </div>
    </AbsoluteFill>
  );
};

// ---- 3〜4：速回しの勉強と、モザイク ----
// 全体の 180 から。最初の 30 フレームは前の場面からの寄りと重なる
const POSE_SWITCHES: { at: number; pose: keyof typeof MOCHI_POSES }[] = (() => {
  const order: (keyof typeof MOCHI_POSES)[] = ['focus', 'stretch', 'focus', 'sleepy', 'focus', 'stretch', 'focus', 'sleepy', 'focus', 'stretch', 'focus', 'sleepy', 'focus', 'stretch', 'focus', 'sleepy', 'focus'];
  const result: { at: number; pose: keyof typeof MOCHI_POSES }[] = [];
  let t = 34;
  let gap = 34;
  for (const pose of order) {
    result.push({ at: Math.round(t), pose });
    t += gap;
    gap = Math.max(6, gap * 0.82);
  }
  return result;
})();
const TL_END = POSE_SWITCHES[POSE_SWITCHES.length - 1].at + 14; // 速回しの終わり（ここからモザイク）

const skyAt = (t: number) => {
  // 昼 → 夕方 → 夜 → 朝 をくり返す（t は 0〜1）
  const stops = ['#CFE6F7', '#F6D3B5', '#3C4A66', '#CFE6F7'];
  const k = (t % 1) * 3;
  const i = Math.floor(k);
  const f = k - i;
  const hex = (c: string) => [1, 3, 5].map((j) => parseInt(c.slice(j, j + 2), 16));
  const a = hex(stops[i]);
  const b = hex(stops[i + 1]);
  return `rgb(${a.map((v, j) => Math.round(mix(v, b[j], f))).join(',')})`;
};

const Timelapse: React.FC = () => {
  const frame = useCurrentFrame();
  const s = useSpring();
  const enter = s(0, 30, HEAVY);
  // 速さ：ポーズの切り替えと同じく、だんだん速く。時間の進み（日の数）
  const speed = easeIn(lin(frame, 20, TL_END - 20));
  const days = speed * 3.2;

  // いまのポーズと、ひとつ前からの切り替え
  const idx = POSE_SWITCHES.reduce((acc, p, i) => (frame >= p.at ? i : acc), -1);
  const current = idx >= 0 ? MOCHI_POSES[POSE_SWITCHES[idx].pose] : MOCHI_POSES.focus;
  const previous = idx > 0 ? MOCHI_POSES[POSE_SWITCHES[idx - 1].pose] : MOCHI_POSES.idle;
  const switchT = idx >= 0 ? s(POSE_SWITCHES[idx].at, 10, SNAPPY) : 1;
  let pose = blend(previous, current, switchT);
  // 集中しているときは、書く手が小さく動く
  if (pose.eyes === 'focus') pose = { ...pose, armR: pose.armR + Math.sin(frame / 2.2) * 8, tilt: pose.tilt + Math.sin(frame / 5) * 1.5 };

  // モザイク：カメラを見る → ぽんと乗る → 左右に逃げる → 遅れて追いかける
  const look = s(TL_END, 16, SNAPPY);
  const mosaicIn = s(TL_END + 14, 24, BOUNCY);
  const dodge1 = s(TL_END + 40, 20, SNAPPY);
  const dodge2 = s(TL_END + 70, 22, SNAPPY);
  const charX = 540 + 300 * dodge1 - 600 * dodge2 + 300 * s(TL_END + 104, 24, SOFT);
  // モザイクは少し遅れて追う（同じ動きを 6 フレーム遅らせ、ばねを柔らかく）
  const lag1 = s(TL_END + 46, 26, BOUNCY);
  const lag2 = s(TL_END + 76, 28, BOUNCY);
  const mosaicX = 540 + 300 * lag1 - 600 * lag2 + 300 * s(TL_END + 108, 26, SOFT);
  const giveUp = s(TL_END + 120, 24, BOUNCY);
  if (frame >= TL_END) {
    pose = blend(pose, { ...MOCHI_POSES.idle, look: 0 }, look);
    // 逃げるときは傾いて跳ねる
    const moving = Math.abs(dodge1 - lag1) + Math.abs(dodge2 - lag2);
    pose = { ...pose, hop: pose.hop + moving * 60, tilt: pose.tilt + (dodge1 - lag1) * 20 - (dodge2 - lag2) * 20 };
    pose = blend(pose, MOCHI_POSES.happy, giveUp * 0.8);
  }

  const size = 640;
  const footY = 1380;
  const faceY = footY - size * 0.9 + size * (345 / 600);
  // 画面の中：窓（空の色が変わる）と時計
  const sky = skyAt(days);
  const hourAngle = days * 720;
  const minuteAngle = days * 8640;
  // REC の時間（だんだん速く）
  const secs = Math.floor(days * 86400 * 0.12);
  const rec = `${Math.floor(secs / 3600)}:${String(Math.floor(secs / 60) % 60).padStart(2, '0')}:${String(secs % 60).padStart(2, '0')}`;
  // 次の場面：画面がカードに縮んで上へはじかれる
  const shrink = s(TL_END + 146, 20, SNAPPY);
  const flick = easeIn(lin(frame, TL_END + 160, 20));
  const cardScale = mix(1, 420 / W, shrink);

  return (
    <AbsoluteFill style={{ opacity: enter, transform: `translateY(${-2400 * flick}px) scale(${cardScale}) rotate(${-3 * shrink}deg)`, transformOrigin: '540px 960px' }}>
      <AbsoluteFill style={{ backgroundColor: '#EAF1F7', borderRadius: 120 * shrink, overflow: 'hidden', boxShadow: shrink > 0 ? '0 60px 120px rgba(46,58,70,0.25)' : undefined }}>
        {/* 窓 */}
        <div style={{ position: 'absolute', left: 120, top: 300, width: 360, height: 440, borderRadius: 40, backgroundColor: sky, boxShadow: 'inset 0 0 0 18px #FFFFFF' }}>
          {/* 太陽と月 */}
          <div style={{ position: 'absolute', left: 180 + Math.cos(days * Math.PI * 2) * 100, top: 200 + Math.sin(days * Math.PI * 2) * 120, width: 70, height: 70, borderRadius: 35, backgroundColor: (days % 1) > 0.45 && (days % 1) < 0.8 ? '#F4F1E0' : '#FFD27A' }} />
        </div>
        {/* 時計 */}
        <div style={{ position: 'absolute', left: 700, top: 360, width: 220, height: 220, borderRadius: 110, backgroundColor: 'white', boxShadow: `0 0 0 14px ${LINE}` }}>
          <div style={{ position: 'absolute', left: 104, top: 50, width: 12, height: 64, borderRadius: 6, backgroundColor: INK, transformOrigin: '6px 60px', transform: `rotate(${hourAngle}deg)` }} />
          <div style={{ position: 'absolute', left: 106, top: 26, width: 8, height: 88, borderRadius: 4, backgroundColor: RED, transformOrigin: '4px 84px', transform: `rotate(${minuteAngle}deg)` }} />
          <div style={{ position: 'absolute', left: 98, top: 98, width: 24, height: 24, borderRadius: 12, backgroundColor: INK }} />
        </div>
        {/* 机 */}
        <div style={{ position: 'absolute', left: 0, right: 0, top: footY - 20, bottom: 0, backgroundColor: '#E9DFD1' }} />
        <div style={{ position: 'absolute', left: 0, right: 0, top: footY - 20, height: 18, backgroundColor: '#DCCFBC' }} />
        {/* キャラクター */}
        <Place x={charX} y={footY} size={size}>
          <Mochi pose={pose} id="tl" blink={pose.eyes === 'open' && blinking(frame, 3)} />
        </Place>
        {/* ノートと鉛筆（キャラクターの前） */}
        <div style={{ position: 'absolute', left: 300, top: footY - 40, width: 480, height: 150, borderRadius: 18, backgroundColor: 'white', transform: 'rotate(-3deg)', boxShadow: `0 6px 0 ${LINE}`, opacity: 1 - lin(frame, TL_END, 12) }}>
          {[0, 1, 2].map((i) => <div key={i} style={{ position: 'absolute', left: 40, right: 40, top: 36 + i * 34, height: 6, borderRadius: 3, backgroundColor: LINE }} />)}
        </div>
        {/* モザイク */}
        {frame >= TL_END + 14 && (
          <div style={{ position: 'absolute', left: mosaicX - 170, top: faceY - 120 - pose.hop * (size / 600), width: 340, height: 220, display: 'grid', gridTemplateColumns: 'repeat(6, 1fr)', borderRadius: 18, overflow: 'hidden', boxShadow: '0 8px 24px rgba(46,58,70,0.12)', transform: `scale(${mosaicIn})` }}>
            {Array.from({ length: 24 }, (_, i) => {
              // 白い顔をモザイクにした色：目のところは墨、ほっぺは空色、ほかは白〜薄い灰色
              const col = i % 6;
              const row = Math.floor(i / 6);
              const color = row === 1 && (col === 1 || col === 4) ? '#55606C'
                : row === 2 && (col === 0 || col === 5) ? '#C4DAEC'
                : row === 2 && (col === 2 || col === 3) ? '#E1E7ED'
                : ['#FFFFFF', '#F4F7FA', '#EBF0F4'][(i * 7) % 3];
              return <div key={i} style={{ backgroundColor: color }} />;
            })}
          </div>
        )}
        {/* REC */}
        <div style={{ position: 'absolute', right: 70, top: 120, display: 'flex', alignItems: 'center', gap: 16, color: INK, fontSize: 72, fontVariantNumeric: 'tabular-nums' }}>
          <div style={{ width: 22, height: 22, borderRadius: 11, backgroundColor: RED, opacity: Math.floor(frame / 15) % 2 ? 1 : 0.3 }} />
          {rec}
        </div>
      </AbsoluteFill>
    </AbsoluteFill>
  );
};

// ---- 5：カードの流れ（全体の 520 から） ----
const CARD_W = 420;
const CARD_H = 520;
const COLS = 2;
const ROWS = 14;
const ROW_H = 620;
const CHOSEN = ROWS * COLS - 3;
const CARD_POSES: (keyof typeof MOCHI_POSES)[] = ['focus', 'happy', 'stretch', 'sleepy', 'wave', 'idle'];
const CARD_BG = ['#EAF1F7', '#F7EDE4', '#EEF3EA', '#EDEAF5', '#F5EBEE', '#EAF1F7'];

const finalSpot = (i: number) => {
  const row = Math.floor(i / COLS);
  const col = i % COLS;
  const shownRow = row - (ROWS - 3);
  return {
    x: W / 2 + (col === 0 ? -235 : 235) - CARD_W / 2,
    y: 340 + shownRow * ROW_H + (col === 1 ? 60 : 0) - CARD_H / 2,
    rotate: (col === 0 ? -1 : 1) * (2 + (row % 3)),
  };
};

const DayCard: React.FC<{ i: number; frame: number }> = ({ i, frame }) => (
  <div style={{ width: '100%', height: '100%', backgroundColor: CARD_BG[i % CARD_BG.length], position: 'relative' }}>
    <div style={{ position: 'absolute', left: '10%', top: '12%', width: '80%', height: '80%' }}>
      <Mochi pose={{ ...MOCHI_POSES[CARD_POSES[i % CARD_POSES.length]], hop: CARD_POSES[i % CARD_POSES.length] === 'happy' ? 20 : 0 }} id={`c${i}`} blink={blinking(frame, i)} />
    </div>
  </div>
);

const CardStream: React.FC = () => {
  const frame = useCurrentFrame();
  const s = useSpring();
  const travel = easeOut(lin(frame, 0, 92));
  const settle = s(84, 30, SNAPPY);
  const total = (ROWS - 3) * ROW_H + H;
  const u = lin(frame, 78, 34);
  const overshoot = 44 * Math.sin(Math.PI * u) * (1 - u);
  const offset = (1 - travel) * total - overshoot;
  const scatter = easeIn(lin(frame, 112, 26));
  return (
    <AbsoluteFill style={{ perspective: 2000 }}>
      <AbsoluteFill style={{ transform: `rotateX(${mix(14, 0, settle)}deg)`, transformOrigin: '540px 1200px' }}>
        {Array.from({ length: ROWS * COLS }, (_, i) => {
          if (i === CHOSEN && frame >= 100) return null;
          const spot = finalSpot(i);
          const y = spot.y + offset;
          if (y > H + 100 || y < -CARD_H - 200) return null;
          const away = spot.x < W / 2 - CARD_W / 2 ? -1 : 1;
          return (
            <div key={i} style={{ position: 'absolute', left: spot.x + away * 700 * scatter, top: y + 200 * scatter, width: CARD_W, height: CARD_H, borderRadius: 44, overflow: 'hidden', boxShadow: '0 30px 60px rgba(46,58,70,0.16)', transform: `rotateZ(${spot.rotate * (0.6 + 0.4 * settle)}deg) scale(${1 - 0.15 * scatter})`, opacity: 1 - scatter }}>
              <DayCard i={i} frame={frame} />
            </div>
          );
        })}
      </AbsoluteFill>
    </AbsoluteFill>
  );
};

// ---- 6：日付の加速 → 1年の草 → ロゴ（全体の 620 から） ----
const COUNT_START = 60;
const FLIP_TIMES: { at: number; day: number }[] = (() => {
  const result: number[] = [];
  let t = COUNT_START;
  let gap = 14;
  while (gap >= 1 && result.length < 60) {
    result.push(Math.round(t));
    t += gap;
    gap *= 0.84;
  }
  const n = result.length;
  return result.map((at, i) => ({ at, day: Math.round(364 * Math.pow(i / (n - 1), 2.2)) }));
})();
const RELEASE = FLIP_TIMES[FLIP_TIMES.length - 1].at + 4;
const dayLabel = (d: number) => {
  const date = new Date(2027, 0, 1 + d);
  return `${date.getMonth() + 1}/${date.getDate()}`;
};

const GRID_COLS = 19;
const GRID_GAP = 140;
const CELL = 45 / W;
const GRID_ROWS = Math.ceil(365 / GRID_COLS);
const GRID_W = (GRID_COLS * W + (GRID_COLS - 1) * GRID_GAP) * CELL;
const GRID_H = (GRID_ROWS * H + (GRID_ROWS - 1) * GRID_GAP) * CELL;
const GRID_X = (W - GRID_W) / 2;
const GRID_Y = (H - GRID_H) / 2;
const cellOrigin = (d: number) => ({ x: (d % GRID_COLS) * (W + GRID_GAP), y: Math.floor(d / GRID_COLS) * (H + GRID_GAP) });
const studied = (d: number) => ((d * 7919) % 100) < 74;
const TARGET = 200;

// 1年の草の小さなマス：キャラクターの頭（白い丸と赤い点）だけ。濃さは勉強した量
const MiniCell: React.FC<{ d: number }> = ({ d }) => {
  const has = studied(d);
  const tint = ['#DCEAF6', '#C5DCF0', '#A9CAE6', '#8FB8DD'][(d * 31) % 4];
  return (
    <div style={{ width: '100%', height: '100%', borderRadius: 200, backgroundColor: has ? tint : '#E8EDF2', position: 'relative' }}>
      {has && (
        <>
          <div style={{ position: 'absolute', left: '22%', top: '38%', width: '56%', height: '32%', borderRadius: '50%', backgroundColor: 'white' }} />
          <div style={{ position: 'absolute', left: '44%', top: '32%', width: '12%', height: '7%', borderRadius: '50%', backgroundColor: RED }} />
        </>
      )}
    </div>
  );
};

const Finale: React.FC = () => {
  const frame = useCurrentFrame();
  const s = useSpring();
  const spot = finalSpot(CHOSEN);
  const expand = s(0, 48, SOFT);
  const x = mix(spot.x, 0, expand);
  const y = mix(spot.y, 0, expand);
  const w = mix(CARD_W, W, expand);
  const h = mix(CARD_H, H, expand);

  const flipIndex = FLIP_TIMES.reduce((acc, f, i) => (frame >= f.at ? i : acc), -1);
  const flip = flipIndex >= 0 ? FLIP_TIMES[flipIndex] : null;
  const released = frame >= RELEASE;
  const counting = flipIndex >= 0 && !released;
  const cardPose = counting ? CARD_POSES[flipIndex % CARD_POSES.length] : CARD_POSES[CHOSEN % CARD_POSES.length];

  const pull = easeOut(lin(frame, RELEASE, 100));
  const scale = Math.exp(mix(0, Math.log(CELL), pull));
  const o = cellOrigin(TARGET);
  const tx = mix(0, GRID_X + o.x * CELL, pull) - o.x * scale;
  const ty = mix(0, GRID_Y + o.y * CELL, pull) - o.y * scale;

  // 引ききったら、キャラクターが草の上に跳び出して手を振る。ロゴ
  const hero = s(RELEASE + 96, 30, BOUNCY);
  const heroWave = Math.sin((frame - RELEASE - 120) / 6) * 25;
  const logo = s(RELEASE + 120, 40, SOFT);
  const veil = s(RELEASE + 90, 40, SOFT);

  return (
    <AbsoluteFill>
      {!released && (
        <div style={{ position: 'absolute', left: x, top: y, width: w, height: h, borderRadius: mix(44, 0, expand), overflow: 'hidden', transform: `rotateZ(${spot.rotate * (1 - expand)}deg)` }}>
          <div style={{ width: '100%', height: '100%', backgroundColor: CARD_BG[(counting ? flipIndex : CHOSEN) % CARD_BG.length], position: 'relative' }}>
            <div style={{ position: 'absolute', left: '10%', top: '22%', width: '80%', height: `${(w * 0.8 / h) * 100}%` }}>
              <Mochi pose={{ ...MOCHI_POSES[cardPose], hop: cardPose === 'happy' ? 20 : 0 }} id="fin" blink={blinking(frame)} />
            </div>
          </div>
          {counting && flip && (
            <div style={{ position: 'absolute', right: 64, top: 130, color: INK, fontSize: 170, lineHeight: 1, fontVariantNumeric: 'tabular-nums', transform: `translateY(${(1 - clamp01((frame - flip.at) / 4)) * -30}px)` }}>{dayLabel(flip.day)}</div>
          )}
        </div>
      )}
      {released && (
        <AbsoluteFill style={{ backgroundColor: PAPER }}>
          <div style={{ position: 'absolute', left: 0, top: 0, transformOrigin: '0 0', transform: `translate(${tx}px, ${ty}px) scale(${scale})` }}>
            {Array.from({ length: 365 }, (_, d) => {
              const c = cellOrigin(d);
              const sx = tx + c.x * scale;
              const sy = ty + c.y * scale;
              if (sx > W || sy > H || sx + W * scale < 0 || sy + H * scale < 0) return null;
              return (
                <div key={d} style={{ position: 'absolute', left: c.x, top: c.y, width: W, height: H, borderRadius: mix(0, 14 / CELL, pull), overflow: 'hidden' }}>
                  {d === TARGET ? (
                    <div style={{ width: '100%', height: '100%', backgroundColor: CARD_BG[1], position: 'relative' }}>
                      <div style={{ position: 'absolute', left: '10%', top: '22%', width: '80%', height: '45%' }}>
                        <Mochi pose={MOCHI_POSES.happy} id="target" />
                      </div>
                    </div>
                  ) : (
                    <MiniCell d={d} />
                  )}
                </div>
              );
            })}
          </div>
          <AbsoluteFill style={{ backgroundColor: PAPER, opacity: 0.8 * veil }} />
          <Place x={540} y={mix(2300, 1150, hero)} size={620}>
            <Mochi pose={{ ...MOCHI_POSES.wave, armR: 140 + heroWave, squash: mix(0.9, 1, hero) }} id="hero" blink={blinking(frame, 5)} />
          </Place>
          <div style={{ position: 'absolute', left: 0, right: 0, top: 1300, textAlign: 'center', color: INK, fontFamily: SERIF, fontWeight: 600, fontSize: 132, opacity: logo, transform: `translateY(${(1 - logo) * 40}px)` }}>
            StudyReel
          </div>
        </AbsoluteFill>
      )}
    </AbsoluteFill>
  );
};
