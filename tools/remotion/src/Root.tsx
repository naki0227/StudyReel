import React from 'react';
import { Composition, Still } from 'remotion';
import { Intro, INTRO_FRAMES } from './Intro';
import { Intro19, INTRO19_FRAMES } from './Intro19';
import { Intro20, INTRO20_FRAMES } from './Intro20';
import { EventArt, EventKind } from './Events';
import { Short, ShortKind, shortFrames } from './Shorts';
import { Proto, PROTO_FRAMES } from './Proto';
import { Proto2, PROTO2_FRAMES } from './Proto2';
import { FontSpecimen } from './FontSpecimen';
import { CharacterSheet } from './Character';
import { StudySceneStill } from './StudyScene';
import { MochiSheet } from './Mochi';
import { Proto3, PROTO3_FRAMES } from './Proto3';
import { Proto4, PROTO4_FRAMES } from './Proto4';
import { Room3DTest } from './Room3D';
import { Proto5, PROTO5_FRAMES } from './Proto5';
import { Proto6, PROTO6_FRAMES } from './Proto6';
import { FlipAd, flipFrames } from './Flip';
import { DOMINO_FRAMES, DominoAd, DominoDay4, DominoScreen, screenFrames } from './Domino';
import { Proto7, PROTO7_FRAMES } from './Proto7';
import { IconConceptsSheet } from './IconConcepts';
import { MochiRef, RefView } from './MochiRef';

// 縦 1080×1920・30fps。言語は --props '{"lang":"en"}' で切り替える
export const Root: React.FC = () => (
  <>
  <Composition
    id="Intro"
    component={Intro}
    durationInFrames={INTRO_FRAMES}
    fps={30}
    width={1080}
    height={1920}
    defaultProps={{ lang: 'ja' as const }}
  />
  <Composition
    id="Intro19"
    component={Intro19}
    durationInFrames={INTRO19_FRAMES}
    fps={30}
    width={1080}
    height={1920}
    defaultProps={{ lang: 'ja' as const }}
  />
  <Composition
    id="Intro20"
    component={Intro20}
    durationInFrames={INTRO20_FRAMES}
    fps={30}
    width={1080}
    height={1920}
    defaultProps={{ lang: 'ja' as const }}
  />
  {/* ショート動画（縦・10〜13秒）。日本語だけ */}
  {(['timelapse', 'mosaic', 'year'] as ShortKind[]).map((kind) => (
    <Composition key={kind} id={`Short-${kind}`} component={Short} durationInFrames={shortFrames(kind)} fps={30} width={1080} height={1920} defaultProps={{ kind }} />
  ))}
  {/* 広告の動きの試作（60fps）。ばねと等速の見比べ */}
  <Composition id="ProtoSpring" component={Proto} durationInFrames={PROTO_FRAMES} fps={60} width={1080} height={1920} defaultProps={{ physics: true }} />
  {/* 3D モデルを作るための見本：--props '{"view":"side"}' */}
  <Still id="MochiRef" component={MochiRef} width={2048} height={2048} defaultProps={{ view: 'front' as RefView }} />
  <Still id="IconConcepts" component={IconConceptsSheet} width={1360} height={1700} />
  {/* 2027年 新年の広告「めくるノート」。会社サイトの紹介動画と同じ動き */}
  <Composition id="FlipAd" component={FlipAd} durationInFrames={flipFrames('v3')} fps={60} width={1080} height={1920} defaultProps={{ lang: 'ja' as const, edition: 'v3' as const }} />
  {/* いま公開中の 2.3 で出せる版（モザイク・1週間の Vlog） */}
  <Composition id="FlipAd23" component={FlipAd} durationInFrames={flipFrames('v23')} fps={60} width={1080} height={1920} defaultProps={{ lang: 'ja' as const, edition: 'v23' as const }} />
  {/* 2027年 新年の広告「4日目のドミノ」。3D のコマは tools/blender/ad から */}
  <Composition id="DominoAd" component={DominoAd} durationInFrames={DOMINO_FRAMES} fps={30} width={1080} height={1920} defaultProps={{ lang: 'ja' as const, clean: false }} />
  {(['a', 'c', 'e'] as const).map((part) => (
    <Composition key={part} id={`DominoScreen-${part}`} component={DominoScreen} durationInFrames={screenFrames[part]} fps={30} width={1080} height={2340} defaultProps={{ part, lang: 'ja' as const }} />
  ))}
  <Still id="DominoDay4" component={DominoDay4} width={1080} height={1920} defaultProps={{ lang: 'ja' as const }} />
  <Composition id="Proto7" component={Proto7} durationInFrames={PROTO7_FRAMES} fps={60} width={1080} height={1920} defaultProps={{ lang: 'ja' as const, edition: 'v3' as const }} />
  <Composition id="Proto6" component={Proto6} durationInFrames={PROTO6_FRAMES} fps={60} width={1080} height={1920} />
  <Composition id="Proto5" component={Proto5} durationInFrames={PROTO5_FRAMES} fps={60} width={1080} height={1920} />
  <Composition id="Room3DTest" component={Room3DTest} durationInFrames={120} fps={60} width={1080} height={1920} />
  <Composition id="Proto4" component={Proto4} durationInFrames={PROTO4_FRAMES} fps={60} width={1080} height={1920} />
  <Composition id="Proto3" component={Proto3} durationInFrames={PROTO3_FRAMES} fps={60} width={1080} height={1920} />
  <Still id="MochiSheet" component={MochiSheet} width={1080} height={1920} />
  <Still id="StudyScene" component={StudySceneStill} width={1080} height={1920} />
  <Still id="CharacterSheet" component={CharacterSheet} width={1080} height={1920} />
  <Still id="FontSpecimen" component={FontSpecimen} width={1080} height={1920} />
  <Composition id="Proto2" component={Proto2} durationInFrames={PROTO2_FRAMES} fps={60} width={1080} height={1920} />
  <Composition id="ProtoLinear" component={Proto} durationInFrames={PROTO_FRAMES} fps={60} width={1080} height={1920} defaultProps={{ physics: false }} />
  {/* App 内イベントの画像：--props '{"kind":"kyotsu"}' */}
  <Still id="EventCard" component={EventArt} width={1920} height={1080} defaultProps={{ kind: 'kimatsu' as EventKind }} />
  <Still id="EventDetail" component={EventArt} width={1080} height={1920} defaultProps={{ kind: 'kimatsu' as EventKind, portrait: true }} />
  </>
);
