/* ═══════════════════════════════════════════════════════════
   fx.js — effets visuels ponctuels de l'Atelier 3D
   ───────────────────────────────────────────────────────────
   Anneaux de diffusion (bus vaisseau), halos montants,
   flashes au sol. Aucune dépendance hors three.js.
   ═══════════════════════════════════════════════════════════ */

/** Crée le gestionnaire d'effets. `scene` : THREE.Scene. */
export function createFx(THREE, scene) {
  const rings = [];
  const flashes = [];

  /** Anneau d'onde partant d'une position (diffusion bus). */
  function broadcastRing(position, color = 0x38d66b) {
    for (let i = 0; i < 3; i++) {
      const mat = new THREE.MeshBasicMaterial({ color, transparent: true, opacity: 0.75, blending: THREE.AdditiveBlending, depthWrite: false, side: THREE.DoubleSide });
      const ring = new THREE.Mesh(new THREE.TorusGeometry(0.22, 0.035, 8, 42), mat);
      ring.position.copy(position);
      ring.rotation.x = Math.PI / 2;
      scene.add(ring);
      rings.push({ mesh: ring, mat, delay: i * 0.22, age: -i * 0.22, life: 1.35 });
    }
  }

  /** Flash lumineux au sol (mise en route moteur / dépôt d'énergie). */
  function floorFlash(x, z, color = 0x38d66b) {
    const mat = new THREE.MeshBasicMaterial({ color, transparent: true, opacity: 0.85, blending: THREE.AdditiveBlending, depthWrite: false });
    const disc = new THREE.Mesh(new THREE.CircleGeometry(0.5, 30), mat);
    disc.rotation.x = -Math.PI / 2;
    disc.position.set(x, 0.012, z);
    scene.add(disc);
    flashes.push({ mesh: disc, mat, age: 0, life: 0.9 });
  }

  function update(dt) {
    for (const ring of [...rings]) {
      ring.age += dt;
      if (ring.age < 0) continue;
      const k = ring.age / ring.life;
      const eased = 1 - Math.pow(1 - Math.min(1, k), 2.4);
      ring.mesh.scale.setScalar(1 + eased * 7.5);
      ring.mat.opacity = Math.max(0, 0.75 * (1 - k) * (1 - k));
      if (k >= 1) { scene.remove(ring.mesh); ring.mesh.geometry.dispose(); ring.mat.dispose(); rings.splice(rings.indexOf(ring), 1); }
    }
    for (const flash of [...flashes]) {
      flash.age += dt;
      const k = flash.age / flash.life;
      flash.mesh.scale.setScalar(1 + k * 9);
      flash.mat.opacity = Math.max(0, 0.85 * (1 - k));
      if (k >= 1) { scene.remove(flash.mesh); flash.mesh.geometry.dispose(); flash.mat.dispose(); flashes.splice(flashes.indexOf(flash), 1); }
    }
  }

  /** Nettoyage (fermeture de l'atelier). */
  function disposeAll() {
    for (const r of rings) { scene.remove(r.mesh); r.mesh.geometry.dispose(); r.mat.dispose(); }
    for (const f of flashes) { scene.remove(f.mesh); f.mesh.geometry.dispose(); f.mat.dispose(); }
    rings.length = 0; flashes.length = 0;
  }

  return { broadcastRing, floorFlash, update, disposeAll };
}
