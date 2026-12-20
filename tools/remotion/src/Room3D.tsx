import React, { useEffect, useMemo, useState } from 'react';
import { ThreeCanvas } from '@remotion/three';
import { continueRender, delayRender, staticFile, useCurrentFrame, useVideoConfig } from 'remotion';
import * as THREE from 'three';
import { GLTFLoader } from 'three/examples/jsm/loaders/GLTFLoader.js';
import { RoomEnvironment } from 'three/examples/jsm/environments/RoomEnvironment.js';
import { useThree } from '@react-three/fiber';

// Blender で作った部屋（tools/pv/3d/room.glb）を、Three.js でその場で描く試し。
// Cycles（光の跳ね返りを計算する）より速く描けるかを確かめる。光と影は Three.js 側で当てる

const useGLB = (file: string) => {
  const [scene, setScene] = useState<THREE.Group | null>(null);
  const [handle] = useState(() => delayRender(`glb ${file}`));
  useEffect(() => {
    new GLTFLoader().load(staticFile(file), (gltf) => {
      gltf.scene.traverse((o) => {
        const mesh = o as THREE.Mesh;
        if (mesh.isMesh) {
          mesh.castShadow = true;
          mesh.receiveShadow = true;
        }
      });
      setScene(gltf.scene);
      continueRender(handle);
    });
  }, [file, handle]);
  return scene;
};

// 映り込み用の環境（部屋の明るさ）
const Environment: React.FC = () => {
  const { gl, scene } = useThree();
  useEffect(() => {
    const pmrem = new THREE.PMREMGenerator(gl);
    const env = pmrem.fromScene(new RoomEnvironment(), 0.04).texture;
    scene.environment = env;
    scene.environmentIntensity = 0.55;
    gl.toneMapping = THREE.AgXToneMapping;
    gl.toneMappingExposure = 1.0;
    gl.shadowMap.enabled = true;
    gl.shadowMap.type = THREE.PCFSoftShadowMap;
    return () => env.dispose();
  }, [gl, scene]);
  return null;
};

const Rig: React.FC<{ room: THREE.Group }> = ({ room }) => {
  const frame = useCurrentFrame();
  const { camera } = useThree();
  // カメラ：ゆっくり寄る（Blender のカメラと同じ位置から）
  const t = frame / 120;
  const from = new THREE.Vector3(0.18, 1.12, 0.95);
  const to = new THREE.Vector3(0.1, 1.0, 0.7);
  camera.position.copy(from.clone().lerp(to, t));
  camera.lookAt(0.02, 0.88, -0.5);
  // キャラクターの体を少し上下させる（動くかの確認）
  const body = room.getObjectByName('body');
  if (body) body.position.y = 0.993 + Math.sin(frame / 8) * 0.01;
  return null;
};

export const Room3DTest: React.FC = () => {
  const { width, height } = useVideoConfig();
  const room = useGLB('3d/room.glb');
  const lampLight = useMemo(() => {
    const l = new THREE.PointLight('#FFD9A0', 1.6, 3, 2);
    l.position.set(0.52, 1.17, -0.78);
    return l;
  }, []);
  return (
    <ThreeCanvas width={width} height={height} camera={{ fov: 58.7, near: 0.05, far: 30 }} shadows>
      <Environment />
      <hemisphereLight args={['#F2F7FF', '#D9CBB8', 0.7]} />
      <directionalLight position={[-2.5, 2.4, -0.2]} intensity={2.6} color="#F6F9FF" castShadow shadow-mapSize={[2048, 2048]} shadow-bias={-0.0004} shadow-radius={6} />
      <primitive object={lampLight} />
      {room && <primitive object={room} />}
      {room && <Rig room={room} />}
    </ThreeCanvas>
  );
};
