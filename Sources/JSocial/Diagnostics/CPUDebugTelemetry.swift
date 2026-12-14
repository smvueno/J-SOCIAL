import Foundation
import WebKit

/// Periodic per-slot SPA activity sample — distinguishes IG burn vs unread thrash vs failed freeze.
/// Evaluates sample JS on each warm slot (installs rAF counters). DEBUG builds also print results.
@MainActor
final class CPUDebugTelemetry {
    private let accountStore: AccountStore
    private let webManager: AccountWebViewManager
    private var task: Task<Void, Never>?

    private static let sampleJS = """
    (function () {
      try {
        if (!window.__jsocialRAFWrap) {
          window.__jsocialRAFWrap = true;
          window.__jsocialRAFCount = 0;
          var orig = window.requestAnimationFrame.bind(window);
          window.requestAnimationFrame = function (cb) {
            var frozen =
              document.documentElement &&
              document.documentElement.classList.contains('jsocial-frozen');
            if (!frozen) {
              window.__jsocialRAFCount = (window.__jsocialRAFCount || 0) + 1;
            } else {
              window.__jsocialRAFBlocked = (window.__jsocialRAFBlocked || 0) + 1;
            }
            return orig(cb);
          };
        }
        var vids = 0, play = 0;
        document.querySelectorAll('video').forEach(function (v) {
          vids++;
          if (!v.paused && !v.ended) play++;
        });
        var running = -1;
        if (document.getAnimations) {
          running = document.getAnimations().filter(function (a) {
            return a.playState === 'running';
          }).length;
        }
        var raf = window.__jsocialRAFCount || 0;
        var blocked = window.__jsocialRAFBlocked || 0;
        window.__jsocialRAFCount = 0;
        window.__jsocialRAFBlocked = 0;
        return JSON.stringify({
          frozen: !!(document.documentElement &&
            document.documentElement.classList.contains('jsocial-frozen')),
          path: (location.pathname || '').slice(0, 80),
          videos: vids,
          playing: play,
          anims: running,
          rafDelta: raf,
          rafBlocked: blocked,
          watchPushes: window.__jsocialWatchPushCount || 0,
          watchSchedules: window.__jsocialWatchScheduleCount || 0,
          igLite: !!window.__jsocialIGOptimize,
          igLiteMode: window.__jsocialIGOptimizeMode || null
        });
      } catch (e) {
        return JSON.stringify({ err: String(e) });
      }
    })()
    """

    init(accountStore: AccountStore, webManager: AccountWebViewManager) {
        self.accountStore = accountStore
        self.webManager = webManager
    }

    func start() {
        guard task == nil else { return }
        task = Task { [weak self] in
            while let self, !Task.isCancelled {
                await self.sampleAll()
                try? await Task.sleep(for: .seconds(12))
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
    }

    private func sampleAll() async {
        for account in accountStore.accounts {
            guard webManager.isWarm(accountID: account.id),
                  let webView = webManager.webViewForDebug(accountID: account.id)
            else { continue }
            #if DEBUG
            let raw = await evaluate(webView, Self.sampleJS) ?? "{}"
            let life = account.id == webManager.activeAccountID ? "active" : "warm"
            print(
                "[CPUDebug] \(account.shortLabel) \(account.keepAlivePolicy.rawValue) \(life) \(raw)"
            )
            #endif
        }
    }

    private func evaluate(_ webView: WKWebView, _ js: String) async -> String? {
        await withCheckedContinuation { cont in
            webView.evaluateJavaScript(js) { result, _ in
                cont.resume(returning: result as? String)
            }
        }
    }
}
