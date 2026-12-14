import AppKit
import Foundation
import WebKit

extension AccountWebViewManager {
    /// Re-apply background freeze after a probe wakes SPA timers/animations.
    func freezeIfBackground(accountID: UUID) {
        guard accountID != activeAccountID else { return }
        suspendSlot(accountID: accountID)
    }

    private func nextPageEnergyGeneration(for accountID: UUID) -> UInt64 {
        let next = (pageEnergyGeneration[accountID] ?? 0) + 1
        pageEnergyGeneration[accountID] = next
        return next
    }

    func suspendSlot(accountID: UUID) {
        guard slots[accountID]?.webView != nil else { return }
        let generation = nextPageEnergyGeneration(for: accountID)
        pageEnergyDesiredAction[accountID] = .freeze
        applyPageEnergyJS(accountID: accountID, action: .freeze, generation: generation)
    }

    func resumeSlot(accountID: UUID) {
        guard slots[accountID]?.webView != nil else { return }
        let generation = nextPageEnergyGeneration(for: accountID)
        pageEnergyDesiredAction[accountID] = .thaw
        applyPageEnergyJS(accountID: accountID, action: .thaw, generation: generation)
    }

    /// Runs freeze/thaw JS and repairs when a stale completion lost the DOM race.
    private func applyPageEnergyJS(accountID: UUID, action: PageEnergyAction, generation: UInt64) {
        guard let webView = slots[accountID]?.webView else { return }
        if action == .thaw {
            webView.setAllMediaPlaybackSuspended(false)
        }
        let script = action == .freeze ? Self.freezeBackgroundPageJS : Self.thawForegroundPageJS
        webView.evaluateJavaScript(script) { [weak self] _, _ in
            Task { @MainActor in
                guard let self else { return }
                let current = self.pageEnergyGeneration[accountID] ?? 0
                let desired = self.pageEnergyDesiredAction[accountID]
                guard let repair = PageEnergyPolicy.repairAction(
                    completed: action,
                    completedGeneration: generation,
                    currentGeneration: current,
                    desired: desired
                ) else { return }
                // Re-apply under the current generation (no bump) so a late freeze
                // cannot leave an active tab paused after a newer thaw.
                self.applyPageEnergyJS(
                    accountID: accountID,
                    action: repair,
                    generation: current
                )
            }
        }
    }

    /// Pause CSS/WAAPI animations + media while a warm tab sits detached.
    /// Recipe backup intervals pause via __jsocialPause*Timers; MutationObservers stay.
    /// Also gates requestAnimationFrame — IG keeps rAF loops alive after CSS pause alone.
    private static let freezeBackgroundPageJS = """
    (function () {
      try {
        if (!document.documentElement) return;
        if (!window.__jsocialNativeRAF) {
          window.__jsocialNativeRAF = window.requestAnimationFrame.bind(window);
          window.__jsocialNativeCAF = window.cancelAnimationFrame.bind(window);
        }
        // Always (re)install soft-freeze wrapper — upgrades stale hard-gate from older sessions.
        window.__jsocialFreezeHooks = 2;
        window.requestAnimationFrame = function (cb) {
          if (
            document.documentElement &&
            document.documentElement.classList.contains('jsocial-frozen')
          ) {
            return window.__jsocialNativeRAF(function (t) {
              setTimeout(function () {
                try { cb(t); } catch (e) {}
              }, 1000);
            });
          }
          return window.__jsocialNativeRAF(cb);
        };
        window.cancelAnimationFrame = function (id) {
          return window.__jsocialNativeCAF(id);
        };
        if (!window.__jsocialPausedAnims) window.__jsocialPausedAnims = [];
        if (!document.getElementById('jsocial-freeze-style')) {
          var s = document.createElement('style');
          s.id = 'jsocial-freeze-style';
          s.textContent = 'html.jsocial-frozen *,html.jsocial-frozen *::before,html.jsocial-frozen *::after{animation-play-state:paused!important;}';
          (document.head || document.documentElement).appendChild(s);
        }
        document.documentElement.classList.add('jsocial-frozen');
        // Pause recipe backup intervals (unread/profile/IG optimize) — MutationObservers stay.
        try { if (typeof window.__jsocialPauseUnreadTimers === 'function') window.__jsocialPauseUnreadTimers(); } catch (e) {}
        try { if (typeof window.__jsocialPauseProfileTimers === 'function') window.__jsocialPauseProfileTimers(); } catch (e) {}
        try { if (typeof window.__jsocialPauseIGOptimizeTimers === 'function') window.__jsocialPauseIGOptimizeTimers(); } catch (e) {}
        if (document.getAnimations) {
          document.getAnimations().forEach(function (a) {
            try {
              if (a.playState === 'running') {
                a.pause();
                window.__jsocialPausedAnims.push(a);
              }
            } catch (e) {}
          });
        }
        document.querySelectorAll('video,audio').forEach(function (m) {
          try { m.pause(); } catch (e) {}
        });
      } catch (e) {}
    })()
    """

    private static let thawForegroundPageJS = """
    (function () {
      try {
        if (document.documentElement) {
          document.documentElement.classList.remove('jsocial-frozen');
        }
        var list = window.__jsocialPausedAnims || [];
        for (var i = 0; i < list.length; i++) {
          try { list[i].play(); } catch (e) {}
        }
        window.__jsocialPausedAnims = [];
        // Do not call media.play() — forces broken players on IG after suspend cycles.
        // Kick one frame so SPA loops can restart after soft-freeze.
        if (window.__jsocialNativeRAF) {
          try { window.__jsocialNativeRAF(function () {}); } catch (e) {}
        }
        // Re-arm recipe backup intervals paused during freeze.
        try { if (typeof window.__jsocialResumeUnreadTimers === 'function') window.__jsocialResumeUnreadTimers(); } catch (e) {}
        try { if (typeof window.__jsocialResumeProfileTimers === 'function') window.__jsocialResumeProfileTimers(); } catch (e) {}
        try { if (typeof window.__jsocialResumeIGOptimizeTimers === 'function') window.__jsocialResumeIGOptimizeTimers(); } catch (e) {}
      } catch (e) {}
    })()
    """
}
