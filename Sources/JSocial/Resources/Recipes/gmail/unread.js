/**
 * Gmail unread probe — Primary Inbox conversations only; never steals the page.
 *
 * Intended surface: Primary list (`#inbox` / `#category/primary`, or inbox search).
 * Updates / Social / Promotions / Forums / Starred / open thread → return null
 * (keep previous Primary baseline; same pattern as Meta Suite wrong-filter).
 *
 * Gmail keeps lists it has shown (other categories, searches) mounted but
 * hidden, so only rendered rows count. Mid-switch, unread rows that exceed the
 * Inbox badge, or a list with no rendered rows, mean a stale list → null.
 */
(function () {
  function hash() {
    return (location.hash || '').toLowerCase();
  }

  /** Other Gmail categories / folders — never publish as Primary. */
  function isNonPrimaryHash(h) {
    if (h.indexOf('#category/') === 0 && h.indexOf('#category/primary') !== 0) {
      return true;
    }
    if (
      h.indexOf('#starred') === 0 ||
      h.indexOf('#snoozed') === 0 ||
      h.indexOf('#sent') === 0 ||
      h.indexOf('#drafts') === 0 ||
      h.indexOf('#spam') === 0 ||
      h.indexOf('#trash') === 0 ||
      h.indexOf('#all') === 0 ||
      h.indexOf('#important') === 0 ||
      h.indexOf('#scheduled') === 0 ||
      h.indexOf('#label/') === 0
    ) {
      return true;
    }
    return false;
  }

  /** Title of Updates/Social/… while hash may still say #inbox mid-switch. */
  function titleLooksNonPrimary(title) {
    var t = (title || '').trim();
    return /^(Updates|Social|Promotions|Forums|Starred|Snoozed|Sent|Drafts|Spam|Trash|Important|Scheduled|All Mail|更新|ソーシャル|プロモーション|フォーラム|スター付き)\b/i.test(
      t
    );
  }

  /**
   * True only on the Primary conversation *list* — not #inbox/<threadId>,
   * not other categories/folders.
   */
  function onInboxList() {
    var h = hash();
    if (isNonPrimaryHash(h)) return false;
    if (titleLooksNonPrimary(document.title || '')) return false;
    if (h.indexOf('#inbox/') === 0) return false;
    if (h.indexOf('#category/primary/') === 0) return false;
    if (!h || h === '#' || h === '#inbox') return true;
    if (h === '#category/primary' || h.indexOf('#category/primary?') === 0) {
      return true;
    }
    if (h.indexOf('#search/') === 0) {
      try {
        var q = decodeURIComponent(h.slice('#search/'.length));
        if (/\bin:inbox\b/i.test(q) && !/\bin:(sent|trash|spam|drafts)\b/i.test(q)) {
          return true;
        }
      } catch (e) {}
    }
    return false;
  }

  /**
   * Stale other-category DOM after hash/title already flipped to Primary:
   * unread rows outnumber the Inbox conversation badge.
   */
  function listLooksStaleForInboxBadge(count) {
    var rows = desktopUnreadRows().length;
    if (!rows) return false;
    if (count <= 0) return true;
    return rows > count;
  }

  function parseTitleCount(title) {
    var t = title || '';
    var m = t.match(/\bInbox\s*\((\d+)\)/i);
    if (m) return parseInt(m[1], 10) || 0;
    m = t.match(/^\((\d+)\)\s*Inbox\b/i);
    if (m) return parseInt(m[1], 10) || 0;
    m = t.match(/受信トレイ\s*\((\d+)\)/);
    if (m) return parseInt(m[1], 10) || 0;
    m = t.match(/^\((\d+)\)\s*受信トレイ/);
    if (m) return parseInt(m[1], 10) || 0;
    return 0;
  }

  /** Left-nav Inbox badge count (EN/JA). */
  function inboxNavCount() {
    var links = document.querySelectorAll(
      'a[href*="#inbox"], a[aria-label*="Inbox" i], a[aria-label*="受信トレイ"]'
    );
    var best = 0;
    for (var i = 0; i < links.length; i++) {
      var a = links[i];
      var href = (a.getAttribute('href') || '').toLowerCase();
      var alOnly = (a.getAttribute('aria-label') || '').trim();
      if (href && href.indexOf('#inbox') === -1 && href.indexOf('/inbox') === -1) {
        if (!/^inbox\b/i.test(alOnly) && !/^受信トレイ/.test(alOnly)) continue;
      }
      var label = (alOnly || a.textContent || '').replace(/\s+/g, ' ').trim();
      if (!/\binbox\b/i.test(label) && !/受信トレイ/.test(label)) continue;
      var m =
        label.match(/^(?:inbox|受信トレイ)\s*\((\d+)\)/i) ||
        label.match(/^(?:inbox|受信トレイ)\s+(\d+)\b/i) ||
        label.match(/(?:inbox|受信トレイ)\s*\((\d+)\)/i) ||
        label.match(/(?:inbox|受信トレイ)\s+(\d+)\b/i);
      if (m) {
        var n = parseInt(m[1], 10) || 0;
        if (n > best && n < 100000) best = n;
      }
    }
    return best;
  }

  function inboxThreadCount() {
    return Math.max(parseTitleCount(document.title || ''), inboxNavCount());
  }

  function isRendered(el) {
    return el.getClientRects().length > 0;
  }

  /** Conversation rows exist but none is rendered (list hidden mid-navigation). */
  function listHidden() {
    var rows = document.querySelectorAll('tr.zA');
    if (!rows.length) return false;
    for (var i = 0; i < rows.length; i++) {
      if (isRendered(rows[i])) return false;
    }
    return true;
  }

  function desktopUnreadRows() {
    var nodes = document.querySelectorAll('tr.zA.zE');
    var out = [];
    var seen = {};
    for (var i = 0; i < nodes.length; i++) {
      var row = nodes[i];
      if (!isRendered(row)) continue;
      var idEl = row.querySelector('[data-legacy-thread-id], span[data-thread-id]');
      var id =
        (idEl &&
          (idEl.getAttribute('data-legacy-thread-id') ||
            idEl.getAttribute('data-thread-id'))) ||
        row.getAttribute('data-legacy-thread-id') ||
        String(i);
      if (seen[id]) continue;
      seen[id] = true;
      out.push(row);
    }
    return out;
  }

  function mobileUnreadRows() {
    return Array.prototype.slice.call(
      document.querySelectorAll(
        'div[role="listitem"][aria-label*="unread" i], ' +
          'div[role="option"][aria-label*="unread" i], ' +
          'div[data-unread="true"]'
      )
    ).filter(isRendered);
  }

  function unreadRows() {
    if (!onInboxList()) return [];
    var desktop = desktopUnreadRows();
    if (desktop.length) return desktop;
    return mobileUnreadRows();
  }

  function metaFromAria(row) {
    var aria = (row.getAttribute('aria-label') || '').trim();
    if (!aria) return null;
    var raw = aria.replace(/^unread[, ]+/i, '').trim();
    var parts = raw.split(',').map(function (p) {
      return p.trim();
    }).filter(Boolean);
    if (!parts.length) return null;
    return {
      sender: parts[0].slice(0, 120),
      subject: parts.length > 1 ? parts[1].slice(0, 120) : null,
      snippet: parts.length > 2 ? parts.slice(2).join(', ').slice(0, 120) : null
    };
  }

  function rowSender(row) {
    if (!row) return null;
    var el =
      row.querySelector('span[email]') ||
      row.querySelector('.yW span[name]') ||
      row.querySelector('.bA4 span[name]') ||
      row.querySelector('.bA4 span') ||
      row.querySelector('span[name]');
    if (el) {
      var t = (
        el.getAttribute('name') ||
        el.getAttribute('email') ||
        el.textContent ||
        ''
      )
        .trim()
        .replace(/\s+/g, ' ')
        .replace(/\s+\d+$/, '')
        .trim();
      if (t && !/^unread$/i.test(t)) return t.slice(0, 120);
    }
    var aria = metaFromAria(row);
    return aria ? aria.sender : null;
  }

  function rowSubject(row) {
    if (!row) return null;
    var el =
      row.querySelector('span[data-thread-id]') ||
      row.querySelector('.bqe') ||
      row.querySelector('.bog') ||
      row.querySelector('.y6 span') ||
      row.querySelector('[data-legacy-thread-id]');
    if (el) {
      var t = (el.textContent || '').trim().replace(/\s+/g, ' ');
      if (t) return t.slice(0, 120);
    }
    var aria = metaFromAria(row);
    return aria ? aria.subject : null;
  }

  function rowSnippet(row) {
    if (!row) return null;
    var el = row.querySelector('.y2') || row.querySelector('.xT span.y2');
    if (el) {
      var t = (el.textContent || '')
        .trim()
        .replace(/\s+/g, ' ')
        .replace(/^[\s\-–—]+/, '');
      if (t) return t.slice(0, 120);
    }
    var aria = metaFromAria(row);
    return aria ? aria.snippet : null;
  }

  function rowPreview(row) {
    var subject = rowSubject(row);
    var snippet = rowSnippet(row);
    if (subject && snippet) {
      // Gmail often prefixes snippet with " - " or repeats the subject.
      var snip = snippet.replace(/^[\s\-–—]+/, '');
      if (snip.indexOf(subject) === 0) {
        snip = snip.slice(subject.length).replace(/^[\s\-–—]+/, '');
      }
      if (!snip) return subject.slice(0, 160);
      return (subject + ' — ' + snip).slice(0, 160);
    }
    return (snippet || subject || '').slice(0, 160) || null;
  }

  function rowThreadId(row) {
    if (!row) return null;
    var idEl = row.querySelector('[data-legacy-thread-id], span[data-thread-id], [data-thread-id]');
    var id =
      (idEl &&
        (idEl.getAttribute('data-legacy-thread-id') ||
          idEl.getAttribute('data-thread-id'))) ||
      row.getAttribute('data-legacy-thread-id') ||
      row.getAttribute('data-thread-id');
    if (id && String(id).trim()) return String(id).trim().slice(0, 80);
    return null;
  }

  function collectActivity(limit) {
    var rows = unreadRows();
    var lines = [];
    var seen = {};
    // limit 0 → collect none (do not scrape unlimited when badge is 0).
    var max = typeof limit === 'number' && limit > 0 ? limit : 0;
    if (!max) return lines;
    for (var i = 0; i < rows.length; i++) {
      if (lines.length >= max) break;
      var row = rows[i];
      var sender = rowSender(row);
      if (!sender) continue;
      // Skip unstable row-index ids — remounts renotify as “new”.
      var tid = rowThreadId(row);
      if (!tid) continue;
      if (seen[tid]) continue;
      seen[tid] = true;
      // id + tab + sender=preview — Swift diffs by id; banner uses sender/preview.
      lines.push(tid + '\t' + sender + '=' + (rowPreview(row) || ''));
    }
    return lines;
  }

  function isProbeReady() {
    var t = (document.title || '').trim();
    if (!t || /^Gmail$/i.test(t) || /^mail$/i.test(t)) return false;
    if (document.querySelector('tr.zA, div[role="main"], [role="main"]')) return true;
    if (/\bInbox\b/i.test(t) || /受信トレイ/.test(t) || inboxNavCount() > 0) return true;
    return /gmail|mail\.google/i.test(t);
  }

  window.__jsocialReady = function () {
    return isProbeReady();
  };

  window.__jsocialProbeUnread = function () {
    if (!isProbeReady()) return null;
    // Primary Inbox list only — ignore Updates/Social/… and open threads
    // so category tab switches do not re-banner (keep previous baseline).
    if (!onInboxList()) return null;

    if (listHidden()) return null;
    var count = inboxThreadCount();
    // Hash/title already Primary while Updates rows still mounted.
    if (listLooksStaleForInboxBadge(count)) return null;

    var rows = unreadRows();
    // Cap to inbox badge — leftover DOM rows after Starred/Sent inflate the map.
    var lines = collectActivity(count);
    var sender = null;
    var preview = null;

    if (rows.length) {
      sender = rowSender(rows[0]);
      preview = rowPreview(rows[0]);
    } else if (lines.length) {
      var parsed = lines[0];
      var tab = parsed.indexOf('\t');
      if (tab !== -1) parsed = parsed.slice(tab + 1);
      var eq = parsed.indexOf('=');
      sender = eq === -1 ? parsed || null : parsed.slice(0, eq) || null;
      preview = eq === -1 ? null : parsed.slice(eq + 1) || null;
    }

    var payload = {
      count: count,
      sender: sender,
      preview: preview
    };

    if (lines.length) {
      payload.activityKey = lines.join('\n');
    } else if (count === 0) {
      // Trusted empty on Primary list (badge clear). Missing activityKey →
      // Swift keeps a stale badge (probe zero ignored).
      payload.activityKey = '';
    }

    return payload;
  };

  if (typeof window.__jsocialStartUnreadWatch === 'function') {
    window.__jsocialStartUnreadWatch({ backupMs: 5000, startDelayMs: 1000 });
  }
})();
