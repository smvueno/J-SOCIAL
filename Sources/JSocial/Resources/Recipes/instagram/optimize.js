/**
 * Instagram Direct idle patch — recipe-only.
 * Lowers CPU on open inbox/chat via CSS. Does not wrap rAF (that broke Reels intermittently).
 * Background quieting is global freeze (jsocial-frozen); we only pause media while frozen.
 */
(function () {
  if (window.__jsocialIGOptimize) return;
  window.__jsocialIGOptimize = true;

  function path() {
    return (location.pathname || '').toLowerCase();
  }

  function onPlaybackSurface() {
    var p = path();
    return (
      p.indexOf('/reel') !== -1 ||
      p.indexOf('/reels') !== -1 ||
      p.indexOf('/stories') !== -1 ||
      p.indexOf('/tv') !== -1 ||
      p.indexOf('/p/') !== -1
    );
  }

  /** Large in-page video (in-chat Reel overlay often keeps /direct URL). */
  function hasVisibleVideo() {
    try {
      var list = document.querySelectorAll('video');
      for (var i = 0; i < list.length; i++) {
        var v = list[i];
        if (v.offsetWidth >= 120 && v.offsetHeight >= 120) return true;
      }
    } catch (e) {}
    return false;
  }

  function onDirectSurface() {
    return path().indexOf('/direct') !== -1;
  }

  /** CSS idle savings on Direct only — never while a Reel/post/overlay video is up. */
  function shouldLite() {
    return onDirectSurface() && !onPlaybackSurface() && !hasVisibleVideo();
  }

  function injectCSS() {
    if (document.getElementById('jsocial-ig-lite-style')) return;
    var s = document.createElement('style');
    s.id = 'jsocial-ig-lite-style';
    s.textContent = [
      'html.jsocial-ig-lite.jsocial-ig-direct *,',
      'html.jsocial-ig-lite.jsocial-ig-direct *::before,',
      'html.jsocial-ig-lite.jsocial-ig-direct *::after{',
      '  animation-duration:.001ms!important;',
      '  animation-iteration-count:1!important;',
      '  transition-duration:.001ms!important;',
      '  scroll-behavior:auto!important;',
      '}',
      'html.jsocial-ig-lite.jsocial-ig-direct *{',
      '  backdrop-filter:none!important;',
      '  -webkit-backdrop-filter:none!important;',
      '}'
    ].join('');
    (document.documentElement || document).appendChild(s);
  }

  function syncSurfaceClass() {
    var root = document.documentElement;
    if (!root) return;
    root.classList.add('jsocial-ig-lite');
    if (shouldLite()) root.classList.add('jsocial-ig-direct');
    else root.classList.remove('jsocial-ig-direct');
  }

  /** Pause media only while background-frozen — never touch players when active. */
  function syncFrozenMedia() {
    var frozen =
      document.documentElement &&
      document.documentElement.classList.contains('jsocial-frozen');
    if (!frozen) return;
    try {
      document.querySelectorAll('video,audio').forEach(function (m) {
        try {
          if (!m.paused && !m.ended) m.pause();
        } catch (e) {}
      });
    } catch (e) {}
  }

  var optimizeIntervalId = null;

  function clearOptimizeInterval() {
    if (optimizeIntervalId != null) {
      clearInterval(optimizeIntervalId);
      optimizeIntervalId = null;
    }
  }

  function startOptimizeInterval() {
    if (optimizeIntervalId != null) return;
    optimizeIntervalId = setInterval(function () {
      syncSurfaceClass();
      syncFrozenMedia();
    }, 1500);
  }

  /** Cleared while html.jsocial-frozen; thaw re-arms. */
  window.__jsocialPauseIGOptimizeTimers = function () {
    clearOptimizeInterval();
  };

  window.__jsocialResumeIGOptimizeTimers = function () {
    startOptimizeInterval();
  };

  function boot() {
    injectCSS();
    syncSurfaceClass();
    if (
      !(
        document.documentElement &&
        document.documentElement.classList.contains('jsocial-frozen')
      )
    ) {
      startOptimizeInterval();
    }
    window.__jsocialIGOptimizeMode = 'direct-css';
  }

  if (document.documentElement) {
    boot();
  } else {
    document.addEventListener('DOMContentLoaded', boot);
  }
})();
