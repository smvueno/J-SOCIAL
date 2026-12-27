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
 * unless the recipe re-installs via `__jsocialResetProfileWatch`). When the app
 * rejects a picture it calls `__jsocialProfileRejected()`, which allows up to
 * three more attempts, each after a longer wait.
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

  function hasBridge() {
    return !!(
      window.webkit &&
      webkit.messageHandlers &&
      webkit.messageHandlers.jsocialProfile
    );
  }

  function postPicture(dataURL) {
    webkit.messageHandlers.jsocialProfile.postMessage({ dataURL: dataURL });
    window.__jsocialProfileCaptured = true;
  }

  async function fetchAsDataURL(url) {
    var resp = await fetch(url, { credentials: 'include' });
    if (!resp.ok) throw new Error('http-' + resp.status);
    var blob = await resp.blob();
    return await new Promise(function (resolve, reject) {
      var reader = new FileReader();
      reader.onloadend = function () {
        resolve(String(reader.result));
      };
      reader.onerror = function () {
        reject(new Error('read'));
      };
      reader.readAsDataURL(blob);
    });
  }

  /** One capture attempt; resolves to a short status for the debug log. */
  async function captureOnce(opts) {
    if (typeof window.__jsocialFetchProfilePicture !== 'function') return 'no-fn';
    var result = await window.__jsocialFetchProfilePicture(opts);
    if (!result) return 'no-url';
    if (!hasBridge()) return 'no-bridge';
    var original = String(result);
    if (original.indexOf('data:image/') === 0) {
      postPicture(original);
      return 'ok-data';
    }
    if (!/^https?:\/\//i.test(original)) return 'bad-url';
    var upgraded = original;
    if (typeof window.__jsocialUpgradeAvatarURL === 'function') {
      upgraded = window.__jsocialUpgradeAvatarURL(original);
    }
    var urls = upgraded === original ? [original] : [upgraded, original];
    var lastErr = '';
    for (var i = 0; i < urls.length; i++) {
      try {
        postPicture(await fetchAsDataURL(urls[i]));
        return i === 0 ? 'ok-fetch' : 'ok-fetch-fallback';
      } catch (e) {
        lastErr = e && e.message ? e.message : String(e);
      }
    }
    // CDN often blocks page fetch (CORS) while <img> still loads: Swift downloads the URL.
    postPicture(original);
    return 'ok-url:' + lastErr;
  }

  var captureInFlight = false;

  async function capture() {
    if (captureInFlight) return;
    captureInFlight = true;
    try {
      await captureOnce();
    } catch (e) {
    } finally {
      captureInFlight = false;
    }
  }

  /** Manual re-fetch from the app (Diagnostics / editor); bypasses the in-flight guard. */
  window.__jsocialCaptureProfileNow = function (opts) {
    window.__jsocialResetProfileWatch();
    return captureOnce(opts);
  };

  var rejectedCount = 0;
  var retryNotBefore = 0;
  var maxRejectedRetries = 3;
  var rejectedRetryBaseMs = 30000;

  function maybeCapture() {
    if (Date.now() < retryNotBefore) return;
    if (typeof window.__jsocialProfileReady !== 'function') return;
    if (!window.__jsocialProfileReady()) return;
    capture();
  }

  window.__jsocialResetProfileWatch = function () {
    window.__jsocialProfileCaptured = false;
    rejectedCount = 0;
    retryNotBefore = 0;
  };

  window.__jsocialProfileRejected = function () {
    if (rejectedCount >= maxRejectedRetries) return;
    rejectedCount += 1;
    retryNotBefore = Date.now() + rejectedRetryBaseMs * rejectedCount;
    window.__jsocialProfileCaptured = false;
    if (
      window.__jsocialProfileWatchStarted &&
      !(document.documentElement && document.documentElement.classList.contains('jsocial-frozen'))
    ) {
      startProfileBackupInterval();
    }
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
