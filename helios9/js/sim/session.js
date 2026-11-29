/* ═══════════════════════════════════════════════════════════
   session.js — gestion de l'opération en cours (TEST / UPLOAD)
   Une seule opération à la fois ; STOP l'interrompt via AbortSignal.
   ═══════════════════════════════════════════════════════════ */

let current = null;

/** Démarre une opération. Renvoie { signal, end() }. */
export function beginOperation(kind) {
  const controller = new AbortController();
  current = { kind, controller };
  return {
    signal: controller.signal,
    end: () => { if (current?.controller === controller) current = null; },
  };
}

/** Demande l'arrêt de l'opération en cours. Renvoie son type, ou null. */
export function abortCurrentOperation() {
  if (!current) return null;
  const kind = current.kind;
  current.controller.abort();
  return kind;
}

export function currentOperation() {
  return current?.kind ?? null;
}
