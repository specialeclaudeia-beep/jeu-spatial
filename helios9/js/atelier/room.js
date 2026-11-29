/* ═══════════════════════════════════════════════════════════
   room.js — le « Pont moteurs » du RV Cassiopeia en 3D
   ───────────────────────────────────────────────────────────
   Salle procédurale complète (primitives uniquement) :
   moteur MK-IV, réacteur HX-1, générateur, sas, consoles,
   hublot étoilé, pont réactif… Chaque machine a un état animé,
   piloté par l'Atelier via l'objet `levels`.
   ═══════════════════════════════════════════════════════════ */

/* ── Textures procédurales (canvas) ───────────────────────── */

function makeCanvas(w, h, draw) {
  const canvas = document.createElement('canvas');
  canvas.width = w; canvas.height = h;
  draw(canvas.getContext('2d'), w, h);
  return canvas;
}

function floorTexture(THREE) {
  const canvas = makeCanvas(1024, 1024, (ctx, w, h) => {
    ctx.fillStyle = '#1c2620'; ctx.fillRect(0, 0, w, h);
    /* Plaques métalliques 4×4 */
    const cell = w / 4;
    for (let gy = 0; gy < 4; gy++) {
      for (let gx = 0; gx < 4; gx++) {
        const x = gx * cell, y = gy * cell;
        const tone = 27 + ((gx * 7 + gy * 13) % 3) * 5;
        ctx.fillStyle = `rgb(${tone}, ${tone + 6}, ${tone + 3})`;
        ctx.fillRect(x + 2, y + 2, cell - 4, cell - 4);
        /* Rivets */
        ctx.fillStyle = '#2b3833';
        for (const [rx, ry] of [[14, 14], [cell - 14, 14], [14, cell - 14], [cell - 14, cell - 14]]) {
          ctx.beginPath(); ctx.arc(x + rx, y + ry, 4, 0, Math.PI * 2); ctx.fill();
        }
        /* Traces d'usure */
        ctx.strokeStyle = 'rgba(255,255,255,0.025)';
        for (let i = 0; i < 5; i++) {
          ctx.beginPath();
          const sx = x + Math.random() * cell, sy = y + Math.random() * cell;
          ctx.moveTo(sx, sy); ctx.lineTo(sx + (Math.random() - 0.5) * 120, sy + (Math.random() - 0.5) * 120); ctx.stroke();
        }
      }
    }
    /* Joints entre plaques */
    ctx.strokeStyle = '#0c120f'; ctx.lineWidth = 5;
    for (let i = 0; i <= 4; i++) {
      ctx.beginPath(); ctx.moveTo(i * cell, 0); ctx.lineTo(i * cell, h); ctx.stroke();
      ctx.beginPath(); ctx.moveTo(0, i * cell); ctx.lineTo(w, i * cell); ctx.stroke();
    }
  });
  const tex = new THREE.CanvasTexture(canvas);
  tex.wrapS = tex.wrapT = THREE.RepeatWrapping;
  tex.repeat.set(2, 1.4);
  tex.colorSpace = THREE.SRGBColorSpace;
  tex.anisotropy = 4;
  return tex;
}

function wallTexture(THREE) {
  const canvas = makeCanvas(1024, 512, (ctx, w, h) => {
    ctx.fillStyle = '#212d26'; ctx.fillRect(0, 0, w, h);
    ctx.fillStyle = '#1a241f';
    for (let y = 0; y < 4; y++) for (let x = 0; x < 8; x++) {
      ctx.fillRect(x * 128 + 3, y * 128 + 3, 122, 122);
    }
    /* Rivets */
    ctx.fillStyle = '#26332d';
    for (let y = 0; y < 4; y++) for (let x = 0; x < 8; x++) {
      for (const [rx, ry] of [[12, 12], [116, 12], [12, 116], [116, 116]]) {
        ctx.beginPath(); ctx.arc(x * 128 + rx, y * 128 + ry, 3.2, 0, Math.PI * 2); ctx.fill();
      }
    }
    /* Bandeau conduite intermédiaire */
    ctx.fillStyle = '#101712'; ctx.fillRect(0, h / 2 - 16, w, 32);
    ctx.fillStyle = '#22302a'; ctx.fillRect(0, h / 2 - 16, w, 3); ctx.fillRect(0, h / 2 + 13, w, 3);
  });
  const tex = new THREE.CanvasTexture(canvas);
  tex.wrapS = tex.wrapT = THREE.RepeatWrapping;
  tex.repeat.set(3, 1);
  tex.colorSpace = THREE.SRGBColorSpace;
  return tex;
}

function starfieldTexture(THREE) {
  const canvas = makeCanvas(512, 512, (ctx, w, h) => {
    const grad = ctx.createRadialGradient(w / 2, h / 2, 40, w / 2, h / 2, w * 0.72);
    grad.addColorStop(0, '#131b2e'); grad.addColorStop(1, '#05070f');
    ctx.fillStyle = grad; ctx.fillRect(0, 0, w, h);
    for (let i = 0; i < 260; i++) {
      const r = Math.random();
      ctx.fillStyle = r > 0.92 ? '#cfe6ff' : r > 0.75 ? '#9fd3a8' : '#e8ecef';
      ctx.globalAlpha = 0.35 + Math.random() * 0.65;
      const s = r > 0.95 ? 2.4 : Math.random() * 1.6 + 0.4;
      ctx.beginPath(); ctx.arc(Math.random() * w, Math.random() * h, s, 0, Math.PI * 2); ctx.fill();
    }
    ctx.globalAlpha = 1;
  });
  const tex = new THREE.CanvasTexture(canvas);
  tex.colorSpace = THREE.SRGBColorSpace;
  return tex;
}

function logoDecalTexture(THREE) {
  const canvas = makeCanvas(512, 512, (ctx, w, h) => {
    ctx.clearRect(0, 0, w, h);
    ctx.strokeStyle = 'rgba(56,214,107,0.85)';
    ctx.lineWidth = 14;
    ctx.beginPath(); ctx.arc(256, 256, 190, 0, Math.PI * 2); ctx.stroke();
    ctx.lineWidth = 6;
    ctx.beginPath(); ctx.arc(256, 256, 150, 0, Math.PI * 2); ctx.stroke();
    ctx.fillStyle = 'rgba(56,214,107,0.9)';
    ctx.font = '700 74px "Cascadia Mono", ui-monospace, monospace';
    ctx.textAlign = 'center'; ctx.textBaseline = 'middle';
    ctx.fillText('HELIOS-9', 256, 236);
    ctx.font = '700 34px "Cascadia Mono", ui-monospace, monospace';
    ctx.fillStyle = 'rgba(56,214,107,0.55)';
    ctx.fillText('PONT MOTEURS', 256, 312);
    for (let i = 0; i < 12; i++) {
      const a = (i / 12) * Math.PI * 2;
      ctx.save(); ctx.translate(256, 256); ctx.rotate(a);
      ctx.fillStyle = 'rgba(56,214,107,0.5)';
      ctx.fillRect(176, -3, 26, 6); ctx.restore();
    }
  });
  const tex = new THREE.CanvasTexture(canvas);
  tex.colorSpace = THREE.SRGBColorSpace;
  return tex;
}

function hazardTexture(THREE) {
  const canvas = makeCanvas(256, 64, (ctx, w, h) => {
    ctx.fillStyle = '#caa53d'; ctx.fillRect(0, 0, w, h);
    ctx.fillStyle = '#141414';
    for (let x = -h; x < w + h; x += 42) {
      ctx.beginPath(); ctx.moveTo(x, h); ctx.lineTo(x + 21, 0); ctx.lineTo(x + 42, 0); ctx.lineTo(x + 21, h); ctx.fill();
    }
  });
  const tex = new THREE.CanvasTexture(canvas);
  tex.wrapS = THREE.RepeatWrapping; tex.repeat.set(3, 1);
  tex.colorSpace = THREE.SRGBColorSpace;
  return tex;
}

/** Écran de télémétrie VIVANT (courbe défilante + valeur). */
function makeTelemetryScreen(THREE, { title, unit, color = '#38d66b', min = 0, max = 800 }) {
  const canvas = makeCanvas(256, 160, () => {});
  const ctx = canvas.getContext('2d');
  const texture = new THREE.CanvasTexture(canvas);
  texture.colorSpace = THREE.SRGBColorSpace;
  const history = new Array(48).fill(0.5);
  let phase = 0;

  function draw(value) {
    phase += 0.16;
    history.push((Math.sin(phase) * 0.12 + 0.5) + (Math.random() - 0.5) * 0.05);
    history.shift();
    ctx.fillStyle = '#060d0a'; ctx.fillRect(0, 0, 256, 160);
    ctx.strokeStyle = 'rgba(56,214,107,0.16)'; ctx.lineWidth = 1;
    for (let y = 32; y < 150; y += 28) { ctx.beginPath(); ctx.moveTo(0, y); ctx.lineTo(256, y); ctx.stroke(); }
    ctx.fillStyle = 'rgba(140,190,160,0.75)';
    ctx.font = '700 15px "Cascadia Mono", monospace';
    ctx.fillText(title, 10, 18);
    /* Courbe */
    ctx.strokeStyle = color; ctx.lineWidth = 2.4; ctx.shadowColor = color; ctx.shadowBlur = 7;
    ctx.beginPath();
    history.forEach((v, i) => { const x = (i / (history.length - 1)) * 256; const y = 140 - v * 80; i ? ctx.lineTo(x, y) : ctx.moveTo(x, y); });
    ctx.stroke(); ctx.shadowBlur = 0;
    /* Valeur */
    ctx.fillStyle = color; ctx.font = '700 21px "Cascadia Mono", monospace';
    ctx.textAlign = 'right';
    ctx.fillText(value == null ? '—' : `${value.toFixed(unit === 'bar' ? 2 : 0)} ${unit}`, 246, 22);
    ctx.textAlign = 'left';
    texture.needsUpdate = true;
  }
  draw(null);
  return { texture, draw };
}

function staticScreen(THREE, lines, accent = '#38d66b') {
  const canvas = makeCanvas(256, 160, (ctx, w, h) => {
    ctx.fillStyle = '#050c09'; ctx.fillRect(0, 0, w, h);
    ctx.fillStyle = 'rgba(140,190,160,0.7)'; ctx.font = '700 12px "Cascadia Mono", monospace';
    ctx.fillText(lines.title ?? '', 10, 20);
    ctx.fillStyle = accent; ctx.font = '700 30px "Cascadia Mono", monospace';
    ctx.shadowColor = accent; ctx.shadowBlur = 10;
    ctx.fillText(lines.big ?? '', 10, 78);
    ctx.shadowBlur = 0;
    ctx.fillStyle = 'rgba(140,190,160,0.85)'; ctx.font = '12px "Cascadia Mono", monospace';
    (lines.small ?? []).forEach((line, i) => ctx.fillText(line, 10, 108 + i * 18));
  });
  const tex = new THREE.CanvasTexture(canvas);
  tex.colorSpace = THREE.SRGBColorSpace;
  return tex;
}

/** Étiquette flottante (nom de machine). */
function makeLabel(THREE, text) {
  const canvas = makeCanvas(256, 56, (ctx, w, h) => {
    ctx.clearRect(0, 0, w, h);
    ctx.fillStyle = 'rgba(10, 18, 15, 0.78)';
    const r = 10;
    ctx.beginPath(); ctx.roundRect(2, 2, w - 4, h - 4, r); ctx.fill();
    ctx.strokeStyle = 'rgba(56,214,107,0.4)'; ctx.lineWidth = 2; ctx.stroke();
    ctx.fillStyle = '#9fe8bd'; ctx.font = '700 21px "Cascadia Mono", monospace';
    ctx.textAlign = 'center'; ctx.textBaseline = 'middle';
    ctx.fillText(text, w / 2, h / 2 + 1);
  });
  const tex = new THREE.CanvasTexture(canvas);
  tex.colorSpace = THREE.SRGBColorSpace;
  const sprite = new THREE.Sprite(new THREE.SpriteMaterial({ map: tex, transparent: true, depthTest: false }));
  sprite.scale.set(1.3, 0.285, 1);
  return sprite;
}

/* ═══════════════════════════════════════════════════════════
   Construction de la salle
   ═══════════════════════════════════════════════════════════ */

export function buildRoom(THREE, scene) {
  scene.background = new THREE.Color(0x060a09);
  scene.fog = new THREE.Fog(0x060a09, 17, 40);

  const W = 18, D = 12, H = 4.6;
  const disposables = [];

  /* ── Sol + décalques ── */
  const floor = new THREE.Mesh(
    new THREE.BoxGeometry(W, 0.3, D),
    new THREE.MeshStandardMaterial({ map: floorTexture(THREE), roughness: 0.9, metalness: 0.18 }),
  );
  floor.position.y = -0.15;
  floor.receiveShadow = true;
  scene.add(floor);

  const decal = new THREE.Mesh(
    new THREE.PlaneGeometry(4.4, 4.4),
    new THREE.MeshStandardMaterial({ map: logoDecalTexture(THREE), transparent: true, roughness: 0.8, polygonOffset: true, polygonOffsetFactor: -1 }),
  );
  decal.rotation.x = -Math.PI / 2;
  decal.position.set(0, 0.005, 0.4);
  scene.add(decal);

  const hazard = new THREE.Mesh(
    new THREE.PlaneGeometry(5.2, 0.62),
    new THREE.MeshStandardMaterial({ map: hazardTexture(THREE), roughness: 0.85 }),
  );
  hazard.rotation.x = -Math.PI / 2;
  hazard.position.set(-4.4, 0.006, -3.35);
  scene.add(hazard);

  /* ── Murs ── */
  const wallMat = new THREE.MeshStandardMaterial({ map: wallTexture(THREE), roughness: 0.88, metalness: 0.12 });
  const mkWall = (w, h, d, x, y, z) => {
    const wall = new THREE.Mesh(new THREE.BoxGeometry(w, h, d), wallMat);
    wall.position.set(x, y, z);
    wall.receiveShadow = true;
    scene.add(wall);
    return wall;
  };
  mkWall(W, H, 0.3, 0, H / 2, -D / 2 - 0.15);   /* nord */
  mkWall(W, H, 0.3, 0, H / 2, D / 2 + 0.15);    /* sud — derrière la caméra */
  mkWall(0.3, H, D, -W / 2 - 0.15, H / 2, 0);   /* ouest */
  mkWall(0.3, H, D, W / 2 + 0.15, H / 2, 0);    /* est */

  /* ── Hublots étoilés ── */
  const starTex = starfieldTexture(THREE);
  const mkPorthole = (x, y, z, rotY) => {
    const ring = new THREE.Mesh(new THREE.TorusGeometry(0.78, 0.085, 12, 36), new THREE.MeshStandardMaterial({ color: 0x39494a, roughness: 0.4, metalness: 0.85 }));
    ring.position.set(x, y, z); ring.rotation.y = rotY;
    scene.add(ring);
    const glass = new THREE.Mesh(new THREE.CircleGeometry(0.76, 36), new THREE.MeshStandardMaterial({ map: starTex, emissive: 0xffffff, emissiveMap: starTex, emissiveIntensity: 0.85, roughness: 0.2 }));
    glass.position.set(x, y, z); glass.rotation.y = rotY;
    scene.add(glass);
  };
  mkPorthole(0.9, 2.75, -D / 2 + 0.01, 0);
  mkPorthole(-W / 2 + 0.01, 2.6, 3.6, Math.PI / 2);

  /* ── MOTEUR MK-IV (encastré nord-ouest) ── */
  const engineGroup = new THREE.Group();
  engineGroup.position.set(-4.4, 1.62, -D / 2 + 0.42);
  const drum = new THREE.Mesh(new THREE.CylinderGeometry(1.28, 1.28, 2.1, 28, 1, true), new THREE.MeshStandardMaterial({ color: 0x2a3530, roughness: 0.5, metalness: 0.8, side: THREE.DoubleSide }));
  drum.rotation.z = Math.PI / 2;
  drum.rotation.y = Math.PI / 2;
  engineGroup.add(drum);
  const intake = new THREE.Mesh(new THREE.CylinderGeometry(1.28, 0.92, 0.5, 28, 1, true), new THREE.MeshStandardMaterial({ color: 0x39463f, roughness: 0.45, metalness: 0.85, side: THREE.DoubleSide }));
  intake.rotation.z = Math.PI / 2; intake.position.x = 1.28;
  engineGroup.add(intake);
  /* Cœur incandescent */
  const coreMat = new THREE.MeshStandardMaterial({ color: 0x1a0d06, emissive: 0xff7a26, emissiveIntensity: 0.35, roughness: 0.6 });
  const core = new THREE.Mesh(new THREE.CircleGeometry(0.86, 28), coreMat);
  core.position.x = 1.54;
  engineGroup.add(core);
  /* Anneaux de l'admission */
  for (const [x, r] of [[1.1, 1.28], [1.34, 1.13], [1.56, 0.92]]) {
    const ring = new THREE.Mesh(new THREE.TorusGeometry(r, 0.075, 10, 32), new THREE.MeshStandardMaterial({ color: 0x51605a, roughness: 0.35, metalness: 0.9 }));
    ring.position.x = x; ring.rotation.y = Math.PI / 2;
    engineGroup.add(ring);
  }
  /* Aubes de la turbine (tournent quand le moteur tourne) */
  const fan = new THREE.Group();
  fan.position.x = 1.5;
  for (let i = 0; i < 7; i++) {
    const blade = new THREE.Mesh(new THREE.BoxGeometry(0.03, 1.35, 0.34), new THREE.MeshStandardMaterial({ color: 0x222b27, roughness: 0.4, metalness: 0.9 }));
    blade.rotation.x = (i / 7) * Math.PI;
    fan.add(blade);
  }
  engineGroup.add(fan);
  scene.add(engineGroup);
  /* Socle + garde-corps */
  const plinth = new THREE.Mesh(new THREE.BoxGeometry(3.4, 0.5, 1.7), new THREE.MeshStandardMaterial({ color: 0x1d2621, roughness: 0.7, metalness: 0.3 }));
  plinth.position.set(-4.4, 0.25, -D / 2 + 1.15);
  plinth.castShadow = true; plinth.receiveShadow = true;
  scene.add(plinth);
  for (const xOff of [-1.55, 1.55]) {
    const post = new THREE.Mesh(new THREE.CylinderGeometry(0.045, 0.045, 1.0, 8), new THREE.MeshStandardMaterial({ color: 0x3a4a42, metalness: 0.8, roughness: 0.35 }));
    post.position.set(-4.4 + xOff, 0.95, -D / 2 + 1.15);
    scene.add(post);
  }
  const rail = new THREE.Mesh(new THREE.CylinderGeometry(0.05, 0.05, 3.6, 8), new THREE.MeshStandardMaterial({ color: 0x4a5a50, metalness: 0.85, roughness: 0.3 }));
  rail.rotation.z = Math.PI / 2; rail.position.set(-4.4, 1.42, -D / 2 + 1.15);
  scene.add(rail);

  /* ── REFROIDISSEMENT RC-1 (nord, mur) ── */
  const coolerGroup = new THREE.Group();
  coolerGroup.position.set(-1.1, 1.95, -D / 2 + 0.32);
  const coolerBody = new THREE.Mesh(new THREE.BoxGeometry(1.7, 1.15, 0.55), new THREE.MeshStandardMaterial({ color: 0x243029, roughness: 0.55, metalness: 0.6 }));
  coolerGroup.add(coolerBody);
  const coolerGrill = new THREE.Mesh(new THREE.TorusGeometry(0.42, 0.05, 8, 28), new THREE.MeshStandardMaterial({ color: 0x46554c, metalness: 0.85, roughness: 0.35 }));
  coolerGrill.position.z = 0.3;
  coolerGroup.add(coolerGrill);
  const coolerFan = new THREE.Group();
  for (let i = 0; i < 5; i++) {
    const blade = new THREE.Mesh(new THREE.BoxGeometry(0.09, 0.68, 0.03), new THREE.MeshStandardMaterial({ color: 0x141c18, metalness: 0.7, roughness: 0.4 }));
    blade.rotation.z = (i / 5) * Math.PI * 2;
    coolerFan.add(blade);
  }
  coolerFan.position.z = 0.29;
  coolerGroup.add(coolerFan);
  const coolerLight = new THREE.Mesh(new THREE.SphereGeometry(0.035, 8, 8), new THREE.MeshStandardMaterial({ color: 0x38d66b, emissive: 0x38d66b, emissiveIntensity: 0.25 }));
  coolerLight.position.set(0.65, 0.42, 0.3);
  coolerGroup.add(coolerLight);
  scene.add(coolerGroup);

  /* ── Colonne PRESSION (piédestal + jauge inclinée face à la pièce) ── */
  const pressureGroup = new THREE.Group();
  pressureGroup.position.set(-2.35, 0, -2.35);
  const ped = new THREE.Mesh(new THREE.CylinderGeometry(0.3, 0.38, 0.82, 16), new THREE.MeshStandardMaterial({ color: 0x232d28, roughness: 0.55, metalness: 0.55 }));
  ped.position.y = 0.41; ped.castShadow = true;
  pressureGroup.add(ped);
  const panel = new THREE.Group();
  panel.position.set(0, 1.02, 0.12);
  panel.rotation.x = -0.22;
  pressureGroup.add(panel);
  const panelBox = new THREE.Mesh(new THREE.BoxGeometry(0.78, 0.6, 0.08), new THREE.MeshStandardMaterial({ color: 0x1c2521, roughness: 0.5, metalness: 0.6 }));
  panelBox.castShadow = true;
  panel.add(panelBox);
  const gauge = new THREE.Mesh(new THREE.CylinderGeometry(0.2, 0.2, 0.07, 24), new THREE.MeshStandardMaterial({ color: 0x39463f, roughness: 0.35, metalness: 0.85 }));
  gauge.rotation.x = Math.PI / 2; gauge.position.set(0, 0.04, 0.055);
  panel.add(gauge);
  const dial = new THREE.Mesh(new THREE.CircleGeometry(0.165, 24), new THREE.MeshStandardMaterial({ color: 0xe8ecef, roughness: 0.55 }));
  dial.position.set(0, 0.04, 0.092);
  panel.add(dial);
  const tickMat = new THREE.MeshBasicMaterial({ color: 0x2a2f2c });
  for (let i = 0; i <= 6; i++) {
    const tick = new THREE.Mesh(new THREE.BoxGeometry(0.012, 0.035, 0.002), tickMat);
    const angle = 2.25 - (i / 6) * 4.5;  /* arc utile : -128° … +128° */
    tick.position.set(Math.sin(angle) * 0.135, 0.04 + Math.cos(angle) * 0.135, 0.094);
    panel.add(tick);
  }
  const needlePivot = new THREE.Group();
  needlePivot.position.set(0, 0.04, 0.096);
  const needle = new THREE.Mesh(new THREE.BoxGeometry(0.016, 0.135, 0.004), new THREE.MeshStandardMaterial({ color: 0xd6403c }));
  needle.position.y = 0.062;
  needlePivot.add(needle);
  panel.add(needlePivot);
  const needleHub = new THREE.Mesh(new THREE.CircleGeometry(0.02, 10), new THREE.MeshStandardMaterial({ color: 0x222222 }));
  needleHub.position.set(0, 0.04, 0.098);
  panel.add(needleHub);
  scene.add(pressureGroup);

  /* ── RÉACTEUR HX-1 (coin arrière-droit) ── */
  const reactorGroup = new THREE.Group();
  reactorGroup.position.set(6.35, 0, -4.35);
  const cradleA = new THREE.Mesh(new THREE.BoxGeometry(0.5, 1.5, 1.9), new THREE.MeshStandardMaterial({ color: 0x232d28, roughness: 0.6, metalness: 0.5 }));
  cradleA.position.set(-0.95, 0.75, 0); cradleA.rotation.z = 0.22;
  const cradleB = cradleA.clone(); cradleB.position.x = 0.95; cradleB.rotation.z = -0.22;
  reactorGroup.add(cradleA, cradleB);
  const reactorMat = new THREE.MeshStandardMaterial({ color: 0x101714, emissive: 0x2bd96f, emissiveIntensity: 0.12, roughness: 0.35, metalness: 0.3 });
  const reactorCore = new THREE.Mesh(new THREE.SphereGeometry(0.78, 22, 18), reactorMat);
  reactorCore.position.y = 1.62;
  reactorCore.castShadow = true;
  reactorGroup.add(reactorCore);
  /* Anneaux de confinement */
  for (const y of [1.25, 1.62, 2.0]) {
    const ring = new THREE.Mesh(new THREE.TorusGeometry(0.83, 0.05, 8, 26), new THREE.MeshStandardMaterial({ color: 0x3c4a43, metalness: 0.85, roughness: 0.35 }));
    ring.rotation.x = Math.PI / 2; ring.position.y = y;
    reactorGroup.add(ring);
  }
  scene.add(reactorGroup);

  /* ── GÉNÉRATEUR GN-2 (nord-est) ── */
  const generatorGroup = new THREE.Group();
  generatorGroup.position.set(2.6, 0, -D / 2 + 0.55);
  const genBody = new THREE.Mesh(new THREE.BoxGeometry(1.6, 1.7, 0.95), new THREE.MeshStandardMaterial({ color: 0x27332c, roughness: 0.5, metalness: 0.65 }));
  genBody.position.y = 0.85; genBody.castShadow = true;
  generatorGroup.add(genBody);
  const genVent = new THREE.Mesh(new THREE.BoxGeometry(1.1, 0.5, 0.06), new THREE.MeshStandardMaterial({ color: 0x111815, roughness: 0.7 }));
  genVent.position.set(0, 1.15, 0.49);
  generatorGroup.add(genVent);
  for (let i = 0; i < 5; i++) {
    const slat = new THREE.Mesh(new THREE.BoxGeometry(0.95, 0.05, 0.02), new THREE.MeshStandardMaterial({ color: 0x39463f, metalness: 0.8, roughness: 0.4 }));
    slat.position.set(0, 0.98 + i * 0.09, 0.53);
    generatorGroup.add(slat);
  }
  const genLamp = new THREE.Mesh(new THREE.SphereGeometry(0.05, 8, 8), new THREE.MeshStandardMaterial({ color: 0x38d66b, emissive: 0x38d66b, emissiveIntensity: 0.3 }));
  genLamp.position.set(-0.55, 1.55, 0.49);
  generatorGroup.add(genLamp);
  scene.add(generatorGroup);

  /* ── SAS (mur ouest) ── */
  const airlockGroup = new THREE.Group();
  airlockGroup.position.set(-W / 2 + 0.02, 0, 1.15);
  const airlockFrame = new THREE.Mesh(new THREE.BoxGeometry(0.32, 2.6, 2.15), new THREE.MeshStandardMaterial({ color: 0x2c3833, roughness: 0.45, metalness: 0.7 }));
  airlockFrame.position.y = 1.3;
  airlockGroup.add(airlockFrame);
  const mkDoor = (side) => {
    const door = new THREE.Mesh(new THREE.BoxGeometry(0.14, 2.15, 0.98), new THREE.MeshStandardMaterial({ color: 0x3d4c44, roughness: 0.4, metalness: 0.85 }));
    door.position.set(0.17, 1.24, side * 0.5);
    door.castShadow = true;
    airlockGroup.add(door);
    return door;
  };
  const doorA = mkDoor(1);
  const doorB = mkDoor(-1);
  const airlockLamp = new THREE.Mesh(new THREE.BoxGeometry(0.06, 0.09, 0.5), new THREE.MeshStandardMaterial({ color: 0x38d66b, emissive: 0x38d66b, emissiveIntensity: 1.4 }));
  airlockLamp.position.set(0.2, 2.72, 0);
  airlockGroup.add(airlockLamp);
  scene.add(airlockGroup);

  /* ── Console COQUE (mur ouest) ── */
  const hullScreenTex = staticScreen(THREE, { title: 'COQUE · INTÉGRITÉ', big: '98.4 %', small: ['SECTEURS 12/12 NOMINAUX', 'DERNIER SCAN : J-2'] });
  const hullGroup = mkConsole(THREE, scene, { x: -W / 2 + 0.52, z: -2.6, rotY: Math.PI / 2, screenTex: hullScreenTex });

  /* ── Station Survie O₂ (mur est) ── */
  const o2ScreenTex = staticScreen(THREE, { title: 'SURVIE · O₂', big: '20.9 %', small: ['CO₂ 0.4 % · NOMINAL', 'FILTRES : 82 %'] }, '#6fd3ff');
  const o2Group = new THREE.Group();
  o2Group.position.set(W / 2 - 0.35, 0, -0.8);
  const o2Body = new THREE.Mesh(new THREE.BoxGeometry(0.75, 1.9, 1.15), new THREE.MeshStandardMaterial({ color: 0x243230, roughness: 0.5, metalness: 0.6 }));
  o2Body.position.y = 0.95; o2Body.castShadow = true;
  o2Group.add(o2Body);
  const o2FanRing = new THREE.Mesh(new THREE.TorusGeometry(0.24, 0.045, 8, 22), new THREE.MeshStandardMaterial({ color: 0x46605c, metalness: 0.8, roughness: 0.35 }));
  o2FanRing.rotation.y = Math.PI / 2; o2FanRing.position.set(-0.39, 1.15, 0);
  o2Group.add(o2FanRing);
  const o2Screen = new THREE.Mesh(new THREE.PlaneGeometry(0.5, 0.34), new THREE.MeshStandardMaterial({ map: o2ScreenTex, emissive: 0xffffff, emissiveMap: o2ScreenTex, emissiveIntensity: 0.9 }));
  o2Screen.rotation.y = -Math.PI / 2; o2Screen.position.set(-0.395, 1.72, 0);
  o2Group.add(o2Screen);
  scene.add(o2Group);

  /* ── Baie TENSION (avant droite) ── */
  const voltScreenTex = staticScreen(THREE, { title: 'BUS ÉLECTRIQUE', big: '27.4 V', small: ['CHARGE 62 % · BT-9', 'ONDULATION 0.2 V'] }, '#ffd76a');
  const voltGroup = new THREE.Group();
  voltGroup.position.set(5.25, 0, 4.35);
  voltGroup.rotation.y = Math.PI + 0.42;
  const voltBody = new THREE.Mesh(new THREE.BoxGeometry(1.35, 1.65, 0.72), new THREE.MeshStandardMaterial({ color: 0x2c2a1e, roughness: 0.55, metalness: 0.6 }));
  voltBody.position.y = 0.83; voltBody.castShadow = true;
  voltGroup.add(voltBody);
  const voltScreen = new THREE.Mesh(new THREE.PlaneGeometry(0.92, 0.55), new THREE.MeshStandardMaterial({ map: voltScreenTex, emissive: 0xffffff, emissiveMap: voltScreenTex, emissiveIntensity: 0.95 }));
  voltScreen.position.set(0, 1.05, 0.375);
  voltGroup.add(voltScreen);
  scene.add(voltGroup);

  /* ── Citerne CARBURANT (avant centre) ── */
  const fuelGroup = new THREE.Group();
  fuelGroup.position.set(0.45, 0, 4.35);
  fuelGroup.rotation.y = Math.PI;
  const tankBody = new THREE.Mesh(new THREE.CylinderGeometry(0.62, 0.62, 2.35, 20), new THREE.MeshStandardMaterial({ color: 0x32382c, roughness: 0.42, metalness: 0.75 }));
  tankBody.rotation.z = Math.PI / 2; tankBody.position.y = 0.92; tankBody.castShadow = true;
  fuelGroup.add(tankBody);
  for (const x of [-1.1, 1.1]) {
    const cap = new THREE.Mesh(new THREE.SphereGeometry(0.62, 18, 12, 0, Math.PI * 2, 0, Math.PI / 2), new THREE.MeshStandardMaterial({ color: 0x3d4433, roughness: 0.45, metalness: 0.75 }));
    cap.rotation.z = x < 0 ? Math.PI / 2 : -Math.PI / 2; cap.position.set(x, 0.92, 0);
    fuelGroup.add(cap);
  }
  const fuelStripe = new THREE.Mesh(new THREE.CylinderGeometry(0.63, 0.63, 0.16, 20, 1, true), new THREE.MeshStandardMaterial({ color: 0xc9a63d, roughness: 0.5, metalness: 0.4 }));
  fuelStripe.rotation.z = Math.PI / 2; fuelStripe.position.y = 0.92;
  fuelGroup.add(fuelStripe);
  scene.add(fuelGroup);

  /* ── Console TEMPÉRATURE (avant gauche) — écran vivant ── */
  const tempScreen = makeTelemetryScreen(THREE, { title: 'SONDE CT-7 · TEMP', unit: '°C', color: '#ff9c5b', max: 800 });
  const tempGroup = mkConsole(THREE, scene, { x: -5.35, z: 3.1, rotY: Math.PI - 0.5, screenTex: tempScreen.texture, screenW: 0.78, screenH: 0.5 });

  /* ── Mât ANTENNE (centre-droite, champ libre) ── */
  const antennaGroup = new THREE.Group();
  antennaGroup.position.set(3.55, 0, 2.15);
  const antennaBase = new THREE.Mesh(new THREE.CylinderGeometry(0.3, 0.4, 0.34, 14), new THREE.MeshStandardMaterial({ color: 0x28322d, roughness: 0.5, metalness: 0.6 }));
  antennaBase.position.y = 0.17;
  antennaGroup.add(antennaBase);
  const mast = new THREE.Mesh(new THREE.CylinderGeometry(0.055, 0.085, 2.3, 10), new THREE.MeshStandardMaterial({ color: 0x46554c, roughness: 0.4, metalness: 0.85 }));
  mast.position.y = 1.4;
  antennaGroup.add(mast);
  const dish = new THREE.Mesh(new THREE.ConeGeometry(0.42, 0.3, 18, 1, true), new THREE.MeshStandardMaterial({ color: 0x596a5e, roughness: 0.35, metalness: 0.9, side: THREE.DoubleSide }));
  dish.position.y = 2.62; dish.rotation.x = Math.PI / 3.4;
  antennaGroup.add(dish);
  const antennaTipMat = new THREE.MeshStandardMaterial({ color: 0x38d66b, emissive: 0x38d66b, emissiveIntensity: 2.0 });
  const antennaTip = new THREE.Mesh(new THREE.SphereGeometry(0.06, 10, 10), antennaTipMat);
  antennaTip.position.y = 2.78;
  antennaGroup.add(antennaTip);
  scene.add(antennaGroup);

  /* ── Dôme RADAR (plafond, capteur motion) ── */
  const radarGroup = new THREE.Group();
  radarGroup.position.set(0, H - 0.28, 0.35);
  const radarDome = new THREE.Mesh(new THREE.SphereGeometry(0.42, 16, 10, 0, Math.PI * 2, 0, Math.PI / 2), new THREE.MeshStandardMaterial({ color: 0x2c3833, roughness: 0.45, metalness: 0.6 }));
  radarGroup.add(radarDome);
  const radarSweep = new THREE.Mesh(new THREE.BoxGeometry(0.035, 0.015, 0.4), new THREE.MeshStandardMaterial({ color: 0x38d66b, emissive: 0x38d66b, emissiveIntensity: 2.4 }));
  radarSweep.position.y = -0.03; radarSweep.geometry.translate(0, 0, 0.19);
  radarGroup.add(radarSweep);
  scene.add(radarGroup);

  /* ── Balise d'ALARME (plafond centre) ── */
  const beaconGroup = new THREE.Group();
  beaconGroup.position.set(0, H - 0.08, -0.6);
  const beaconBase = new THREE.Mesh(new THREE.CylinderGeometry(0.16, 0.2, 0.1, 14), new THREE.MeshStandardMaterial({ color: 0x33241f, roughness: 0.6 }));
  beaconGroup.add(beaconBase);
  const beaconMat = new THREE.MeshStandardMaterial({ color: 0xf04444, emissive: 0xf04444, emissiveIntensity: 0.15, roughness: 0.3, transparent: true, opacity: 0.96 });
  const beacon = new THREE.Mesh(new THREE.SphereGeometry(0.13, 12, 10), beaconMat);
  beacon.position.y = -0.14;
  beaconGroup.add(beacon);
  scene.add(beaconGroup);

  /* ── Rubans lumineux plafond ── */
  const stripMat = new THREE.MeshStandardMaterial({ color: 0x111815, emissive: 0xcff5de, emissiveIntensity: 0.7 });
  const strips = [];
  for (const z of [-1.9, 1.9]) {
    const strip = new THREE.Mesh(new THREE.BoxGeometry(7.4, 0.06, 0.42), stripMat.clone());
    strip.position.set(0, H - 0.04, z);
    scene.add(strip); strips.push(strip);
  }

  /* ── Dôme de BOUCLIER (invisible par défaut) ── */
  const shieldMat = new THREE.MeshBasicMaterial({ color: 0x38d66b, transparent: true, opacity: 0, side: THREE.BackSide, blending: THREE.AdditiveBlending, depthWrite: false });
  const shield = new THREE.Mesh(new THREE.SphereGeometry(5.6, 26, 14, 0, Math.PI * 2, 0, Math.PI / 2), shieldMat);
  shield.scale.set(1, 0.52, 1);
  shield.position.y = -0.08;
  scene.add(shield);
  const shieldWireMat = new THREE.MeshBasicMaterial({ color: 0x38d66b, wireframe: true, transparent: true, opacity: 0, blending: THREE.AdditiveBlending, depthWrite: false });
  const shieldWire = new THREE.Mesh(new THREE.SphereGeometry(5.52, 10, 5, 0, Math.PI * 2, 0, Math.PI / 2.15), shieldWireMat);
  shieldWire.scale.set(1, 0.52, 1);
  shieldWire.position.y = -0.08;
  scene.add(shieldWire);

  /* ── Caisses de soute ── */
  const crateMat = new THREE.MeshStandardMaterial({ color: 0x27312b, roughness: 0.75, metalness: 0.25 });
  const crateEdge = new THREE.MeshStandardMaterial({ color: 0x38d66b, emissive: 0x1a4a2c, emissiveIntensity: 0.7, roughness: 0.5 });
  const mkCrate = (x, z, s, rot = 0) => {
    const crate = new THREE.Mesh(new THREE.BoxGeometry(s, s * 0.82, s * 0.9), crateMat);
    crate.position.set(x, s * 0.41, z); crate.rotation.y = rot; crate.castShadow = true; crate.receiveShadow = true;
    scene.add(crate);
    const band = new THREE.Mesh(new THREE.BoxGeometry(s * 1.02, s * 0.09, s * 0.92), crateEdge);
    band.position.set(x, s * 0.62, z); band.rotation.y = rot;
    scene.add(band);
  };
  mkCrate(-7.6, -4.6, 1.05); mkCrate(-6.6, -5.05, 0.72, 0.4);
  mkCrate(7.7, 3.7, 0.95, -0.3); mkCrate(7.35, 2.35, 0.68, 0.9); mkCrate(-7.9, 4.5, 0.85, 0.2);

  /* ── Tuyauterie murale ── */
  const pipeMat = new THREE.MeshStandardMaterial({ color: 0x33403a, roughness: 0.45, metalness: 0.8 });
  const pipe1 = new THREE.Mesh(new THREE.CylinderGeometry(0.09, 0.09, W - 1, 10), pipeMat);
  pipe1.rotation.z = Math.PI / 2; pipe1.position.set(0, 3.35, -D / 2 + 0.22);
  scene.add(pipe1);
  const pipe2 = new THREE.Mesh(new THREE.CylinderGeometry(0.06, 0.06, D - 2, 10), pipeMat);
  pipe2.rotation.x = Math.PI / 2; pipe2.position.set(-D * 0 + W / 2 - 0.22, 2.6, 0);
  scene.add(pipe2);

  /* ── Étiquettes nominatives ── */
  const labelDefs = [
    ['MOTEUR MK-IV', -4.4, 3.35, -D / 2 + 0.6],
    ['REFROIDISSEMENT RC-1', -1.1, 2.85, -D / 2 + 0.33],
    ['RÉACTEUR HX-1', 6.35, 3.25, -4.35],
    ['GÉNÉRATEUR GN-2', 2.6, 2.35, -D / 2 + 0.55],
    ['SAS · SOUTE', -W / 2 + 0.62, 3.15, 1.15],
    ['SURVIE · O₂', W / 2 - 0.72, 2.35, -0.8],
    ['BUS ÉLECTRIQUE', 5.25, 2.15, 4.35],
    ['CARBURANT', 0.45, 1.95, 4.35],
    ['SONDE CT-7', -5.35, 1.75, 3.1],
    ['MÂT ANTENNE', 3.55, 3.15, 2.15],
  ];
  for (const [text, x, y, z] of labelDefs) {
    const label = makeLabel(THREE, text);
    label.position.set(x, y, z);
    scene.add(label);
  }

  /* ── Lumière & ambiance ── */
  const hemi = new THREE.HemisphereLight(0xbfd8cf, 0x1a1410, 0.75);
  scene.add(hemi);
  const key = new THREE.DirectionalLight(0xfff4e0, 1.65);
  key.position.set(5.5, 8.5, 6.5);
  key.castShadow = true;
  key.shadow.mapSize.set(1024, 1024);
  key.shadow.camera.left = -11; key.shadow.camera.right = 11;
  key.shadow.camera.top = 8; key.shadow.camera.bottom = -8;
  key.shadow.bias = -0.0006;
  scene.add(key);
  const engineLight = new THREE.PointLight(0xff8a3d, 0.5, 12, 1.6);
  engineLight.position.set(-4.2, 1.7, -3.2);
  scene.add(engineLight);
  const reactorLight = new THREE.PointLight(0x3dff88, 0.6, 10, 1.6);
  reactorLight.position.set(6.35, 1.8, -4.3);
  scene.add(reactorLight);
  const alarmLight = new THREE.PointLight(0xf04444, 0, 26, 1.4);
  alarmLight.position.set(0, H - 0.4, -0.4);
  scene.add(alarmLight);
  const consoleLight = new THREE.PointLight(0x38d66b, 0.35, 9, 1.8);
  consoleLight.position.set(0, 1.1, 0.4);
  scene.add(consoleLight);

  /* ── Stations de lecture (où LUTIN va lire/ manipuler) ── */
  const stations = {
    temp:     { x: -5.35, z: 1.55, face: 0,           label: 'sonde de température' },
    pressure: { x: -2.35, z: -1.15, face: Math.PI,    label: 'colonne de pression' },
    fuel:     { x: 0.45,  z: 2.55, face: 0,           label: 'citerne carburant' },
    hull:     { x: -6.45, z: -2.6, face: -Math.PI / 2, label: 'console coque' },
    o2:       { x: 6.45,  z: -0.8, face: Math.PI / 2, label: 'station survie O₂' },
    voltage:  { x: 5.25,  z: 2.5,  face: 0,           label: 'baie électrique' },
    motion:   { x: 0,     z: 0.45, face: Math.PI,     label: 'dôme radar', lookUp: true },
    engine:   { x: -4.4,  z: -2.15, face: Math.PI,    label: 'moteur MK-IV' },
    cooler:   { x: -1.1,  z: -3.6, face: Math.PI,     label: 'refroidissement RC-1' },
    reactor:  { x: 5.0,   z: -3.1, face: 2.32,        label: 'réacteur HX-1' },
    generator:{ x: 2.6,   z: -3.55, face: Math.PI,    label: 'générateur GN-2' },
    airlock:  { x: -6.35, z: 1.15, face: -Math.PI / 2, label: 'sas de soute' },
    shields:  { x: 3.55,  z: 3.5,  face: Math.PI,     label: 'déflecteurs · mât antenne' },
    alarm:    { x: 0,     z: 0.5,  face: Math.PI,     label: 'balise d’alarme', lookUp: true },
    lights:   { x: 0,     z: 1.35, face: Math.PI,     label: 'éclairage du pont', lookUp: true },
  };


  /* ── État vivant (cibles lissées par update) ── */
  const live = {
    engine: 0, cooler: 0, reactor: 0, generator: 0, shields: 0, lights: 1, airlock: 0, alarm: 0, radar: 0,
  };
  const target = { ...live };
  const setMachine = (name, on) => { if (name in target) target[name] = on ? 1 : 0; };
  const setEngineLevel = (v) => { target.engine = v; };

  const steamSprites = [];
  const steamTex = makeSteamTexture(THREE);

  /* ── Mise à jour par frame ── */
  function update(dt, t) {
    /* Lissage des niveaux machine */
    for (const key of Object.keys(live)) live[key] += (target[key] - live[key]) * Math.min(1, dt * 3.2);

    /* Moteur : turbine + cœur + lumière + tremblement */
    fan.rotation.x += dt * (0.4 + live.engine * 9.5);
    coreMat.emissiveIntensity = 0.28 + live.engine * 1.75;
    engineLight.intensity = 0.35 + live.engine * 2.6;
    engineGroup.position.x = -4.4 + (live.engine > 0.25 ? Math.sin(t * 47) * 0.012 * live.engine : 0);
    engineGroup.position.y = 1.62 + (live.engine > 0.25 ? Math.sin(t * 39) * 0.008 * live.engine : 0);

    /* Refroidissement */
    coolerFan.rotation.z += dt * (0.3 + live.cooler * 13);
    coolerLight.material.emissiveIntensity = 0.25 + live.cooler * 2.0;

    /* Réacteur : pulsation lente */
    reactorMat.emissiveIntensity = 0.12 + live.reactor * (1.15 + Math.sin(t * 2.2) * 0.45);
    reactorLight.intensity = 0.25 + live.reactor * (1.35 + Math.sin(t * 2.2) * 0.5);

    /* Générateur : étincelles périodiques */
    genLamp.material.emissiveIntensity = 0.3 + live.generator * (1.6 + Math.sin(t * 9) * 0.5 + Math.random() * 0.4);
    if (live.generator > 0.5 && Math.random() < dt * 2.6) spawnSparks();

    /* Bouclier : dôme translucide pulsant */
    shieldMat.opacity = live.shields * (0.034 + Math.sin(t * 1.5) * 0.01);
    shieldWireMat.opacity = live.shields * (0.035 + Math.sin(t * 1.5 + 1) * 0.009);

    /* Éclairage du pont */
    const lightLevel = 0.1 + live.lights * 0.72;
    for (const strip of strips) strip.material.emissiveIntensity = lightLevel;
    hemi.intensity = 0.42 + live.lights * 0.62;
    consoleLight.intensity = 0.18 + live.lights * 0.25;

    /* Sas : ouverture / fermeture animée */
    const doorOffset = 0.5 - live.airlock * 0.46;   /* 1 = fermé */
    doorA.position.z = doorOffset; doorB.position.z = -doorOffset;
    airlockLamp.material.emissiveIntensity = live.airlock > 0.5 ? 0.7 : 1.6;
    airlockLamp.material.emissive = new THREE.Color(live.airlock > 0.5 ? 0xf2b13c : 0x38d66b);

    /* Alarme : balise tournante + lumière rouge */
    beaconGroup.rotation.y = live.alarm > 0.03 ? t * 3.6 : 0;
    beaconMat.emissiveIntensity = 0.15 + live.alarm * (1.9 + Math.sin(t * 6.2) * 1.5);
    alarmLight.intensity = live.alarm * (1.5 + Math.sin(t * 6.2) * 1.3);

    /* Radar */
    radarGroup.rotation.y += dt * (0.5 + live.radar * 2.5);
    live.radar = Math.max(0, live.radar - dt * 0.6);

    /* Vapeur du moteur */
    if (live.engine > 0.35 && Math.random() < dt * 2.2) spawnSteam();
    for (const puff of [...steamSprites]) {
      puff.life -= dt;
      puff.sprite.position.y += dt * 0.55;
      puff.sprite.position.x += dt * 0.28;
      const k = Math.max(0, puff.life / puff.maxLife);
      puff.sprite.material.opacity = k * 0.42;
      puff.sprite.scale.setScalar(0.55 + (1 - k) * 1.35);
      if (puff.life <= 0) { scene.remove(puff.sprite); puff.sprite.material.dispose(); steamSprites.splice(steamSprites.indexOf(puff), 1); }
    }

    /* Écran température : balayage permanent */
    tempScreenTick += dt;
    if (tempScreenTick > 0.22) { tempScreenTick = 0; tempScreen.draw(lastTemp); }
  }

  let tempScreenTick = 0;
  let lastTemp = null;

  function setTempValue(v) { lastTemp = v; }
  function setPressureValue(v) {
    const clamped = Math.max(0.6, Math.min(1.6, v));
    needlePivot.rotation.z = 1.15 - ((clamped - 0.6) / 1.0) * 2.3;
  }
  function radarPulse() { live.radar = 1; }

  /* ── Étincelles du générateur ── */
  const sparks = [];
  function spawnSparks() {
    const origin = new THREE.Vector3(2.6, 1.62, -D / 2 + 1.12);
    for (let i = 0; i < 3; i++) {
      const spark = new THREE.Mesh(
        new THREE.SphereGeometry(0.022, 6, 6),
        new THREE.MeshBasicMaterial({ color: 0xffd76a }),
      );
      spark.position.copy(origin);
      scene.add(spark);
      sparks.push({ mesh: spark, vx: (Math.random() - 0.5) * 1.6, vy: 1.1 + Math.random() * 1.1, vz: Math.random() * 1.7 + 0.4, life: 0.65 });
    }
  }
  function updateSparks(dt) {
    for (const s of [...sparks]) {
      s.vy -= 5.2 * dt;
      s.mesh.position.x += s.vx * dt;
      s.mesh.position.y += s.vy * dt;
      s.mesh.position.z += s.vz * dt;
      s.life -= dt;
      if (s.life <= 0 || s.mesh.position.y < 0.02) {
        scene.remove(s.mesh); s.mesh.material.dispose(); sparks.splice(sparks.indexOf(s), 1);
      }
    }
  }

  function spawnSteam() {
    const sprite = new THREE.Sprite(new THREE.SpriteMaterial({ map: steamTex, transparent: true, opacity: 0.4, depthWrite: false }));
    sprite.position.set(-2.75 + (Math.random() - 0.5) * 0.3, 2.9 + Math.random() * 0.3, -D / 2 + 0.35);
    sprite.scale.setScalar(0.55);
    scene.add(sprite);
    steamSprites.push({ sprite, life: 1.6, maxLife: 1.6 });
  }

  function setMachineTarget(name, on) {
    if (name === 'engine') setEngineLevel(on ? 1 : 0);
    else setMachine(name, on);
  }
  function resetMachines() {
    for (const key of Object.keys(target)) target[key] = key === 'lights' ? 1 : 0;
    for (const key of Object.keys(live)) live[key] = key === 'lights' ? 1 : 0;
    lastTemp = null;
  }

  return {
    stations,
    lutinSpawn: { x: 0, z: 1.35 },
    update: (dt, t) => { update(dt, t); updateSparks(dt); },
    setMachineTarget,
    resetMachines,
    setTempValue,
    setPressureValue,
    radarPulse,
    getLive: () => ({ ...live }),
    getTarget: () => ({ ...target }),
    disposables,
  };
}

/* ── Console générique (pied + écran incliné) ── */
function mkConsole(THREE, scene, { x, z, rotY = 0, screenTex = null, screenW = 0.72, screenH = 0.46 }) {
  const group = new THREE.Group();
  group.position.set(x, 0, z);
  group.rotation.y = rotY;
  const pedestal = new THREE.Mesh(new THREE.CylinderGeometry(0.16, 0.22, 0.78, 12), new THREE.MeshStandardMaterial({ color: 0x222c27, roughness: 0.5, metalness: 0.6 }));
  pedestal.position.y = 0.39; pedestal.castShadow = true;
  group.add(pedestal);
  const deck = new THREE.Group();
  deck.position.y = 0.86;
  deck.rotation.x = -0.38;
  const bodyC = new THREE.Mesh(new THREE.BoxGeometry(0.94, 0.6, 0.1), new THREE.MeshStandardMaterial({ color: 0x2b3530, roughness: 0.45, metalness: 0.65 }));
  bodyC.castShadow = true;
  deck.add(bodyC);
  if (screenTex) {
    const screen = new THREE.Mesh(new THREE.PlaneGeometry(screenW, screenH), new THREE.MeshStandardMaterial({ map: screenTex, emissive: 0xffffff, emissiveMap: screenTex, emissiveIntensity: 0.95 }));
    screen.position.z = 0.056;
    deck.add(screen);
  }
  const trim = new THREE.Mesh(new THREE.BoxGeometry(0.98, 0.035, 0.12), new THREE.MeshStandardMaterial({ color: 0x38d66b, emissive: 0x1a4a2c, emissiveIntensity: 0.9 }));
  trim.position.y = -0.3;
  deck.add(trim);
  group.add(deck);
  scene.add(group);
  return group;
}

function makeSteamTexture(THREE) {
  const canvas = makeCanvas(64, 64, (ctx, w, h) => {
    const grad = ctx.createRadialGradient(32, 32, 2, 32, 32, 30);
    grad.addColorStop(0, 'rgba(235,240,238,0.9)');
    grad.addColorStop(1, 'rgba(235,240,238,0)');
    ctx.fillStyle = grad; ctx.fillRect(0, 0, w, h);
  });
  const tex = new THREE.CanvasTexture(canvas);
  tex.colorSpace = THREE.SRGBColorSpace;
  return tex;
}
