'use client';

import { type CSSProperties, useEffect, useRef, useState } from 'react';
import { type DockAction, DesktopWidgets, Dock, Menubar } from './DesktopChrome';
import { PANEL_STYLES, type ThemeStyleId, themeStyleMeta } from './panel/model';
import NotchSurface, { type SurfaceState, peekFor } from './panel/NotchSurface';
import useFitZoom from './panel/useFitZoom';
import { useDemo } from './panel/useDemo';

const HOVER_DELAY = 170;
const CLOSE_DELAY = 280;

const HERO_THEME_PRESETS: ThemeStyleId[] = [
  'obsidian',
  'pixelArcade',
  'pixelPastel',
  'reactor',
  'cyberNeon',
  'princess',
  'matcha',
];

/**
 * The hero stage: the real Bondex Notch running live on a mock MacBook desktop.
 * Hover to open, click to pin, press ⌘K or search for Command Palette, drag
 * files onto the notch for Shelf, or trigger hardware HUDs & Floating Island
 * from the simulator bar beneath the display.
 */
export default function NotchDemo() {
  const { setRoot, ...demo } = useDemo({
    agents: ['claude', 'antigravity'],
    build: false,
    meeting: false,
    initialStyle: 'glass',
    initialSilhouette: 'attached',
    initialAccent: 'ocean',
  });
  const [state, setState] = useState<SurfaceState>('peek');
  const [interacted, setInteracted] = useState(false);
  const pinned = useRef(false);
  const openTimer = useRef<ReturnType<typeof setTimeout>>(undefined);
  const closeTimer = useRef<ReturnType<typeof setTimeout>>(undefined);
  const screen = useRef<HTMLDivElement>(null);
  const zoom = useFitZoom(screen, 620);

  const idle: SurfaceState = peekFor(demo) ? 'peek' : 'collapsed';

  const expand = (latch = false) => {
    clearTimeout(openTimer.current);
    clearTimeout(closeTimer.current);
    if (latch) pinned.current = true;
    setState('expanded');
    setInteracted(true);
  };

  const collapse = () => {
    clearTimeout(openTimer.current);
    clearTimeout(closeTimer.current);
    pinned.current = false;
    demo.setLockedOpen(false);
    demo.closePalette();
    demo.closeCameraMirror();
    demo.setSettingsOpen(false);
    setState('collapsed');
  };

  const previewHudPeek = (trigger: () => void) => {
    clearTimeout(openTimer.current);
    clearTimeout(closeTimer.current);
    pinned.current = false;
    setInteracted(true);
    setState('peek');
    trigger();
  };

  useEffect(() => () => {
    clearTimeout(openTimer.current);
    clearTimeout(closeTimer.current);
  }, []);

  const handleDock = (action: DockAction) => {
    expand(true);
    if (action === 'mirror') {
      demo.openCameraMirror();
      return;
    }
    if (action === 'settings') {
      demo.setSettingsOpen(true);
      return;
    }
    demo.setTab(action);
  };

  const cycleStyle = () => {
    demo.selectProfile(null);
    const idx = PANEL_STYLES.findIndex((item) => item.id === demo.panelStyle);
    const next = PANEL_STYLES[(idx + 1) % PANEL_STYLES.length];
    demo.setPanelStyle(next.id);
    expand(true);
  };

  const shown: SurfaceState = state === 'expanded' ? 'expanded' : idle;
  const screenBrightness = 0.55 + demo.brightness * 0.45;
  const currentStyleName = PANEL_STYLES.find((s) => s.id === demo.panelStyle)?.name ?? 'Liquid glass';

  return (
    <div className="stage" ref={setRoot}>
      <div
        className="stage__screen"
        ref={screen}
        onClick={() => {
          if (shown === 'expanded' && !demo.lockedOpen) collapse();
        }}
      >
        <div className="stage__desktop" style={{ filter: `brightness(${screenBrightness.toFixed(2)})` }}>
          <Menubar
            dndActive={demo.dndActive}
            keepAwake={demo.keepAwake.active}
            micMuted={demo.micMuted}
            onOpenControlCenter={() => {
              demo.setTab('system');
              expand(true);
            }}
          />
          <DesktopWidgets />
          <Dock onSelect={handleDock} />
        </div>

        <div className="stage__notch" style={{ zoom }}>
          <NotchSurface
            demo={demo}
            state={shown}
            role="region"
            aria-label="Interactive demo of the Bondex Notch panel"
            onClose={collapse}
            onMouseEnter={() => {
              clearTimeout(closeTimer.current);
              if (shown !== 'expanded') openTimer.current = setTimeout(() => expand(false), HOVER_DELAY);
            }}
            onMouseLeave={() => {
              clearTimeout(openTimer.current);
              if (shown === 'expanded' && !pinned.current && !demo.lockedOpen) {
                closeTimer.current = setTimeout(collapse, CLOSE_DELAY);
              }
            }}
            onFocus={() => {
              if (shown !== 'expanded') expand(false);
            }}
            onClick={(event) => {
              event.stopPropagation();
              pinned.current = true;
              if (shown !== 'expanded') expand(true);
            }}
            onKeyDown={(event) => {
              if (event.key !== 'Escape' || shown !== 'expanded') return;
              event.preventDefault();
              if (demo.paletteOpen) demo.closePalette();
              else if (demo.cameraMirrorOpen) demo.closeCameraMirror();
              else if (demo.settingsOpen) demo.setSettingsOpen(false);
              else collapse();
            }}
            onDropFiles={(names) => {
              demo.addToShelf(names);
              demo.setTab('shelf');
              expand(true);
            }}
          />
        </div>

        <p className={`stage__hint${interacted ? ' is-hidden' : ''}`}>
          Hover or click the notch · Try the controls below
        </p>
      </div>

      {/* Hardware key & mode simulator bar directly beneath the MacBook screen */}
      <div className="stage-sim" role="toolbar" aria-label="Simulate macOS notch actions and hardware HUDs">
        <div className="stage-sim__group">
          <span className="stage-sim__label">Hardware HUDs</span>
          <div className="stage-sim__keys">
            <button
              type="button"
              onClick={() => previewHudPeek(() => demo.setVolume(demo.volume > 0.85 ? 0.35 : Math.min(demo.volume + 0.16, 1), true))}
            >
              Volume
            </button>
            <button
              type="button"
              onClick={() => previewHudPeek(() => demo.setBrightness(demo.brightness < 0.45 ? 0.92 : demo.brightness - 0.22, true))}
            >
              Brightness
            </button>
            <button
              type="button"
              onClick={() => previewHudPeek(() => demo.toggleBluetoothDevice('airpods-pro'))}
            >
              AirPods
            </button>
            <button
              type="button"
              className={demo.dndActive ? 'is-active' : undefined}
              onClick={() => previewHudPeek(() => demo.toggleDnd(true))}
            >
              Focus DND
            </button>
            <button
              type="button"
              className={demo.micMuted ? 'is-danger' : undefined}
              onClick={() => previewHudPeek(() => demo.toggleMicMute(true))}
            >
              {demo.micMuted ? 'Unmute Mic' : 'Mute Mic'}
            </button>
            <button
              type="button"
              className={demo.hasAttention ? 'is-amber' : undefined}
              onClick={() => previewHudPeek(demo.toggleAttention)}
            >
              Needs You
            </button>
          </div>
        </div>

        <span className="stage-sim__sep" aria-hidden="true" />

        <div className="stage-sim__group">
          <span className="stage-sim__label">Surface &amp; Tools</span>
          <div className="stage-sim__keys">
            <button
              type="button"
              className={demo.silhouette === 'floating' ? 'is-active' : undefined}
              onClick={() => {
                setInteracted(true);
                demo.setSilhouette((s) => (s === 'floating' ? 'attached' : 'floating'));
              }}
            >
              {demo.silhouette === 'floating' ? 'Floating Island' : 'Hardware Notch'}
            </button>
            <button
              type="button"
              style={{ '--btn-accent': demo.accentHex } as CSSProperties}
              onClick={cycleStyle}
            >
              {currentStyleName}
            </button>
            <button
              type="button"
              className={demo.cameraMirrorOpen && shown === 'expanded' ? 'is-active' : undefined}
              onClick={() => {
                expand(true);
                demo.toggleCameraMirror();
              }}
            >
              Camera Mirror
            </button>
            <button
              type="button"
              className={demo.paletteOpen && shown === 'expanded' ? 'is-active' : undefined}
              onClick={() => {
                expand(true);
                if (demo.paletteOpen) demo.closePalette();
                else demo.openPalette();
              }}
            >
              ⌃⌥P Palette
            </button>
          </div>
        </div>

        <div className="stage-sim__group stage-sim__group--themes">
          <span className="stage-sim__label">Theme Styles</span>
          <div className="stage-sim__keys">
            {HERO_THEME_PRESETS.map((id) => {
              const item = themeStyleMeta(id);
              const active = demo.themeStyle === id;
              return (
                <button
                  key={id}
                  type="button"
                  className={`stage-sim__theme-btn${active ? ' is-active' : ''}`}
                  style={{ '--swatch-a': item.panelTop, '--swatch-b': item.accentHex } as CSSProperties}
                  onClick={() => {
                    demo.setThemeStyle(id);
                    expand(true);
                  }}
                >
                  <i className="stage-sim__swatch" aria-hidden="true" />
                  <span>{item.name}</span>
                </button>
              );
            })}
            <a className="stage-sim__more" href="#themes">
              All 14 ↓
            </a>
          </div>
        </div>
      </div>
    </div>
  );
}
