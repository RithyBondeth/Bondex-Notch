const api = typeof browser !== 'undefined' ? browser : chrome;
const HOST_NAME = 'com.bondex.notch.media';

/** @type {chrome.runtime.Port | null} */
let nativePort = null;
let nativeConnected = false;
let lastError = '';
let reconnectDelayMs = 1500;
let reconnectTimer = null;

/** @type {Map<number, { track: any, updatedAt: number }>} */
const tabStates = new Map();
/** @type {number | null} */
let activeMediaTabId = null;

function detectBrowserName() {
  const ua = navigator.userAgent || '';
  if (ua.includes('Firefox/')) return 'Firefox';
  if (ua.includes('Edg/')) return 'Edge';
  if (ua.includes('OPR/')) return 'Opera';
  if (ua.includes('Vivaldi/')) return 'Vivaldi';
  if (ua.includes('Brave')) return 'Brave';
  return 'Browser';
}

function selectBestTab() {
  let bestTabId = null;
  let bestEntry = null;
  const now = Date.now();

  for (const [tabId, entry] of tabStates.entries()) {
    if (!entry.track || now - entry.updatedAt > 5 * 60 * 1000) {
      tabStates.delete(tabId);
      continue;
    }
    if (!bestEntry) {
      bestTabId = tabId;
      bestEntry = entry;
      continue;
    }
    const aPlaying = Boolean(entry.track.isPlaying);
    const bPlaying = Boolean(bestEntry.track.isPlaying);
    if (aPlaying !== bPlaying) {
      if (aPlaying) {
        bestTabId = tabId;
        bestEntry = entry;
      }
      continue;
    }
    if (entry.updatedAt > bestEntry.updatedAt) {
      bestTabId = tabId;
      bestEntry = entry;
    }
  }

  activeMediaTabId = bestTabId;
  return bestEntry ? { ...bestEntry.track, tabID: bestTabId } : null;
}

function connectNative() {
  if (nativePort) return nativePort;
  if (reconnectTimer) {
    clearTimeout(reconnectTimer);
    reconnectTimer = null;
  }

  try {
    const port = api.runtime.connectNative(HOST_NAME);
    nativePort = port;
    nativeConnected = true;
    lastError = '';
    reconnectDelayMs = 1500;

    port.onMessage.addListener((message) => {
      if (!message || typeof message !== 'object') return;
      if (message.type === 'command') {
        handleNativeCommand(message);
      }
    });

    port.onDisconnect.addListener(() => {
      const err = api.runtime.lastError && api.runtime.lastError.message;
      lastError = err || 'Disconnected from Bondex Notch';
      nativePort = null;
      nativeConnected = false;

      // Retry gently if a media tab is currently playing.
      const current = selectBestTab();
      if (current && current.isPlaying) {
        scheduleReconnect();
      }
    });

    port.postMessage({ type: 'hello', browserName: detectBrowserName() });
    pushCurrentState();
    return port;
  } catch (err) {
    lastError = String((err && err.message) || err || 'Could not connect');
    nativePort = null;
    nativeConnected = false;
    return null;
  }
}

function scheduleReconnect() {
  if (reconnectTimer) return;
  const delay = reconnectDelayMs;
  reconnectDelayMs = Math.min(reconnectDelayMs * 2, 15000);
  reconnectTimer = setTimeout(() => {
    reconnectTimer = null;
    connectNative();
  }, delay);
}

function pushCurrentState() {
  const track = selectBestTab();
  if (!nativePort) {
    if (!track) return;
    connectNative();
  }
  if (!nativePort) return;
  try {
    nativePort.postMessage({ type: 'state', track });
  } catch {
    nativePort = null;
    nativeConnected = false;
  }
}

function handleNativeCommand(message) {
  const targetTabId = activeMediaTabId;
  if (targetTabId == null) return;
  try {
    api.tabs.sendMessage(
      targetTabId,
      {
        type: 'command',
        action: message.action,
        position: message.position
      },
      () => {
        void api.runtime.lastError;
      }
    );
  } catch {
    // Tab may have closed.
  }
}

api.runtime.onMessage.addListener((message, sender, sendResponse) => {
  if (!message || typeof message !== 'object') return false;

  if (message.type === 'media-state') {
    const tabId = sender && sender.tab && sender.tab.id;
    if (tabId == null) return false;

    if (message.track && message.track.title) {
      tabStates.set(tabId, { track: message.track, updatedAt: Date.now() });
    } else {
      tabStates.delete(tabId);
    }
    pushCurrentState();
    return false;
  }

  if (message.type === 'popup-status') {
    sendResponse({
      connected: nativeConnected,
      error: lastError,
      track: selectBestTab()
    });
    return false;
  }

  if (message.type === 'popup-reconnect') {
    if (nativePort) {
      try {
        nativePort.disconnect();
      } catch {
        // Ignore.
      }
      nativePort = null;
    }
    reconnectDelayMs = 1500;
    connectNative();
    // Ask audible/active tabs to re-report immediately.
    api.tabs.query({}, (tabs) => {
      for (const tab of tabs || []) {
        if (tab.id != null && (tab.audible || tab.active)) {
          api.tabs.sendMessage(tab.id, { type: 'request-state' }, () => {
            void api.runtime.lastError;
          });
        }
      }
    });
    sendResponse({ connected: nativeConnected, error: lastError, track: selectBestTab() });
    return false;
  }

  return false;
});

api.tabs.onRemoved.addListener((tabId) => {
  if (tabStates.delete(tabId)) {
    pushCurrentState();
  }
});

api.tabs.onUpdated.addListener((tabId, changeInfo) => {
  if (changeInfo.status === 'loading' && tabStates.delete(tabId)) {
    pushCurrentState();
  }
});

// Connect eagerly on startup so Bondex Notch sees the browser as connected
// immediately and skips redundant AppleScript polling.
connectNative();
