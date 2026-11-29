/* ═══════════════════════════════════════════════════════════
   lutin.js — LUTIN-9, la mascotte exécutante (type « lutin Scratch »)
   ───────────────────────────────────────────────────────────
   Petit humanoïde procédural (primitives three.js uniquement),
   animé par une machine à états : idle / walk / read / wave /
   crouch / panic / point. Aucune texture externe.
   ═══════════════════════════════════════════════════════════ */

export class Lutin9 {
  /** @param {typeof import('../vendor/three.module.min.js')} THREE */
  constructor(THREE) {
    this.THREE = THREE;
    this.group = new THREE.Group();
    this.group.name = 'lutin9';

    /* ── Matériaux ── */
    const suit = new THREE.MeshStandardMaterial({ color: 0xdfe8e2, roughness: 0.55, metalness: 0.08 });
    const suitShade = new THREE.MeshStandardMaterial({ color: 0xb9c6bd, roughness: 0.6, metalness: 0.1 });
    const accent = new THREE.MeshStandardMaterial({ color: 0x38d66b, roughness: 0.4, metalness: 0.2, emissive: 0x123f24, emissiveIntensity: 0.9 });
    const dark = new THREE.MeshStandardMaterial({ color: 0x141c19, roughness: 0.35, metalness: 0.65 });
    const visor = new THREE.MeshStandardMaterial({ color: 0x0b1418, roughness: 0.08, metalness: 0.9, emissive: 0x1d3a34, emissiveIntensity: 0.7 });

    /* ── Hanches (pivot locomoteur) ── */
    this.hips = new THREE.Group();
    this.hips.position.y = 0.46;
    this.group.add(this.hips);

    /* ── Torse ── */
    this.torso = new THREE.Group();
    this.hips.add(this.torso);
    const chest = new THREE.Mesh(new THREE.CapsuleGeometry(0.155, 0.24, 6, 14), suit);
    chest.position.y = 0.17;
    chest.castShadow = true;
    this.torso.add(chest);
    /* Bandeau poitrine : identification + lampe */
    const stripe = new THREE.Mesh(new THREE.BoxGeometry(0.2, 0.045, 0.02), accent);
    stripe.position.set(0, 0.24, 0.142);
    this.torso.add(stripe);
    const chestLamp = new THREE.Mesh(new THREE.SphereGeometry(0.026, 10, 10), new THREE.MeshStandardMaterial({ color: 0x38d66b, emissive: 0x38d66b, emissiveIntensity: 2.2 }));
    chestLamp.position.set(0, 0.13, 0.152);
    this.torso.add(chestLamp);
    this.chestLamp = chestLamp;

    /* ── Sac à dos (réservoirs + lampe) ── */
    const pack = new THREE.Mesh(new THREE.BoxGeometry(0.2, 0.26, 0.12), suitShade);
    pack.position.set(0, 0.18, -0.185);
    pack.castShadow = true;
    this.torso.add(pack);
    for (const side of [-1, 1]) {
      const tank = new THREE.Mesh(new THREE.CylinderGeometry(0.042, 0.042, 0.2, 10), suit);
      tank.position.set(side * 0.055, 0.18, -0.265);
      this.torso.add(tank);
      const cap = new THREE.Mesh(new THREE.CylinderGeometry(0.046, 0.046, 0.02, 10), accent);
      cap.position.set(side * 0.055, 0.29, -0.265);
      this.torso.add(cap);
    }

    /* ── Tête / casque ── */
    this.head = new THREE.Group();
    this.head.position.y = 0.435;
    this.torso.add(this.head);
    const helmet = new THREE.Mesh(new THREE.SphereGeometry(0.155, 20, 16), suit);
    helmet.castShadow = true;
    this.head.add(helmet);
    const visorMesh = new THREE.Mesh(new THREE.SphereGeometry(0.132, 18, 12, -Math.PI * 0.42, Math.PI * 0.84, Math.PI * 0.28, Math.PI * 0.42), visor);
    visorMesh.position.set(0, 0.012, 0.028);
    this.head.add(visorMesh);
    const antenna = new THREE.Mesh(new THREE.CylinderGeometry(0.008, 0.008, 0.09, 6), dark);
    antenna.position.set(0.07, 0.185, -0.02);
    this.head.add(antenna);
    this.antennaTip = new THREE.Mesh(new THREE.SphereGeometry(0.017, 8, 8), new THREE.MeshStandardMaterial({ color: 0x38d66b, emissive: 0x38d66b, emissiveIntensity: 2.6 }));
    this.antennaTip.position.set(0.07, 0.235, -0.02);
    this.head.add(this.antennaTip);

    /* ── Bras (pivots épaule) ── */
    const buildArm = (side) => {
      const pivot = new THREE.Group();
      pivot.position.set(side * 0.2, 0.3, 0);
      const upper = new THREE.Mesh(new THREE.CapsuleGeometry(0.045, 0.14, 4, 10), suit);
      upper.position.y = -0.1;
      upper.castShadow = true;
      pivot.add(upper);
      const glove = new THREE.Mesh(new THREE.SphereGeometry(0.052, 10, 10), accent);
      glove.position.y = -0.215;
      pivot.add(glove);
      this.torso.add(pivot);
      return pivot;
    };
    this.shoulderL = buildArm(-1);
    this.shoulderR = buildArm(1);

    /* ── Jambes (pivots hanche) ── */
    const buildLeg = (side) => {
      const pivot = new THREE.Group();
      pivot.position.set(side * 0.095, 0.02, 0);
      const thigh = new THREE.Mesh(new THREE.CapsuleGeometry(0.055, 0.13, 4, 10), suitShade);
      thigh.position.y = -0.1;
      thigh.castShadow = true;
      pivot.add(thigh);
      const boot = new THREE.Mesh(new THREE.BoxGeometry(0.095, 0.07, 0.15), dark);
      boot.position.set(0, -0.225, 0.02);
      pivot.add(boot);
      this.hips.add(pivot);
      return pivot;
    };
    this.hipL = buildLeg(-1);
    this.hipR = buildLeg(1);

    /* ── État d'animation ── */
    this.pose = 'idle';        // idle | walk | read | wave | crouch | panic | point
    this.phase = 0;            // phase de marche
    this.time = 0;
    this.panicEnergy = 0;
    this.group.traverse((node) => { if (node.isMesh) node.castShadow = true; });
  }

  /** Change la pose (les poses tenues sont conservées jusqu'au prochain appel). */
  setPose(name) { this.pose = name; }

  get position() { return this.group.position; }

  /** Oriente le personnage vers une cible (lissé). */
  faceTowards(x, z, dt, speed = 10) {
    const dx = x - this.group.position.x;
    const dz = z - this.group.position.z;
    if (Math.abs(dx) + Math.abs(dz) < 0.001) return;
    const target = Math.atan2(dx, dz);
    let delta = target - this.group.rotation.y;
    while (delta > Math.PI) delta -= Math.PI * 2;
    while (delta < -Math.PI) delta += Math.PI * 2;
    this.group.rotation.y += delta * Math.min(1, dt * speed);
  }

  /** Mise à jour par frame. Appelé par la boucle de rendu. */
  update(dt) {
    this.time += dt;
    const t = this.time;
    const sin = Math.sin;

    /* Respiration naturelle (toutes poses) */
    const breathe = 1 + sin(t * 2.1) * 0.02;
    this.torso.scale.set(1, breathe, 1);
    this.antennaTip.material.emissiveIntensity = 2 + sin(t * 3.2) * 1.1;

    switch (this.pose) {
      case 'walk': {
        this.phase += dt * 8.6;
        const s = sin(this.phase);
        this.hipL.rotation.x = s * 0.78;
        this.hipR.rotation.x = -s * 0.78;
        this.shoulderL.rotation.x = -s * 0.6;
        this.shoulderR.rotation.x = s * 0.6;
        this.hips.position.y = 0.46 + Math.abs(sin(this.phase * 2)) * 0.045;
        this.torso.rotation.x = 0.16;
        this.torso.rotation.z = s * 0.045;
        this.head.rotation.y = sin(this.phase * 0.5) * 0.15;
        break;
      }
      case 'read': {
        /* Un bras levé vers la console, tête baissée vers l'écran */
        this.hipL.rotation.x *= 0.9; this.hipR.rotation.x *= 0.9;
        this.shoulderR.rotation.x = -1.15 + sin(t * 1.8) * 0.05;
        this.shoulderR.rotation.z = -0.35;
        this.shoulderL.rotation.x = -0.15;
        this.shoulderL.rotation.z = 0.12;
        this.head.rotation.x = 0.32;
        this.hips.position.y += (0.44 - this.hips.position.y) * 0.2;
        this.torso.rotation.x = 0.08;
        break;
      }
      case 'wave': {
        this.shoulderR.rotation.x = -2.35;
        this.shoulderR.rotation.z = -0.5 + sin(t * 7.5) * 0.55;
        this.shoulderL.rotation.x = -0.15;
        this.hips.position.y = 0.46 + sin(t * 3.4) * 0.02;
        this.torso.rotation.x = 0; this.torso.rotation.z = sin(t * 7.5) * 0.03;
        this.head.rotation.y = sin(t * 2.2) * 0.2;
        break;
      }
      case 'point': {
        this.shoulderR.rotation.x = -1.5;
        this.shoulderR.rotation.z = -0.15;
        this.shoulderL.rotation.x = 0.12;
        this.torso.rotation.x = 0.05; this.torso.rotation.z = 0;
        this.head.rotation.x = 0.05;
        break;
      }
      case 'crouch': {
        this.hipL.rotation.x = -1.25; this.hipR.rotation.x = -1.25;
        this.shoulderL.rotation.x = 0.35; this.shoulderR.rotation.x = 0.35;
        this.shoulderL.rotation.z = 0.25; this.shoulderR.rotation.z = -0.25;
        this.hips.position.y += (0.31 - this.hips.position.y) * 0.25;
        this.torso.rotation.x = 0.28;
        this.head.rotation.x = 0.18;
        break;
      }
      case 'panic': {
        /* Les deux bras en l'air, oscillation rapide — mode "crise" */
        this.panicEnergy = Math.min(1, this.panicEnergy + dt * 2);
        const flail = sin(t * 11) * 0.5 * this.panicEnergy;
        this.shoulderL.rotation.x = -2.6 + flail;
        this.shoulderR.rotation.x = -2.6 - flail;
        this.shoulderL.rotation.z = 0.45 + flail * 0.4; this.shoulderR.rotation.z = -0.45 - flail * 0.4;
        this.hips.position.y = 0.46 + sin(t * 22) * 0.012 * this.panicEnergy;
        this.head.rotation.y = sin(t * 9) * 0.4 * this.panicEnergy;
        this.torso.rotation.z = sin(t * 13) * 0.05 * this.panicEnergy;
        break;
      }
      default: { /* idle */
        this.hipL.rotation.x *= 0.92; this.hipR.rotation.x *= 0.92;
        this.shoulderL.rotation.x *= 0.92; this.shoulderR.rotation.x *= 0.92;
        this.shoulderL.rotation.z *= 0.92; this.shoulderR.rotation.z *= 0.92;
        this.shoulderL.rotation.x = sin(t * 1.7) * 0.06;
        this.shoulderR.rotation.x = -sin(t * 1.7) * 0.06;
        this.head.rotation.y = sin(t * 0.6) * 0.28;
        this.head.rotation.x = sin(t * 0.9) * 0.06;
        this.hips.position.y = 0.46 + sin(t * 2.1) * 0.012;
        this.torso.rotation.x = 0; this.torso.rotation.z = 0;
        this.panicEnergy = 0;
      }
    }
  }
}
