/* ═══════════════════════════════════════════════════════════
   HEL-Lang — analyse, validation statique et simulation
   ───────────────────────────────────────────────────────────
   Moteur conforme aux pages Notion de référence :
   « Langage électrique programmable — commandes et règles
   validées » (dont « Ajouts validés — 28 novembre 2026 ») :
   check/dif, and/or/not, if … then … else if … else, while,
   always repeat frequency(n), repeat (n), break/continue,
   stop repeat, pause/resume, create command / return,
   send/alert/message/reply/respond, receive … only wtd,
   approb / confirm(n) / else, log / show log / clear log,
   clear screen, wait (ticks) & wait(cond) & time => (n),
   interruptions de wait (if … then unwait), unwait "n".

   29/11/2026 : le moteur C++ (engine-cpp/) est la SEULE source de
   vérité du langage (règle de Gwenaël). Ce fichier est l'ancien
   moteur JS du modèle web : il suit le C++ (même règle des noms
   composés, isDeviceName) et ne sert plus de référence.

   Formats imposés par la spec :
     · erreur       → « Error at line N: … »
     · commande inutile → « Command useless at line N. »
   ═══════════════════════════════════════════════════════════ */

import { SENSORS, MACHINES } from './spec.js';
import { sleep } from '../ui/dom.js';

const SENSOR_SET  = new Set(SENSORS.map((s) => s.name));
const SENSOR_MAP  = new Map(SENSORS.map((s) => [s.name, s]));
const MACHINE_SET = new Set(MACHINES);
const BLOCK_OPENERS = new Set(['always', 'repeat', 'while', 'if', 'elseIf', 'else', 'createCommand']);
const MESSAGE_TYPES = new Set(['message', 'alert', 'approb']);

/* Noms d'appareils composés (« engine 2 », « thruster left », « roue arrière gauche »).
   Même règle que isDeviceName() du moteur C++ (engine-cpp/src/parser.cpp), qui fait foi :
   des mots de lettres (lettres latines accentuées comprises), chiffres et « _ », séparés
   par des espaces ; le premier mot commence par une lettre ou « _ ». Le nom est gardé tel
   qu'il est écrit : il doit correspondre exactement au nom donné par le jeu (Notion § 13). */
const NAME_FIRST = 'A-Za-z_\\u00C0-\\u00D6\\u00D8-\\u00F6\\u00F8-\\u024F\\u1E00-\\u1EFF';
const NAME_CHAR  = `${NAME_FIRST}0-9`;
export const DEVICE_NAME_RE = new RegExp(`^[${NAME_FIRST}][${NAME_CHAR}]*(?: +[${NAME_CHAR}]+)*$`);
export function isDeviceName(name) { return typeof name === 'string' && DEVICE_NAME_RE.test(name); }

const WAIT_MAX_TICKS = 5000;   // borne de sécurité de la simulation
const SIM_CYCLES = 3;          // cycles simulés pour les boucles infinies
const CONFIRM_TICKS = 20;      // latence réseau simulée (confirm)
const KEY_PRESS_CYCLES = 4;    // simulation de « while "c" pressed »

/* ───────────────────────────────────────────────────────────
   1. Découpage en lignes (indentation significative, 4 espaces)
   ─────────────────────────────────────────────────────────── */

/** Retire un commentaire « # … » en respectant les chaînes. */
function stripComment(text) {
  let inString = false;
  for (let i = 0; i < text.length; i++) {
    const c = text[i];
    if (c === '"') inString = !inString;
    else if (c === '#' && !inString) return text.slice(0, i).trimEnd();
  }
  return text;
}

export function parseLines(source) {
  return source.split('\n').map((raw, index) => {
    const expanded = raw.replace(/\t/g, '    ');
    const trimmedStart = expanded.trimStart();
    const indent = expanded.length - trimmedStart.length;
    const text = stripComment(trimmedStart.trim());
    return { line: index + 1, indent, text, raw };
  });
}

/* ───────────────────────────────────────────────────────────
   2. Classification d'une ligne en nœud du langage
   ─────────────────────────────────────────────────────────── */

const fail = (line, msg) => Object.assign(new Error(msg), { line });

/**
 * Découpe « check a/b » : premier « / » de niveau 0 (hors chaînes et parenthèses).
 * Le slash EST le séparateur des deux valeurs (cf. spec §1).
 */
function splitCheck(src, line) {
  let depth = 0, inString = false;
  for (let i = 0; i < src.length; i++) {
    const c = src[i];
    if (c === '"') inString = !inString;
    else if (!inString) {
      if (c === '(') depth += 1;
      else if (c === ')') depth -= 1;
      else if (c === '/' && depth === 0) {
        const left = src.slice(0, i).trim();
        const right = src.slice(i + 1).trim();
        if (!left || !right) throw fail(line, 'check exige deux valeurs non vides séparées par « / »');
        return { left, right };
      }
    }
  }
  throw fail(line, 'check exige deux valeurs séparées par « / »');
}

/** Extrait l'argument de « wait (…) » par comptage équilibré des parenthèses + suffixe +/- . */
function splitWait(src, line) {
  const m = /^wait\s*\(\s*/.exec(src);
  if (!m) return null;
  let depth = 0, inString = false;
  for (let i = m[0].length - 1; i < src.length; i++) {
    const c = src[i];
    if (c === '"') inString = !inString;
    else if (!inString) {
      if (c === '(') depth += 1;
      else if (c === ')') {
        depth -= 1;
        if (depth === 0) {
          const inner = src.slice(m[0].length, i).trim();
          const suffix = src.slice(i + 1).trim();
          if (suffix && !/^[+-]$/.test(suffix)) {
            throw fail(line, `Suffix inattendu après wait : « ${suffix} » (seuls + et - sont admis)`);
          }
          return { inner, suffix: suffix || null };
        }
      }
    }
  }
  throw fail(line, 'wait : parenthèse fermante manquante');
}

/** Découpe une liste d'arguments « a, b, "c d" » en respectant chaînes et parenthèses. */
export function splitArgs(src) {
  const out = [];
  let cur = '', depth = 0, inString = false;
  for (let i = 0; i < src.length; i++) {
    const c = src[i];
    if (c === '"') inString = !inString;
    if (!inString) {
      if (c === '(') depth += 1;
      else if (c === ')') depth -= 1;
      else if (c === ',' && depth === 0) { out.push(cur.trim()); cur = ''; continue; }
    }
    cur += c;
  }
  if (cur.trim()) out.push(cur.trim());
  return out;
}

/** Cherche la sous-chaîne « to <ip|computer> » en fin de texte + « frequency(n) » terminal. */
function splitSendTail(rest) {
  let s = rest.trim();
  let frequency = null;
  const fm = /\s+frequency\s*\(\s*(\d+)\s*\)\s*$/.exec(s);
  if (fm) { frequency = +fm[1]; s = s.slice(0, fm.index).trimEnd(); }
  let target = 'network';
  const tm = /\s+to\s+(computer|[0-9]+(?:\.[0-9]+){0,2})\s*$/i.exec(s);
  if (tm) { target = tm[1]; s = s.slice(0, tm.index).trimEnd(); }
  return { text: s.trim(), target, frequency };
}

/** Approbation distante : « approb <action…> [to <ip>] ». */
function splitApprob(rest) {
  const s = rest.trim();
  const tm = /\s+to\s+(computer|[0-9]+(?:\.[0-9]+){0,2})\s*$/i.exec(s);
  if (tm) return { action: s.slice(0, tm.index).trim(), target: tm[1] };
  return { action: s, target: 'network' };
}

function classify(node) {
  const t = node.text;
  let m;
  const set = (kind, extra) => Object.assign(node, { kind, ...extra });

  /* ── Boucles ─────────────────────────────────────────── */
  if (/^always\s+repeat$/.test(t))                       return set('always', {});
  m = /^always\s+repeat\s+frequency\s*\(\s*(\d+)\s*\)$/.exec(t);
  if (m)                                                 return set('always', { freq: +m[1] });
  if (/^always\b/.test(t))                               return set('always-bad', {});
  m = /^repeat\s*\(\s*(\d+)\s*\)$/.exec(t);
  if (m)                                                 return set('repeat', { n: +m[1] });
  if (/^repeat\b/.test(t))                               return set('repeat-bad', {});
  m = /^while\s+"([^"]+)"\s+pressed$/i.exec(t);
  if (m)                                                 return set('while', { key: m[1] });
  m = /^while\s+(.+)$/.exec(t);
  if (m)                                                 return set('while', { condSrc: m[1].trim() });
  if (/^while\b/.test(t))                                return set('while-bad', {});

  m = /^if\s+(.+)$/.exec(t);
  if (m)                                                 return set('if', { condSrc: m[1].trim() });
  m = /^else\s+if\s+(.+)$/.exec(t);
  if (m)                                                 return set('elseIf', { condSrc: m[1].trim() });
  if (/^else$/.test(t))                                  return set('else', {});
  if (/^then$/.test(t))                                  return set('then', {});

  /* ── Préfixe optionnel « then … » ────────────────────── */
  let body = t;
  let thenWord = false;
  m = /^then\s+(.+)$/.exec(t);
  if (m) { body = m[1].trim(); thenWord = true; }

  m = /^check\s+(.+)$/.exec(body);
  if (m) {
    try { const parts = splitCheck(m[1], node.line); return set('check', { ...parts, then: thenWord }); }
    catch (error) { return set('check-bad', { msg: error.message, then: thenWord }); }
  }

  if (/^stop\s+repeat$/.test(body))                     return set('break', { stopRepeat: true, then: thenWord });

  /* ask / start / stop <nom> : le nom est tout ce qui suit le mot de commande (noms composés admis) */
  m = /^ask\s+(.+)$/.exec(body);                         if (m && isDeviceName(m[1].trim())) return set('ask', { name: m[1].trim(), then: thenWord });
  if (/^ask\b/.test(body))                               return set('ask-bad', { then: thenWord });
  m = /^start\s+(.+)$/.exec(body);                       if (m && isDeviceName(m[1].trim())) return set('start', { machine: m[1].trim(), then: thenWord });
  m = /^stop\s+(.+)$/.exec(body);                        if (m && isDeviceName(m[1].trim())) return set('stop', { machine: m[1].trim(), then: thenWord });
  if (/^(start|stop)\b/.test(body))                      return set('machine-bad', { then: thenWord });

  /* put <propriété>(<appareil>) to (<valeur>) — espace admise avant la parenthèse */
  m = /^put\s+([A-Za-z_]\w*)\s*\(\s*([^)]*)\s*\)\s+to\s+\(([^)]*)\)\s*$/.exec(body);
  if (m) return set('put', { prop: m[1], machine: m[2].trim(), exprSrc: m[3].trim(), then: thenWord });
  m = /^put\s+(.+?)\s+to\s+\(([^)]*)\)\s*$/.exec(body);
  if (m) return set('put', { prop: null, machine: m[1].trim(), exprSrc: m[2].trim(), then: thenWord });
  if (/^put\b/.test(body))                               return set('put-bad', { then: thenWord });
  /* x% / y% power <appareil> (<sortie'>) — l'appareil est le texte entre « power » et la parenthèse (Notion § 13) */
  m = /^([xXyY])%\s+power\s+(.+?)\s*\(\s*([A-Za-z_]\w*)(')?\s*\)\s*$/i.exec(body);
  if (m && isDeviceName(m[2].trim())) return set('power', { axis: m[1].toLowerCase(), machine: m[2].trim(), name: m[3], outPrime: Boolean(m[4]), then: thenWord });
  if (/^[xXyY]\s*%\s*power\b/.test(body))                  return set('power-bad', { then: thenWord });

  m = /^sup\s+([A-Za-z_]\w*)$/.exec(body);                if (m) return set('sup', { name: m[1], then: thenWord });
  if (/^sup\b/.test(body))                               return set('sup-bad', { then: thenWord });

  /* ── Communication réseau ─────────────────────────────── */
  m = /^alert\s+to\s+(computer|[0-9]+(?:\.[0-9]+){0,2})\s*$/i.exec(body);
  if (m) return set('send', { type: 'alert', exprSrc: '""', target: m[1], frequency: null, then: thenWord });
  m = /^(send|message|alert)\s+(.+)$/.exec(body);
  if (m) {
    const word = m[1];
    const { text, target, frequency } = splitSendTail(m[2]);
    const type = word === 'send' ? 'message' : word;   // send = message générique prioritaire bas
    return set('send', { type, exprSrc: text, target, frequency, then: thenWord });
  }
  if (/^(send|message|alert)$/.test(body))               return set('send-bad', { msg: `${body} exige un texte ou une valeur`, then: thenWord });
  if (/^send\b/.test(body) || /^message\b/.test(body) || /^alert\b/.test(body)) return set('send-bad', { msg: `${body.split(' ')[0]} : syntaxe invalide`, then: thenWord });

  m = /^respond\s*(.*)$/.exec(body);
  if (m) return set('respond', { exprSrc: m[1].trim() || '""', then: thenWord });

  m = /^reply\s*(.*)$/.exec(body);
  if (m) return set('reply', { exprSrc: m[1].trim() || '""', then: thenWord });

  if (/^receive$/.test(body))                            return set('receive', { types: null, from: null, then: thenWord });
  m = /^receive\s+only\s+wtd\s*\(\s*([^)]*)\s*\)(?:\s+from\s*\(\s*([\d.]+)\s*\))?\s*$/.exec(body);
  if (m) {
    const types = splitArgs(m[1]).map((x) => x.toLowerCase());
    return set('receiveOnly', { types, from: m[2] ?? null, then: thenWord });
  }
  if (/^receive\b/.test(body))                           return set('receive-bad', { then: thenWord });

  /* ── Attentes ────────────────────────────────────────── */
  m = /^wait\s*\(\s*(\d+(?:\.\d+)?)\s*\)\s*$/.exec(body);
  if (m) return set('wait', { durTicks: +m[1], condSrc: null, suffix: null, then: thenWord });
  if (/^wait\b/.test(body)) {
    try {
      const { inner, suffix } = splitWait(body, node.line);
      return set('wait', { durTicks: null, condSrc: inner, suffix, then: thenWord });
    } catch (error) {
      return set('wait-bad', { msg: error.message, then: thenWord });
    }
  }
  m = /^unwait\s+"(\d+)"$/.exec(body);                   if (m) return set('unwait', { index: +m[1], then: thenWord });
  if (/^unwait\b/.test(body))                            return set('unwait-bad', { then: thenWord });

  /* ── Contrôle de flot ────────────────────────────────── */
  if (/^break$/.test(body))                              return set('break', { then: thenWord });
  if (/^continue$/.test(body))                           return set('continue', { then: thenWord });
  if (/^pause$/.test(body))                              return set('pause', { then: thenWord });
  if (/^resume$/.test(body))                             return set('resume', { then: thenWord });
  m = /^return\s+(.+)$/.exec(body);                      if (m) return set('return', { exprSrc: m[1].trim(), then: thenWord });
  if (/^return\b/.test(body))                            return set('return', { exprSrc: '0', then: thenWord });

  m = /^create\s+command\s+([A-Za-z_]\w*)\s*\(\s*([^)]*)\s*\)\s*$/.exec(body);
  if (m) return set('createCommand', { name: m[1], params: splitArgs(m[2]) });
  if (/^create\b/.test(body))                            return set('create-bad', { then: thenWord });

  m = /^approb\s+(.+)$/.exec(body);
  if (m) { const { action, target } = splitApprob(m[1]); return set('approb', { action, target, then: thenWord }); }
  if (/^approb\b/.test(body))                            return set('approb-bad', { then: thenWord });

  m = /^confirm\s*\(\s*(\d+)\s*\)\s*$/.exec(body);       if (m) return set('confirm', { ticks: +m[1], then: thenWord });
  if (/^confirm$/.test(body))                            return set('confirm', { ticks: null, then: thenWord });
  if (/^confirm\b/.test(body))                           return set('confirm-bad', { then: thenWord });

  /* ── Terminal / journal ──────────────────────────────── */
  if (/^show\s+log$/.test(body))                         return set('showLog', { then: thenWord });
  if (/^clear\s+log$/.test(body))                        return set('clearLog', { then: thenWord });
  if (/^clear\s+screen$/.test(body))                     return set('clearScreen', { then: thenWord });
  m = /^log\s+(.+)$/.exec(body);                         if (m) return set('log', { exprSrc: m[1].trim(), then: thenWord });
  if (/^log$/.test(body))                                return set('log-bad', { then: thenWord });
  m = /^show\s+(.+)$/.exec(body);                        if (m) return set('show', { exprSrc: m[1].trim(), then: thenWord });

  /* ── Affectation  nom = valeur ───────────────────────── */
  m = /^([A-Za-z_]\w*)\s*=\s*(.+)$/.exec(body);
  if (m) return set('assign', { name: m[1], exprSrc: m[2].trim(), then: thenWord });

  /* ── Appel de commande personnalisée ─────────────────── */
  m = /^([A-Za-z_]\w*)\s*\((.*)\)$/.exec(body);
  if (m) return set('call', { name: m[1], argsSrc: splitArgs(m[2]), then: thenWord });

  return set('unknown', { body, then: thenWord });
}

/**
 * Construit l'arbre du programme. `ordered` = nœuds significatifs dans l'ordre du fichier.
 */
const WAIT_SCOPE_KINDS = new Set(['always', 'repeat', 'while', 'createCommand']);
const BRANCH_HOSTS = new Set(['if', 'elseIf', 'else', 'while', 'confirm']);

/**
 * Normalisation des branches « then » / « else » vers un hôte unique (if / else if / else / while / confirm).
 * Formes acceptées (toutes présentes dans la page Notion) :
 *   A — « then <instruction> » inline   (if dif …)        → instruction then:true
 *   B — « then » seul + bloc indenté sous le même nœud   → nœud then (bloc)
 *   C — « then » seul + bloc indenté frère de l'hôte     → nœud then frère
 *   D — « else » seul : bloc indenté suivant, sinon l'unique instruction suivante (exemple « ligne plate » de la page)
 * Chaque hôte accumule ses instructions dans node.thenBranch ; un seul « then » par hôte.
 */
function findBranchHost(siblings, i, parent) {
  for (let j = i - 1; j >= 0; j--) {
    const c = siblings[j];
    if (BRANCH_HOSTS.has(c.kind)) return c.thenBranch ? { host: null, reason: 'double' } : { host: c };
  }
  if (BRANCH_HOSTS.has(parent?.kind)) return parent.thenBranch ? { host: null, reason: 'double' } : { host: parent };
  return { host: null, reason: 'orphan' };
}

function normalizeBranches(siblings, parent) {
  for (const node of siblings) {
    if (node.children?.length) normalizeBranches(node.children, node);
  }
  for (let i = 0; i < siblings.length; i++) {
    const n = siblings[i];
    const isInlineThen = n.then === true;
    const isThenWord = n.kind === 'then';
    if (!isInlineThen && !isThenWord) continue;
    const { host, reason } = findBranchHost(siblings, i, parent);
    if (!host) { n.orphanThen = reason ?? 'orphan'; continue; }
    if (host.kind === 'while' || host.kind === 'confirm') {
      // « then » après while/confirm n'est pas couvert par la page — erreur explicite plutôt que silence
      n.orphanThen = host.kind;
      continue;
    }
    siblings.splice(i, 1);
    i -= 1;
    const stmts = isThenWord ? (n.children ?? []) : [n];
    for (const s of stmts) s.branchAction = true; // instruction atomique d'une branche then (pas de pop de cadres)
    host.thenBranch = (host.thenBranch ?? []).concat(stmts);
  }
  for (let i = 0; i < siblings.length; i++) {
    const n = siblings[i];
    if (n.kind === 'else' && n.children.length === 0 && i + 1 < siblings.length) {
      n.children = [siblings[i + 1]];
      n.inlinePopped = true;
      n.children[0].branchAction = true;
      siblings.splice(i + 1, 1);
    }
  }
}

export function parseProgram(source) {
  const lines = parseLines(source);
  const root = { type: 'root', indent: -1, line: 0, children: [] };
  const stack = [root];
  const ordered = [];
  for (const ln of lines) {
    if (!ln.text) continue;
    const node = { ...ln, type: 'stmt', children: [] };
    classify(node);
    while (stack.length > 1 && ln.indent <= stack[stack.length - 1].indent) stack.pop();
    stack[stack.length - 1].children.push(node);
    ordered.push(node);
    stack.push(node);
  }
  /* Normalisation then/else (avant toute analyse ou exécution) */
  normalizeBranches(root.children, null);

  /* ordered = toutes les instructions restant dans le programme, en ordre source */
  ordered.length = 0;
  const flatten = (node) => {
    ordered.push(node);
    if (node.thenBranch) for (const c of node.thenBranch) flatten(c);
    for (const c of node.children ?? []) flatten(c);
  };
  for (const child of root.children) flatten(child);
  ordered.sort((a, b) => a.line - b.line);

  /* Numérotation des waits par boucle (spec §6 : « le n-ième wait de la boucle concernée »).
     Types d'ouverture de portée : root implicit, always / repeat / while / create command.
     Compté de haut en bas dans le code ; if/else/then ne créent pas de portée. */
  const scopeCounters = new Map();
  let scopeSeq = 0;
  const assignLoopPos = (node, scopeId) => {
    if (node.kind === 'wait') {
      const n = (scopeCounters.get(scopeId) ?? 0) + 1;
      scopeCounters.set(scopeId, n);
      node.loopPos = n;
    }
    const inside = WAIT_SCOPE_KINDS.has(node.kind) ? ++scopeSeq : scopeId;
    for (const child of node.children ?? []) assignLoopPos(child, inside);
    for (const child of node.thenBranch ?? []) assignLoopPos(child, inside);
  };
  for (const child of root.children) assignLoopPos(child, 0);
  return { root, ordered, lines };
}

/* ───────────────────────────────────────────────────────────
   3. Tokenizer d'expressions + évaluation (2 décimales max)
   ─────────────────────────────────────────────────────────── */

const TOKEN_CACHE_LIMIT = 600;
const tokenCache = new Map();
/** `nom'` (valeur issue d'une commande personnalisée) est tokenisé tel quel puis démapé. */
const TOKEN_RE = /\s*(\d+(?:\.\d+)?|"(?:[^"\\]|\\.)*"|[A-Za-z_]\w*'?|=>|>=|<=|=<|==|!=|>|<|=|dif|\+|-|\*|\/|%|\(|\)|,|!)/g;

export function tokenizeExpr(src) {
  const cached = tokenCache.get(src);
  if (cached) return cached;
  const tokens = [];
  const bad = [];
  let match;
  let lastIndex = 0;
  TOKEN_RE.lastIndex = 0;
  while ((match = TOKEN_RE.exec(src))) {
    const gap = src.slice(lastIndex, match.index).trim();
    if (gap) bad.push(gap);
    lastIndex = TOKEN_RE.lastIndex;
    const tok = match[1];
    if (/^\d/.test(tok))            tokens.push({ type: 'num',   value: tok });
    else if (tok.startsWith('"'))   tokens.push({ type: 'str',   value: tok });
    else if (/^[A-Za-z_]/.test(tok)) {
      if (tok.endsWith("'"))        tokens.push({ type: 'prime', value: tok.slice(0, -1) });
      else                          tokens.push({ type: 'ident', value: tok });
    } else                          tokens.push({ type: 'op',    value: tok });
  }
  const tail = src.slice(lastIndex).trim();
  if (tail) bad.push(tail);
  const result = { tokens, bad };
  if (tokenCache.size >= TOKEN_CACHE_LIMIT) tokenCache.delete(tokenCache.keys().next().value);
  tokenCache.set(src, result);
  return result;
}

const unquote = (s) => s.slice(1, -1).replace(/\\"/g, '"').replace(/\\#/g, '#');
const round2 = (v) => Math.round((v + Number.EPSILON) * 100) / 100;
const num = (v) => {
  if (typeof v === 'number') return v;
  if (typeof v === 'string') {
    const t = v.trim();
    if (t === '') return 0;
    if (t === 'on' || t === 'true') return 1;
    if (t === 'off' || t === 'false') return 0;
    const n = Number(t);
    return Number.isNaN(n) ? 0 : n;
  }
  return 0;
};
const truthy = (v) => {
  if (typeof v === 'string') return !(v === '' || v === 'off' || v === 'false' || v === '0');
  return Boolean(num(v));
};

const COMPARATORS = new Set(['>', '<', '>=', '<=', '=', '==', '!=', 'dif', '=>', '=<']);
const KEYWORDS = new Set(['and', 'or', 'not', 'btwn', 'min', 'max', 'abs', 'simp', 'random', 'time', 'result']);
const normalizeComparator = (op) => (op === '=>' ? '>=' : op === '=<' ? '<=' : op);

function compare(op, l, r) {
  const lop = normalizeComparator(op === 'dif' ? '!=' : op);
  const bothStrings = typeof l === 'string' && typeof r === 'string';
  if (bothStrings && !/^[\d.]+$/.test(l.trim()) && !/^[\d.]+$/.test(r.trim())) {
    switch (lop) { case '=': case '==': return l === r ? 1 : 0; case '!=': return l !== r ? 1 : 0; default: return 0; }
  }
  const a = num(l), b = num(r);
  switch (lop) {
    case '>':  return a >  b ? 1 : 0;
    case '<':  return a <  b ? 1 : 0;
    case '>=': return a >= b ? 1 : 0;
    case '<=': return a <= b ? 1 : 0;
    case '=':
    case '==': return round2(a) === round2(b) ? 1 : 0;
    case '!=': return round2(a) !== round2(b) ? 1 : 0;
    default: return 0;
  }
}

function getVar(map, name, state) {
  if (map.has(name)) {
    const v = map.get(name);
    if (v === undefined) throw Object.assign(new Error(`Variable « ${name} » supprimée par sup (affectez-la de nouveau)`), {});
    return v;
  }
  if (state?.primeScope?.has(name)) return state.primeScope.get(name);
  if (state?.machines?.has(name)) return state.machines.get(name); // machines lisibles comme variables booléennes (spec S12)
  const sensor = SENSOR_MAP.get(name);
  if (sensor && name !== 'time') return round2(sensor.baseline); // sonde brute lue sans ask : valeur nominale
  if (name === 'result') return state?.lastReturn ?? 0;
  if (name === 'time') return state?.elapsedTicks ?? 0;
  if (name === 'on') return 'on';
  if (name === 'off') return 'off';
  if (name === 'true') return 1;
  if (name === 'false') return 0;
  throw new Error(`Variable « ${name} » non définie`);
}

function applyPendingCheck(node, state) {
  const check = state?.pendingCheck;
  if (!check) {
    throw Object.assign(new Error(`if « ${node.checkOp} » sans « check » correspondant`), {});
  }
  const l = evalExpr(check.left, state);
  const r = evalExpr(check.right, state);
  return compare(node.checkOp, l, r);
}

/* Compare deux valeurs d'après l'opérateur de la source. */
function comparatorFromToken(v) { return v; }

/**
 * Évalue une expression (arithmétique ou conditionnelle).
 * `state` peut être une simple Map (compat) ou l'état d'exécution complet.
 */
export function evalExpr(src, state) {
  // Compat : appel avec une Map de variables (tests, outils).
  if (state instanceof Map || state === undefined) {
    return evaluate(src, { vars: state ?? new Map(), elapsedTicks: 0, primeScope: null, lastReturn: 0, pendingCheck: null });
  }
  return evaluate(src, state);
}

function evaluate(src, st) {
  const { tokens, bad } = tokenizeExpr(src);
  if (bad.length) throw new Error(`Caractère invalide « ${bad[0]} » dans l'expression`);
  let pos = 0;
  const peek = () => tokens[pos];
  const eat = () => tokens[pos++];
  const TIME = { __time: true };

  /* ---------- appels de fonctions ---------- */
  const callArg = () => {
    const v = parseExpr();
    if (peek()?.value !== ')' && peek()?.value !== ',') {
      if (peek()?.value === undefined) throw new Error('Parenthèse « ) » manquante');
    }
    return v;
  };
  const callArgs = (count) => {
    const args = [];
    if (peek()?.value === ')') { eat(); return args; }
    for (;;) {
      args.push(parseExpr());
      const p = peek();
      if (p?.value === ',') { eat(); continue; }
      if (p?.value === ')') { eat(); break; }
      throw new Error(`Parenthèse « ) » manquante dans l'appel (trouvé « ${p?.value ?? 'fin'} »)`);
    }
    if (count !== null && args.length !== count) throw new Error(`Argument(s) attendus : ${count}, reçus : ${args.length}`);
    return args;
  };

  const parsePrimary = () => {
    const t = peek();
    if (!t) throw new Error('Expression tronquée');
    if (t.type === 'num') { eat(); return parseFloat(t.value); }
    if (t.type === 'str') { eat(); return unquote(t.value); }
    if (t.value === '(') {
      eat();
      const v = parseExpr();
      if (peek()?.value !== ')') throw new Error('Parenthèse « ) » manquante');
      eat();
      return v;
    }
    if (t.type === 'prime') {
      eat();
      if (!st.primeScope) throw new Error(`« ${t.value}' » sans commande personnalisée précédente`);
      if (!st.primeScope.has(t.value)) throw new Error(`Variable « ${t.value}' » absente de la commande personnalisée`);
      return st.primeScope.get(t.value);
    }
    if (t.type === 'ident') {
      const name = t.value;
      eat();
      if (name === 'time') return TIME;
      if (peek()?.value === '(') {
        eat(); // (
        if (name === 'btwn') {
          const [a, b, c] = callArgs(3);
          return (a > b && a < c) ? 1 : 0; // strictement entre, bornes exclues
        }
        if (name === 'min') {
          const [a, b] = callArgs(2);
          return round2(Math.min(num(a), num(b)));
        }
        if (name === 'max') {
          const [a, b] = callArgs(2);
          return round2(Math.max(num(a), num(b)));
        }
        if (name === 'abs') {
          const [a] = callArgs(1);
          return round2(Math.abs(num(a)));
        }
        if (name === 'simp') {
          const [a] = callArgs(1);
          // la page ne définit que simp(x)+ et simp(x)-
          if (peek()?.value === '+') { eat(); return Math.ceil(num(a)); }
          if (peek()?.value === '-') { eat(); return Math.floor(num(a)); }
          throw new Error('simp(x) exige un suffixe : simp(x)+ (arrondi supérieur) ou simp(x)- (arrondi inférieur)');
        }
        if (name === 'random') {
          const [a, b] = callArgs(2);
          let decimals = 0;
          const suffix = peek();
          if (suffix?.type === 'ident' && (suffix.value === 'd' || suffix.value === 'c')) {
            decimals = suffix.value === 'd' ? 1 : 2;
            eat();
          }
          const lo = num(a), hi = num(b);
          if (hi < lo) throw new Error('random(x,y) : x doit être ≤ y');
          const raw = lo + Math.random() * (hi - lo); // bornes INCLUSES
          const scale = 10 ** decimals;
          return Math.round(raw * scale) / scale;
        }
        throw new Error(`Fonction « ${name} » inconnue (attendues : btwn, min, max, abs, simp, random)`);
      }
      return getVar(st.vars, name, st);
    }
    throw new Error(`Jeton inattendu « ${t.value} »`);
  };

  const toNumber = (v) => (v === TIME ? (st.elapsedTicks ?? 0) : num(v));

  const parseUnary = () => {
    if (peek()?.value === '-') { eat(); return -toNumber(parseUnary()); }
    if (peek()?.value === '+') { eat(); return toNumber(parseUnary()); }
    if (peek()?.value === '!' || (peek()?.type === 'ident' && peek()?.value === 'not')) { eat(); return truthy(parseUnary()) ? 0 : 1; }
    return parsePrimary();
  };

  const parseMulDiv = () => {
    let v = parseUnary();
    while (peek() && ['*', '/', '%'].includes(peek().value)) {
      const op = eat().value;
      const r = parseUnary();
      const a = toNumber(v), b = toNumber(r);
      if (b === 0 && (op === '/' || op === '%')) throw new Error('Division par zéro');
      v = op === '*' ? round2(a * b) : op === '/' ? round2(a / b) : round2(a % b);
    }
    return v;
  };

  const parseAddSub = () => {
    let v = parseMulDiv();
    while (peek() && (peek().value === '+' || peek().value === '-')) {
      const op = eat().value;
      const r = parseMulDiv();
      const a = toNumber(v), b = toNumber(r);
      v = op === '+' ? round2(a + b) : round2(a - b);
    }
    return v;
  };

  /** Comparaison, avec prise en charge spéciale de `time` (parenthèses = secondes). */
  const parseComparison = () => {
    let left = parseAddSub();
    while (peek() && COMPARATORS.has(peek().value)) {
      const op = eat().value;
      const leftIsTime = left === TIME;
      let right;
      let unitSeconds = false;
      if (leftIsTime && peek()?.value === '(') {
        eat(); // (
        const inner = parseAddSub();
        if (peek()?.value !== ')') throw new Error('Parenthèse « ) » manquante après time (…)');
        eat(); // )
        right = inner;
        unitSeconds = true; // parenthèses = secondes (60 ticks = 1 s simulée)
      } else {
        right = parseAddSub();
      }
      const av = leftIsTime
        ? (unitSeconds ? Math.floor((st.elapsedTicks ?? 0) / 60) : (st.elapsedTicks ?? 0))
        : left;
      left = compare(comparatorFromToken(op), av, right);
    }
    return left === TIME ? toNumber(TIME) : left;
  };

  const parseAnd = () => {
    let v = parseComparison();
    while (peek()?.type === 'ident' && peek()?.value === 'and') {
      eat();
      const r = parseComparison();
      v = truthy(v) && truthy(r) ? 1 : 0;
    }
    return v;
  };

  const parseOr = () => {
    let v = parseAnd();
    while (peek()?.type === 'ident' && peek()?.value === 'or') {
      eat();
      const r = parseAnd();
      v = truthy(v) || truthy(r) ? 1 : 0;
    }
    return v;
  };

  const parseExpr = parseOr;
  const value = parseExpr();
  if (pos < tokens.length) throw new Error(`Élément inattendu « ${tokens[pos].value} »`);
  return value;
}

/* ───────────────────────────────────────────────────────────
   4. Validation statique (appelée par TEST et l'éditeur)
   ─────────────────────────────────────────────────────────── */

const TIME_ATOM = /^time\s*(=>|>=|<=|=<|=|==|!=|<|>)\s*(?:\(\s*([\d.]+)\s*\)|([\d.]+))$/;
const ALERT_ATOM = /^(alert|message)\s+from\s+([\d.]+)$/i;
const APPROB_ATOM = /^message\s+approb\b/i;

/** Sépare une condition combinée par and/or (niveau 0 uniquement). */
function splitBool(src) {
  const parts = [];
  let cur = '', depth = 0, inString = false;
  const ops = [];
  for (let i = 0; i < src.length; i++) {
    const c = src[i];
    if (c === '"') inString = !inString;
    else if (!inString) {
      if (c === '(') depth += 1;
      else if (c === ')') depth -= 1;
      if (depth === 0 && /[A-Za-z]/.test(c)) {
        const rest = src.slice(i);
        const m = /^(and|or)\b/.exec(rest);
        if (m) {
          parts.push(cur.trim());
          ops.push(m[1]);
          cur = '';
          i += m[0].length - 1;
          continue;
        }
      }
    }
    cur += c;
  }
  parts.push(cur.trim());
  return { atoms: parts, ops };
}

const BARE_CHECK = /^(=|==|dif|!=|<|>|<=|>=|=>|=<)$/;
const isIpLike = (s) => /^[\d]+(\.[\d]+){0,2}$/.test(s) || s === 'computer';

function checkExpr(expr, line, defined, errors, warnings) {
  const { tokens, bad } = tokenizeExpr(expr);
  for (const gap of bad) errors.push({ line, msg: `Caractère invalide « ${gap} » dans l'expression` });
  for (const t of tokens) {
    if (t.type !== 'ident') continue;
    const isSensor = SENSOR_SET.has(t.value);
    if (KEYWORDS.has(t.value)) continue;
    const isMachine = MACHINE_SET.has(t.value);
    const isDefined = defined.has(t.value) || isMachine;
    if (!isDefined && !isSensor && !BARE_CHECK.test(t.value)) {
      warnings.push({ line, msg: `Variable « ${t.value} » utilisée avant d'être définie` });
    } else if (isSensor && !isDefined) {
      warnings.push({ line, msg: `Sonde « ${t.value} » lue sans « ask » préalable (valeur nominale en simulation)` });
    }
  }
  let depth = 0;
  for (const t of tokens) {
    if (t.value === '(') depth += 1;
    if (t.value === ')') depth -= 1;
    if (depth < 0) { errors.push({ line, msg: 'Parenthèse « ) » en trop' }); return; }
  }
  if (depth > 0) errors.push({ line, msg: 'Parenthèse « ( » non fermée' });
}

/** Validation propre aux conditions (gère and/or/not/time/alert nativement). */
function checkCond(condSrc, line, defined, errors, warnings) {
  const trimmed = condSrc.trim();
  if (ALERT_ATOM.test(trimmed) || APPROB_ATOM.test(trimmed)) return;
  checkExpr(condSrc, line, defined, errors, warnings);
}

const ANALYZE_CACHE_LIMIT = 50;
const analyzeCache = new Map();

/**
 * Analyse un programme HEL-Lang (spec Notion « commandes et règles validées »).
 * @returns {{errors:Array, warnings:Array, root:object, ordered:Array}}
 */
export function analyze(source, ctx = {}) {
  /* Appareils connus : la liste de base (spec.js) + ceux que l'hôte (le jeu) déclare avec leur
     puissance nominale (ctx.nominalPower, noms composés admis : « engine 2 »). */
  const hostDevices = (ctx.nominalPower && typeof ctx.nominalPower === 'object')
    ? Object.keys(ctx.nominalPower).filter((k) => k !== '*' && isDeviceName(k)) : [];
  const knownMachines = hostDevices.length ? new Set([...MACHINES, ...hostDevices]) : MACHINE_SET;
  const cacheKey = `${ctx.computer?.id ?? 'global'}\u0001${hostDevices.join('\u0002')}\u0001${source}`;
  const cached = analyzeCache.get(cacheKey);
  if (cached) {
    analyzeCache.delete(cacheKey);
    analyzeCache.set(cacheKey, cached);
    return cached;
  }
  const errors = [];
  const warnings = [];
  const { root, ordered, lines } = parseProgram(source);

  if (!source.trim()) warnings.push({ line: 1, msg: 'Programme vide — rien à tester' });

  for (const l of lines) {
    if (l.raw.includes('\t')) errors.push({ line: l.line, msg: 'Tabulation détectée — continuez avec 4 espaces' });
  }

  /* Passe 1 : enregistre les commandes personnalisées (appel possible avant la ligne de définition) */
  const commandDefs = new Map();
  for (const n of ordered) {
    if (n.kind !== 'createCommand') continue;
    if (commandDefs.has(n.name)) errors.push({ line: n.line, msg: `Commande personnalisée « ${n.name} » déjà définie` });
    const seen = new Set();
    for (const p of n.params) {
      if (seen.has(p)) errors.push({ line: n.line, msg: `Paramètre « ${p} » déclaré deux fois dans « ${n.name} »` });
      seen.add(p);
    }
    commandDefs.set(n.name, n.params);
  }

  const defined = new Set();
  const frames = [];

  const popTo = (indent, strict = false) => {
    while (frames.length && (strict ? frames[frames.length - 1].indent > indent : frames[frames.length - 1].indent >= indent)) frames.pop();
  };
  const hasFrame = (kinds) => frames.some((f) => kinds.includes(f.kind));

  let pendingCheck = false;

  for (const n of ordered) {
    if (n.orphanThen) {
      errors.push({ line: n.line, msg: n.orphanThen === 'double'
        ? '« then » en double — une seule branche then par condition'
        : n.orphanThen === 'while' || n.orphanThen === 'confirm'
          ? `« then … » après ${n.orphanThen} — la page ne définit pas cette construction`
          : '« then … » sans if / else if / else correspondant' });
    }
    if (n.indent % 4 !== 0) errors.push({ line: n.line, msg: 'Indentation par multiples de 4 espaces attendue' });
    const quotes = (n.text.match(/"/g) ?? []).length;
    if (quotes % 2 === 1) errors.push({ line: n.line, msg: 'Chaîne non terminée (guillemet ouvrant sans fermeture)' });

    if (!n.branchAction) popTo(n.indent, n.kind === 'else' || n.kind === 'elseIf');

    /* « if dif … » consomme le check courant (spec §1) */
    const bareCheck = n.condSrc != null && BARE_CHECK.test(n.condSrc.trim());

    const keepPending = n.kind === 'check' || n.kind === 'if' || n.kind === 'elseIf' || n.kind === 'else';
    if (!keepPending) pendingCheck = false;

    switch (n.kind) {
      case 'always': frames.push({ indent: n.indent, kind: 'always' }); break;
      case 'always-bad':
        errors.push({ line: n.line, msg: 'Syntaxe : always repeat [frequency(n)]' });
        break;
      case 'repeat':
        if (!Number.isFinite(n.n) || n.n < 1) errors.push({ line: n.line, msg: 'repeat (n) exige n ≥ 1' });
        if (n.n > 1000) errors.push({ line: n.line, msg: 'repeat borné à 1000 itérations' });
        frames.push({ indent: n.indent, kind: 'repeat' });
        break;
      case 'repeat-bad':
        errors.push({ line: n.line, msg: 'Syntaxe : repeat (10)' });
        break;
      case 'while':
        if (n.condSrc) checkCond(n.condSrc, n.line, defined, errors, warnings);
        frames.push({ indent: n.indent, kind: 'while' });
        break;
      case 'while-bad':
        errors.push({ line: n.line, msg: 'Syntaxe : while <condition>  ou  while "c" pressed' });
        break;
      case 'if':
      case 'elseIf':
        if (n.kind === 'elseIf') {
          const top = frames[frames.length - 1];
          if (!(top && (top.kind === 'if' || top.kind === 'elseIf') && top.indent === n.indent)) {
            errors.push({ line: n.line, msg: 'else if sans if correspondant' });
          }
        }
        if (bareCheck) {
          if (!pendingCheck) errors.push({ line: n.line, msg: `if « ${n.condSrc.trim()} » sans « check » immédiatement avant` });
        } else {
          checkCond(n.condSrc, n.line, defined, errors, warnings);
        }
        frames.push({ indent: n.indent, kind: n.kind });
        break;
      case 'else': {
        const eff = frames[frames.length - 1];
        if (eff && (eff.kind === 'if' || eff.kind === 'elseIf' || eff.kind === 'while' || eff.kind === 'confirm') && eff.indent === n.indent) {
          // if/else-if consommé par son else frère ; while-else autorisé par §12 (une occurrence)
          eff.kind = 'else';
        } else if (eff && eff.kind === 'else' && eff.indent === n.indent) {
          errors.push({ line: n.line, msg: 'else déjà présent pour ce if' });
        } else {
          errors.push({ line: n.line, msg: 'else sans if correspondant' });
        }
        frames.push({ indent: n.indent, kind: 'else' });
        break;
      }
      case 'check':
        checkExpr(n.left, n.line, defined, errors, warnings);
        checkExpr(n.right, n.line, defined, errors, warnings);
        pendingCheck = true;
        break;
      case 'check-bad':
        errors.push({ line: n.line, msg: n.msg ?? 'check invalide' });
        break;
      case 'ask':
        if (!SENSOR_SET.has(n.name)) {
          errors.push({ line: n.line, msg: `Composant « ${n.name} » inconnu — composants lisibles : ${SENSORS.map((s) => s.name).join(', ')}` });
        } else {
          defined.add(n.name);
          defined.add(`last_${n.name}`);
        }
        break;
      case 'ask-bad':
        errors.push({ line: n.line, msg: 'Syntaxe : ask <composant>' });
        break;
      case 'assign':
        checkCond(n.exprSrc, n.line, defined, errors, warnings);
        defined.add(n.name);
        break;
      case 'start':
      case 'stop':
        if (!knownMachines.has(n.machine)) {
          errors.push({ line: n.line, msg: `Machine « ${n.machine} » inconnue — connues : ${[...knownMachines].join(', ')}` });
        } else if (Array.isArray(ctx.computer?.components)
                   && !ctx.computer.components.some((c) => c.machineKey === n.machine)) {
          warnings.push({ line: n.line, msg: `« ${n.machine} » n'est pas installé sur ${ctx.computer.name} (commande inerte en simulation)` });
        }
        break;
      case 'machine-bad':
        errors.push({ line: n.line, msg: 'Syntaxe : start <machine> | stop <machine>' });
        break;
      case 'put': {
        if (n.machine && /^[A-Za-z_]\w*$/.test(n.machine) && !MACHINE_SET.has(n.machine) && SENSOR_SET.has(n.machine) === false) {
          /* put sur une propriété de composant : la cible n'est pas forcément une MACHINE  */
        }
        checkCond(n.exprSrc, n.line, defined, errors, warnings);
        break;
      }
      case 'put-bad':
        errors.push({ line: n.line, msg: 'Syntaxe : put <prop>(<cible>) to (<valeur>)' });
        break;
      case 'power': {
        /* x%/y% power <cible> (<sortie'>) — nominal fourni par la machine (ctx.nominalPower) */
        if (n.outPrime) defined.add(`${n.name}'`); else defined.add(n.name);
        break;
      }
      case 'power-bad':
        errors.push({ line: n.line, msg: 'Syntaxe : x% power <appareil> (<sortie′>) — ex. x% power engine(x′)' });
        break;
      case 'sup':
        if (defined.size && !defined.has(n.name)) warnings.push({ line: n.line, msg: `sup « ${n.name} » : variable jamais affectée dans ce code` });
        break;
      case 'sup-bad':
        errors.push({ line: n.line, msg: 'Syntaxe : sup <variable>' });
        break;
      case 'send':
        checkCond(n.exprSrc, n.line, defined, errors, warnings);
        if (n.target !== 'network' && !isIpLike(n.target)) {
          errors.push({ line: n.line, msg: `Destinataire « ${n.target} » invalide (attendu : computer ou une adresse chiffrée)` });
        }
        break;
      case 'send-bad':
        errors.push({ line: n.line, msg: n.msg ?? 'send exige un texte ou une valeur' });
        break;
      case 'respond':
      case 'reply':
        checkCond(n.exprSrc, n.line, defined, errors, warnings);
        break;
      case 'receive':
        break;
      case 'receiveOnly':
        for (const type of n.types) {
          if (!MESSAGE_TYPES.has(type)) warnings.push({ line: n.line, msg: `Type de message « ${type} » inconnu — attendus : message, alert, approb` });
        }
        break;
      case 'receive-bad':
        errors.push({ line: n.line, msg: 'Syntaxe : receive [only wtd (message, alert) [from (ip)]]' });
        break;
      case 'wait':
        if (n.durTicks == null && n.condSrc) {
          const { atoms } = splitBool(n.condSrc);
          for (const atom of atoms) {
            const t = atom.trim();
            if (TIME_ATOM.test(t)) continue;
            if (ALERT_ATOM.test(t)) continue;
            if (BARE_CHECK.test(t)) { errors.push({ line: n.line, msg: 'wait(…) avec un comparateur nu : écrivez la comparaison complète (wait(temp=650))' }); continue; }
            checkCond(t.replace(/^\((.*)\)$/s, '$1'), n.line, defined, errors, warnings);
          }
          if (n.suffix && !/^=$|=|>=|<=/.test(n.condSrc)) {
            // suffixe pertinent seulement sur une égalité
            if (!/(^|[^=<>!])=([^=]|$)/.test(n.condSrc) && !/(=>|<=|>=)/.test(n.condSrc)) {
              warnings.push({ line: n.line, msg: `Suffix « ${n.suffix} » sans égalité — comparateur inchangé` });
            }
          }
        }
        break;
      case 'wait-bad':
        errors.push({ line: n.line, msg: n.msg ?? 'wait invalide' });
        break;
      case 'unwait':
        break;
      case 'unwait-bad':
        errors.push({ line: n.line, msg: 'Syntaxe : unwait "2"' });
        break;
      case 'break':
        if (!hasFrame(['always', 'repeat', 'while'])) errors.push({ line: n.line, msg: 'break en dehors d’une boucle' });
        break;
      case 'continue':
        if (!hasFrame(['always', 'repeat', 'while'])) errors.push({ line: n.line, msg: 'continue en dehors d’une boucle' });
        break;
      case 'pause':
      case 'resume':
        if (!hasFrame(['always', 'repeat', 'while'])) errors.push({ line: n.line, msg: `${n.kind} en dehors d’une boucle` });
        break;
      case 'return':
        if (!hasFrame(['command'])) errors.push({ line: n.line, msg: 'return en dehors d’une commande personnalisée' });
        if (n.exprSrc) checkCond(n.exprSrc, n.line, defined, errors, warnings);
        break;
      case 'createCommand': {
        const params = commandDefs.get(n.name) ?? n.params;
        for (const p of params) defined.add(p);
        frames.push({ indent: n.indent, kind: 'command' });
        break;
      }
      case 'create-bad':
        errors.push({ line: n.line, msg: 'Syntaxe : create command nom (paramètres)' });
        break;
      case 'call':
        if (!commandDefs.has(n.name)) {
          errors.push({ line: n.line, msg: `Commande personnalisée « ${n.name} » inconnue (create command attendu)` });
        } else {
          const params = commandDefs.get(n.name);
          if (n.argsSrc.length !== params.length) {
            const missing = Math.max(0, params.length - n.argsSrc.length);
            const extra = Math.max(0, n.argsSrc.length - params.length);
            if (missing) errors.push({ line: n.line, msg: `Commande « ${n.name} » : ${missing} paramètre(s) obligatoire(s) manquant(s)` });
            if (extra) errors.push({ line: n.line, msg: `Commande « ${n.name} » : ${extra} paramètre(s) en trop (aucun défaut)` });
          }
          for (const arg of n.argsSrc) checkExpr(arg, n.line, defined, errors, warnings);
        }
        break;
      case 'approb':
        if (!n.action) errors.push({ line: n.line, msg: 'approb exige une action à transmettre' });
        break;
      case 'approb-bad':
        errors.push({ line: n.line, msg: 'Syntaxe : approb <action> [to <ip>]' });
        break;
      case 'confirm':
        frames.push({ indent: n.indent, kind: 'confirm' });
        break;
      case 'confirm-bad':
        errors.push({ line: n.line, msg: 'Syntaxe : confirm [(150)]' });
        break;
      case 'log':
        checkCond(n.exprSrc, n.line, defined, errors, warnings);
        break;
      case 'log-bad':
        errors.push({ line: n.line, msg: 'Syntaxe : log "texte" | log <variable>' });
        break;
      case 'show':
        checkCond(n.exprSrc, n.line, defined, errors, warnings);
        break;
      case 'showLog':
      case 'clearLog':
      case 'clearScreen':
        break;
      case 'unknown':
        errors.push({ line: n.line, msg: 'Syntax unknown and undefined.' });
        break;
      default:
        break;
    }
  }

  /* Corps de bloc attendu après un opener */
  for (let i = 0; i < ordered.length - 1; i++) {
    const n = ordered[i];
    if (!BLOCK_OPENERS.has(n.kind)) continue;
    if (n.thenBranch?.length) continue; // corps « then » (inline ou bloc) déjà présent
    if (n.inlinePopped) continue;       // « else » qui a adopté l'instruction suivante
    const next = ordered[i + 1];
    if (next.indent <= n.indent) {
      errors.push({ line: next.line, msg: `Bloc attendu après « ${n.text.split(' ').slice(0, 2).join(' ')} … » — indenter de 4 espaces` });
    }
  }

  const result = { errors, warnings, root, ordered };
  if (analyzeCache.size >= ANALYZE_CACHE_LIMIT) analyzeCache.delete(analyzeCache.keys().next().value);
  analyzeCache.set(cacheKey, result);
  return result;
}

/* ───────────────────────────────────────────────────────────
   5. Simulation (réservée au bouton TEST)

   La spec autorise « wait(cond) » avec interruptions ; en mode
   TEST on avance le temps par sauts de ticks jusqu'à résolution
   (borné à WAIT_MAX_TICKS). Les lignes restent séquencées et
   déterministes — les sondes dérivent comme dans le jeu.
   ─────────────────────────────────────────────────────────── */

const SENSOR_FORMAT = {
  temp: (v) => `${v.toFixed(0)} °C`,
  pressure: (v) => `${v.toFixed(2)} bar`,
  fuel: (v) => `${v.toFixed(1)} %`,
  hull: (v) => `${v.toFixed(1)} %`,
  o2: (v) => `${v.toFixed(1)} %`,
  motion: (v) => (v >= 0.5 ? '1' : '0'),
  voltage: (v) => `${v.toFixed(1)} V`,
};
const formatSensor = (name, v) => (SENSOR_FORMAT[name] ?? ((x) => String(round2(x))))(v);
const numberToText = (v) => { const n = round2(num(v)); return Number.isInteger(n) ? String(n) : String(n); };
const valueToText = (v) => (typeof v === 'number' ? numberToText(v) : String(v));
const normalizeText = (s) => String(s).trim().replace(/\s+/g, ' ');

export function createSensorState() {
  const map = new Map();
  for (const s of SENSORS) map.set(s.name, s.baseline);
  return map;
}

/** Fait « vivre » la sonde d'un cran (dérive lente, biais utile à la démo thermique). */
export function readSensor(state, name) {
  let v = state.get(name) ?? 0;
  switch (name) {
    case 'temp':     v += 3 + Math.random() * 5.5; break;   // chauffe progressivement
    case 'pressure': v += (Math.random() - 0.5) * 0.04; break;
    case 'fuel':     v = Math.max(0, v - 0.03); break;
    case 'hull':     break;                                  // structure stable
    case 'o2':       v += (Math.random() - 0.5) * 0.05; break;
    case 'motion':   v = Math.random() < 0.12 ? 1 : 0; break;
    case 'voltage':  v += (Math.random() - 0.5) * 0.2; break;
    default: break;
  }
  const nv = round2(v);
  state.set(name, nv);
  return nv;
}

/** Variante silencieuse utilisée pendant les sauts de ticks des waits. */
function hiddenDrift(state) {
  for (const s of SENSORS) {
    const v = state.get(s.name) ?? s.baseline;
    let nv = v;
    switch (s.name) {
      case 'temp':     nv = v + 2.2 + Math.random() * 3.4; break;
      case 'pressure': nv = v + (Math.random() - 0.5) * 0.03; break;
      case 'fuel':     nv = Math.max(0, v - 0.012); break;
      case 'o2':       nv = v + (Math.random() - 0.5) * 0.04; break;
      case 'motion':   nv = Math.random() < 0.12 ? 1 : 0; break;
      case 'voltage':  nv = v + (Math.random() - 0.5) * 0.15; break;
      default: break;
    }
    state.set(s.name, round2(nv));
  }
}

const ALERT_RE = /^(alert|message)\s+from\s+([\d.]+)$/i;
const APPROB_RE = /^message\s+approb\s+(.+)$/i;

function inboxHas(st, type, from) {
  return st.inbox.some((m) => m.type === type && (!from || m.from === from));
}

/** Sépare au niveau 0 sur le mot-clé `word` (and / or), en respectant chaînes et parenthèses. */
function splitTopLevel(src, word) {
  const parts = [];
  let cur = '', depth = 0, inString = false;
  const isWordEdge = (c) => !c || /[^A-Za-z0-9_]/.test(c);
  for (let i = 0; i < src.length; i++) {
    const c = src[i];
    if (c === '"') { inString = !inString; cur += c; continue; }
    if (!inString) {
      if (c === '(') { depth += 1; cur += c; continue; }
      if (c === ')') { depth -= 1; cur += c; continue; }
      if (/[A-Za-z]/.test(c) && depth === 0) {
        const rest = src.slice(i);
        if (rest.startsWith(word) && isWordEdge(rest[word.length]) && isWordEdge(src[i - 1])) {
          parts.push(cur.trim());
          cur = '';
          i += word.length - 1;
          continue;
        }
      }
    }
    cur += c;
  }
  if (cur.trim()) parts.push(cur.trim());
  return parts;
}

/** Conditions logiques de haut niveau : or (priorité faible) / and / not. */
function evalBool(src, st) {
  const orParts = splitTopLevel(src, 'or');
  if (orParts.length > 1) return orParts.some((p) => truthy(evalBool(p, st))) ? 1 : 0;
  const andParts = splitTopLevel(src, 'and');
  if (andParts.length > 1) return andParts.every((p) => truthy(evalBool(p, st))) ? 1 : 0;
  const t = src.trim();
  if (/^not\b/.test(t)) return truthy(evalBool(t.replace(/^not\s+/, ''), st)) ? 0 : 1;
  return evalAtom(t, st);
}

/** Évalue un atome : alert / message approb / check nu / expression brute. */
function evalAtom(src, st) {
  const t = src.trim();
  const m = ALERT_RE.exec(t);
  if (m) return inboxHas(st, m[1].toLowerCase(), m[2]) ? 1 : 0;
  const a = APPROB_RE.exec(t);
  if (a) {
    const lr = st.lastReceived;
    if (!lr) return 0;
    const want = normalizeText(a[1]);
    if (lr.type === 'message' && normalizeText(lr.text) === normalizeText(`approb ${want}`)) return 1;
    return lr.type === 'approb' && normalizeText(lr.text) === want ? 1 : 0;
  }
  if (BARE_CHECK.test(t)) {
    const check = st.pendingCheck;
    st.pendingCheck = null; // un check ne sert qu'une fois
    if (!check) throw Object.assign(new Error(`« if ${t} » sans « check » immédiatement avant`), {});
    const l = evaluate(check.left, st);
    const r = evaluate(check.right, st);
    return compare(t, l, r);
  }
  return evaluate(t, st);
}

/** Évalue une condition, avec gestion native de alert/approb/check nu et de and/or/not au niveau réseau. */
function evalCondition(src, st) {
  return evalBool(String(src).trim(), st);
}

/** Compare les wait-atoms du type time avec parenthèses = secondes, sans parenthèses = ticks. */
function rewriteWaitSuffix(condSrc, suffix) {
  if (!suffix) return condSrc;
  const target = suffix === '+' ? '=>' : '=<';
  let depth = 0, inString = false;
  for (let i = 0; i < condSrc.length; i++) {
    const c = condSrc[i];
    if (c === '"') inString = !inString;
    else if (!inString) {
      if (c === '(') depth += 1;
      else if (c === ')') depth -= 1;
      else if (c === '=' && depth === 0) {
        const prev = condSrc[i - 1], next = condSrc[i + 1];
        if (prev === '!' || prev === '<' || prev === '>' || prev === '=' || next === '=') continue;
        return condSrc.slice(0, i) + target + condSrc.slice(i + 1);
      }
    }
  }
  return condSrc; // déjà un comparateur explicite — on ne touche à rien
}

function collectCommands(nodes, map) {
  for (const n of nodes) {
    if (n.kind === 'createCommand') map.set(n.name, { params: n.params, children: n.children, line: n.line });
    if (n.children?.length) collectCommands(n.children, map);
  }
}

const ReturnSignal = (value) => ({ __return: value });
const BreakSignal  = () => ({ __break: true });
const ContinueSignal = () => ({ __continue: true });

const clamp1000 = (v) => { const n = num(v); return Math.max(-1000, Math.min(1000, Number.isFinite(n) ? n : 0)); };
const nominalOf = (st, machine) => {
  const table = st.nominalPower;
  const raw = (table && typeof table === 'object' && (table[machine] ?? table['*']));
  const v = Number.isFinite(raw) ? raw : (st.defaultNominalPower ?? 2000);
  return Number.isFinite(v) && v > 0 ? v : 2000;
};

function createRuntimeState(ctx) {
  const sensors = createSensorState();
  const machines = new Map(MACHINES.map((m) => [m, 'off'])); // engine = on / while engine = on (spec S12)
  /* Joystick du joueur (manette) : injecté par l'hôte (jeu / tests). Défaut : axes à 0. */
  const jx = clamp1000(ctx?.joystick?.x ?? ctx?.joystickX ?? 0);
  const jy = clamp1000(ctx?.joystick?.y ?? ctx?.joystickY ?? 0);
  sensors.set('x', jx);
  sensors.set('y', jy);
  return {
    powers: new Map(),          // puissances en cours par appareil (MAJ par « x% power »)
    nominalPower: (ctx?.nominalPower && typeof ctx.nominalPower === 'object') ? { ...ctx.nominalPower } : {},
    defaultNominalPower: Number.isFinite(ctx?.defaultNominalPower) ? ctx.defaultNominalPower : 2000,
    sensors,
    machines,
    vars: new Map(),
    primeScope: null,
    lastReturn: undefined,
    localIp: ctx.computer?.ip ?? '166.016.900',
    emit: ctx.emit,
    signal: ctx.signal,
    evt: typeof ctx.onEvent === 'function' ? (obj) => { try { ctx.onEvent(obj); } catch { /* atelier isolé */ } } : null,
    paceMs: ctx.paceMs ?? 0,
    cyclePauseMs: ctx.cyclePauseMs ?? 0,
    steps: 0,
    outputs: 0,
    effectCount: 0,
    failed: false,
    ticks: 0,
    elapsedTicks: 0,
    pendingCheck: null,
    pendingApprobs: [],
    approbs: [],
    inbox: Array.isArray(ctx.fakeInbox) ? ctx.fakeInbox.map((m) => ({ ...m })) : [],
    lastReceived: null,
    log: [],
    loopStack: [],
    obsCount: 0,
    keyPresses: new Map(),
    activeWait: null,
    commands: new Map(),
    onClearScreen: typeof ctx.onClearScreen === 'function' ? ctx.onClearScreen : null,
  };
}

const formatShow = (expr, raw) => {
  const trimmed = String(expr).trim();
  if (/^[A-Za-z_]\w*$/.test(trimmed) && typeof raw === 'number') {
    const name = trimmed;
    return `${name} = ${SENSOR_SET.has(name) ? formatSensor(name, raw) : numberToText(raw)}`;
  }
  if (RAW_STRING_RE.test(trimmed)) return unquote(trimmed);
  return typeof raw === 'number' ? numberToText(raw) : String(raw);
};
const RAW_STRING_RE = /^"(?:[^"\\]|\\.)*"$/;

const obs = (st) => st.obsCount ?? 0;


async function execBlock(nodes, st, paceMs) {
  for (let i = 0; i < nodes.length; i++) {
    if (st.signal?.aborted || st.failed) return;
    const node = nodes[i];
    st.steps++;
    if (st.evt) st.evt({ type: 'line', line: node.line, kind: node.kind, text: node.text });
    if (st.steps > 500) {
      st.emit('err', `Error at line ${node.line}: Limite de sécurité — 500 opérations simulées`);
      st.log.push({ tick: st.ticks, text: `Limite de sécurité atteinte (ligne ${node.line})` });
      if (st.evt) st.evt({ type: 'error', line: node.line, message: 'Limite de sécurité : 500 opérations' });
      st.failed = true;
      return;
    }
    if (node.orphanThen) {
      st.emit('err', `Error at line ${node.line}: « then » sans if / else if / else / while correspondant`);
      st.log.push({ tick: st.ticks, text: `Erreur ligne ${node.line} : « then » orphelin` });
      if (st.evt) st.evt({ type: 'error', line: node.line, message: '« then » orphelin' });
      st.failed = true;
      return;
    }
    try {
      const skip = await execNode(node, nodes, i, st);
      i += skip;
    } catch (error) {
      if (error?.__return !== undefined || error?.__break || error?.__continue) throw error;
      const line = error?.line ?? node.line;
      const message = error?.message ?? String(error);
      st.emit('err', `Error at line ${line}: ${message}`);
      st.log.push({ tick: st.ticks, text: `Erreur ligne ${line} : ${message}` });
      if (st.evt) st.evt({ type: 'error', line, message });
      st.failed = true;
      return;
    }
    if (paceMs) await sleep(paceMs, st.signal).catch(() => {});
  }
}

/** Marque le corps d'une interruption utile ou le signale (spec §6 : « Command useless »). */
async function execInterrupt(interruptNode, st) {
  const before = obs(st);
  await execBlock(bodyOf(interruptNode), st, st.paceMs);
  if (st.failed) return true;
  if (obs(st) <= before) {
    st.emit('warn', `Command useless at line ${interruptNode.line}.`);
    st.log.push({ tick: st.ticks, text: `Command useless at line ${interruptNode.line}.` });
    if (st.evt) st.evt({ type: 'warn', line: interruptNode.line, message: 'Command useless' });
  }
  return true;
}

async function execWait(node, siblings, index, st) {
  const interrupts = [];
  let consumed = 0;
  for (let j = index + 1; j < siblings.length; j++) {
    if (siblings[j].kind === 'if') { interrupts.push(siblings[j]); consumed += 1; } else break;
  }
  let pos = node.loopPos;
  if (pos == null) {
    pos = 0;
    for (let j = 0; j <= index; j++) if (siblings[j].kind === 'wait') pos += 1;
  }

  const prevElapsed = st.elapsedTicks ?? 0;
  st.elapsedTicks = 0;
  st.activeWait = { pos, cancelled: false, fired: new Set() };

  let condSrc = node.condSrc;
  if (condSrc && node.suffix) condSrc = rewriteWaitSuffix(condSrc, node.suffix);
  const maxTicks = node.durTicks != null ? Math.max(1, Math.ceil(node.durTicks)) : WAIT_MAX_TICKS;

  let satisfied = false;
  for (let tick = 1; tick <= maxTicks; tick++) {
    st.ticks += 1;
    st.elapsedTicks += 1;
    hiddenDrift(st.sensors);
    for (const sensor of SENSORS) {
      const name = sensor.name;
      const old = st.vars.get(name);
      const now = st.sensors.get(name);
      if (old !== undefined) {
        st.vars.set(`last_${name}`, old);
        st.vars.set(name, now);
      }
    }
    if (st.signal?.aborted || st.failed) break;

    /* Déclencheurs d'interruption (spec §6/§12) */
    for (const interrupt of interrupts) {
      if (st.activeWait.fired.has(interrupt)) continue; // déclenchement unique par wait
      let value = 0;
      try { value = truthy(evalCondition(interrupt.condSrc, st)); } catch { value = 0; }
      if (value) { st.activeWait.fired.add(interrupt); await execInterrupt(interrupt, st); }
    }
    if (st.signal?.aborted || st.failed) break;

    if (node.durTicks != null) {
      if (tick >= node.durTicks) satisfied = true;
    } else if (condSrc) {
      try { satisfied = truthy(evalCondition(condSrc, st)); } catch (error) {
        const line = node.line;
        st.emit('err', `Error at line ${line}: ${error?.message ?? error}`);
        st.log.push({ tick: st.ticks, text: `Erreur ligne ${line} : ${error?.message ?? error}` });
        if (st.evt) st.evt({ type: 'error', line, message: String(error?.message ?? error) });
        st.failed = true;
        break;
      }
    } else satisfied = true;

    if (satisfied || st.activeWait?.cancelled) break;
    if (tick % 250 === 0) await sleep(0, st.signal).catch(() => {});
  }

  const wasCancelled = st.activeWait?.cancelled === true;
  const effective = st.elapsedTicks;
  st.activeWait = null;
  st.elapsedTicks = prevElapsed;
  if (!satisfied && node.durTicks == null && !st.failed && !wasCancelled) {
    st.emit('dim', `wait non résolue après ${WAIT_MAX_TICKS} ticks (simulation limitée) — le programme continue`);
    st.log.push({ tick: st.ticks, text: `wait ligne ${node.line} : borne de simulation atteinte` });
  }
  if (st.evt) st.evt({ type: 'wait', line: node.line, ticks: effective });
  return consumed;
}

async function execLoop(node, st, body, maxIterations) {
  const record = { kind: node.kind, paused: false };
  st.loopStack.push(record);
  let iterations = 0;
  let outcome = 'end';
  try {
    const test = typeof body.test === 'function' ? body.test : null;
    for (;;) {
      if (st.signal?.aborted || st.failed) { outcome = 'end'; break; }
      if (++iterations > maxIterations) { outcome = 'limit'; break; }
      if (record.paused) { st.ticks += 1; continue; }
      if (test && !test()) { outcome = 'end'; break; }
      try {
        await execBlock(node.children, st, st.paceMs);
      } catch (signal) {
        if (signal?.__continue) { /* itération suivante */ }
        else if (signal?.__break) { outcome = 'break'; break; }
        else throw signal;
      }
    }
    return outcome;
  } finally {
    st.loopStack.pop();
  }
}

async function execNode(node, siblings, index, st) {
  const emit = st.emit;
  const evt = st.evt;

  switch (node.kind) {
    case 'always': {
      const record = { kind: 'always', paused: false };
      st.loopStack.push(record);
      for (let c = 1; c <= SIM_CYCLES && !st.failed; c++) {
        if (st.signal?.aborted) break;
        emit('dim', `──── cycle simulé ${c}/${SIM_CYCLES} (cadence nominale, temps accéléré) ────`);
        if (evt) evt({ type: 'cycle', cycle: c });
        if (record.paused) continue;
        try {
          await execBlock(node.children, st, st.paceMs);
        } catch (signal) {
          if (signal?.__continue) { /* cycle suivant */ }
          else if (signal?.__break) break;
          else throw signal;
        }
        if (st.cyclePauseMs && c < SIM_CYCLES) await sleep(st.cyclePauseMs, st.signal).catch(() => {});
      }
      st.loopStack.pop();
      return 0;
    }

    case 'repeat':
      await execLoop(node, st, { test: () => true }, Math.min(Math.max(1, node.n ?? 1), 1000));
      return 0;

    case 'while':
      if (node.key != null) {
        const key = String(node.key).toLowerCase();
        if (!st.keyPresses.has(key)) st.keyPresses.set(key, KEY_PRESS_CYCLES);
        await execLoop(node, st, {
          test: () => {
            const left = st.keyPresses.get(key) ?? 0;
            if (left <= 0) return false;
            st.keyPresses.set(key, left - 1);
            st.ticks += 1;
            return true;
          },
        }, 1000);
      } else {
        const outcome = await execLoop(node, st, { test: () => truthy(evalCondition(node.condSrc, st)) }, 500);
        /* « else » après while : exécuté une seule fois quand la condition devient fausse (§12) — jamais après break */
        if (outcome !== 'break') {
          const next = siblings[index + 1];
          if (next?.kind === 'else') {
            await execBlock(next.children, st, st.paceMs);
            return 1;
          }
        }
      }
      return 0;

    case 'if':
    case 'elseIf': {
      if (node.kind === 'elseIf') return 0; // consommé par la chaîne du if parent
      return execConditional(node, siblings, index, st);
    }

    case 'else':
      return 0; // consommé par le if/elseIf/while/confirm frère

    case 'check':
      st.pendingCheck = { left: node.left, right: node.right };
      if (evt) evt({ type: 'check', line: node.line, left: node.left, right: node.right });
      return 0;

    case 'assign': {
      const value = evaluate(node.exprSrc, st);
      /* Historique automatique (spec §3) : contexte d'échantillonnage (ask) uniquement */
      st.vars.set(node.name, value);
      if (MACHINE_SET.has(node.name)) st.machines.set(node.name, valueToText(value)); // les machines sont lisibles comme des variables (engine = on)
      st.effectCount++;
      if (evt) evt({ type: 'set', line: node.line, name: node.name, value });
      return 0;
    }

    case 'sup':
      st.vars.set(node.name, undefined);
      emit('dim', `[variable] ${node.name} — valeur supprimée (la variable existe toujours)`);
      if (evt) evt({ type: 'sup', line: node.line, name: node.name });
      return 0;

    case 'ask': {
      const value = readSensor(st.sensors, node.name);
      const old = st.vars.get(node.name);
      if (old !== undefined) st.vars.set(`last_${node.name}`, old);
      else st.vars.set(`last_${node.name}`, value); // premier ask : pas de fausse alerte
      st.vars.set(node.name, value);
      st.effectCount++;
      emit('dim', `[sonde] ${node.name} ← ${formatSensor(node.name, value)}`);
      if (evt) evt({ type: 'ask', line: node.line, name: node.name, value });
      return 0;
    }

    case 'start':
      st.machines.set(node.machine, 'on');
      emit('machine', `${node.machine.toUpperCase()} → START`);
      st.effectCount++; st.obsCount++;
      if (evt) evt({ type: 'machine', line: node.line, machine: node.machine, action: 'start' });
      return 0;

    case 'stop':
      st.machines.set(node.machine, 'off');
      emit('machine', `${node.machine.toUpperCase()} → STOP`);
      st.effectCount++; st.obsCount++;
      if (evt) evt({ type: 'machine', line: node.line, machine: node.machine, action: 'stop' });
      return 0;

    case 'put': {
      const value = evaluate(node.exprSrc, st);
      const targetLabel = node.prop ? `${node.prop}(${node.machine})` : node.machine;
      emit('machine', `PUT ${targetLabel} ← ${valueToText(value)}`);
      st.effectCount++; st.obsCount++;
      if (evt) evt({ type: 'machine', line: node.line, machine: node.machine, action: 'put', value });
      return 0;
    }

    case 'power': {
      /* x% / y% power <cible> (<sortie′>) — proportionnelle : |axe|/1000 × nominale */
      const axisValue = num(st.sensors.get(node.axis) ?? 0);
      const nominal = nominalOf(st, node.machine);
      const eff = round2(nominal * Math.abs(axisValue) / 1000);
      st.powers.set(node.machine, eff);
      emit('machine', `${String(node.machine).toUpperCase()} → POWER ${numberToText(eff)}`);
      st.effectCount++; st.obsCount++;
      if (evt) evt({ type: 'machine', line: node.line, machine: node.machine, action: 'power', value: eff });
      /* portée prime : x′ = valeur calculée (lisible ensuite, comme après une commande) */
      const prime = new Map(st.primeScope ?? []);
      prime.set(node.name, eff);
      st.primeScope = prime;
      if (!node.outPrime) st.vars.set(node.name, eff);
      return 0;
    }


    case 'send':
    case 'respond':
    case 'reply': {
      const isRespond = node.kind === 'respond';
      const isReply = node.kind === 'reply';
      const text = valueToText(evaluate(node.exprSrc, st));
      let target = isRespond ? 'network' : (node.target ?? 'network');
      if (isReply) {
        if (st.lastReceived?.from) target = st.lastReceived.from;
        else emit('warn', 'reply sans message reçu — diffusion à tout le réseau');
      }
      const type = isRespond || isReply ? 'message' : node.type;
      const targetLabel = target === 'network' ? 'réseau (diffusion)' : `${target}`;
      emit('tx', `${st.localIp} → ${targetLabel} : « ${text} » (${type})`);
      st.outputs++;
      st.effectCount++; st.obsCount++;
      if (node.frequency) emit('dim', `(fréquence ${node.frequency} ignorée en simulation TEST — la cadence réelle dépend du contexte)`);
      if (evt) evt({ type: 'send', line: node.line, message: text, to: target, messageType: type });
      return 0;
    }

    case 'receive':
    case 'receiveOnly': {
      const types = node.kind === 'receiveOnly' ? node.types : null;
      const from = node.kind === 'receiveOnly' ? node.from : null;
      const matches = st.inbox.filter((m) => (!types || types.includes(m.type)) && (!from || m.from === from));
      const discarded = st.inbox.length - matches.length;
      if (discarded) emit('dim', `[réseau] ${discarded} message(s) hors filtre ignoré(s) (non conservés)`);
      st.inbox = []; // reçoit = consomme ; les hors-filtre ne sont pas conservés (spec §5)
      if (matches.length === 0) {
        if (!discarded) emit('dim', `[réseau] aucun message${types ? ` (filtre : ${types.join(', ')})` : ''} — boîte de réception vide`);
        return 0;
      }
      st.lastReceived = matches[matches.length - 1];
      emit('tx', `[réseau] ← ${st.lastReceived.type} de ${st.lastReceived.from} : « ${st.lastReceived.text} »${matches.length > 1 ? ` (+${matches.length - 1} omis)` : ''}`);
      if (evt) evt({ type: 'recv', line: node.line, message: st.lastReceived.text, from: st.lastReceived.from, messageType: st.lastReceived.type });
      return 0;
    }

    case 'wait':
      return execWait(node, siblings, index, st);

    case 'unwait':
      if (st.activeWait && st.activeWait.pos === node.index && !st.activeWait.cancelled) st.obsCount++; // une annulation effective EST l'effet recherché
      if (st.activeWait && st.activeWait.pos === node.index) {
        st.activeWait.cancelled = true;
        emit('dim', `[attente] unwait "${node.index}" — attente annulée`);
      } else {
        emit('dim', `[attente] unwait "${node.index}" — aucun effet (attente terminée ou numéro inexistant)`);
      }
      return 0;

    case 'break':
      throw BreakSignal();
    case 'continue':
      throw ContinueSignal();

    case 'pause': {
      const loop = [...st.loopStack].reverse().find((l) => !l.paused);
      if (loop) loop.paused = true;
      return 0;
    }
    case 'resume': {
      const loop = [...st.loopStack].reverse().find((l) => l.paused);
      if (loop) loop.paused = false;
      return 0;
    }

    case 'return': {
      const value = node.exprSrc ? evaluate(node.exprSrc, st) : 0;
      throw ReturnSignal(value);
    }

    case 'createCommand':
      return 0; // déclaration consommée par le pré-collecteur

    case 'call':
      return execCall(node, st);

    case 'approb': {
      const action = normalizeText(node.action);
      const record = { id: st.approbs.length + 1, action, target: node.target, tick: st.ticks, resolved: false };
      st.approbs.push(record);
      st.pendingApprobs.push(record);
      st.log.push({ tick: st.ticks, text: `demande approb envoyée : ${action}` });
      const targetLabel = node.target === 'network' ? 'réseau (diffusion)' : node.target;
      emit('tx', `${st.localIp} → ${targetLabel} : « approb ${action} » (message)`);
      st.outputs++;
      st.effectCount++; st.obsCount++;
      /* La demande est transmise comme un message (page §12) : le destinataire filtre sur « message » */
      if (evt) evt({ type: 'send', line: node.line, message: `approb ${action}`, to: node.target, messageType: 'message' });
      return 0;
    }

    case 'confirm': {
      const pending = [...st.pendingApprobs].reverse().find((r) => !r.resolved);
      if (!pending) { emit('warn', 'confirm sans approb préalable — ignorée'); return consumeElseSibling(siblings, index); }
      pending.resolved = true;
      st.ticks += CONFIRM_TICKS;
      st.elapsedTicks = (st.elapsedTicks ?? 0) + CONFIRM_TICKS;
      const ok = node.ticks == null || node.ticks >= CONFIRM_TICKS;
      if (ok) {
        const from = pending.target === 'network' ? '166.016.900' : pending.target;
        st.lastReceived = { from, type: 'message', text: 'DONE' };
        st.log.push({ tick: st.ticks, text: `confirmation reçue : ${pending.action}` });
        emit('ok', `[réseau] confirmation reçue (simulée) — ${pending.action}`);
        st.effectCount++; st.obsCount++;
        if (evt) evt({ type: 'confirm', line: node.line, action: pending.action, ok: true });
      } else {
        st.log.push({ tick: st.ticks, text: `confirmation absente — délai de ${node.ticks} ticks expiré (${pending.action})` });
        emit('warn', `confirm(${node.ticks}) — aucune confirmation dans le délai`);
        if (evt) evt({ type: 'confirm', line: node.line, action: pending.action, ok: false });
      }
      const skipped = consumeElseSibling(siblings, index);
      if (!ok) {
        const next = siblings[index + 1];
        if (next?.kind === 'else') await execBlock(next.children, st, st.paceMs);
      }
      return skipped;
    }

    case 'log': {
      const text = valueToText(evaluate(node.exprSrc, st));
      st.log.push({ tick: st.ticks, text });
      st.effectCount++; st.obsCount++;
      if (evt) evt({ type: 'log', line: node.line, text });
      return 0;
    }

    case 'showLog':
      if (st.log.length === 0) emit('out', '[journal] vide');
      else st.log.forEach((entry, i) => emit('out', `[log #${i + 1}] (tick ${entry.tick}) ${entry.text}`));
      return 0;

    case 'clearLog':
      st.log.length = 0;
      emit('dim', '[journal] activité effacée');
      return 0;

    case 'clearScreen':
      if (st.onClearScreen) st.onClearScreen();
      emit('dim', '(écran effacé)');
      st.obsCount++;
      return 0;

    case 'show': {
      const raw = evaluate(node.exprSrc, st);
      st.outputs++;
      const text = formatShow(node.exprSrc, raw);
      emit('out', `[sortie] ${text}`);
      st.effectCount++; st.obsCount++;
      if (evt) evt({ type: 'show', line: node.line, expr: node.exprSrc, value: raw, text });
      return 0;
    }

    case 'always-bad': case 'repeat-bad': case 'while-bad': case 'check-bad': case 'ask-bad':
    case 'machine-bad': case 'put-bad': case 'sup-bad': case 'send-bad': case 'receive-bad':
    case 'power-bad':
    case 'wait-bad': case 'unwait-bad': case 'create-bad': case 'approb-bad': case 'confirm-bad':
    case 'log-bad':
      return 0; // l'analyse statique a déjà émis le diagnostic précis

    default:
      throw Object.assign(new Error(`Syntax unknown and undefined.`), { line: node.line });
  }
}

/** Consomme l'éventuel « else » qui suit un confirm (les deux branches le réclament). */
function consumeElseSibling(siblings, index) {
  const next = siblings[index + 1];
  return next?.kind === 'else' ? 1 : 0;
}

/** Exécute un elseIf/else de tête de chaîne ciblée par execConditional. */
async function execConditional(node, siblings, index, st) {
  const st0 = st;
  /* Corps d'une branche = ses thenBranch (fusionnées, en ordre source) puis ses instructions résiduelles */
  const bodyFor = bodyOf;
  const cond = truthy(evalCondition(node.condSrc, st0));
  if (cond) {
    await execBlock(bodyFor(node), st0, st0.paceMs);
    return skipSiblingChain(siblings, index + 1);
  }
  // Cherche la première branche alternative prise
  let k = index + 1;
  let consumed = 0;
  while (k < siblings.length && (siblings[k].kind === 'elseIf' || siblings[k].kind === 'else')) {
    const candidate = siblings[k];
    if (candidate.kind === 'else') {
      await execBlock(candidate.children, st0, st0.paceMs);
      return (k - index);
    }
    if (truthy(evalCondition(candidate.condSrc, st0))) {
      await execBlock(bodyFor(candidate), st0, st0.paceMs);
      return (k - index) + skipSiblingChain(siblings, k + 1);
    }
    k += 1;
    consumed += 1;
  }
  return consumed;
}

function skipSiblingChain(siblings, from) {
  let n = 0;
  while (from + n < siblings.length && ['then', 'elseIf', 'else'].includes(siblings[from + n].kind)) n += 1;
  return n;
}

/** Corps d'une branche conditionnelle : thenBranch (fusionnées, ordre source) puis enfants restants. */
function bodyOf(n) {
  return n.thenBranch ? [...n.thenBranch, ...(n.children ?? [])].sort((a, b) => a.line - b.line) : (n.children ?? []);
}

/** Appel de commande personnalisée : contexte de variables séparé (spec §4). */
async function execCall(node, st) {
  const cmd = st.commands.get(node.name);
  if (!cmd) throw Object.assign(new Error(`Commande personnalisée « ${node.name} » inconnue`), { line: node.line });
  const values = node.argsSrc.map((arg) => evaluate(arg, st));
  const childScope = new Map();
  cmd.params.forEach((p, i) => childScope.set(p, values[i]));

  const prevVars = st.vars;
  const prevPrime = st.primeScope;
  const prevElapsed = st.elapsedTicks;
  const failedBefore = st.failed;

  st.vars = childScope;
  st.primeScope = null;
  st.elapsedTicks = 0;

  let returnValue;
  try {
    await execBlock(cmd.children, st, st.paceMs);
  } catch (signal) {
    if (signal?.__return !== undefined) returnValue = signal.__return;
    else { // Break/Continue ne remontent pas dans l'appelant
      if (signal?.__break || signal?.__continue) { /* ignoré */ returnValue = undefined; }
      else throw signal;
    }
  }

  const snapshot = new Map(childScope);   // valeurs internes exposées via temp'
  st.vars = prevVars;
  st.primeScope = snapshot;
  st.elapsedTicks = prevElapsed;
  st.lastReturn = returnValue;
  prevVars.set('result', returnValue ?? 0);

  /* Spec §4 : l'erreur d'une commande arrête LA COMMANDE, pas le programme principal */
  if (st.failed && !failedBefore) st.failed = false;

  if (st.evt) st.evt({ type: 'call', line: node.line, name: node.name, value: returnValue });
  return 0;
}

/**
 * Exécute le programme en mode simulation.
 * @param {object} program  — retour de parseProgram()
 * @param {object} ctx      — { computer, emit(type, text), signal, paceMs, cyclePauseMs, onEvent, onClearScreen, fakeInbox }
 */
export async function simulate(program, ctx) {
  const onEvent = typeof ctx.onEvent === 'function' ? ctx.onEvent : null;
  const emit = ctx.emit ?? (() => {});
  const st = createRuntimeState(ctx);
  collectCommands(program.root.children, st.commands);

  const evt = (obj) => st.evt?.(obj);
  evt({ type: 'program-start' });

  /* Pré-vol : un « then » sans hôte rend le programme invalide — rien n'est exécuté */
  const orphan = (program.ordered ?? []).find((n) => n.orphanThen);
  if (orphan) {
    const message = orphan.orphanThen === 'double' ? '« then » en double — une seule branche then par condition'
      : (orphan.orphanThen === 'while' || orphan.orphanThen === 'confirm') ? `« then … » après ${orphan.orphanThen} — construction non définie`
      : '« then … » sans if / else if / else correspondant';
    emit('err', `Error at line ${orphan.line}: ${message}`);
    st.log.push({ tick: st.ticks, text: `Erreur ligne ${orphan.line} : ${message}` });
    if (st.evt) st.evt({ type: 'error', line: orphan.line, message });
    evt({ type: 'done', ok: false, outputs: 0, aborted: false });
    return { ok: false, outputs: 0, aborted: false };
  }

  const topLevel = program.root.children;
  if (topLevel.length === 0) {
    emit('warn', 'Rien à exécuter — le programme est vide.');
  }

  await execBlock(topLevel, st, ctx.paceMs ?? 0);

  evt({ type: 'done', ok: !st.failed, outputs: st.outputs, aborted: Boolean(ctx.signal?.aborted) });
  return { ok: !st.failed, outputs: st.outputs, aborted: Boolean(ctx.signal?.aborted) };
}
