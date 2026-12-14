/**
 * Shared live unread watch — inject before per-recipe unread.js.
 * Recipes define window.__jsocialProbeUnread(); this posts changes to jsocialUnread.
 */
(function () {
  if (window.__jsocialUnreadWatchInstalled) return;
  window.__jsocialUnreadWatchInstalled = true;

  var lastKey = null;
  var pushTimer = null;
  var backupIntervalId = null;
  var backupMsStored = 5000;
  var attachFn = null;

  function postSnapshot(snap) {
    try {
      if (
        window.webkit &&
        webkit.messageHandlers &&
        webkit.messageHandlers.jsocialUnread
      ) {
        webkit.messageHandlers.jsocialUnread.postMessage(snap);
      }
    } catch (e) {}
  }

  function pushIfChanged() {
    try {
      if (typeof window.__jsocialProbeUnread !== 'function') return;
      var snap = window.__jsocialProbeUnread();
      if (!snap) return;
      var key =
        String(snap.count) +
        '|' +
        (snap.sender || '') +
        '|' +
        (snap.preview || '') +
        '|' +
        (snap.activityKey || '');
      if (key === lastKey) return;
      lastKey = key;
      postSnapshot(snap);
    } catch (e) {}
  }

  function schedulePush() {
    if (pushTimer) clearTimeout(pushTimer);
    pushTimer = setTimeout(pushIfChanged, 120);
  }

  function clearBackupInterval() {
    if (backupIntervalId != null) {
      clearInterval(backupIntervalId);
      backupIntervalId = null;
    }
  }

  function startBackupInterval() {
    if (backupIntervalId != null || !attachFn) return;
    backupIntervalId = setInterval(function () {
      attachFn();
      pushIfChanged();
    }, backupMsStored);
  }

  /** Cleared while html.jsocial-frozen; thaw re-arms. */
  window.__jsocialPauseUnreadTimers = function () {
    clearBackupInterval();
  };

  window.__jsocialResumeUnreadTimers = function () {
    if (!window.__jsocialUnreadWatchStarted) return;
    startBackupInterval();
  };

  /**
   * @param {object} [opts]
   * @param {function(): Element|null} [opts.root] — optional mutation root (e.g. chat list)
   * @param {number} [opts.backupMs] — light backup interval (default 5000)
   * @param {number} [opts.startDelayMs] — delay before first attach (default 800)
   * @param {boolean} [opts.observeMutations] — false = timer backup only (safer for heavy SPAs)
   * @param {boolean} [opts.observeTitle] — observe <title> (default true when observing)
   */
  window.__jsocialStartUnreadWatch = function (opts) {
    opts = opts || {};
    if (window.__jsocialUnreadWatchStarted) return;
    window.__jsocialUnreadWatchStarted = true;

    backupMsStored = opts.backupMs || 5000;
    var startDelay = opts.startDelayMs || 800;
    var rootFn = typeof opts.root === 'function' ? opts.root : null;
    var observeMutations = opts.observeMutations !== false;
    var observeTitle = opts.observeTitle !== false;

    function attach() {
      if (!observeMutations) return;
      var titleEl = document.querySelector('title');
      if (observeTitle && titleEl && !titleEl.__jsocialObserved) {
        titleEl.__jsocialObserved = true;
        new MutationObserver(schedulePush).observe(titleEl, {
          childList: true,
          characterData: true,
          subtree: true
        });
      }
      if (rootFn) {
        var root = rootFn();
        if (root && !root.__jsocialObserved) {
          root.__jsocialObserved = true;
          new MutationObserver(schedulePush).observe(root, {
            childList: true,
            subtree: true,
            characterData: true,
            attributes: true,
            attributeFilter: ['aria-label', 'title', 'data-testid', 'class']
          });
        }
      } else if (document.body && !document.body.__jsocialObserved) {
        document.body.__jsocialObserved = true;
        new MutationObserver(schedulePush).observe(document.body, {
          childList: true,
          subtree: true,
          characterData: true
        });
      }
    }
    attachFn = attach;

    function boot() {
      attach();
      pushIfChanged();
      // Skip arming while already frozen (warm background boot).
      if (
        document.documentElement &&
        document.documentElement.classList.contains('jsocial-frozen')
      ) {
        return;
      }
      startBackupInterval();
    }

    if (document.readyState === 'loading') {
      document.addEventListener('DOMContentLoaded', function () {
        setTimeout(boot, startDelay);
      });
    } else {
      setTimeout(boot, startDelay);
    }
  };
})();
