/* ═══════════════════════════════════════════════════════════
   HEL-Lang — coloration syntaxique pour l'éditeur
   Sortie : une chaîne HTML composée de <div class="line">…</div>
   (une ligne = une div, alignement garanti avec la gouttière).
   Aligné sur la page Notion « commandes et règles validées ».
   ═══════════════════════════════════════════════════════════ */

import { escapeHtml } from '../ui/dom.js';

const KEYWORDS = new Set([
  'always', 'repeat', 'while', 'break', 'continue', 'pause', 'resume',
  'if', 'else', 'then', 'check', 'dif', 'and', 'or', 'not', 'btwn',
  'ask', 'start', 'stop', 'put', 'sup', 'show', 'clear', 'log',
  'send', 'message', 'alert', 'respond', 'reply', 'receive', 'only', 'wtd', 'from',
  'always', 'wait', 'unwait', 'create', 'command', 'return',
  'approb', 'confirm', 'time', 'result',
  'screen', 'once',
]);
const FUNCTIONS = new Set(['frequency', 'simp', 'min', 'max', 'abs', 'random', 'btwn']);
const SENSORS   = new Set(['temp', 'pressure', 'fuel', 'hull', 'o2', 'motion', 'voltage']);
const MACHINES  = new Set(['engine', 'cooler', 'alarm', 'generator', 'airlock', 'lights', 'shields', 'reactor']);

const TOKEN_RE = /(#[^\n]*$)|("(?:[^"\\]|\\.)*"?)|(\b\d+(?:\.\d+)?\b)|([A-Za-z_][A-Za-z0-9_]*'?)|(=>|>=|<=|=<|==|!=|[><=+\-*/%()!,])/gm;

function classifyIdent(word) {
  if (KEYWORDS.has(word))  return 'tok-kw';
  if (FUNCTIONS.has(word)) return 'tok-fn';
  if (SENSORS.has(word))   return 'tok-var';
  if (MACHINES.has(word))  return 'tok-machine';
  return null; // identifiant utilisateur : couleur de base
}

function highlightLine(line) {
  let html = '';
  let lastIndex = 0;
  let match;
  TOKEN_RE.lastIndex = 0;
  while ((match = TOKEN_RE.exec(line))) {
    if (match.index > lastIndex) html += escapeHtml(line.slice(lastIndex, match.index));
    const [, comment, string, number, ident, operator] = match;
    if (comment !== undefined) {
      html += `<span class="tok-com">${escapeHtml(comment)}</span>`;
    } else if (string !== undefined) {
      const closed = /"(?:[^"\\]|\\.)*"$/.test(string);
      html += `<span class="${closed ? 'tok-str' : 'tok-str-err'}">${escapeHtml(string)}</span>`;
    } else if (number !== undefined) {
      html += `<span class="tok-num">${escapeHtml(number)}</span>`;
    } else if (ident !== undefined) {
      if (ident.endsWith("'")) {
        html += `<span class="tok-var">${escapeHtml(ident)}</span>`;
      } else {
        const cls = classifyIdent(ident);
        html += cls ? `<span class="${cls}">${escapeHtml(ident)}</span>` : escapeHtml(ident);
      }
    } else if (operator !== undefined) {
      html += `<span class="tok-op">${escapeHtml(operator)}</span>`;
    }
    lastIndex = TOKEN_RE.lastIndex;
  }
  html += escapeHtml(line.slice(lastIndex));
  return html;
}

/**
 * @param {string} source
 * @param {{activeLine?:number, errorLines?:Set<number>, warnLines?:Set<number>}} options  (lignes 1-indexées)
 */
export function highlight(source, { activeLine = -1, errorLines = new Set(), warnLines = new Set() } = {}) {
  const lines = source.split('\n');
  const out = [];
  for (let i = 0; i < lines.length; i++) {
    const lineNo = i + 1;
    const classes = ['line'];
    if (lineNo === activeLine) classes.push('is-active-line');
    if (errorLines.has(lineNo)) classes.push('is-error-line');
    else if (warnLines.has(lineNo)) classes.push('is-warn-line');
    const content = highlightLine(lines[i]);
    out.push(`<div class="${classes.join(' ')}">${content || ' '}</div>`);
  }
  return out.join('');
}
