/**
 * Gmail — signed-in Google Account avatar (top-right).
 * Never use message-row / sender avatars.
 */
(function () {
  function upgrade(url) {
    return typeof window.__jsocialUpgradeAvatarURL === 'function'
      ? window.__jsocialUpgradeAvatarURL(url)
      : url;
  }

  function bestImg(img) {
    return typeof window.__jsocialBestImgURL === 'function'
      ? window.__jsocialBestImgURL(img)
      : img && img.src
        ? upgrade(img.src)
        : null;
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

  function isPhotoURL(url) {
    if (!url || typeof url !== 'string') return false;
    if (!/^https?:\/\//i.test(url)) return false;
    // Initials / empty masks are not a real profile photo.
    if (/profile_mask|silhouette|avatar_default|no.?photo/i.test(url)) return false;
    return true;
  }

  function accountButton() {
    return (
      document.querySelector('a[aria-label*="Google Account"]') ||
      document.querySelector('a[aria-label*="Google-Konto"]') ||
      document.querySelector('a[aria-label*="Cuenta de Google"]') ||
      document.querySelector('a[href*="accounts.google.com"][aria-label]') ||
      document.querySelector('header a[aria-label*="@"][role="button"]') ||
      document.querySelector('a[aria-label*="@"][href*="SignOutOptions"]')
    );
  }

  function fromAccountButton() {
    var btn = accountButton();
    if (!btn) return null;

    var img = btn.querySelector('img[src^="http"]');
    if (img) {
      var u = bestImg(img);
      if (u && isPhotoURL(u)) return u;
    }

    var nodes = [btn].concat(Array.prototype.slice.call(btn.querySelectorAll('*')));
    for (var i = 0; i < nodes.length; i++) {
      var b = bgURL(nodes[i]);
      if (b && isPhotoURL(b)) return b;
    }
    return null;
  }

  window.__jsocialDumpProfileCandidates = function () {
    var btn = accountButton();
    var label = btn ? btn.getAttribute('aria-label') || '' : '';
    return JSON.stringify({
      hasButton: !!btn,
      label: label.slice(0, 120),
      pick: fromAccountButton(),
      title: document.title.slice(0, 80),
    });
  };

  window.__jsocialProfileReady = function () {
    return !!accountButton();
  };

  window.__jsocialFetchProfilePicture = async function () {
    return fromAccountButton();
  };
})();
