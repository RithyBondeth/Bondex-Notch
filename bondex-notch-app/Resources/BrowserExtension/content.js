(() => {
  const api = typeof browser !== 'undefined' ? browser : chrome;
  if (!api || !api.runtime) return;

  const MEDIA_EVENTS = [
    'play',
    'playing',
    'pause',
    'ended',
    'seeking',
    'seeked',
    'loadedmetadata',
    'durationchange',
    'volumechange',
    'emptied'
  ];

  let heartbeatTimer = null;
  let lastSerialized = '';
  let lastSentAt = 0;

  function findBestElement() {
    const list = document.querySelectorAll('video, audio');
    let best = null;
    let bestScore = -1;
    for (let i = 0; i < list.length; i++) {
      const el = list[i];
      const d = el.duration;
      if (!d || d !== d || d < 3) continue;
      const score = (el.paused ? 0 : 2) + (el.muted ? 0 : 1);
      if (score > bestScore || (score === bestScore && best && d > best.duration)) {
        best = el;
        bestScore = score;
      }
    }
    return best;
  }

  function resolveArtworkURL(raw) {
    if (!raw) return '';
    try {
      const u = new URL(raw, document.baseURI);
      return /^https?:$/.test(u.protocol) ? u.href : '';
    } catch {
      return '';
    }
  }

  function youtubeThumbnail() {
    try {
      const u = new URL(location.href);
      const host = u.hostname.toLowerCase();
      let id = '';
      if (host === 'youtu.be') {
        id = u.pathname.slice(1).split('/')[0] || '';
      } else if (host === 'youtube.com' || host.endsWith('.youtube.com')) {
        id = u.searchParams.get('v') || '';
        if (!id) {
          const parts = u.pathname.split('/').filter(Boolean);
          const idx = parts.findIndex((p) => p === 'shorts' || p === 'live' || p === 'embed');
          if (idx >= 0 && parts[idx + 1]) id = parts[idx + 1];
        }
      }
      if (/^[A-Za-z0-9_-]{11}$/.test(id)) {
        return `https://i.ytimg.com/vi/${id}/hqdefault.jpg`;
      }
    } catch {
      // Ignore malformed URLs.
    }
    return '';
  }

  function extractArtwork(el, meta) {
    if (meta && Array.isArray(meta.artwork)) {
      let bestWidth = -1;
      let bestSrc = '';
      for (const item of meta.artwork) {
        const w = parseInt(String(item.sizes || '').split('x')[0], 10) || 0;
        const candidate = resolveArtworkURL(item.src);
        if (candidate && w > bestWidth) {
          bestWidth = w;
          bestSrc = candidate;
        }
      }
      if (bestSrc) return bestSrc;
    }

    if (el && el.poster) {
      const poster = resolveArtworkURL(el.poster);
      if (poster) return poster;
    }

    const yt = youtubeThumbnail();
    if (yt) return yt;

    const metas = document.getElementsByTagName('meta');
    for (let i = 0; i < metas.length; i++) {
      const key =
        metas[i].getAttribute('property') ||
        metas[i].getAttribute('name') ||
        metas[i].getAttribute('itemprop') ||
        '';
      if (
        key === 'og:image' ||
        key === 'twitter:image' ||
        key === 'twitter:image:src' ||
        key === 'thumbnailUrl'
      ) {
        const url = resolveArtworkURL(metas[i].content);
        if (url) return url;
      }
    }
    return '';
  }

  function readState() {
    const el = findBestElement();
    if (!el) return null;

    let meta = null;
    try {
      meta = navigator.mediaSession && navigator.mediaSession.metadata;
    } catch {
      meta = null;
    }

    const title = ((meta && meta.title) || document.title || '').trim();
    if (!title) return null;

    const duration = Number.isFinite(el.duration) && el.duration > 0 ? el.duration : 0;
    const position = Number.isFinite(el.currentTime) && el.currentTime >= 0 ? el.currentTime : 0;

    return {
      title,
      artist: ((meta && meta.artist) || '').trim(),
      album: ((meta && meta.album) || '').trim(),
      isPlaying: !el.paused && !el.ended,
      duration,
      position,
      artworkURL: extractArtwork(el, meta) || null,
      pageURL: location.href,
      sampledAt: Date.now()
    };
  }

  function syncHeartbeat(isPlaying) {
    if (isPlaying && !heartbeatTimer) {
      heartbeatTimer = setInterval(() => report(false), 2000);
    } else if (!isPlaying && heartbeatTimer) {
      clearInterval(heartbeatTimer);
      heartbeatTimer = null;
    }
  }

  function report(force) {
    const state = readState();
    syncHeartbeat(Boolean(state && state.isPlaying));

    const stableKey = state
      ? JSON.stringify([
          state.title,
          state.artist,
          state.album,
          state.isPlaying,
          Math.round(state.duration),
          state.artworkURL
        ])
      : 'null';

    const now = Date.now();
    if (!force && stableKey === lastSerialized && now - lastSentAt < 1800) {
      return;
    }
    lastSerialized = stableKey;
    lastSentAt = now;

    try {
      api.runtime.sendMessage({ type: 'media-state', track: state }, () => {
        // Consume lastError silently if service worker is waking up.
        void api.runtime.lastError;
      });
    } catch {
      // Extension context may be invalidated during reload.
    }
  }

  function performCommand(action, position) {
    const el = findBestElement();
    switch (action) {
      case 'playPause': {
        if (!el) return false;
        if (el.paused) {
          Promise.resolve(el.play()).catch(() => {});
        } else {
          el.pause();
        }
        setTimeout(() => report(true), 120);
        return true;
      }
      case 'next': {
        const selectors = [
          '.ytp-next-button',
          '[data-testid="control-button-skip-forward"]',
          '.skipControl__next',
          '[aria-label="Next"]',
          '[title="Next"]'
        ];
        for (const selector of selectors) {
          const btn = document.querySelector(selector);
          if (btn && !btn.disabled) {
            btn.click();
            setTimeout(() => report(true), 250);
            return true;
          }
        }
        return false;
      }
      case 'previous': {
        const selectors = [
          '.ytp-prev-button',
          '[data-testid="control-button-skip-back"]',
          '.skipControl__previous',
          '[aria-label="Previous"]',
          '[title="Previous"]'
        ];
        for (const selector of selectors) {
          const btn = document.querySelector(selector);
          if (btn && !btn.disabled) {
            btn.click();
            setTimeout(() => report(true), 250);
            return true;
          }
        }
        if (el) {
          el.currentTime = 0;
          setTimeout(() => report(true), 120);
          return true;
        }
        return false;
      }
      case 'seek': {
        if (!el || typeof position !== 'number' || !Number.isFinite(position)) return false;
        const maxTime = Number.isFinite(el.duration) && el.duration > 0 ? el.duration : position;
        el.currentTime = Math.min(Math.max(position, 0), maxTime);
        setTimeout(() => report(true), 120);
        return true;
      }
      default:
        return false;
    }
  }

  for (const eventName of MEDIA_EVENTS) {
    document.addEventListener(
      eventName,
      (event) => {
        const target = event.target;
        if (target && (target.tagName === 'VIDEO' || target.tagName === 'AUDIO')) {
          report(true);
        }
      },
      true
    );
  }

  // Catch SPA title updates (YouTube, Spotify Web, SoundCloud) while media exists.
  const titleEl = document.querySelector('title');
  if (titleEl) {
    const titleObserver = new MutationObserver(() => {
      if (findBestElement()) report(true);
    });
    titleObserver.observe(titleEl, { childList: true, characterData: true, subtree: true });
  }

  window.addEventListener('pagehide', () => {
    syncHeartbeat(false);
    try {
      api.runtime.sendMessage({ type: 'media-state', track: null }, () => {
        void api.runtime.lastError;
      });
    } catch {
      // Ignore on unload.
    }
  });

  api.runtime.onMessage.addListener((message, _sender, sendResponse) => {
    if (!message || typeof message !== 'object') return false;
    if (message.type === 'command') {
      const ok = performCommand(message.action, message.position);
      sendResponse({ ok });
      return false;
    }
    if (message.type === 'request-state') {
      report(true);
      sendResponse({ ok: true });
      return false;
    }
    return false;
  });

  // Initial check after load in case media auto-started before script ran.
  setTimeout(() => report(false), 500);
})();
