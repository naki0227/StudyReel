import React from 'react';
import { AbsoluteFill, Sequence, spring, useCurrentFrame, useVideoConfig } from 'remotion';
import { CameraMotionBlur } from '@remotion/motion-blur';
import { Mochi, MOCHI_POSES, MochiPose } from './Mochi';
import { DayRow, GRASS, GRASS_LEVEL, grassLevel, RecordingScreen, UI, UI_JP, UI_MINCHO, UI_SANS, useUIFonts } from './AppUI';

// 広告の試作4：キャラクター（Mochi・仮）＋ 本物のアプリの画面（録画画面・ホームの記録・1年の草）。言葉はほぼ使わない
// 1. 赤い丸 → キャラクターの頭に落ちる → スマホ（録画画面）がすべり込み、録画ボタンを押す → 画面の中へ
// 2. 録画画面のまま速回し：窓の外が昼→夜、時計がぐるぐる、ポーズがだんだん速く切り替わる、タイマーが加速
// 3. カメラを見ると顔にモザイク。逃げても遅れて追いかけてくる
// 4. 録画画面がホームの記録のカードに縮んで上へ → 毎日のカードが大量に流れて6枚で止まる
// 5. 1枚が全画面に → 日付が加速 → その日が1年の草の1マスに縮む → 草が埋まる → キャラクターが跳び乗る → ロゴ

export const PROTO4_FRAMES = 930;

const W = 1080;
const H = 1920;
const INK = UI.ink;
const RED = UI.red;
const WALL = '#EEF2F6';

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
  squash: mix(a.squash, b.squash, t), hop: mix(a.hop, b.hop, t), tilt: mix(a.tilt, b.tilt, t),
  armL: mix(a.armL, b.armL, t), armR: mix(a.armR, b.armR, t), look: mix(a.look, b.look, t),
  eyes: t < 0.5 ? a.eyes : b.eyes, mouth: t < 0.5 ? a.mouth : b.mouth,
});
const blinking = (frame: number, seed = 0) => (frame + seed * 37) % 170 < 5;

const Place: React.FC<{ x: number; y: number; size: number; children: React.ReactNode }> = ({ x, y, size, children }) => (
  <div style={{ position: 'absolute', left: x - size / 2, top: y - size * 0.9, width: size, height: size }}>{children}</div>
);

const skyAt = (t: number) => {
  const stops = ['#CFE6F7', '#F6D3B5', '#3C4A66', '#CFE6F7'];
  const k = (((t % 1) + 1) % 1) * 3;
  const i = Math.floor(k);
  const f = k - i;
  const hex = (c: string) => [1, 3, 5].map((j) => parseInt(c.slice(j, j + 2), 16));
  const a = hex(stops[i]);
  const b = hex(stops[i + 1]);
  return `rgb(${a.map((v, j) => Math.round(mix(v, b[j], f))).join(',')})`;
};

// ---- カメラに映る部屋（1080×1920）。録画画面の中身にも、ホームのサムネイルにも使う ----
const Room: React.FC<{ pose: MochiPose; days: number; charX?: number; frame: number; mosaic?: { x: number; scale: number } | null; note?: number; id: string; blink?: boolean }> = ({ pose, days, charX = 540, frame, mosaic = null, note = 1, id, blink = false }) => {
  const size = 700;
  const footY = 1430;
  const faceY = footY - size * 0.9 + size * (345 / 600) - pose.hop * (size / 600);
  const hourAngle = days * 720;
  const minuteAngle = days * 8640;
  const sunT = ((days % 1) + 1) % 1;
  return (
    <div style={{ position: 'absolute', left: 0, top: 0, width: W, height: H, background: WALL, overflow: 'hidden' }}>
      {/* 窓 */}
      <div style={{ position: 'absolute', left: 110, top: 360, width: 380, height: 470, borderRadius: 40, background: skyAt(days), boxShadow: 'inset 0 0 0 20px #FFFFFF', overflow: 'hidden' }}>
        <div style={{ position: 'absolute', left: 170 + Math.cos(days * Math.PI * 2) * 110, top: 220 + Math.sin(days * Math.PI * 2) * 140, width: 76, height: 76, borderRadius: 38, background: sunT > 0.45 && sunT < 0.8 ? '#F4F1E0' : '#FFD27A' }} />
        <div style={{ position: 'absolute', left: 190, top: 0, width: 20, height: 470, background: '#FFFFFF' }} />
      </div>
      {/* 時計 */}
      <div style={{ position: 'absolute', left: 690, top: 420, width: 240, height: 240, borderRadius: 120, background: 'white', boxShadow: `0 0 0 16px ${UI.line}` }}>
        <div style={{ position: 'absolute', left: 114, top: 54, width: 12, height: 70, borderRadius: 6, background: INK, transformOrigin: '6px 66px', transform: `rotate(${hourAngle}deg)` }} />
        <div style={{ position: 'absolute', left: 116, top: 28, width: 8, height: 96, borderRadius: 4, background: '#E8463A', transformOrigin: '4px 92px', transform: `rotate(${minuteAngle}deg)` }} />
        <div style={{ position: 'absolute', left: 107, top: 107, width: 26, height: 26, borderRadius: 13, background: INK }} />
      </div>
      {/* 本棚 */}
      <div style={{ position: 'absolute', left: 690, top: 830, width: 300, height: 16, borderRadius: 8, background: '#D8CDBD' }} />
      {[0, 1, 2, 3, 4, 5].map((i) => (
        <div key={i} style={{ position: 'absolute', left: 708 + i * 44, top: 730 - (i % 2) * 16, width: 34, height: 100 + (i % 2) * 16, borderRadius: 6, background: ['#9EC3E2', '#E8B7A8', '#B9C9A8', '#E6D3A3', '#A8B6C8', '#D9A6B8'][i] }} />
      ))}
      {/* 机 */}
      <div style={{ position: 'absolute', left: 0, right: 0, top: footY - 20, bottom: 0, background: '#E9DFD1' }} />
      <div style={{ position: 'absolute', left: 0, right: 0, top: footY - 20, height: 20, background: '#DCCFBC' }} />
      <Place x={charX} y={footY} size={size}>
        <Mochi pose={pose} id={id} blink={blink} />
      </Place>
      {/* ノート */}
      <div style={{ position: 'absolute', left: 280, top: footY - 50, width: 520, height: 170, borderRadius: 18, background: 'white', transform: 'rotate(-3deg)', boxShadow: `0 8px 0 ${UI.line}`, opacity: note }}>
        {[0, 1, 2].map((i) => <div key={i} style={{ position: 'absolute', left: 44, right: 44, top: 40 + i * 38, height: 7, borderRadius: 4, background: UI.line }} />)}
      </div>
      {/* モザイク（白い顔をモザイクにした色） */}
      {mosaic && mosaic.scale > 0.001 && (
        <div style={{ position: 'absolute', left: mosaic.x - 190, top: faceY - 130, width: 380, height: 252, display: 'grid', gridTemplateColumns: 'repeat(6, 1fr)', borderRadius: 20, overflow: 'hidden', boxShadow: '0 10px 30px rgba(46,58,70,0.14)', transform: `scale(${mosaic.scale})` }}>
          {Array.from({ length: 24 }, (_, i) => {
            const col = i % 6;
            const row = Math.floor(i / 6);
            const color = row === 1 && (col === 1 || col === 4) ? '#55606C'
              : row === 2 && (col === 0 || col === 5) ? '#C4DAEC'
              : row === 2 && (col === 2 || col === 3) ? '#E1E7ED'
              : ['#FFFFFF', '#F4F7FA', '#EBF0F4'][(i * 7) % 3];
            return <div key={i} style={{ background: color }} />;
          })}
        </div>
      )}
      {frame < 0 ? null : null}
    </div>
  );
};

export const Proto4: React.FC = () => {
  useUIFonts();
  return (
    <AbsoluteFill style={{ background: UI.paper, overflow: 'hidden' }}>
      <Sequence durationInFrames={215} layout="none"><Intro /></Sequence>
      <Sequence from={196} durationInFrames={350} layout="none"><Recording /></Sequence>
      <Sequence from={520} durationInFrames={170} layout="none">
        <CameraMotionBlur samples={8} shutterAngle={200}><Feed /></CameraMotionBlur>
      </Sequence>
      <Sequence from={630} layout="none"><Finale /></Sequence>
    </AbsoluteFill>
  );
};

// ---- 1. 赤い丸 → キャラクター → スマホの録画画面 ----
const PHONE_W = 340;
const PHONE_H = PHONE_W * 2868 / 1320;
const PHONE_X = 790;           // 真ん中
const PHONE_BOTTOM = 1290;      // スマホの下端（台の上）

const Intro: React.FC = () => {
  const frame = useCurrentFrame();
  const s = useSpring();
  const pop = s(0, 30, BOUNCY);
  const rise = s(28, 34, SNAPPY);
  const size = 520;
  const footY = 1420;
  const charX = 330;
  const charY = mix(H + 400, footY, rise);
  const headY = charY - size * 0.9 + size * (168 / 600);
  const fall = easeIn(lin(frame, 52, 14));
  const dotX = mix(540, charX, clamp01((frame - 40) / 26));
  const dotY = frame < 52 ? mix(960, 820, clamp01((frame - 30) / 22)) : mix(820, headY, fall);
  const landed = frame >= 66;
  const impact = s(66, 30, BOUNCY);
  const phoneIn = s(80, 36, SNAPPY);
  const reach = s(112, 18, SNAPPY);
  const press = s(128, 8, SNAPPY) * (1 - s(136, 14, BOUNCY));
  const recording = frame >= 136;
  const morph = s(136, 20, BOUNCY);
  const happy = s(144, 20, BOUNCY);
  const zoom = easeIn(lin(frame, 166, 34));

  let pose = blend(MOCHI_POSES.idle, { ...MOCHI_POSES.idle, look: 0.8, tilt: 8, armR: 75 }, reach);
  pose = blend(pose, MOCHI_POSES.happy, happy);
  pose = { ...pose, squash: pose.squash * (landed ? mix(0.82, 1, impact) : 1) };

  // スマホの画面に寄る：画面の中心が真ん中に来て、画面の幅が 1080 になるまで
  const screenCx = PHONE_X;
  const screenCy = PHONE_BOTTOM - PHONE_H / 2;
  const target = W / (PHONE_W - 24);
  const scale = Math.exp(mix(0, Math.log(target), zoom));
  const secs = recording ? Math.floor((frame - 136) / 8) : 0;
  const timer = `00:${String(secs).padStart(2, '0')}`;
  const phoneX = mix(W + 300, PHONE_X, phoneIn);
  // スマホのカメラに映る自分（左右反転）
  const mirror = { ...pose, look: -pose.look, armL: pose.armR, armR: pose.armL, tilt: -pose.tilt };

  return (
    <AbsoluteFill style={{ transformOrigin: `${screenCx}px ${screenCy}px`, transform: `translate(${(540 - screenCx) * zoom}px, ${(960 - screenCy) * zoom}px) scale(${scale})` }}>
      <div style={{ position: 'absolute', left: 0, right: 0, top: footY, height: 4, background: UI.line }} />
      {frame >= 28 && (
        <Place x={charX} y={charY} size={size}>
          <Mochi pose={pose} id="intro" blink={blinking(frame)} hideDot={!landed} />
        </Place>
      )}
      {!landed && (
        <div style={{ position: 'absolute', left: dotX - 60, top: dotY - 60, width: 120, height: 120, borderRadius: 60, background: '#E8463A', transform: `scale(${pop * (frame < 52 ? 1 : mix(1, 0.43, fall))})` }} />
      )}
      {/* 台とスマホ */}
      <div style={{ position: 'absolute', left: phoneX - PHONE_W / 2, top: PHONE_BOTTOM - PHONE_H, width: PHONE_W, height: PHONE_H, transformOrigin: '50% 100%', transform: `rotate(${(1 - phoneIn) * 14}deg)` }}>
        <div style={{ position: 'absolute', left: PHONE_W / 2 - 18, top: PHONE_H - 30, width: 36, height: footY - PHONE_BOTTOM + 30, borderRadius: 18, background: '#D5DEE7' }} />
        <div style={{ position: 'absolute', left: PHONE_W / 2 - 90, top: footY - PHONE_BOTTOM + PHONE_H - 22, width: 180, height: 30, borderRadius: 15, background: '#C9D4DE' }} />
        <div style={{ position: 'absolute', inset: 0, borderRadius: 56, background: '#1B2129', padding: 12, boxSizing: 'border-box', boxShadow: '0 30px 60px rgba(46,58,70,0.25)' }}>
          <div style={{ width: '100%', height: '100%', borderRadius: 46, overflow: 'hidden', position: 'relative' }}>
            <div style={{ transform: `scale(${(PHONE_W - 24) / W})`, transformOrigin: '0 0', width: W, height: (PHONE_H - 24) * W / (PHONE_W - 24) }}>
              <RecordingScreen height={(PHONE_H - 24) * W / (PHONE_W - 24)} recording={recording} timer={timer} press={press} morph={morph} blink={Math.floor(frame / 15) % 2 === 0}>
                <div style={{ position: 'absolute', left: 0, top: ((PHONE_H - 24) * W / (PHONE_W - 24) - H) / 2 }}>
                  <Room pose={mirror} days={0.05} frame={frame} id="mirror" note={0} />
                </div>
              </RecordingScreen>
            </div>
            {/* ダイナミックアイランド */}
            <div style={{ position: 'absolute', left: '50%', top: 10, width: 90, height: 26, marginLeft: -45, borderRadius: 13, background: '#000' }} />
          </div>
        </div>
      </div>
    </AbsoluteFill>
  );
};

// ---- 2〜3. 録画画面のまま速回し → モザイク ----
const POSE_SWITCHES: { at: number; pose: keyof typeof MOCHI_POSES }[] = (() => {
  const order: (keyof typeof MOCHI_POSES)[] = ['focus', 'stretch', 'focus', 'sleepy', 'focus', 'stretch', 'focus', 'sleepy', 'focus', 'stretch', 'focus', 'sleepy', 'focus', 'stretch', 'focus', 'sleepy', 'focus'];
  const result: { at: number; pose: keyof typeof MOCHI_POSES }[] = [];
  let t = 20;
  let gap = 32;
  for (const pose of order) {
    result.push({ at: Math.round(t), pose });
    t += gap;
    gap = Math.max(6, gap * 0.82);
  }
  return result;
})();
const TL_END = POSE_SWITCHES[POSE_SWITCHES.length - 1].at + 12;

const Recording: React.FC = () => {
  const frame = useCurrentFrame();
  const s = useSpring();
  const speed = easeIn(lin(frame, 10, TL_END - 10));
  const days = 0.05 + speed * 3.2;
  const idx = POSE_SWITCHES.reduce((acc, p, i) => (frame >= p.at ? i : acc), -1);
  const current = idx >= 0 ? MOCHI_POSES[POSE_SWITCHES[idx].pose] : MOCHI_POSES.happy;
  const previous = idx > 0 ? MOCHI_POSES[POSE_SWITCHES[idx - 1].pose] : MOCHI_POSES.happy;
  const switchT = idx >= 0 ? s(POSE_SWITCHES[idx].at, 10, SNAPPY) : 1;
  let pose = blend(previous, current, switchT);
  if (pose.eyes === 'focus') pose = { ...pose, armR: pose.armR + Math.sin(frame / 2.2) * 8, tilt: pose.tilt + Math.sin(frame / 5) * 1.5 };

  // モザイク
  const look = s(TL_END, 16, SNAPPY);
  const mosaicIn = s(TL_END + 14, 24, BOUNCY);
  const d1 = s(TL_END + 44, 18, SNAPPY);
  const d2 = s(TL_END + 74, 20, SNAPPY);
  const back = s(TL_END + 104, 22, SOFT);
  const charX = 540 + 280 * d1 - 560 * d2 + 280 * back;
  // 遅れて追いかける：同じ動きを少し後ろから、弾むばねで。追いつくと、ぴたっと顔に乗る
  const l1 = s(TL_END + 52, 24, BOUNCY);
  const l2 = s(TL_END + 82, 24, BOUNCY);
  const lb = s(TL_END + 110, 22, BOUNCY);
  const mosaicX = 540 + 280 * l1 - 560 * l2 + 280 * lb;
  const giveUp = s(TL_END + 136, 22, BOUNCY);
  if (frame >= TL_END) {
    pose = blend(pose, { ...MOCHI_POSES.idle }, look);
    const gap = (d1 - l1) - (d2 - l2) + (back - lb);
    pose = { ...pose, hop: pose.hop + Math.abs(gap) * 80, tilt: pose.tilt + gap * 18, look: clamp01(Math.abs(gap) * 2) * Math.sign(-gap) };
    pose = blend(pose, MOCHI_POSES.happy, giveUp * 0.8);
  }

  const secs = Math.floor(easeIn(lin(frame, 0, TL_END)) * 3 * 3600 + frame / 8);
  const timer = frame < TL_END ? `${Math.floor(secs / 3600)}:${String(Math.floor(secs / 60) % 60).padStart(2, '0')}:${String(secs % 60).padStart(2, '0')}` : '3:00:00';
  // 次：ホームのカードに縮んで、上へはじかれる
  const shrink = s(TL_END + 160, 20, SNAPPY);
  const flick = easeIn(lin(frame, TL_END + 174, 20));
  const enter = lin(frame, 0, 6);
  return (
    <AbsoluteFill style={{ opacity: enter, transformOrigin: '540px 960px', transform: `translateY(${-2600 * flick}px) scale(${mix(1, 420 / W, shrink)}) rotate(${-3 * shrink}deg)` }}>
      <div style={{ width: W, height: H, borderRadius: 120 * shrink, overflow: 'hidden', boxShadow: shrink > 0 ? '0 60px 120px rgba(46,58,70,0.25)' : undefined }}>
        <RecordingScreen height={H} recording timer={timer} morph={1} blink={Math.floor(frame / 15) % 2 === 0}>
          <Room pose={pose} days={days} charX={charX} frame={frame} id="rec" blink={pose.eyes === 'open' && blinking(frame, 3)} note={1 - lin(frame, TL_END, 12)} mosaic={frame >= TL_END + 14 ? { x: mosaicX, scale: mosaicIn } : null} />
        </RecordingScreen>
      </div>
    </AbsoluteFill>
  );
};

// ---- 4. ホームの記録のカードが流れてくる ----
const CARD_W = 420;
const CARD_H = CARD_W * 1.18;
const COLS = 2;
const ROWS = 14;
const ROW_H = 600;
const CHOSEN = ROWS * COLS - 3;
const CARD_POSES: (keyof typeof MOCHI_POSES)[] = ['focus', 'happy', 'stretch', 'sleepy', 'wave', 'idle'];
const WEEK = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
const cardDay = (i: number) => new Date(2027, 0, 3 + i);
const finalSpot = (i: number) => {
  const row = Math.floor(i / COLS);
  const col = i % COLS;
  const shown = row - (ROWS - 3);
  return { x: W / 2 + (col === 0 ? -235 : 235) - CARD_W / 2, y: 360 + shown * ROW_H + (col === 1 ? 60 : 0) - CARD_H / 2, rotate: (col === 0 ? -1 : 1) * (2 + (row % 3)) };
};
const Thumb: React.FC<{ i: number; frame: number }> = ({ i, frame }) => {
  const pose = CARD_POSES[i % CARD_POSES.length];
  return (
    <div style={{ position: 'absolute', inset: 0, overflow: 'hidden' }}>
      <div style={{ position: 'absolute', left: (CARD_W - W * 0.52) / 2, top: -330, transform: 'scale(0.52)', transformOrigin: '0 0' }}>
        <Room pose={{ ...MOCHI_POSES[pose], hop: pose === 'happy' ? 20 : 0 }} days={(i * 0.37) % 1} frame={frame} id={`t${i}`} blink={blinking(frame, i)} />
      </div>
    </div>
  );
};
const minutesOf = (i: number) => 40 + ((i * 47) % 150);

const Feed: React.FC = () => {
  const frame = useCurrentFrame();
  const s = useSpring();
  const travel = easeOut(lin(frame, 0, 92));
  const settle = s(84, 30, SNAPPY);
  const total = (ROWS - 3) * ROW_H + H;
  const u = lin(frame, 78, 34);
  const offset = (1 - travel) * total - 44 * Math.sin(Math.PI * u) * (1 - u);
  const scatter = easeIn(lin(frame, 112, 26));
  return (
    <AbsoluteFill style={{ perspective: 2000 }}>
      <AbsoluteFill style={{ transform: `rotateX(${mix(14, 0, settle)}deg)`, transformOrigin: '540px 1200px' }}>
        {Array.from({ length: ROWS * COLS }, (_, i) => {
          if (i === CHOSEN && frame >= 110) return null;
          const spot = finalSpot(i);
          const y = spot.y + offset;
          if (y > H + 100 || y < -CARD_H - 200) return null;
          const away = spot.x < W / 2 - CARD_W / 2 ? -1 : 1;
          const d = cardDay(i);
          return (
            <div key={i} style={{ position: 'absolute', left: spot.x + away * 700 * scatter, top: y + 200 * scatter, boxShadow: '0 30px 60px rgba(46,58,70,0.16)', borderRadius: 34, transform: `rotateZ(${spot.rotate * (0.6 + 0.4 * settle)}deg) scale(${1 - 0.15 * scatter})`, opacity: 1 - scatter }}>
              <DayRow day={d.getDate()} weekday={WEEK[d.getDay()]} minutes={minutesOf(i)} width={CARD_W}><Thumb i={i} frame={frame} /></DayRow>
            </div>
          );
        })}
      </AbsoluteFill>
    </AbsoluteFill>
  );
};

// ---- 5. 日付の加速 → 1年の草の1マス → 草が埋まる → ロゴ ----
const COUNT_START = 56;
const FLIP_TIMES: { at: number; day: number }[] = (() => {
  const r: number[] = [];
  let t = COUNT_START;
  let gap = 14;
  while (gap >= 1 && r.length < 60) {
    r.push(Math.round(t));
    t += gap;
    gap *= 0.84;
  }
  return r.map((at, i) => ({ at, day: Math.round(364 * Math.pow(i / (r.length - 1), 2.2)) }));
})();
const RELEASE = FLIP_TIMES[FLIP_TIMES.length - 1].at + 4;
const dayLabel = (d: number) => {
  const date = new Date(2027, 0, 1 + d);
  return `${date.getMonth() + 1}/${date.getDate()}`;
};

// 年のカード（アプリの「1年の草」）
const YEAR_CARD = { x: 70, y: 620, w: 940, h: 700 };
const GRID_X = YEAR_CARD.x + (YEAR_CARD.w - (GRASS.cols * (GRASS.cell + GRASS.gap) - GRASS.gap)) / 2;
const GRID_Y = YEAR_CARD.y + 420;
const TARGET = { week: 30, day: 3 };
const cellRect = (week: number, day: number) => ({ x: GRID_X + week * (GRASS.cell + GRASS.gap), y: GRID_Y + day * (GRASS.cell + GRASS.gap), w: GRASS.cell, h: GRASS.cell });

const Finale: React.FC = () => {
  const frame = useCurrentFrame();
  const s = useSpring();
  const spot = finalSpot(CHOSEN);
  const expand = s(0, 46, SOFT);

  const flipIndex = FLIP_TIMES.reduce((acc, f, i) => (frame >= f.at ? i : acc), -1);
  const flip = flipIndex >= 0 ? FLIP_TIMES[flipIndex] : null;
  const counting = flipIndex >= 0 && frame < RELEASE;
  const thumbI = counting ? flipIndex : CHOSEN;

  // その日が1マスへ：めくれの勢いのまま速く縮み始めて、ゆっくり収まる。大きさは対数で
  const shrink = easeOut(lin(frame, RELEASE, 70));
  const target = cellRect(TARGET.week, TARGET.day);
  const full = { x: 0, y: 0, w: W, h: H };
  const from = expand < 1 ? { x: mix(spot.x, 0, expand), y: mix(spot.y, 0, expand), w: mix(CARD_W, W, expand), h: mix(CARD_H, H, expand) } : full;
  const lw = Math.exp(mix(Math.log(from.w), Math.log(target.w), shrink));
  const lh = Math.exp(mix(Math.log(from.h), Math.log(target.h), shrink));
  const cx = mix(from.x + from.w / 2, target.x + target.w / 2, shrink);
  const cy = mix(from.y + from.h / 2, target.y + target.h / 2, shrink);
  const contentFade = clamp01((shrink - 0.75) / 0.2);

  const cardIn = s(RELEASE + 18, 34, SOFT);
  // 草が左から埋まる（だんだん速く）と、日数の数え上げ
  const fill = easeIn(lin(frame, RELEASE + 46, 60));
  const weeksShown = fill * GRASS.cols;
  const daysCount = Math.round(fill * 247);
  const hero = s(RELEASE + 112, 30, BOUNCY);
  const wave = Math.sin((frame - RELEASE - 130) / 6) * 25;
  const logo = s(RELEASE + 136, 40, SOFT);

  return (
    <AbsoluteFill>
      {/* 年のカード */}
      {frame >= RELEASE && (
        <div style={{ position: 'absolute', left: YEAR_CARD.x, top: YEAR_CARD.y, width: YEAR_CARD.w, height: YEAR_CARD.h, background: UI.card, borderRadius: 40, boxShadow: '0 40px 90px rgba(46,58,70,0.16)', opacity: cardIn, transform: `translateY(${(1 - cardIn) * 60}px) scale(${mix(0.96, 1, cardIn)})` }}>
          <div style={{ position: 'absolute', left: 56, top: 48, fontFamily: UI_MINCHO, fontWeight: 600, fontSize: 44, color: UI.deep }}>StudyReel</div>
          <div style={{ position: 'absolute', right: 56, top: 54, fontFamily: UI_SANS, fontSize: 36, color: UI.sub }}>2027</div>
          <div style={{ position: 'absolute', left: 56, top: 150, fontFamily: UI_JP, fontSize: 34, color: UI.sub }}>勉強した日</div>
          <div style={{ position: 'absolute', left: 50, top: 190, fontFamily: UI_MINCHO, fontWeight: 600, fontSize: 170, color: INK, lineHeight: 1, fontVariantNumeric: 'tabular-nums' }}>{daysCount}<span style={{ fontSize: 70 }}>日</span></div>
        </div>
      )}
      {frame >= RELEASE && Array.from({ length: GRASS.cols }, (_, w) => Array.from({ length: 7 }, (_, d) => {
        if (w === TARGET.week && d === TARGET.day) return null;
        const r = cellRect(w, d);
        const on = w < weeksShown;
        const pop = on ? clamp01((weeksShown - w) / 2) : 0;
        return <div key={`${w}-${d}`} style={{ position: 'absolute', left: r.x, top: r.y, width: r.w, height: r.h, borderRadius: 3, background: on ? GRASS_LEVEL[grassLevel(w, d)] : GRASS_LEVEL[0], opacity: cardIn, transform: `scale(${on ? mix(1.5, 1, pop) : 0.85})` }} />;
      }))}

      {/* その日（カード → 全画面 → 1マス） */}
      <div style={{ position: 'absolute', left: cx - lw / 2, top: cy - lh / 2, width: lw, height: lh, borderRadius: frame < RELEASE ? mix(34, 0, expand) : mix(0, 3, shrink), overflow: 'hidden', transform: `rotateZ(${spot.rotate * (1 - expand)}deg)`, background: GRASS_LEVEL[4] }}>
        <div style={{ position: 'absolute', inset: 0, opacity: 1 - contentFade }}>
          <div style={{ position: 'absolute', left: 0, top: 0, width: W, height: H, transformOrigin: '0 0', transform: `scale(${lw / W}, ${lh / H})` }}>
            <div style={{ position: 'absolute', left: 0, top: -120 * (1 - expand) }}>
              <Room pose={{ ...MOCHI_POSES[CARD_POSES[thumbI % CARD_POSES.length]] }} days={counting ? (flipIndex * 0.37) % 1 : (CHOSEN * 0.37) % 1} frame={frame} id="fin" blink={blinking(frame)} />
            </div>
          </div>
        </div>
      </div>

      {/* 右上：日付が加速してめくれる */}
      {counting && flip && (
        <div style={{ position: 'absolute', right: 64, top: 150, color: INK, fontFamily: 'Anton, sans-serif', fontSize: 170, lineHeight: 1, transform: `translateY(${(1 - clamp01((frame - flip.at) / 4)) * -30}px)` }}>{dayLabel(flip.day)}</div>
      )}

      {/* キャラクターが年のカードに跳び乗る */}
      {frame >= RELEASE + 100 && (
        <Place x={760} y={mix(YEAR_CARD.y - 400, YEAR_CARD.y + 8, hero)} size={360}>
          <Mochi pose={{ ...MOCHI_POSES.wave, armR: 140 + wave, squash: mix(1.15, 1, hero) }} id="hero" blink={blinking(frame, 5)} />
        </Place>
      )}
      <div style={{ position: 'absolute', left: 0, right: 0, top: 1480, textAlign: 'center', opacity: logo, transform: `translateY(${(1 - logo) * 40}px)` }}>
        <div style={{ display: 'inline-flex', alignItems: 'center', gap: 24 }}>
          <div style={{ width: 46, height: 46, borderRadius: 23, background: '#E8463A' }} />
          <div style={{ fontFamily: UI_MINCHO, fontWeight: 600, fontSize: 120, color: INK }}>StudyReel</div>
        </div>
      </div>
    </AbsoluteFill>
  );
};
