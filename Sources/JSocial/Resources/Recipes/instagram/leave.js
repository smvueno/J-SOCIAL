/**
 * Instagram leave-open-conversation (mode: stay).
 *
 * Stay on the open `/direct/t/…` URL. While away, wrap fetch + XHR so
 * mark-seen style requests no-op / fake-OK (like opening a Reel/image in-chat).
 * Does NOT navigate. Does NOT fake Page Visibility or window-focus signals
 * (those are the WhatsApp leave path).
 *
 * Injected atDocumentStart; also safe to eval again (idempotent install).
 */
(function () {
  if (window.__jsocialIGLeaveInstalled) return;
  window.__jsocialIGLeaveInstalled = true;
  window.__jsocialIGAway = false;

  // Lab CDP: GraphQL names useIGDMarkThreadAsReadMutation / …ValidationMutation
  var SEEN_BODY = /mark_seen|markSeen|item_seen|thread_seen|MarkThreadAsRead|useIGDMarkThreadAsRead/i;

  function looksLikeMarkSeen(url, body) {
    var u = typeof url === 'string' ? url : String(url || '');
    if (u.indexOf('/seen/') !== -1) return true;
    if (SEEN_BODY.test(u)) return true;
    if (body == null) return false;
    try {
      if (typeof body === 'string') return SEEN_BODY.test(body);
      if (typeof URLSearchParams !== 'undefined' && body instanceof URLSearchParams) {
        return SEEN_BODY.test(body.toString());
      }
      if (typeof FormData !== 'undefined' && body instanceof FormData) {
        var parts = [];
        body.forEach(function (v, k) {
          parts.push(k + '=' + v);
        });
        return SEEN_BODY.test(parts.join('&'));
      }
    } catch (e) {}
    return false;
  }

  function fakeOkResponse() {
    try {
      return new Response('{}', {
        status: 200,
        statusText: 'OK',
        headers: { 'Content-Type': 'application/json' }
      });
    } catch (e) {
      return Promise.resolve({ ok: true, status: 200, json: function () { return Promise.resolve({}); } });
    }
  }

  var nativeFetch = window.fetch;
  if (typeof nativeFetch === 'function') {
    window.fetch = function (input, init) {
      try {
        if (window.__jsocialIGAway) {
          var url = typeof input === 'string'
            ? input
            : (input && input.url) ? input.url : String(input || '');
          var body = init && init.body != null
            ? init.body
            : (input && typeof input === 'object' && input.body != null ? input.body : null);
          if (looksLikeMarkSeen(url, body)) {
            return Promise.resolve(fakeOkResponse());
          }
        }
      } catch (e) {}
      return nativeFetch.apply(this, arguments);
    };
  }

  var XHR = window.XMLHttpRequest;
  if (typeof XHR === 'function') {
    var nativeOpen = XHR.prototype.open;
    var nativeSend = XHR.prototype.send;
    XHR.prototype.open = function (method, url) {
      try {
        this.__jsocialIGUrl = typeof url === 'string' ? url : String(url || '');
      } catch (e) {
        this.__jsocialIGUrl = '';
      }
      return nativeOpen.apply(this, arguments);
    };
    XHR.prototype.send = function (body) {
      try {
        if (window.__jsocialIGAway && looksLikeMarkSeen(this.__jsocialIGUrl, body)) {
          var self = this;
          setTimeout(function () {
            try {
              Object.defineProperty(self, 'readyState', { configurable: true, get: function () { return 4; } });
              Object.defineProperty(self, 'status', { configurable: true, get: function () { return 200; } });
              Object.defineProperty(self, 'responseText', { configurable: true, get: function () { return '{}'; } });
              Object.defineProperty(self, 'response', { configurable: true, get: function () { return '{}'; } });
              if (typeof self.onreadystatechange === 'function') self.onreadystatechange();
              if (typeof self.onload === 'function') self.onload();
            } catch (e) {}
          }, 0);
          return;
        }
      } catch (e) {}
      return nativeSend.apply(this, arguments);
    };
  }

  /**
   * Leave: suppress mark-seen while staying on the open DM.
   * @returns {string} JSON {ok, already?, away}
   */
  window.__jsocialLeaveAway = function () {
    try {
      if (window.__jsocialIGAway === true) {
        return JSON.stringify({ ok: true, already: true, away: true });
      }
      window.__jsocialIGAway = true;
      try {
        if (document.activeElement && typeof document.activeElement.blur === 'function') {
          document.activeElement.blur();
        }
      } catch (e) {}
      return JSON.stringify({ ok: true, away: true });
    } catch (e) {
      return JSON.stringify({ ok: false, why: String(e) });
    }
  };

  /**
   * Warm reselect: allow mark-seen again.
   * @returns {string} JSON {ok, already?, away}
   */
  window.__jsocialLeaveRestore = function () {
    try {
      if (window.__jsocialIGAway !== true) {
        return JSON.stringify({ ok: true, already: true, away: false });
      }
      window.__jsocialIGAway = false;
      return JSON.stringify({ ok: true, away: false });
    } catch (e) {
      return JSON.stringify({ ok: false, why: String(e) });
    }
  };
})();
