/* ═══════════════════════════════════════════════════════════
   tween.js — micro-directeur d'interpolations (sans dépendance)
   Utilisé par l'Atelier 3D : déplacements, fondus, pulsations.
   ═══════════════════════════════════════════════════════════ */

export const EASING = {
  linear: (k) => k,
  quadOut: (k) => k * (2 - k),
  quadInOut: (k) => (k < 0.5 ? 2 * k * k : 1 - Math.pow(-2 * k + 2, 2) / 2),
  cubicInOut: (k) => (k < 0.5 ? 4 * k * k * k : 1 - Math.pow(-2 * k + 2, 3) / 2),
  backOut: (k) => { const c = 1.70158; const p = k - 1; return 1 + (c + 1) * p * p * p + c * p * p; },
};

/**
 * Crée un gestionnaire de tweens.
 *  update(now)   — à appeler à chaque frame (performance.now())
 *  to(target, props, durationMs, opts) — anime les clés numériques de `target`
 *  cancelAll()   — interrompt tous les tweens en cours (résolution false)
 */
export function createTweens() {
  const active = new Set();

  function to(target, props, durationMs = 400, { easing = EASING.cubicInOut, onUpdate = null, onComplete = null } = {}) {
    return new Promise((resolve) => {
      const start = {};
      for (const key of Object.keys(props)) start[key] = target[key];
      const tween = {
        target, props, start,
        t0: performance.now(),
        duration: Math.max(1, durationMs),
        easing, onUpdate, onComplete, resolve,
        cancelled: false,
      };
      active.add(tween);
    });
  }

  function update(now) {
    for (const tween of [...active]) {
      if (tween.cancelled) { active.delete(tween); tween.resolve(false); continue; }
      const k = Math.min(1, (now - tween.t0) / tween.duration);
      const e = tween.easing(k);
      for (const key of Object.keys(tween.props)) {
        tween.target[key] = tween.start[key] + (tween.props[key] - tween.start[key]) * e;
      }
      tween.onUpdate?.(e, k);
      if (k >= 1) { active.delete(tween); tween.onComplete?.(); tween.resolve(true); }
    }
  }

  function cancelAll() { for (const tween of active) tween.cancelled = true; }

  return { to, update, cancelAll, get size() { return active.size; } };
}
