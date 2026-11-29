/* ═══════════════════════════════════════════════════════════
   editor.js — éditeur de code HEL-Lang
   ───────────────────────────────────────────────────────────
   Technique : un <textarea> transparent posé sur un <pre>
   coloré, scroll synchronisé. Gouttière de numéros de lignes,
   indentation automatique, diagnostic (erreurs de syntaxe) en
   surbrillance de ligne. AUCUN framework — autonome, hors-ligne.
   ═══════════════════════════════════════════════════════════ */

import * as store from './store.js';
import { highlight } from './lang/highlighter.js';
import { el, escapeHtml } from './ui/dom.js';

const INDENT = '    ';
const BLOCK_OPENER = /(?:^|\s)(?:always repeat[^\n]*|repeat\s*\(\s*\d+\s*\)|while\s+.+|if\s+.+|else if\s+.+|else|create command\s+[^\n]*)\s*$/i;

let host = null;
let surface = null;
let gutterInner = null;
let codeArea = null;
let pre = null;
let textarea = null;
let emptyState = null;

let currentFileId = null;
let activeLine = 1;
let errorLines = new Set();
let warnLines = new Set();
let renderQueued = false;
let selectionQueued = false;
let callbacks = { onSave: null, onRunTest: null, onNewFile: null };

/* ═══════════ Montage ═══════════ */

export function mountEditor(callbacksConfig = {}) {
  callbacks = { ...callbacks, ...callbacksConfig };
  host = document.getElementById('editor-host');

  /* Surface de l'éditeur */
  surface = el('div', { class: 'editor-surface' });
  const gutter = el('div', { class: 'editor-gutter', 'aria-hidden': 'true' });
  gutterInner = el('div', { class: 'gutter-inner' });
  gutter.append(gutterInner);

  codeArea = el('div', { class: 'editor-code' });
  pre = el('pre', { class: 'hl', 'aria-hidden': 'true' });
  const preCode = el('code');
  pre.append(preCode);
  textarea = el('textarea', {
    class: 'code-input',
    spellcheck: 'false',
    autocapitalize: 'off',
    autocomplete: 'off',
    autocorrect: 'off',
    'aria-label': 'Éditeur de code HEL-Lang',
    wrap: 'off',
  });
  codeArea.append(pre, textarea);
  surface.append(gutter, codeArea);

  /* État vide (aucun onglet) */
  emptyState = buildEmptyState();

  host.append(surface, emptyState);

  /* ── Évènements ── */
  textarea.addEventListener('input', onInput);
  textarea.addEventListener('scroll', syncScroll);
  textarea.addEventListener('keydown', onKeydown);
  textarea.addEventListener('click', queueSelectionUpdate);
  document.addEventListener('selectionchange', onSelectionChange);

  store.on('tabs', refresh);
  store.on('file', refresh);

  refresh();
}

function buildEmptyState() {
  const wrap = el('div', { class: 'editor-empty', hidden: true });
  wrap.innerHTML = `
    <svg class="watermark" viewBox="0 0 96 96" aria-hidden="true">
      <path fill="none" stroke="#38D66B" stroke-width="2" opacity=".8"
            d="M48 6l36.4 21v42L48 90 11.6 69V27L48 6z"/>
      <path fill="none" stroke="#176B3A" stroke-width="1.6"
            d="M48 22l22.5 13v26L48 74 25.5 61V35L48 22z"/>
      <circle cx="48" cy="48" r="5.5" fill="#38D66B"/>
    </svg>
    <h2>Aucun fichier ouvert</h2>
    <p>Ouvrez un <code style="font-family:var(--font-mono);color:var(--green)">.program</code> depuis l'explorateur,
       ou créez-en un pour programmer ce calculateur.</p>
    <div class="shortcut-grid">
      <kbd>Ctrl</kbd><span>+ <kbd>Entrée</kbd> — exécuter en TEST</span>
      <kbd>Ctrl</kbd><span>+ <kbd>S</kbd> — enregistrer le fichier</span>
      <kbd>Tab</kbd><span>— indenter la sélection (Maj+Tab pour désindenter)</span>
      <kbd>Ctrl</kbd><span>+ <kbd>/</kbd> — commenter / décommenter</span>
    </div>`;
  const btn = el('button', { class: 'editor-empty-btn', text: '+ Nouveau fichier' });
  btn.addEventListener('click', () => callbacks.onNewFile?.());
  wrap.append(btn);
  return wrap;
}

/* ═══════════ Synchronisation avec le store ═══════════ */

function refresh() {
  const state = store.getState();
  const open = state.openFileIds;
  let activeId = state.activeFileId;
  if (activeId && !open.includes(activeId)) activeId = open[0] ?? null;
  if (!activeId && open.length) activeId = open[0];

  if (!open.length) {
    currentFileId = null;
    surface.style.display = 'none';
    emptyState.hidden = false;
    updateStatusbarCursor();
    return;
  }

  surface.style.display = 'grid';
  emptyState.hidden = true;

  if (activeId !== currentFileId) {
    currentFileId = activeId;
    textarea.value = store.getBuffer(activeId) ?? '';
    activeLine = 1;
    errorLines = new Set();
    warnLines = new Set();
    queueRender();
    syncScroll();
  }
}

/* ═══════════ Rendu (coloration + gouttière) ═══════════ */

function queueRender() {
  if (renderQueued) return;
  renderQueued = true;
  requestAnimationFrame(() => {
    renderQueued = false;
    renderCode();
  });
}

function renderCode() {
  const value = textarea.value;
  pre.innerHTML = highlight(value, { activeLine, errorLines, warnLines });

  const lineCount = value.split('\n').length;
  const parts = [];
  for (let i = 1; i <= lineCount; i++) {
    const cls = ['gl'];
    if (i === activeLine) cls.push('is-active');
    else if (errorLines.has(i)) cls.push('is-error');
    else if (warnLines.has(i)) cls.push('is-warn');
    parts.push(`<span class="${cls.join(' ')}">${i}</span>`);
  }
  gutterInner.innerHTML = parts.join('');

  // Alignement horizontal/vertical identique au textarea
  pre.style.transform = `translate(${-textarea.scrollLeft}px, ${-textarea.scrollTop}px)`;
  gutterInner.style.transform = `translateY(${-textarea.scrollTop}px)`;
}

function syncScroll() {
  pre.style.transform = `translate(${-textarea.scrollLeft}px, ${-textarea.scrollTop}px)`;
  gutterInner.style.transform = `translateY(${-textarea.scrollTop}px)`;
}

function onInput() {
  if (!currentFileId) return;
  // Un fichier modifié efface ses diagnostics — ils reviendront au prochain TEST
  errorLines = new Set();
  warnLines = new Set();
  store.setBuffer(currentFileId, textarea.value);
  queueRender();
  queueSelectionUpdate();
}

/* ═══════════ Sélection / position du curseur ═══════════ */

function lineOfOffset(value, offset) {
  let line = 1;
  for (let i = 0; i < offset && i < value.length; i++) if (value[i] === '\n') line++;
  return line;
}

function queueSelectionUpdate() {
  if (selectionQueued) return;
  selectionQueued = true;
  requestAnimationFrame(() => {
    selectionQueued = false;
    const value = textarea.value;
    const line = lineOfOffset(value, textarea.selectionStart);
    if (line !== activeLine) {
      activeLine = line;
      queueRender();
    }
    updateStatusbarCursor();
  });
}

function onSelectionChange() {
  if (document.activeElement === textarea) queueSelectionUpdate();
}

function updateStatusbarCursor() {
  const elCursor = document.getElementById('sb-cursor');
  if (!elCursor) return;
  if (!currentFileId) { elCursor.textContent = 'Ln –, Col –'; return; }
  const upto = textarea.value.slice(0, textarea.selectionStart);
  const line = upto.split('\n').length;
  const col = upto.length - upto.lastIndexOf('\n');
  elCursor.textContent = `Ln ${line}, Col ${col}`;
}

/* ═══════════ Clavier ═══════════ */

function onKeydown(event) {
  const meta = event.ctrlKey || event.metaKey;

  if (meta && (event.key === 's' || event.key === 'S')) {
    event.preventDefault();
    callbacks.onSave?.(currentFileId);
    return;
  }
  if (meta && event.key === 'Enter') {
    event.preventDefault();
    callbacks.onRunTest?.();
    return;
  }
  if (meta && event.key === '/') {
    event.preventDefault();
    toggleComment();
    return;
  }

  if (event.key === 'Tab') {
    event.preventDefault();
    if (event.shiftKey) outdentSelection();
    else indentSelection();
    return;
  }
  if (event.key === 'Enter') {
    event.preventDefault();
    insertAutoNewline();
    return;
  }
  if (event.key === 'Backspace' && textarea.selectionStart === textarea.selectionEnd) {
    const { lineStart, before } = currentLineContext();
    if (/^ +$/.test(before) && before.length > 0) {
      event.preventDefault();
      const drop = before.length % INDENT.length || INDENT.length;
      replaceRange(textarea.selectionStart - drop, textarea.selectionStart, '');
    }
  }
}

function currentLineContext() {
  const start = textarea.selectionStart;
  const value = textarea.value;
  const lineStart = value.lastIndexOf('\n', start - 1) + 1;
  return { lineStart, before: value.slice(lineStart, start) };
}

/** Insère du texte à la place de la sélection et recentre le curseur. */
function replaceRange(start, end, text, cursorOffset = text.length) {
  const value = textarea.value;
  textarea.value = value.slice(0, start) + text + value.slice(end);
  const pos = start + cursorOffset;
  textarea.selectionStart = textarea.selectionEnd = pos;
  onInput();
  syncScroll();
}

function insertAutoNewline() {
  const { lineStart, before } = currentLineContext();
  const value = textarea.value;
  const lineEnd = value.indexOf('\n', textarea.selectionStart);
  const currentLine = value.slice(lineStart, lineEnd === -1 ? value.length : lineEnd);
  const currentIndent = (currentLine.match(/^ */) ?? [''])[0];
  const opensBlock = BLOCK_OPENER.test(currentLine.trimEnd());
  const insert = '\n' + currentIndent + (opensBlock ? INDENT : '');
  replaceRange(textarea.selectionStart, textarea.selectionEnd, insert, insert.length);
}

function selectedLineRange() {
  const value = textarea.value;
  const start = textarea.selectionStart;
  const end = textarea.selectionEnd;
  const firstLineStart = value.lastIndexOf('\n', start - 1) + 1;
  // Sélection finissant exactement sur le début d'une ligne : ne pas inclure cette ligne
  const effectiveEnd = end > start && value[end - 1] === '\n' ? end - 1 : end;
  const lastNewline = value.indexOf('\n', effectiveEnd);
  const lastLineEnd = lastNewline === -1 ? value.length : lastNewline;
  return { firstLineStart, lastLineEnd, start, end };
}

function indentSelection() {
  const { firstLineStart, lastLineEnd, start, end } = selectedLineRange();
  const block = textarea.value.slice(firstLineStart, lastLineEnd);
  const indented = block.split('\n').map((l) => INDENT + l).join('\n');
  textarea.value = textarea.value.slice(0, firstLineStart) + indented + textarea.value.slice(lastLineEnd);
  textarea.selectionStart = start + INDENT.length;
  textarea.selectionEnd = end + INDENT.length + (block.split('\n').length - 1) * INDENT.length;
  onInput();
}

function outdentSelection() {
  const { firstLineStart, lastLineEnd, start, end } = selectedLineRange();
  const block = textarea.value.slice(firstLineStart, lastLineEnd);
  let removedTotal = 0;
  let removedFirstLine = 0;
  const outdented = block.split('\n').map((l, i) => {
    const m = l.match(/^ {1,4}/);
    const cut = m ? m[0].length : 0;
    if (i === 0) removedFirstLine = cut;
    removedTotal += cut;
    return l.slice(cut);
  }).join('\n');
  textarea.value = textarea.value.slice(0, firstLineStart) + outdented + textarea.value.slice(lastLineEnd);
  textarea.selectionStart = Math.max(firstLineStart, start - removedFirstLine);
  textarea.selectionEnd = Math.max(textarea.selectionStart, end - removedTotal);
  onInput();
}

/** Bascule les lignes sélectionnées en commentaire HEL (« # »). */
function toggleComment() {
  const { firstLineStart, lastLineEnd, start, end } = selectedLineRange();
  const block = textarea.value.slice(firstLineStart, lastLineEnd);
  const lines = block.split('\n');
  const allCommented = lines.every((l) => !l.trim() || l.trimStart().startsWith('#'));
  const next = lines.map((l) => {
    if (!l.trim()) return l;
    return allCommented ? l.replace(/^(\s*)# ?/, '$1') : l.replace(/^(\s*)/, '$1# ');
  }).join('\n');
  textarea.value = textarea.value.slice(0, firstLineStart) + next + textarea.value.slice(lastLineEnd);
  const delta = next.length - block.length;
  textarea.selectionStart = start;
  textarea.selectionEnd = end + delta;
  onInput();
}

/* ═══════════ API publique (utilisée par le reste de l'app) ═══════════ */

/** Insère un gabarit HEL-Lang à la position du curseur. */
export function insertSnippet(snippet) {
  if (!currentFileId) return;
  textarea.focus();
  const start = textarea.selectionStart;
  const end = textarea.selectionEnd;
  // Le gabarit multi-ligne respecte l'indentation courante
  const { before } = currentLineContext();
  const baseIndent = (before.match(/^ */) ?? [''])[0];
  const adjusted = snippet.split('\n').map((l, i) => (i === 0 ? l : baseIndent + l)).join('\n');
  replaceRange(start, end, adjusted, adjusted.length);
}

/** Applique les diagnostics de syntaxe (lignes 1-indexées). */
export function setDiagnostics(errors, warnings) {
  errorLines = new Set(errors.map((e) => e.line));
  warnLines = new Set(warnings.map((w) => w.line).filter((l) => !errorLines.has(l)));
  queueRender();
}

export function clearDiagnostics() {
  errorLines = new Set();
  warnLines = new Set();
  queueRender();
}

export function getActiveFileId() { return currentFileId; }
