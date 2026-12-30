const api = typeof browser !== 'undefined' ? browser : chrome;

function render(state) {
  const dot = document.getElementById('dot');
  const statusText = document.getElementById('statusText');
  const trackCard = document.getElementById('trackCard');
  const trackTitle = document.getElementById('trackTitle');
  const trackSub = document.getElementById('trackSub');
  const hint = document.getElementById('hint');

  if (state && state.connected) {
    dot.className = 'dot ok';
    statusText.textContent = 'Connected to Bondex Notch';
    hint.style.display = 'none';
  } else {
    dot.className = 'dot err';
    statusText.textContent = (state && state.error) || 'Bridge not connected';
    hint.style.display = 'block';
  }

  if (state && state.track && state.track.title) {
    trackCard.style.display = 'block';
    trackTitle.textContent = state.track.title;
    const parts = [];
    if (state.track.artist) parts.push(state.track.artist);
    parts.push(state.track.isPlaying ? 'Playing' : 'Paused');
    trackSub.textContent = parts.join(' · ');
  } else {
    trackCard.style.display = 'none';
  }
}

function refresh() {
  api.runtime.sendMessage({ type: 'popup-status' }, (response) => {
    void api.runtime.lastError;
    render(response);
  });
}

document.getElementById('reconnectBtn').addEventListener('click', () => {
  api.runtime.sendMessage({ type: 'popup-reconnect' }, (response) => {
    void api.runtime.lastError;
    render(response);
    setTimeout(refresh, 400);
  });
});

refresh();
