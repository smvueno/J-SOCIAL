/**
 * Instagram Direct — read inbox list only (never open threads / no Seen).
 *
 * Probes often run on /direct/t/* where list chrome is wrong, so off-list
 * results use the title badge only.
 */
(function () {
  function path() {
    return (location.pathname || '').toLowerCase();
  }

  function onDirectSurface() {
    return path().indexOf('/direct') !== -1;
  }

  function onInboxList() {
    var p = path();
    return (
      p.indexOf('/direct/inbox') !== -1 ||
      p === '/direct' ||
      p === '/direct/' ||
      p.indexOf('/direct/folder') !== -1 ||
      p.indexOf('/direct/new') !== -1
    );
  }

  function isProbeReady() {
    var t = (document.title || '').trim();
    if (!t || /^Instagram$/i.test(t)) return false;
    return onDirectSurface();
  }

  function parseTitleCount(title) {
    var m = title.match(/^\((\d+)\)/);
    return m ? parseInt(m[1], 10) || 0 : 0;
  }

  function isTimeLike(s) {
    return (
      /^\d+\s*[smhdw]$/i.test(s) ||
      /^\d+:\d+$/.test(s) ||
      /^(just now|yesterday|today|now)$/i.test(s) ||
      /^\d+\s*(min|mins|minute|minutes|hr|hrs|hour|hours|day|days|week|weeks|mo|month|months|yr|year|years)\b/i.test(
        s
      )
    );
  }

  function isNoiseToken(s) {
    if (!s) return true;
    if (s === '·' || s === '•') return true;
    if (/^\d+$/.test(s)) return true;
    if (/^unread$/i.test(s)) return true;
    if (isTimeLike(s)) return true;
    if (/^(active|online|sent|delivered|seen|enter)$/i.test(s)) return true;
    return false;
  }

  function stripTrailingTime(line) {
    var m = line.match(/^(.*?)(?:\s*[·•]\s*\S+)\s*$/);
    if (m && m[1] && !isTimeLike(m[1].trim())) return m[1].trim();
    return line;
  }

  function hasBoldText(row) {
    var nodes = row.querySelectorAll('span, div, h2, h3, a');
    for (var i = 0; i < nodes.length; i++) {
      var el = nodes[i];
      var styleAttr = el.getAttribute('style') || '';
      if (/font-weight:\s*(bold|[6-9]00)/i.test(styleAttr)) return true;
      try {
        var w = window.getComputedStyle(el).fontWeight;
        if (w === 'bold' || parseInt(w, 10) >= 600) return true;
      } catch (e) {}
    }
    return false;
  }

  function rawLines(row) {
    return (row.innerText || '')
      .split('\n')
      .map(function (x) {
        return x.trim().replace(/\s+/g, ' ');
      })
      .filter(Boolean);
  }

  function metaFromRow(row) {
    var lines = rawLines(row);
    var sender = null;
    var preview = null;
    for (var i = 0; i < lines.length; i++) {
      var line = lines[i];
      if (!sender) {
        if (isNoiseToken(line) || /\d+\s+new\s+messages?/i.test(line)) continue;
        sender = line;
        continue;
      }
      if (!preview) {
        if (isNoiseToken(line)) continue;
        preview = stripTrailingTime(line).slice(0, 120);
        break;
      }
    }
    if (sender && preview && sender === preview) preview = null;

    var hasTime =
      lines.some(isTimeLike) || lines.indexOf('·') !== -1 || lines.indexOf('•') !== -1;
    var looksLikeNote =
      (preview && /your note/i.test(preview)) ||
      (sender && /note in a while/i.test(sender));
    var looksLikeChrome =
      !sender ||
      /^partnership/i.test(sender || '') ||
      sender === 'Unread' ||
      looksLikeNote;

    var unread =
      !looksLikeChrome &&
      hasTime &&
      (hasBoldText(row) ||
        /\d+\s+new\s+messages?/i.test(preview || '') ||
        !!(row.getAttribute('aria-label') || '').match(/unread/i));

    return {
      sender: looksLikeChrome ? null : sender,
      preview: looksLikeChrome ? null : preview,
      unread: !!unread,
      hasTime: hasTime,
      bold: hasBoldText(row),
      lines: lines.slice(0, 6)
    };
  }

  function threadRows() {
    // Prefer real thread anchors when href is present.
    var links = document.querySelectorAll('a[href*="/direct/t/"]');
    var withHref = [];
    for (var i = 0; i < links.length; i++) {
      var href = links[i].getAttribute('href') || '';
      if (href.indexOf('/direct/t/') !== -1) withHref.push(links[i]);
    }
    if (withHref.length) return withHref;

    // Mobile layout: conversation rows often lack href — take listitems with chat-shaped text.
    var items = document.querySelectorAll('[role="listitem"], div[role="button"]');
    var out = [];
    for (var j = 0; j < items.length; j++) {
      var meta = metaFromRow(items[j]);
      if (meta.sender && meta.preview && meta.hasTime) out.push(items[j]);
    }
    return out;
  }

  function collectUnreadThreads() {
    var rows = threadRows();
    var out = [];
    var seen = {};
    for (var i = 0; i < rows.length; i++) {
      var row = rows[i];
      var href = row.getAttribute('href') || '';
      var meta = metaFromRow(row);
      if (!meta.unread || !meta.sender) continue;
      var id = href || meta.sender;
      if (seen[id]) continue;
      seen[id] = true;
      meta.id = id;
      out.push(meta);
    }
    return out;
  }

  function dumpInbox(limit) {
    var rows = threadRows();
    var parts = [];
    var n = Math.min(rows.length, limit || 8);
    for (var i = 0; i < n; i++) {
      var meta = metaFromRow(rows[i]);
      parts.push(
        '#' +
          i +
          ' unread=' +
          meta.unread +
          ' bold=' +
          meta.bold +
          ' sender=' +
          JSON.stringify(meta.sender) +
          ' preview=' +
          JSON.stringify(meta.preview) +
          ' lines=' +
          JSON.stringify(meta.lines)
      );
    }
    return (
      'path=' +
      location.pathname +
      ' inbox=' +
      onInboxList() +
      ' rows=' +
      rows.length +
      ' | ' +
      parts.join(' || ')
    );
  }

  window.__jsocialReady = function () {
    return isProbeReady();
  };

  window.__jsocialProbeUnread = function () {
    if (!isProbeReady()) return null;

    var titleCount = parseTitleCount(document.title || '');
    var threads = collectUnreadThreads();

    // Thread page — title badge only; omit activityKey so count↑ + last banner hint work.
    // Exception: title clear + visible list with zero unread rows → trusted "" (else badge sticks).
    if (!onInboxList() && threads.length === 0) {
      var listRows = threadRows();
      var offList = {
        count: titleCount,
        sender: null,
        preview: null,
        dump: dumpInbox(4)
      };
      if (titleCount === 0 && listRows.length > 0) {
        offList.activityKey = '';
      }
      return offList;
    }

    var count = titleCount > 0 ? titleCount : threads.length;
    var activityKey = threads
      .map(function (t) {
        return (t.sender || '') + '=' + (t.preview || '');
      })
      .join('\n');

    var top = threads.length ? threads[0] : null;
    var payload = {
      count: count,
      sender: top ? top.sender : null,
      preview: top ? top.preview : null,
      dump: dumpInbox(6)
    };

    // Only publish activityKey with real rows or confident zero — never "".
    if (activityKey) {
      payload.activityKey = activityKey;
    } else if (count === 0) {
      payload.activityKey = '';
    }
    return payload;
  };

  if (typeof window.__jsocialStartUnreadWatch === 'function') {
    window.__jsocialStartUnreadWatch({ backupMs: 4000, startDelayMs: 1000 });
  }
})();
