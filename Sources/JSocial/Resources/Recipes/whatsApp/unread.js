/**
 * WhatsApp Web — chat unread probe. Live watch via shared __jsocialStartUnreadWatch.
 */
(function () {
  if (window.__jsocialWAInstalled) return;
  window.__jsocialWAInstalled = true;

  var lastMainSnapshot = null;

  function parseTitleCount(title) {
    var m = title.match(/^\((\d+)\)/);
    return m ? parseInt(m[1], 10) || 0 : 0;
  }

  function chatListRoot() {
    return (
      document.querySelector('#pane-side') ||
      document.querySelector('[aria-label="Chat list"]') ||
      document.querySelector('[data-testid="chat-list"]') ||
      document.querySelector('#side')
    );
  }

  function isUnreadBadge(el) {
    if (!el) return false;
    var label = (el.getAttribute('aria-label') || '').toLowerCase();
    if (label.indexOf('unread') !== -1) return true;
    var tid = el.getAttribute('data-testid') || '';
    return tid.indexOf('unread') !== -1;
  }

  function unreadFromRow(row) {
    var badge =
      row.querySelector('[data-testid="icon-unread-count"]') ||
      row.querySelector('[data-testid="icon-unread"]') ||
      row.querySelector('[aria-label*="unread message" i]') ||
      row.querySelector('[aria-label*="unread messages" i]') ||
      row.querySelector('[aria-label*="unread" i]');
    if (!badge) return 0;
    var label = badge.getAttribute('aria-label') || badge.textContent || '';
    var m = label.match(/(\d+)/);
    if (m) return parseInt(m[1], 10) || 0;
    var t = (badge.textContent || '').trim();
    if (/^\d+$/.test(t)) return parseInt(t, 10) || 0;
    // Explicit unread marker without a digit counts as 1; never invent otherwise.
    if (/unread/i.test(label)) return 1;
    return 0;
  }

  function nameFromRow(row) {
    var titled = row.querySelector('span[title]');
    if (titled && !isUnreadBadge(titled)) {
      var name = (titled.getAttribute('title') || titled.textContent || '').trim();
      if (name && !/^\d+$/.test(name) && !/unread/i.test(name)) return name;
    }
    var frame = row.querySelector(
      '[data-testid="cell-frame-title"] span, [data-testid="cell-frame-title"]'
    );
    if (frame && !isUnreadBadge(frame)) {
      var n = (frame.textContent || '').trim();
      if (n && !/^\d+$/.test(n) && !/unread/i.test(n)) return n;
    }
    return null;
  }

  /** True for WA Design System / status icon nodes (ligature names leak via textContent). */
  function isIconEl(el) {
    if (!el || el.nodeType !== 1) return false;
    var tag = el.tagName || '';
    if (tag === 'SVG' || tag === 'PATH' || tag === 'USE') return true;
    var tid = el.getAttribute('data-testid') || '';
    if (/status|icon|check|ack|last-msg-status|msg-dblcheck|msg-check/i.test(tid)) {
      return true;
    }
    var cls = el.getAttribute('class') || '';
    if (/(?:^|\s)(?:wd[sc]-)?ic-[a-z0-9_-]+/i.test(cls)) return true;
    if (/(?:^|\s)wds-icon(?:\s|$|-)/i.test(cls)) return true;
    return false;
  }

  /** Collect visible text under root, skipping icon subtrees. */
  function textSkippingIcons(root) {
    if (!root) return '';
    var parts = [];
    function walk(node) {
      if (!node) return;
      if (node.nodeType === 3) {
        var t = (node.nodeValue || '').replace(/\s+/g, ' ').trim();
        if (t) parts.push(t);
        return;
      }
      if (node.nodeType !== 1) return;
      if (isIconEl(node)) return;
      var kids = node.childNodes;
      for (var i = 0; i < kids.length; i++) walk(kids[i]);
    }
    walk(root);
    return parts.join(' ');
  }

  /**
   * Strip icon ligature names that glue onto message text
   * (e.g. wds-ic-readAh, ic-imagePhoto, recalledYou deleted…).
   * Stops before CamelCase so "ic-imagePhoto" → "Photo".
   */
  function scrubPreview(text) {
    if (!text) return null;
    var p = String(text)
      // Icon tokens are lowercase; do not use /i or CamelCase tails get eaten.
      .replace(
        /\b(?:wd[sc]-)?ic-[a-z0-9]+(?:-[a-z0-9]+)*(?=[A-Z\u00C0-\u024F\u3040-\u9fff]|\s|[^\w-]|$)/g,
        ''
      )
      .replace(/\bwds-icon[a-z0-9_-]*/g, '')
      // recalledYou… — no \b after the word (next char is still a word char).
      .replace(
        /\b(recalled|forwarded|pinned|starred|muted|missed|camera|sticker|document|contact|location|poll|audio|video|voice|gif|status|dblcheck|delivered)(?=[A-Z\u00C0-\u024F\u3040-\u9fff])/g,
        ''
      )
      .replace(/\s+/g, ' ')
      .trim();
    if (!p || /^\d+$/.test(p) || /^unread\b/i.test(p)) return null;
    return p.slice(0, 120);
  }

  function previewFromRow(row, name) {
    var secondary = row.querySelector('[data-testid="cell-frame-secondary"]');
    if (secondary) {
      var titled = secondary.querySelector('span[title]');
      if (titled) {
        var fromAttr = scrubPreview(titled.getAttribute('title') || '');
        if (fromAttr && fromAttr !== name) return fromAttr;
      }
      var fromWalk = scrubPreview(textSkippingIcons(secondary));
      if (fromWalk && fromWalk !== name) return fromWalk;
    }
    var lines = (row.innerText || '')
      .split('\n')
      .map(function (x) {
        return scrubPreview(x);
      })
      .filter(Boolean);
    var body = lines.filter(function (x) {
      return (
        x !== name &&
        !/^\d+\s*unread/i.test(x) &&
        !/unread message/i.test(x)
      );
    });
    return body.length ? body[body.length - 1] : null;
  }

  /** The "Archived" entry at the top of the main list carries its own unread number. */
  function isArchivedEntry(row) {
    return !!row.querySelector('[data-icon*="archive" i]');
  }

  function searchHasText(side) {
    var fields = side.querySelectorAll(
      'input:not([type]), input[type="text"], input[type="search"], [contenteditable="true"]'
    );
    for (var i = 0; i < fields.length; i++) {
      var f = fields[i];
      var text = f.tagName === 'INPUT' ? f.value : f.textContent;
      if ((text || '').trim()) return true;
    }
    return false;
  }

  /** A filter chip other than the first ("All") is selected. */
  function filterNarrowsList(side) {
    var tabs = side.querySelectorAll('[role="tablist"] [role="tab"]');
    for (var i = 1; i < tabs.length; i++) {
      if (tabs[i].getAttribute('aria-selected') === 'true') return true;
    }
    return false;
  }

  /** A drawer (Archived, Starred, settings…) laid over the chat list. Unknown → false. */
  function listCovered(root) {
    var r = root.getBoundingClientRect();
    if (r.width < 1 || r.height < 1) return false;
    var x = r.left + r.width / 2;
    var y = r.top + Math.min(r.height / 2, 200);
    if (x < 0 || y < 0 || x >= window.innerWidth || y >= window.innerHeight) return false;
    var hit = document.elementFromPoint(x, y);
    return !!hit && !root.contains(hit);
  }

  /** Main chat list as the user left it: not Archived, a search or a filter chip. */
  function onMainChatList() {
    var root = chatListRoot();
    if (!root) return false;
    var side = document.querySelector('#side');
    if (side && (searchHasText(side) || filterNarrowsList(side))) return false;
    return !listCovered(root);
  }

  function collectUnreadChats() {
    var root = chatListRoot() || document;
    var rows = root.querySelectorAll(
      '[data-testid="cell-frame-container"], [role="row"], [role="listitem"]'
    );
    var chats = [];
    var seen = {};
    for (var i = 0; i < rows.length; i++) {
      var row = rows[i];
      if (isArchivedEntry(row)) continue;
      var unread = unreadFromRow(row);
      if (unread <= 0) continue;
      var name = nameFromRow(row) || 'WhatsApp chat';
      if (seen[name]) continue;
      seen[name] = true;
      chats.push({
        sender: name,
        preview: previewFromRow(row, name),
        unread: unread
      });
    }
    return chats;
  }

  window.__jsocialProbeUnread = function () {
    // Bare "WhatsApp" + empty/loading list → not ready (false zero → startup re-notify).
    if (!isProbeReady()) return null;
    // QR pairing screen is "ready" for shell, but must not publish count 0.
    if (isQRScreen()) return null;
    // Archived, search and filter views list other chats. Repeat the last main-list
    // snapshot: null would hand the badge to the title count.
    if (!onMainChatList()) return lastMainSnapshot;

    var chats = collectUnreadChats();
    var badgeSum = 0;
    for (var i = 0; i < chats.length; i++) badgeSum += chats[i].unread;
    var titleCount = parseTitleCount(document.title || '');
    var count = badgeSum > 0 ? badgeSum : titleCount;
    if (count <= 0 && titleCount > 0) count = titleCount;
    var top = chats.length ? chats[0] : null;
    var activityKey = chats
      .map(function (c) {
        return (c.sender || '') + '=' + (c.preview || '');
      })
      .join('\n');

    // Title often carries the latest preview: "WhatsApp | Yeah.."
    var titlePreview = null;
    var tm = (document.title || '').match(
      /^(\(\d+\)\s*)?WhatsApp(?:\s+Web)?\s*\|\s*(.+)$/i
    );
    if (tm) titlePreview = scrubPreview(tm[2]);

    var payload = {
      count: count,
      sender: top ? top.sender : null,
      preview: (top && top.preview) || titlePreview
    };
    // Only publish activityKey when we have chat rows or a confident zero.
    // Title-only (N) with empty list must use count↑ — empty "" was blocking banners.
    if (chats.length > 0 || count === 0) {
      payload.activityKey = activityKey;
    }
    lastMainSnapshot = payload;
    return payload;
  };

  function isQRScreen() {
    return !!document.querySelector(
      'canvas[aria-label*="Scan" i], [data-ref="qrcode"], [data-testid="qrcode"]'
    );
  }

  /** Strict: safe to read unread (avoids startup false-zero banners). */
  function isProbeReady() {
    if (isQRScreen()) return false;
    var root = chatListRoot();
    if (!root || (root.clientHeight || 0) < 40) return false;
    var t = (document.title || '').trim();
    if (/^WhatsApp(\s+Web)?$/i.test(t)) {
      var rows = root.querySelectorAll(
        '[data-testid="cell-frame-container"], [role="row"], [role="listitem"]'
      );
      if (!rows.length) return false;
    }
    return true;
  }

  /**
   * Loose: SPA shell is present. Must NOT require pane height — WA often boots in a
   * 0×0 offscreen webview; blocking here delays probes and skips layout remounts.
   */
  window.__jsocialReady = function () {
    if (isQRScreen()) {
      return true;
    }
    if (chatListRoot()) return true;
    var t = document.title || '';
    if (/^\(\d+\)\s*WhatsApp/i.test(t)) return true;
    if (t === 'WhatsApp' || t === 'WhatsApp Web') return false;
    return /whatsapp/i.test(t);
  };

  if (typeof window.__jsocialStartUnreadWatch === 'function') {
    window.__jsocialStartUnreadWatch({
      root: chatListRoot,
      backupMs: 4000,
      startDelayMs: 800
    });
  }
})();
