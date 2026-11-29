/* ═══════════════════════════════════════════════════════════
   Icônes SVG inline (trait, currentColor) — aucune ressource externe
   ═══════════════════════════════════════════════════════════ */

const stroke = (inner, size = 16) =>
  `<svg viewBox="0 0 ${size} ${size}" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${inner}</svg>`;

export const ICONS = {
  folder:      stroke('<path d="M1.8 4.4a1 1 0 0 1 1-1h3.2l1.5 1.6h5.7a1 1 0 0 1 1 1v6.6a1 1 0 0 1-1 1H2.8a1 1 0 0 1-1-1V4.4z" fill="rgba(201,185,107,.14)"/>'),
  fileLocal:   stroke('<path d="M9.3 2H4.6a1 1 0 0 0-1 1v10a1 1 0 0 0 1 1h6.8a1 1 0 0 0 1-1V4.8L9.3 2z"/><path d="M9.3 2v2.9h3" fill="currentColor" stroke="none" opacity=".65"/>'),
  fileShared:  stroke('<path d="M9.3 2H4.6a1 1 0 0 0-1 1v10a1 1 0 0 0 1 1h6.8a1 1 0 0 0 1-1V4.8L9.3 2z"/><circle cx="8" cy="10.1" r="2.7"/><path d="M5.3 10.1h5.4M8 7.4a6 6 0 0 1 0 5.4M8 7.4a6 6 0 0 0 0 5.4" stroke-width="1.15"/>'),
  chevronRight: stroke('<path d="M6 4.5 9.5 8 6 11.5"/>', 16),
  chevronDown:  stroke('<path d="M4.5 6 8 9.5 11.5 6"/>', 16),
  chevronRightWide: stroke('<path d="M6 4.5 9.5 8 6 11.5"/>'),
  trash:       stroke('<path d="M2.6 4h10.8M6.4 4V2.4h3.2V4M4 4l.75 9.2A1.3 1.3 0 0 0 6 14.4h4a1.3 1.3 0 0 0 1.27-1.2L12 4"/>'),
  pencil:      stroke('<path d="M10.9 2.6a1.35 1.35 0 0 1 1.9 1.9L5.6 12.7l-2.6.7.7-2.6L10.9 2.6z"/>'),
  x:           stroke('<path d="M4 4l8 8M12 4l-8 8"/>'),
  check:       stroke('<path d="M3 8.5 6.5 12 13 4.5"/>'),
  alert:       stroke('<path d="M8 2 1.5 13.5h13L8 2z"/><path d="M8 6.5v3.4M8 11.6v.1"/>'),
  info:        stroke('<circle cx="8" cy="8" r="6.2"/><path d="M8 7.4v3.4M8 4.9v.1"/>'),

  /* Composants (types) */
  engine:      stroke('<path d="M3 9.5a5 5 0 0 1 5-5h3l2.5 2v3l-2.5 2H8a5 5 0 0 1-5-5z"/><path d="M6.5 12.5v2M11 12.5v2M3 8h-1.5M3 11h-1.5"/>', 16),
  thermometer: stroke('<path d="M8 2a1.6 1.6 0 0 1 1.6 1.6v6.1a3.4 3.4 0 1 1-3.2 0V3.6A1.6 1.6 0 0 1 8 2z"/><circle cx="8" cy="12.4" r=".9" fill="currentColor" stroke="none"/>'),
  zap:         stroke('<path d="M9 1.5 3.5 9H7l-1 5.5L11.5 7H8l1-5.5z"/>'),
  battery:     stroke('<rect x="1.5" y="5" width="11" height="6" rx="1.2"/><path d="M14.5 7v2M5 7.4v1.2M7.6 7.4v1.2"/>'),
  fan:         stroke('<circle cx="8" cy="8" r="1.4"/><path d="M8 6.6c.3-2.4 1.7-3.7 3.4-3.6 1.2 2-.3 3.7-3.4 3.6zM9.2 9.2c2.3 1 2.8 2.9 1.8 4.3-1.9.6-3.6-1-1.8-4.3zM6.8 9.2c-2.3 1-4 .2-4.6-1.7 1.9-1.2 4-.2 4.6 1.7z"/>'),
  droplet:     stroke('<path d="M8 2s4.6 5.2 4.6 8.6a4.6 4.6 0 0 1-9.2 0C3.4 7.2 8 2 8 2z"/>'),
  radar:       stroke('<circle cx="8" cy="8" r="6.2"/><circle cx="8" cy="8" r="3.4"/><circle cx="8" cy="8" r=".6" fill="currentColor"/><path d="M8 8l4.4-4.4"/>'),
  bell:        stroke('<path d="M8 2.2a4.4 4.4 0 0 1 4.4 4.4c0 3 .9 4.2 1.5 5.1H2.1c.6-.9 1.5-2.1 1.5-5.1A4.4 4.4 0 0 1 8 2.2z"/><path d="M6.6 13.4a1.5 1.5 0 0 0 2.8 0"/>'),
  camera:      stroke('<rect x="1.6" y="4.4" width="12.8" height="8.4" rx="1.4"/><circle cx="8" cy="8.6" r="2.3"/><circle cx="12.2" cy="6.6" r=".4" fill="currentColor"/>'),
  lock:        stroke('<rect x="3.4" y="6.6" width="9.2" height="6.6" rx="1.2"/><path d="M5.6 6.6V5a2.4 2.4 0 0 1 4.8 0v1.6"/><circle cx="8" cy="9.9" r=".7" fill="currentColor" stroke="none"/>'),
  lightbulb:   stroke('<path d="M8 1.8a4.3 4.3 0 0 1 2.4 7.8c-.6.5-.9 1-.9 1.7H6.5c0-.7-.3-1.2-.9-1.7A4.3 4.3 0 0 1 8 1.8z"/><path d="M6.6 13.4h2.8M7.1 15.2h1.8"/>'),
  leaf:        stroke('<path d="M13 3C7 3 3.5 6.5 3.5 12c5.5 0 9.5-3.5 9.5-9z"/><path d="M3.5 12C6 9 9 6.5 13 3"/>'),
  wind:        stroke('<path d="M2 6h7.5a1.8 1.8 0 1 0-1.8-1.8M2 9.3h10.5a1.8 1.8 0 1 1-1.8 1.8M2 12.6h5"/>'),
  antenna:     stroke('<circle cx="8" cy="12.4" r="1.1" fill="currentColor" stroke="none"/><path d="M4.9 9.3a4.4 4.4 0 0 1 6.2 0M2.6 6.8a8 8 0 0 1 10.8 0"/>'),
  compass:     stroke('<circle cx="8" cy="8" r="6.3"/><path d="M10.6 5.4 9 9l-3.6 1.6L7 7l3.6-1.6z"/>'),
  star:        stroke('<path d="M8 1.8l1.9 3.9 4.3.6-3.1 3 .7 4.2L8 11.7l-3.8 2 .7-4.3-3.1-3 4.3-.6L8 1.8z"/>'),
  gauge:       stroke('<path d="M2.5 10a6 6 0 1 1 11 0"/><path d="M8 10l3-3.4"/><circle cx="8" cy="10" r=".9" fill="currentColor" stroke="none"/>'),
  shield:      stroke('<path d="M8 1.8 13 4.2v3.6c0 3.4-2.1 5.6-5 6.9-2.9-1.3-5-3.5-5-6.9V4.2z"/><path d="M8 5.2v5.4"/>'),
  reactor:     stroke('<circle cx="8" cy="8" r="6"/><circle cx="8" cy="8" r="1.5"/><path d="M8 2.4a5.6 5.6 0 0 1 4.8 2.8M8 13.6A5.6 5.6 0 0 1 3.2 10.8M3.2 5.2A5.6 5.6 0 0 0 8 13.6"/>'),
  flask:       stroke('<path d="M6.5 2h3M7 2v4L3.5 12a1.4 1.4 0 0 0 1.3 1.8h6.4A1.4 1.4 0 0 0 12.5 12L9 6V2"/>'),
  wifi:        stroke('<path d="M2 6.4a9 9 0 0 1 12 0M4.4 9.2a5.6 5.6 0 0 1 7.2 0"/><circle cx="8" cy="12" r="1" fill="currentColor" stroke="none"/>'),
};

export function icon(name) {
  return ICONS[name] ?? ICONS.fileLocal;
}
