/**
 * Instagram — own avatar only (never DM thread-row faces).
 *
 * CDN fetch from page/Swift often fails (CORS / signed URL). Prefer rasterizing
 * the already-decoded <img> or <canvas> to a data URL in-page.
 */
(function () {
  // Don't rewrite signed cdninstagram URLs — bumps break oh=/oe= signatures.
  window.__jsocialUpgradeAvatarURL = function (url) {
    return url;
  };

  function isOwnProfileHref(href) {
    if (!href || typeof href !== 'string') return false;
    var path = href.split('?')[0].split('#')[0];
    if (!/^\/[A-Za-z0-9._]+\/?$/.test(path)) return false;
    if (/^\/(direct|explore|reels|accounts|stories|p|reel|tv|tags|challenge)\b/i.test(path)) {
      return false;
    }
    return true;
  }

  function rasterizeImg(img) {
    if (!img) return null;
    var w = img.naturalWidth || img.width || 0;
    var h = img.naturalHeight || img.height || 0;
    if (w < 24 || h < 24) return null;
    try {
      var c = document.createElement('canvas');
      var side = Math.min(640, Math.max(w, h));
      c.width = side;
      c.height = side;
      var ctx = c.getContext('2d');
      // cover-fit into square
      var scale = Math.max(side / w, side / h);
      var dw = w * scale;
      var dh = h * scale;
      ctx.drawImage(img, (side - dw) / 2, (side - dh) / 2, dw, dh);
      var data = c.toDataURL('image/png');
      if (data && data.length > 800) return data;
    } catch (e) {
      // Cross-origin without CORS taints the canvas.
    }
    return null;
  }

  function rasterizeCanvas(c) {
    if (!c || c.width < 24 || c.height < 24) return null;
    try {
      var data = c.toDataURL('image/png');
      if (data && data.length > 800) return data;
    } catch (e) {}
    return null;
  }

  function httpSrc(img) {
    if (!img) return null;
    if (img.currentSrc && /^https?:\/\//i.test(img.currentSrc)) return img.currentSrc;
    if (img.src && /^https?:\/\//i.test(img.src)) return img.src;
    return null;
  }

  /** Prefer data URL; fall back to https src. */
  function fromImg(img) {
    var data = rasterizeImg(img);
    if (data) return data;
    return httpSrc(img);
  }

  function imgUnder(el) {
    if (!el) return null;
    if (el.tagName === 'IMG') return fromImg(el);
    var img = el.querySelector && el.querySelector('img[src^="http"], img[srcset], img[currentSrc]');
    return fromImg(img);
  }

  function navProfileControl() {
    var labels = ['profile', 'profilo', 'perfil', 'プロフィール', 'profil'];
    var nodes = document.querySelectorAll(
      'a[role="link"], a[href], div[role="link"], span[role="link"], [aria-label]'
    );
    for (var i = 0; i < nodes.length; i++) {
      var el = nodes[i];
      var aria = (el.getAttribute('aria-label') || '').toLowerCase();
      var href = el.getAttribute('href') || '';
      var hitLabel = false;
      for (var j = 0; j < labels.length; j++) {
        if (aria === labels[j] || aria.indexOf(labels[j] + ' ') === 0) {
          hitLabel = true;
          break;
        }
      }
      if (!hitLabel && !isOwnProfileHref(href)) continue;
      if (href && /\/direct\//i.test(href)) continue;
      var got = imgUnder(el);
      if (got) return got;
      var canvas = el.querySelector && el.querySelector('canvas');
      var painted = rasterizeCanvas(canvas);
      if (painted) return painted;
    }
    return null;
  }

  function ownUsernameLinkAvatar() {
    var links = document.querySelectorAll('a[href^="/"]');
    for (var i = 0; i < links.length; i++) {
      var href = links[i].getAttribute('href') || '';
      if (!isOwnProfileHref(href)) continue;
      var got = imgUnder(links[i]);
      if (got) return got;
      var painted = rasterizeCanvas(links[i].querySelector('canvas'));
      if (painted) return painted;
    }
    return null;
  }

  function altProfileImg() {
    var candidates = [
      'img[alt*="profile picture" i]',
      'img[alt*="Foto del profilo" i]',
      'img[alt*="プロフィール写真" i]',
      'img[alt*="foto de perfil" i]',
    ];
    for (var i = 0; i < candidates.length; i++) {
      var got = fromImg(document.querySelector(candidates[i]));
      if (got) return got;
    }
    return null;
  }

  function headerNavImg() {
    var candidates = [
      'nav img[src*="cdninstagram"]',
      'nav img[src*="fbcdn"]',
      'header img[src*="cdninstagram"]',
      'header img[src*="fbcdn"]',
      '[role="navigation"] img[src^="http"]',
    ];
    for (var i = 0; i < candidates.length; i++) {
      var nodes = document.querySelectorAll(candidates[i]);
      for (var j = 0; j < nodes.length; j++) {
        var img = nodes[j];
        if (img.naturalWidth > 0 && img.naturalWidth < 24) continue;
        var got = fromImg(img);
        if (got) return got;
      }
    }
    return null;
  }

  function navCanvasDataURL() {
    var roots = document.querySelectorAll(
      'nav canvas, header canvas, [role="navigation"] canvas, a[href^="/"] canvas'
    );
    for (var i = 0; i < roots.length; i++) {
      var c = roots[i];
      var parent = c.closest && c.closest('a[href]');
      if (parent) {
        var href = parent.getAttribute('href') || '';
        if (href && /\/direct\//i.test(href)) continue;
      }
      var painted = rasterizeCanvas(c);
      if (painted) return painted;
    }
    return null;
  }

  var SOURCES = [
    navProfileControl,
    ownUsernameLinkAvatar,
    altProfileImg,
    headerNavImg,
    navCanvasDataURL,
  ];

  window.__jsocialDumpProfileCandidates = function () {
    var out = {
      title: (document.title || '').slice(0, 80),
      path: location.pathname,
    };
    for (var i = 0; i < SOURCES.length; i++) {
      try {
        var v = SOURCES[i]();
        out[SOURCES[i].name || 's' + i] = v
          ? v.indexOf('data:image/') === 0
            ? 'data'
            : 'url'
          : null;
      } catch (e) {
        out[SOURCES[i].name || 's' + i] = 'err';
      }
    }
    return JSON.stringify(out);
  };

  window.__jsocialProfileReady = function () {
    for (var i = 0; i < SOURCES.length; i++) {
      try {
        if (SOURCES[i]()) return true;
      } catch (e) {}
    }
    return false;
  };

  window.__jsocialFetchProfilePicture = async function () {
    for (var i = 0; i < SOURCES.length; i++) {
      try {
        var v = SOURCES[i]();
        if (v) return v;
      } catch (e) {}
    }
    return null;
  };
})();
