/**
 * WhatsApp Web — kill main UI intro zoom on first mount.
 * Native CSS on `.two`: 0.3s scale(1.4)→1 + opacity 0→1 (hashed keyframe name changes).
 * Stable hooks only: `.two` under main screen / app wrapper.
 */
(function () {
  if (window.__jsocialWAOptimize) return;
  window.__jsocialWAOptimize = true;

  function injectCSS() {
    if (document.getElementById('jsocial-wa-no-intro')) return;
    var s = document.createElement('style');
    s.id = 'jsocial-wa-no-intro';
    s.textContent = [
      '[data-testid="wa-web-main-screen"] > .two,',
      '.app-wrapper-web .two{',
      '  animation:none!important;',
      '  opacity:1!important;',
      '  transform:none!important;',
      '}'
    ].join('');
    (document.documentElement || document.head || document).appendChild(s);
  }

  if (document.documentElement) {
    injectCSS();
  } else {
    document.addEventListener('DOMContentLoaded', injectCSS);
  }
})();
