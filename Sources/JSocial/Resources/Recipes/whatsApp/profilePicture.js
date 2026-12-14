/**
 * WhatsApp Web — logged-in user's avatar only.
 * Never read chat-list / conversation avatars. Ignore static UI assets (Meta AI).
 * Own entry in the left rail is labeled "You" (opens profile / settings).
 *
 * WA CDN quirk (sole home): size bumps on cdn/mmg.whatsapp.net often 403 when
 * fetched out-of-page — override shared upgrade to identity; bestImg uses live URL.
 */
(function () {
  // Size bumps on WA CDN often 403 when fetched out-of-page — never upgrade.
  window.__jsocialUpgradeAvatarURL = function (url) {
    return url;
  };

  function upgrade(url) {
    return typeof window.__jsocialUpgradeAvatarURL === 'function'
      ? window.__jsocialUpgradeAvatarURL(url)
      : url;
  }

  function bestImg(img) {
    // Live <img> URL as-is (see file header — no size rewrite).
    if (!img) return null;
    if (img.currentSrc && /^https?:\/\//i.test(img.currentSrc)) return img.currentSrc;
    if (img.src && /^https?:\/\//i.test(img.src)) return img.src;
    return null;
  }

  /** Real WA avatars live on media CDN — not static.whatsapp.net UI packs. */
  function isRealAvatarURL(url) {
    if (!url || typeof url !== 'string') return false;
    if (!/^https?:\/\//i.test(url)) return false;
    if (/static\.whatsapp\.net/i.test(url)) return false;
    if (/\/rsrc\.php\//i.test(url)) return false;
    if (/data:image\/svg/i.test(url)) return false;
    return true;
  }

  function inForbiddenZone(el) {
    if (!el || !el.closest) return true;
    return !!(
      el.closest('#main') ||
      el.closest('[data-testid="chat-list"]') ||
      el.closest('[aria-label="Chat list"]') ||
      el.closest('[data-testid="conversation-panel-wrapper"]') ||
      el.closest('[data-testid="cell-frame-container"]') ||
      el.closest('div[role="listitem"]') ||
      el.closest('div[role="row"]')
    );
  }

  function bgURL(el) {
    if (!el) return null;
    var style = el.getAttribute('style') || '';
    var m = style.match(/background-image:\s*url\(["']?([^"')]+)/i);
    if (m && m[1]) return upgrade(m[1]);
    var computed = window.getComputedStyle(el).backgroundImage || '';
    var m2 = computed.match(/url\(["']?([^"')]+)/);
    if (m2 && m2[1] && m2[1] !== 'none') return upgrade(m2[1]);
    return null;
  }

  function urlFrom(el) {
    if (!el || inForbiddenZone(el)) return null;
    if (el.tagName === 'IMG') {
      var u = bestImg(el);
      return isRealAvatarURL(u) ? u : null;
    }
    var img = el.querySelector && el.querySelector('img[src^="http"]');
    if (img && !inForbiddenZone(img)) {
      var iu = bestImg(img);
      if (isRealAvatarURL(iu)) return iu;
    }
    var bg = bgURL(el);
    if (isRealAvatarURL(bg)) return bg;
    if (el.querySelectorAll) {
      var nodes = el.querySelectorAll('[style*="background-image"]');
      for (var i = 0; i < nodes.length; i++) {
        if (inForbiddenZone(nodes[i])) continue;
        var b = bgURL(nodes[i]);
        if (isRealAvatarURL(b)) return b;
      }
    }
    return null;
  }

  function railRoot() {
    return (
      document.querySelector('header[data-testid="chatlist-header"]') ||
      document.querySelector('div.two > header') ||
      null
    );
  }

  function labelOf(el) {
    return (
      (el.getAttribute('aria-label') || '') +
      ' ' +
      (el.getAttribute('title') || '')
    ).toLowerCase();
  }

  function isOwnProfileControl(label) {
    // Current WA Web: "You". Older: Profile / Settings.
    return (
      /^\s*you\s*$/i.test(label.trim()) ||
      /\byou\b/.test(label) ||
      /\bprofile\b/.test(label) ||
      (/\bsettings\b/.test(label) && !/\bchat\b/.test(label))
    );
  }

  function fromSideHeader() {
    var side = document.querySelector('#side') || document.querySelector('#pane-side');
    if (!side) return null;
    var header = side.querySelector(':scope > header') || side.querySelector('header');
    if (!header) return null;
    var img = header.querySelector('img[src^="http"]');
    if (img && !inForbiddenZone(img)) {
      var u = bestImg(img);
      if (isRealAvatarURL(u)) return u;
    }
    var bgNodes = header.querySelectorAll('[style*="background-image"], [data-testid*="avatar"]');
    for (var i = 0; i < bgNodes.length; i++) {
      if (inForbiddenZone(bgNodes[i])) continue;
      var b = bgURL(bgNodes[i]);
      if (isRealAvatarURL(b)) return b;
    }
    return null;
  }

  function fromRail() {
    var rail = railRoot();
    if (!rail) return null;

    var labeled = rail.querySelectorAll('[aria-label], [title], [data-navbar-item]');
    for (var i = 0; i < labeled.length; i++) {
      var el = labeled[i];
      if (inForbiddenZone(el)) continue;
      var label = labelOf(el);
      if (!isOwnProfileControl(label)) continue;
      var url = urlFrom(el);
      if (url) return url;
    }
    return null;
  }

  function fromOpenDrawer() {
    var roots = [
      document.querySelector('[data-testid="drawer-left"]'),
      document.querySelector('[data-testid="settings-drawer"]'),
      document.querySelector('[data-animate-drawer-open="true"]'),
    ];
    for (var r = 0; r < roots.length; r++) {
      var root = roots[r];
      if (!root || inForbiddenZone(root)) continue;
      var preferred = root.querySelector(
        '[data-testid="avatar"] img[src^="http"], [data-testid="default-user"] img[src^="http"]'
      );
      if (preferred && !inForbiddenZone(preferred)) {
        var u = bestImg(preferred);
        if (isRealAvatarURL(u)) return u;
      }
      var imgs = root.querySelectorAll('img[src^="http"]');
      for (var i = 0; i < imgs.length; i++) {
        if (inForbiddenZone(imgs[i])) continue;
        var url = bestImg(imgs[i]);
        if (isRealAvatarURL(url)) return url;
      }
      var bgNodes = root.querySelectorAll(
        '[style*="background-image"], [data-testid="avatar"], [data-testid="default-user"]'
      );
      for (var j = 0; j < bgNodes.length; j++) {
        if (inForbiddenZone(bgNodes[j])) continue;
        var b = bgURL(bgNodes[j]);
        if (isRealAvatarURL(b)) return b;
      }
    }
    return null;
  }

  function sleep(ms) {
    return new Promise(function (resolve) {
      setTimeout(resolve, ms);
    });
  }

  async function openOwnProfileDrawer() {
    var rail = railRoot();
    if (!rail) return false;
    var nodes = rail.querySelectorAll(
      '[aria-label], [title], [data-navbar-item], [role="button"], button'
    );
    var youBtn = null;
    for (var i = 0; i < nodes.length; i++) {
      var el = nodes[i];
      if (inForbiddenZone(el)) continue;
      var label = labelOf(el);
      if (/^\s*you\s*$/i.test(label.trim()) || label.trim() === 'you') {
        youBtn = el;
        break;
      }
      if (!youBtn && isOwnProfileControl(label)) youBtn = el;
    }
    if (youBtn) {
      youBtn.click();
      return true;
    }
    return false;
  }

  window.__jsocialDumpProfileCandidates = function () {
    var rail = railRoot();
    var candidates = [];
    function push(source, el, url) {
      candidates.push({
        source: source,
        tag: el && el.tagName,
        label: el ? labelOf(el).slice(0, 80) : '',
        testid: el ? el.getAttribute('data-testid') || '' : '',
        forbidden: el ? inForbiddenZone(el) : true,
        real: isRealAvatarURL(url),
        url: url ? String(url).slice(0, 120) : null,
      });
    }
    if (rail) {
      var labeled = rail.querySelectorAll('[aria-label], [data-navbar-item], button');
      for (var j = 0; j < labeled.length; j++) {
        push('rail-label', labeled[j], urlFrom(labeled[j]));
      }
    }
    push('fromRail', null, fromRail());
    push('fromSideHeader', null, fromSideHeader());
    push('fromDrawer', null, fromOpenDrawer());
    return JSON.stringify({
      hasRail: !!rail,
      title: document.title.slice(0, 80),
      pick: fromRail() || fromSideHeader() || fromOpenDrawer(),
      candidates: candidates.slice(0, 40),
    });
  };

  window.__jsocialProfileReady = function () {
    // Don't claim ready on UI assets — wait for a real avatar or open drawer on refresh.
    return !!(fromRail() || fromSideHeader() || fromOpenDrawer());
  };

  window.__jsocialFetchProfilePicture = async function (opts) {
    opts = opts || {};
    var url = fromRail() || fromSideHeader() || fromOpenDrawer();
    if (url) return url;
    if (opts.openDrawer) {
      if (await openOwnProfileDrawer()) {
        for (var attempt = 0; attempt < 8; attempt++) {
          await sleep(500);
          url = fromOpenDrawer() || fromRail() || fromSideHeader();
          if (url) return url;
        }
      }
    }
    return null;
  };
})();
