/**
 * Shared profile-picture watch.
 *
 * Recipe defines `window.__jsocialFetchProfilePicture()` returning either an
 * absolute https URL or a `data:image/...;base64,...` string for the logged-in
 * user's avatar. The recipe also defines `window.__jsocialProfileReady()` (no
 * args, boolean) — true once the avatar DOM is reachable.
 *
 * This watch boots after DOM ready, polls `__jsocialProfileReady()` and a
 * MutationObserver on the matching selector, then posts the picture to the
 * Swift side via `webkit.messageHandlers.jsocialProfile`.
 *
 * Only one picture is captured per account load (subsequent ones are ignored
 * unless the recipe re-installs via `__jsocialResetProfileWatch`).
 */
(function () {
  if (window.__jsocialProfileWatchInstalled) return;
  window.__jsocialProfileWatchInstalled = true;

  /**
   * Prefer larger CDN variants when the host uses size tokens / srcset.
   * Recipes may override (WhatsApp no-ops — CDN size bumps 403 out-of-page).
   */
  window.__jsocialUpgradeAvatarURL = function (url) {
    if (!url || typeof url !== 'string') return url;
    var u = url;
    // Instagram / Facebook CDN: /s150x150/ → /s640x640/ (or stp size hints).
    u = u.replace(/\/s\d+x\d+\//gi, '/s640x640/');
    u = u.replace(/\/p\d+x\d+\//gi, '/s640x640/');
    u = u.replace(/([?&]stp=[^&]*size[a-z]*)\d+/gi, '$1640');
    // Google Account thumbnails: =s64-c-mo → =s320-c-mo
    u = u.replace(/=s\d+(-[a-z0-9]+)*/gi, function (m) {
      var suffix = m.replace(/=s\d+/, '');
      return '=s320' + suffix;
    });
    // Generic query width/height caps under 640 → bump.
    u = u.replace(/([?&](?:w|width|h|height)=)(\d+)/gi, function (_, key, n) {
      var v = parseInt(n, 10);
      return key + (v > 0 && v < 640 ? '640' : n);
    });
    return u;
  };

  /** Largest candidate from <img srcset> or upgraded src. */
  window.__jsocialBestImgURL = function (img) {
    if (!img) return null;
    var srcset = img.getAttribute('srcset') || img.getAttribute('srcSet') || '';
    if (srcset) {
      var best = null;
      var bestW = 0;
      var parts = srcset.split(',');
      for (var i = 0; i < parts.length; i++) {
        var bits = parts[i].trim().split(/\s+/);
        var candidate = bits[0];
        if (!candidate) continue;
        var w = 0;
        if (bits[1]) {
          var m = bits[1].match(/(\d+)/);
          if (m) w = parseInt(m[1], 10) || 0;
        }
        if (!best || w >= bestW) {
          best = candidate;
          bestW = w;
        }
      }
      if (best) return window.__jsocialUpgradeAvatarURL(best);
    }
    if (img.currentSrc) return window.__jsocialUpgradeAvatarURL(img.currentSrc);
    if (img.src && img.src.indexOf('http') === 0) {
      return window.__jsocialUpgradeAvatarURL(img.src);
    }
    return null;
  };

  function postPicture(dataURL) {
    try {
      if (
        window.webkit &&
        webkit.messageHandlers &&
        webkit.messageHandlers.jsocialProfile
      ) {
        webkit.messageHandlers.jsocialProfile.postMessage({ dataURL: dataURL });
        window.__jsocialProfileCaptured = true;
      }
    } catch (e) {}
  }

  var captureInFlight = false;

  async function capture() {
    if (captureInFlight) return;
    captureInFlight = true;
    try {
      await captureOnce();
    } finally {
      captureInFlight = false;
    }
  }

  async function captureOnce() {
    try {
      if (typeof window.__jsocialFetchProfilePicture !== 'function') return;
      var result = await window.__jsocialFetchProfilePicture();
      if (!result) return;
      var value = String(result);
      if (value.indexOf('data:image/') === 0) {
        postPicture(value);
        return;
      }
      if (/^https?:\/\//i.test(value)) {
        var original = value;
        var upgraded = original;
        // Same rules as manual refetch: always call recipe hook; WA no-ops there.
        if (typeof window.__jsocialUpgradeAvatarURL === 'function') {
          upgraded = window.__jsocialUpgradeAvatarURL(original);
        }
        var urls = upgraded === original ? [original] : [upgraded, original];
        for (var i = 0; i < urls.length; i++) {
          try {
            var resp = await fetch(urls[i], { credentials: 'include' });
            if (!resp.ok) continue;
            var blob = await resp.blob();
            var reader = new FileReader();
            await new Promise(function (resolve) {
              reader.onloadend = function () {
                if (typeof reader.result === 'string') postPicture(reader.result);
                resolve();
              };
              reader.onerror = function () {
                resolve();
              };
              reader.readAsDataURL(blob);
            });
            return;
          } catch (e) {}
        }
        // Last resort: Swift-side download (no page cookies).
        postPicture(original);
        return;
      }
    } catch (e) {}
  }

  function maybeCapture() {
    if (typeof window.__jsocialProfileReady !== 'function') return;
    if (!window.__jsocialProfileReady()) return;
    capture();
  }

  window.__jsocialResetProfileWatch = function () {
    window.__jsocialProfileCaptured = false;
  };

  var profileBackupIntervalId = null;
  var profileBackupMsStored = 6000;

  function clearProfileBackupInterval() {
    if (profileBackupIntervalId != null) {
      clearInterval(profileBackupIntervalId);
      profileBackupIntervalId = null;
    }
  }

  function startProfileBackupInterval() {
    if (profileBackupIntervalId != null) return;
    if (window.__jsocialProfileCaptured) return;
    profileBackupIntervalId = setInterval(function () {
      if (window.__jsocialProfileCaptured) {
        clearProfileBackupInterval();
        return;
      }
      maybeCapture();
    }, profileBackupMsStored);
  }

  /** Cleared while html.jsocial-frozen; thaw re-arms. */
  window.__jsocialPauseProfileTimers = function () {
    clearProfileBackupInterval();
  };

  window.__jsocialResumeProfileTimers = function () {
    if (!window.__jsocialProfileWatchStarted) return;
    startProfileBackupInterval();
  };

  window.__jsocialStartProfileWatch = function (opts) {
    opts = opts || {};
    if (window.__jsocialProfileWatchStarted) return;
    window.__jsocialProfileWatchStarted = true;
    profileBackupMsStored = opts.backupMs || 6000;
    var startDelay = opts.startDelayMs || 1200;

    function boot() {
      // Watch document.body — recipes' `__jsocialProfileReady` predicate decides
      // when the avatar is actually reachable.
      if (document.body && !document.body.__jsocialProfileObserved) {
        document.body.__jsocialProfileObserved = true;
        var lastObservedRun = 0;
        var observerTimer = null;
        new MutationObserver(function () {
          if (window.__jsocialProfileCaptured) return;
          if (observerTimer != null) return;
          var wait = Math.max(0, 500 - (Date.now() - lastObservedRun));
          observerTimer = setTimeout(function () {
            observerTimer = null;
            lastObservedRun = Date.now();
            if (window.__jsocialProfileCaptured) return;
            maybeCapture();
          }, wait);
        }).observe(document.body, {
          childList: true,
          subtree: true,
          attributes: true,
          attributeFilter: ['aria-label', 'src', 'srcset', 'data-testid', 'class']
        });
      }
      maybeCapture();
      if (
        document.documentElement &&
        document.documentElement.classList.contains('jsocial-frozen')
      ) {
        return;
      }
      startProfileBackupInterval();
    }

    if (document.readyState === 'loading') {
      document.addEventListener('DOMContentLoaded', function () {
        setTimeout(boot, startDelay);
      });
    } else {
      setTimeout(boot, startDelay);
    }
  };

  if (typeof window.__jsocialStartProfileWatch === 'function') {
    window.__jsocialStartProfileWatch({ backupMs: 6000, startDelayMs: 1200 });
  }
})();
