'use client';

import { type CSSProperties, useRef, useState } from 'react';
import {
  PANEL_STYLES, THEME_CATEGORIES, THEME_STYLES, type TabId, type ThemeCategoryId,
} from './panel/model';
import NotchSurface, { type SurfaceState, peekFor } from './panel/NotchSurface';
import useFitZoom from './panel/useFitZoom';
import { useDemo } from './panel/useDemo';

/* Live interactive Notch playgrounds powering each Product Tour chapter so
   visitors experience the exact native macOS app rather than static images. */

export function SystemShowcase() {
  const { setRoot, ...demo } = useDemo({
    agents: [],
    build: false,
    meeting: false,
    initialTab: 'system',
    initialStyle: 'glass',
    initialAccent: 'ocean',
    initialPlaying: false,
  });
  const [state, setState] = useState<SurfaceState>('expanded');
  const stage = useRef<HTMLDivElement>(null);
  const zoom = useFitZoom(stage, 570);

  const idle: SurfaceState = peekFor(demo) ? 'peek' : 'collapsed';
  const shown: SurfaceState = state === 'expanded' ? 'expanded' : idle;

  const fireHud = (trigger: () => void) => {
    setState('peek');
    trigger();
  };

  return (
    <div ref={setRoot} className="product-shot real-product real-product--system" style={{ '--demo-accent': demo.accentHex } as CSSProperties}>
      <div className="real-demo-top">
        <span className="real-demo-top__status">
          <i />
          <span>
            <b>System &amp; Hardware HUDs</b>
            <small>Sparklines · Bluetooth · Audio routing · Brightness</small>
          </span>
        </span>
        <button type="button" onClick={() => setState((s) => (s === 'expanded' ? 'peek' : 'expanded'))}>
          {shown === 'expanded' ? 'Peek Mode' : 'Expand Panel'}
        </button>
      </div>

      <div className="real-stage" ref={stage}>
        <div className="real-stage__notch" style={{ zoom }}>
          <NotchSurface
            demo={demo}
            state={shown}
            onClose={() => setState('peek')}
            onClick={() => { if (shown !== 'expanded') setState('expanded'); }}
          />
        </div>
        {shown !== 'expanded' && (
          <button type="button" className="real-stage__reopen" onClick={() => setState('expanded')}>
            Hardware HUD peek active · click to reopen System tab
          </button>
        )}
      </div>

      <div className="real-controls real-controls--single" aria-label="Hardware HUD triggers">
        <div className="real-control-block real-control-block--agents">
          <span className="real-control-label">Trigger Dynamic-Island hardware HUD peeks</span>
          <div className="real-hud-triggers">
            <button type="button" onClick={() => fireHud(() => demo.setVolume(demo.volume > 0.85 ? 0.32 : Math.min(demo.volume + 0.18, 1), true))}>
              Volume
            </button>
            <button type="button" onClick={() => fireHud(() => demo.setBrightness(demo.brightness < 0.45 ? 0.94 : demo.brightness - 0.24, true))}>
              Brightness
            </button>
            <button type="button" onClick={() => fireHud(() => demo.triggerSystemHUD({ kind: 'keyboardBrightness', level: 0.65 }))}>
              Key Light
            </button>
            <button type="button" onClick={() => fireHud(demo.toggleCharging)}>
              Charging
            </button>
            <button type="button" onClick={() => fireHud(() => demo.toggleBluetoothDevice('airpods-pro'))}>
              AirPods
            </button>
            <button type="button" className={demo.dndActive ? 'is-active' : undefined} onClick={() => fireHud(() => demo.toggleDnd(true))}>
              Focus DND
            </button>
            <button type="button" className={demo.micMuted ? 'is-danger' : undefined} onClick={() => fireHud(() => demo.toggleMicMute(true))}>
              Mic Mute
            </button>
            <button type="button" onClick={() => fireHud(() => demo.triggerSystemHUD({ kind: 'capsLock', level: 1, isActive: true }))}>
              Caps Lock
            </button>
            <button
              type="button"
              className={demo.privacy.cameraActive ? 'is-active' : undefined}
              onClick={() => fireHud(() => demo.togglePrivacy('camera'))}
            >
              Cam Privacy
            </button>
          </div>
        </div>
      </div>
      <p className="real-demo-note">Drag any slider · Click Bluetooth to expand paired devices · Toggle mic mute or DND live</p>
    </div>
  );
}

export function MediaMirrorShowcase() {
  const { setRoot, ...demo } = useDemo({
    agents: [],
    build: false,
    meeting: true,
    initialTab: 'music',
    initialStyle: 'glass',
    initialAccent: 'sunset',
    initialPlaying: true,
  });
  const [state, setState] = useState<SurfaceState>('expanded');
  const stage = useRef<HTMLDivElement>(null);
  const zoom = useFitZoom(stage, 570);

  const idle: SurfaceState = peekFor(demo) ? 'peek' : 'collapsed';
  const shown: SurfaceState = state === 'expanded' ? 'expanded' : idle;

  return (
    <div ref={setRoot} className="product-shot real-product real-product--media" style={{ '--demo-accent': demo.ambientAccentHex } as CSSProperties}>
      <div className="real-demo-top">
        <span className="real-demo-top__status">
          <i />
          <span>
            <b>Media, Browser Audio &amp; Camera Mirror</b>
            <small>Blurred album-art glow · scrub timeline · pre-call mirror</small>
          </span>
        </span>
        <button type="button" onClick={() => setState((s) => (s === 'expanded' ? 'peek' : 'expanded'))}>
          {shown === 'expanded' ? 'Compact Peek' : 'Expand Panel'}
        </button>
      </div>

      <div className="real-stage" ref={stage}>
        <div className="real-stage__notch" style={{ zoom }}>
          <NotchSurface
            demo={demo}
            state={shown}
            onClose={() => setState('peek')}
            onClick={() => { if (shown !== 'expanded') setState('expanded'); }}
          />
        </div>
        {shown !== 'expanded' && (
          <button type="button" className="real-stage__reopen" onClick={() => setState('expanded')}>
            Click the notch to open player controls
          </button>
        )}
      </div>

      <div className="real-controls real-controls--single" aria-label="Media and meeting demo controls">
        <div className="real-control-block real-control-block--agents">
          <span className="real-control-label">Switch experience</span>
          <div className="real-hud-triggers">
            <button
              type="button"
              className={!demo.cameraMirrorOpen && demo.tab === 'music' && shown === 'expanded' ? 'is-active' : undefined}
              onClick={() => { setState('expanded'); demo.setTab('music'); }}
            >
              Music &amp; Output
            </button>
            <button
              type="button"
              onClick={() => { setState('expanded'); demo.setTab('music'); demo.nextTrack(); }}
            >
              Next Source ({demo.track.source})
            </button>
            <button
              type="button"
              className={demo.cameraMirrorOpen && shown === 'expanded' ? 'is-active' : undefined}
              onClick={() => { setState('expanded'); demo.openCameraMirror(); }}
            >
              Camera Mirror
            </button>
            <button
              type="button"
              className={!demo.cameraMirrorOpen && demo.tab === 'home' && shown === 'expanded' ? 'is-active' : undefined}
              onClick={() => { setState('expanded'); demo.setTab('home'); }}
            >
              Meeting Agenda
            </button>
            <button
              type="button"
              className={demo.silhouette === 'floating' ? 'is-active' : undefined}
              onClick={() => {
                demo.setSilhouette((s) => (s === 'floating' ? 'attached' : 'floating'));
                setState('peek');
              }}
            >
              Floating Media Peek
            </button>
          </div>
        </div>
      </div>
      <p className="real-demo-note">Drag the track progress bar · Click duration for remaining time · Open the Audio Output drawer</p>
    </div>
  );
}

export function WorkflowShowcase() {
  const { setRoot, ...demo } = useDemo({
    agents: [],
    build: false,
    meeting: false,
    initialTab: 'capture',
    initialStyle: 'glass',
    initialAccent: 'violet',
    initialPlaying: false,
  });
  const stage = useRef<HTMLDivElement>(null);
  const zoom = useFitZoom(stage, 570);

  return (
    <div ref={setRoot} className="product-shot real-product real-product--workflow" style={{ '--demo-accent': demo.accentHex } as CSSProperties}>
      <div className="real-demo-top">
        <span className="real-demo-top__status">
          <i />
          <span>
            <b>Capture, Clipboard, Files &amp; Drop Shelf</b>
            <small>Apple Intelligence tags · clean URLs · AirDrop &amp; Quick Look</small>
          </span>
        </span>
        <button
          type="button"
          onClick={() => {
            demo.addToShelf([`Deck_v${Math.floor(Math.random() * 8) + 2}.pdf`]);
            demo.setTab('shelf');
          }}
        >
          + Drop File
        </button>
      </div>

      <div className="real-stage" ref={stage}>
        <div className="real-stage__notch" style={{ zoom }}>
          <NotchSurface
            demo={demo}
            state="expanded"
            onClose={() => demo.setTab('capture')}
            onDropFiles={(names) => {
              demo.addToShelf(names);
              demo.setTab('shelf');
            }}
          />
        </div>
      </div>

      <div className="real-controls real-controls--single" aria-label="Productivity demo controls">
        <div className="real-control-block real-control-block--agents">
          <span className="real-control-label">Jump straight to a workflow</span>
          <div className="real-hud-triggers">
            <button type="button" className={demo.tab === 'capture' ? 'is-active' : undefined} onClick={() => demo.setTab('capture')}>
              Quick Capture
            </button>
            <button type="button" onClick={() => { demo.setTab('capture'); demo.enhanceDraft(); }}>
              ✦ AI Enhance Note
            </button>
            <button type="button" className={demo.tab === 'clipboard' ? 'is-active' : undefined} onClick={() => demo.setTab('clipboard')}>
              Smart Clipboard
            </button>
            <button type="button" className={demo.tab === 'shelf' ? 'is-active' : undefined} onClick={() => demo.setTab('shelf')}>
              Drop Shelf
            </button>
            <button type="button" className={demo.tab === 'files' ? 'is-active' : undefined} onClick={() => { demo.startDownload(); demo.setTab('files'); }}>
              Live Download
            </button>
            <button type="button" className={demo.tab === 'shortcuts' ? 'is-active' : undefined} onClick={() => demo.setTab('shortcuts')}>
              Action Grid
            </button>
          </div>
        </div>
      </div>
      <p className="real-demo-note">Click ✦ in Clipboard to strip UTM tracking · Hover Shelf files for Quick Look · Drag real files onto the notch</p>
    </div>
  );
}

export function BuddyShowcase() {
  const { setRoot, ...demo } = useDemo({
    agents: [],
    build: false,
    meeting: false,
    initialTab: 'buddy',
    initialStyle: 'glass',
    initialAccent: 'forest',
    initialPlaying: false,
  });
  const [state, setState] = useState<SurfaceState>('expanded');
  const stage = useRef<HTMLDivElement>(null);
  const zoom = useFitZoom(stage, 570);

  const idle: SurfaceState = peekFor(demo) ? 'peek' : 'collapsed';
  const shown: SurfaceState = state === 'expanded' ? 'expanded' : idle;

  return (
    <div ref={setRoot} className="product-shot real-product real-product--buddy" style={{ '--demo-accent': '#57cc8f' } as CSSProperties}>
      <div className="real-demo-top">
        <span className="real-demo-top__status">
          <i />
          <span>
            <b>Wellness Buddy · Live Canvas Mascot</b>
            <small>Follows your pointer · wilts while you work · perks up on breaks</small>
          </span>
        </span>
        <button type="button" onClick={() => setState((s) => (s === 'expanded' ? 'peek' : 'expanded'))}>
          {shown === 'expanded' ? 'Preview Nudge' : 'Expand Buddy'}
        </button>
      </div>

      <div className="real-stage" ref={stage}>
        <div className="real-stage__notch" style={{ zoom }}>
          <NotchSurface
            demo={demo}
            state={shown}
            onClose={() => setState('peek')}
            onClick={() => { if (shown !== 'expanded') setState('expanded'); }}
          />
        </div>
        {shown !== 'expanded' && (
          <button type="button" className="real-stage__reopen" onClick={() => setState('expanded')}>
            {demo.buddyNeedsBreak ? 'Quiet break nudge beside the notch · click to open' : 'Click “Work an hour” to trigger the break nudge'}
          </button>
        )}
      </div>

      <div className="real-controls real-controls--single" aria-label="Wellness buddy controls">
        <div className="real-control-block real-control-block--agents">
          <span className="real-control-label">Interact with your buddy</span>
          <div className="real-hud-triggers">
            <button type="button" onClick={() => { demo.workAnHour(); setState('expanded'); }}>
              Work an hour (watch it wilt)
            </button>
            <button type="button" onClick={() => { demo.logWater(); setState('expanded'); }}>
              + Glass of water
            </button>
            <button type="button" onClick={() => { demo.takeBreak(); setState('expanded'); }}>
              Take a stretch break
            </button>
          </div>
        </div>
      </div>
      <p className="real-demo-note">Move your pointer around the plant or click it to say hi · No camera or keylogging permissions</p>
    </div>
  );
}

const THEME_PREVIEW_TABS: Array<{ id: TabId; label: string }> = [
  { id: 'home', label: 'Home' },
  { id: 'music', label: 'Music' },
  { id: 'system', label: 'System' },
  { id: 'agents', label: 'Agents' },
  { id: 'buddy', label: 'Buddy' },
];

export function AppearanceShowcase() {
  const { setRoot, ...demo } = useDemo({
    agents: ['claude', 'antigravity'],
    build: false,
    meeting: false,
    initialTab: 'home',
    initialTheme: 'pixelArcade',
    initialStyle: 'gradient',
    initialSilhouette: 'attached',
    initialPlaying: true,
    initialKeepAwake: true,
    initialCornerRadius: 10,
  });
  const [category, setCategory] = useState<'all' | ThemeCategoryId>('all');
  const stage = useRef<HTMLDivElement>(null);
  const zoom = useFitZoom(stage, 620);

  const visibleThemes = category === 'all'
    ? THEME_STYLES
    : THEME_STYLES.filter((item) => item.category === category);
  const activeTheme = demo.themeMeta;

  return (
    <div
      ref={setRoot}
      className="product-shot real-product real-product--personalize"
      style={{
        '--demo-accent': demo.accentHex,
        '--demo-secondary': activeTheme.secondaryHex,
        '--demo-accent-ink': activeTheme.isLight ? '#ffffff' : '#030b16',
      } as CSSProperties}
    >
      <div className="real-demo-top">
        <span className="real-demo-top__status">
          <i />
          <span>
            <b>
              {activeTheme.name}
              {activeTheme.badge ? ` · ${activeTheme.badge}` : ''}
            </b>
            <small>
              {activeTheme.tagline} · Buddy: {activeTheme.buddySkinName}
            </small>
          </span>
        </span>
        <button
          type="button"
          className={demo.silhouette === 'floating' ? 'is-active' : undefined}
          onClick={() => demo.setSilhouette((s) => (s === 'floating' ? 'attached' : 'floating'))}
        >
          {demo.silhouette === 'floating' ? 'Floating Island' : 'Hardware Notch'}
        </button>
      </div>

      <div className="real-stage real-stage--appearance" ref={stage}>
        <div className="real-stage__notch" style={{ zoom }}>
          <NotchSurface
            demo={demo}
            state="expanded"
            aria-label="Live Theme Styles studio notch preview"
            onClose={() => demo.setTab('home')}
          />
        </div>
      </div>

      <div className="real-controls real-controls--appearance" aria-label="Theme Styles studio controls">
        <div className="real-control-block">
          <div className="theme-studio__bar">
            <div className="theme-studio__cats" role="tablist" aria-label="Filter themes by collection">
              <button
                type="button"
                role="tab"
                aria-selected={category === 'all'}
                className={category === 'all' ? 'is-active' : undefined}
                onClick={() => setCategory('all')}
              >
                All ({THEME_STYLES.length})
              </button>
              {THEME_CATEGORIES.map((cat) => (
                <button
                  key={cat.id}
                  type="button"
                  role="tab"
                  aria-selected={category === cat.id}
                  className={category === cat.id ? 'is-active' : undefined}
                  onClick={() => setCategory(cat.id)}
                >
                  {cat.label.split(' ')[0]}
                </button>
              ))}
            </div>

            <div className="theme-studio__tabs" role="group" aria-label="Preview widget tab">
              {THEME_PREVIEW_TABS.map((item) => (
                <button
                  key={item.id}
                  type="button"
                  className={demo.tab === item.id ? 'is-active' : undefined}
                  onClick={() => demo.setTab(item.id)}
                >
                  {item.label}
                </button>
              ))}
            </div>
          </div>

          <div className="theme-gallery" role="group" aria-label="Choose a full-notch theme style">
            {visibleThemes.map((item) => {
              const selected = demo.themeStyle === item.id;
              return (
                <button
                  key={item.id}
                  type="button"
                  aria-pressed={selected}
                  className={`theme-card${selected ? ' is-selected' : ''}${item.isLight ? ' is-light' : ''}`}
                  style={{
                    '--tc-top': item.panelTop,
                    '--tc-mid': item.panelMid,
                    '--tc-bottom': item.panelBottom,
                    '--tc-card': item.cardRaised,
                    '--tc-accent': item.accentHex,
                    '--tc-secondary': item.secondaryHex,
                    '--tc-ink': item.primaryInk,
                  } as CSSProperties}
                  onClick={() => demo.setThemeStyle(item.id)}
                >
                  <span className="theme-card__preview" aria-hidden="true">
                    <span className="theme-card__notch-bar">
                      <i className="theme-card__dot theme-card__dot--a" />
                      <i className="theme-card__lens" />
                      <i className="theme-card__dot theme-card__dot--b" />
                    </span>
                    <span className="theme-card__mini-cards">
                      <span className="theme-card__mini-card" />
                      <span className="theme-card__mini-card theme-card__mini-card--accent" />
                    </span>
                  </span>
                  <span className="theme-card__meta">
                    <b>{item.name}</b>
                    {item.badge && <em>{item.badge}</em>}
                  </span>
                </button>
              );
            })}
          </div>
        </div>

        <div className="real-control-block real-control-block--appearance-foot">
          <div className="real-hud-triggers">
            {PANEL_STYLES.map((style) => (
              <button
                key={style.id}
                type="button"
                className={demo.panelStyle === style.id ? 'is-active' : undefined}
                onClick={() => { demo.selectProfile(null); demo.setPanelStyle(style.id); }}
              >
                {style.name}
              </button>
            ))}
          </div>

          <div className="theme-studio__sliders">
            <div className="real-range-field">
              <label htmlFor="demo-width">
                <span>Width</span>
                <b>{demo.panelWidth} pt</b>
              </label>
              <input
                id="demo-width"
                type="range"
                min={480}
                max={600}
                step={10}
                value={demo.panelWidth}
                onChange={(event) => {
                  demo.selectProfile(null);
                  demo.setCustomWidth(Number(event.target.value));
                }}
              />
            </div>

            <div className="real-range-field">
              <label htmlFor="demo-radius">
                <span>Radius</span>
                <b>{demo.cornerRadius} pt</b>
              </label>
              <input
                id="demo-radius"
                type="range"
                min={8}
                max={32}
                step={2}
                value={demo.cornerRadius}
                onChange={(event) => demo.setCornerRadius(Number(event.target.value))}
              />
            </div>
          </div>
        </div>
      </div>
      <p className="real-demo-note">Click any of the 14 themes above to transform the entire notch live · Switch tabs or toggle Floating Island</p>
    </div>
  );
}
