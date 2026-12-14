(() => {
  'use strict';

  const standalone = matchMedia('(display-mode: standalone)').matches ||
    navigator.standalone === true;
  const timing = window.__orAppStartupTiming ??= {};
  timing.standalone = standalone;
  timing.navigationBoundaries = [];

  function boundary(action, persisted) {
    const events = timing.navigationBoundaries;
    if (events.length === 32) events.shift();
    const entry = {
      action,
      atMs: Math.round(performance.now()),
      visibility: document.visibilityState,
      persisted: persisted ?? null,
    };
    events.push(entry);
    window.dispatchEvent(new Event('or-app-browser-boundary'));
  }

  window.addEventListener('pageshow', (event) => boundary('pageshow', event.persisted));
  window.addEventListener('pagehide', (event) => boundary('pagehide', event.persisted));
  window.addEventListener('popstate', () => boundary('popstate'));
  document.addEventListener('visibilitychange', () => boundary('visibilitychange'));

  if (!standalone) return;
  document.documentElement.classList.add('or-app-standalone');

  // Flutter's modern web engine consumes PointerEvents. Avoid canceling legacy
  // TouchEvents when that engine must use them for its own gesture dispatch.
  if (!window.PointerEvent) return;
  const edgeWidth = 24;
  const activationDistance = 12;
  const interactive = 'input, textarea, select, button, [contenteditable], ' +
    '[role="slider"], [data-or-app-edge-gesture-owner]';
  let origin;

  const removeTracking = () => {
    origin = null;
    window.removeEventListener('touchmove', move, true);
  };

  function move(event) {
    if (!origin || event.touches.length !== 1) {
      removeTracking();
      return;
    }
    const touch = event.touches[0];
    if (touch.identifier !== origin.id || event.composedPath().some(ownsGesture)) {
      removeTracking();
      return;
    }
    const dx = touch.clientX - origin.x;
    const dy = touch.clientY - origin.y;
    if (!origin.horizontal) {
      if (Math.max(Math.abs(dx), Math.abs(dy)) < activationDistance) return;
      if (dx * origin.direction < activationDistance || Math.abs(dx) < 1.5 * Math.abs(dy)) {
        removeTracking();
        return;
      }
      origin.horizontal = true;
      boundary(event.cancelable ? 'edge_swipe_canceled' : 'edge_swipe_uncancelable');
    }
    // Prevent only the browser default. Do not stop propagation or cancel
    // corresponding PointerEvents, which still belong to the Flutter arena.
    if (event.cancelable) event.preventDefault();
  }

  function ownsGesture(node) {
    if (!(node instanceof Element)) return false;
    if (node.closest(interactive)) return true;
    if (node.scrollWidth <= node.clientWidth + 1) return false;
    return /^(auto|scroll)$/.test(getComputedStyle(node).overflowX);
  }

  window.addEventListener('touchstart', (event) => {
    removeTracking();
    if (event.touches.length !== 1 || event.composedPath().some(ownsGesture)) return;
    const touch = event.touches[0];
    const viewport = window.visualViewport;
    // A zoomed page may have a legitimate horizontal viewport pan.
    if (viewport && Math.abs(viewport.scale - 1) > 0.01) return;
    const width = viewport?.width ?? document.documentElement.clientWidth;
    const x = touch.clientX - (viewport?.offsetLeft ?? 0);
    const direction = x <= edgeWidth ? 1 : x >= width - edgeWidth ? -1 : 0;
    if (!direction) return;
    origin = { id: touch.identifier, x: touch.clientX, y: touch.clientY, direction };
    window.addEventListener('touchmove', move, { capture: true, passive: false });
  }, { capture: true, passive: true });
  window.addEventListener('touchend', removeTracking, { capture: true, passive: true });
  window.addEventListener('touchcancel', removeTracking, { capture: true, passive: true });
  window.addEventListener('pagehide', removeTracking);
})();
