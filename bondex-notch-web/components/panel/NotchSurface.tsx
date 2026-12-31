'use client';

import Image from 'next/image';
import { type CSSProperties, type HTMLAttributes, useEffect, useId, useLayoutEffect, useRef, useState } from 'react';
import AppPanel, { AudioBars, EventIcon, NOTCH_WIDTH } from './AppPanel';
import BuddyMascot from './BuddyMascot';
import { PrivacyMarks } from './HardwareControls';
import { AgentLogoStack, AgentOrb } from './marks';
import {
  type PrivacyActivityState, type SystemHUDPresentation, type ThemeCardStyle,
  agentTint, buddyDuration, clockString, privacyLabel, systemHUDShowsRail, systemHUDTint,
} from './model';
import { buildNotchPath } from './notchPath';
import NotchThemeBackdrop from './NotchThemeBackdrop';
import Sym from './Symbol';
import { type Demo, type NotchEvent, type WorkingAgent, EVENT_KINDS } from './useDemo';

/* The panel silhouette drawn as ONE continuous G2 cubic Bézier NotchShape
   (matching NotchShape.swift) — Liquid Glass, gradients, glows, and rim light
   all follow the exact same path with zero pseudo-element seams. */

export type SurfaceState = 'collapsed' | 'peek' | 'expanded';

export type Peek =
  | { kind: 'systemHUD'; hud: SystemHUDPresentation }
  | { kind: 'privacy'; privacy: PrivacyActivityState }
  | { kind: 'banner'; event: NotchEvent }
  | { kind: 'agent'; agents: WorkingAgent[]; needsAttention: boolean }
  | { kind: 'focus' }
  | { kind: 'meeting' }
  | { kind: 'buddy' }
  | { kind: 'live' }
  | { kind: 'media' };

export function peekFor(demo: Demo): Peek | null {
  if (demo.systemHUD) return { kind: 'systemHUD', hud: demo.systemHUD };
  if (demo.privacy.cameraActive || demo.privacy.microphoneActive) {
    return { kind: 'privacy', privacy: demo.privacy };
  }
  if (demo.banner) return { kind: 'banner', event: demo.banner };
  if (demo.hasAttention) return { kind: 'agent', agents: demo.agents, needsAttention: true };

  switch (demo.resolvedLivePeekSource) {
    case 'focus': return { kind: 'focus' };
    case 'meeting': return { kind: 'meeting' };
    case 'buddy': return { kind: 'buddy' };
    case 'live': return { kind: 'live' };
    case 'agent': return { kind: 'agent', agents: demo.agents, needsAttention: false };
    case 'media': return { kind: 'media' };
    default: return null;
  }
}

function peekWidth(peek: Peek, isFloating: boolean) {
  const base = isFloating ? 190 : NOTCH_WIDTH;
  switch (peek.kind) {
    case 'systemHUD':
    case 'privacy': return Math.max(base + 240, 380);
    case 'banner': return Math.max(base + 300, 440);
    case 'live':
    case 'meeting': return Math.max(base + 260, 400);
    case 'focus': return Math.max(base + 96, 260);
    case 'buddy': return Math.max(base + 152, 320);
    case 'agent': {
      const count = Math.max(peek.agents.length, 1);
      const wing = peek.needsAttention ? 68 : count === 1 ? 42 : 64;
      return Math.max(base + wing * 2, 236);
    }
    case 'media':
      return isFloating ? Math.max(base + 116, 306) : Math.max(base + 72, 236);
  }
}

function peekGlowColor(demo: Demo, peek: Peek | null): string {
  if (!peek) return demo.ambientAccentHex;
  switch (peek.kind) {
    case 'systemHUD': return systemHUDTint(peek.hud);
    case 'banner': return EVENT_KINDS[peek.event.kind].tint;
    case 'agent': return peek.needsAttention ? '#ffb838' : (peek.agents[0] ? agentTint(peek.agents[0].id) : demo.accentHex);
    case 'meeting': return '#4a9efa';
    case 'buddy': return '#57cc8f';
    case 'privacy': return peek.privacy.cameraActive ? '#40d17a' : '#ff9429';
    case 'media': return demo.track.ambientHex;
    default: return demo.accentHex;
  }
}

const NOTCH_HEIGHT = 32;
const FLARE_RADIUS = 11;

function cardRadiiFor(cardStyle: ThemeCardStyle) {
  switch (cardStyle) {
    case 'pixelBlock': return { card: '3px', tray: '3px', tile: '2px' };
    case 'chamferedHUD': return { card: '8px', tray: '7px', tile: '5px' };
    case 'cyberCut': return { card: '9px', tray: '7px', tile: '5px' };
    case 'tactical': return { card: '6px', tray: '7px', tile: '5px' };
    case 'royalGem': return { card: '17px', tray: '15px', tile: '12px' };
    case 'pillowySoft': return { card: '19px', tray: '15px', tile: '12px' };
    case 'editorialLuxury': return { card: '11px', tray: '9px', tile: '7px' };
    case 'crystalline': return { card: '15px', tray: '11px', tile: '8px' };
    case 'standard': return { card: '13px', tray: '11px', tile: '8px' };
  }
}

interface ShapeValues {
  w: number;
  h: number;
  flare: number;
  r: number;
  topR: number;
}

export default function NotchSurface({
  demo,
  state,
  onClose,
  onDropFiles,
  ...rest
}: {
  demo: Demo;
  state: SurfaceState;
  onClose: () => void;
  onDropFiles?: (names: string[]) => void;
} & HTMLAttributes<HTMLDivElement>) {
  const rimGradId = useId();
  const clipId = useId();
  const panel = useRef<HTMLDivElement>(null);
  const bodyRef = useRef<HTMLDivElement>(null);
  const clipRef = useRef<HTMLDivElement>(null);
  const rimSvgRef = useRef<SVGSVGElement>(null);
  const clipPathRef = useRef<SVGPathElement>(null);
  const rimPathRef = useRef<SVGPathElement>(null);

  const [panelHeight, setPanelHeight] = useState<number | null>(null);
  const [dropTargeted, setDropTargeted] = useState(false);

  const peek = peekFor(demo);
  const shownState: SurfaceState = state === 'peek' && !peek ? 'collapsed' : state;
  const isFloating = demo.silhouette === 'floating';
  const isGlass = demo.panelStyle === 'glass';

  useEffect(() => {
    const element = panel.current;
    if (!element) return;
    const measure = () => setPanelHeight(Math.ceil(element.offsetHeight));
    measure();
    const observer = new ResizeObserver(measure);
    observer.observe(element);
    return () => observer.disconnect();
  }, []);

  const currentPeekWidth = peek ? peekWidth(peek, isFloating) : NOTCH_WIDTH;
  const bottomR = shownState === 'expanded'
    ? demo.cornerRadius
    : shownState === 'peek' && peek
      ? (isFloating ? NOTCH_HEIGHT / 2 : 14)
      : (isFloating ? NOTCH_HEIGHT / 2 : 10);
  const target: ShapeValues = shownState === 'expanded'
    ? { w: demo.panelWidth, h: panelHeight ?? 260, flare: isFloating ? 0 : FLARE_RADIUS, r: bottomR, topR: isFloating ? bottomR : 0 }
    : shownState === 'peek' && peek
      ? { w: currentPeekWidth, h: NOTCH_HEIGHT, flare: isFloating ? 0 : FLARE_RADIUS, r: bottomR, topR: isFloating ? bottomR : 0 }
      : { w: isFloating ? 190 : NOTCH_WIDTH, h: NOTCH_HEIGHT, flare: isFloating ? 0 : FLARE_RADIUS, r: bottomR, topR: isFloating ? bottomR : 0 };

  // Frozen initial geometry so React re-renders (e.g., 1s clock ticks) never
  // overwrite imperative rAF spring attributes mid-transition.
  const [mountSnapshot] = useState(() => {
    const geom = buildNotchPath(target.w, target.h, target.flare, target.r, isFloating, target.topR);
    return {
      geom,
      bodyStyle: { width: geom.totalWidth, height: geom.height } as CSSProperties,
      clipStyle: { clipPath: `path("${geom.fillPath}")` } as CSSProperties,
    };
  });

  // Spring-driven silhouette morphing (direct DOM mutation, zero React re-renders per frame).
  const currentRef = useRef<ShapeValues>(target);
  const velocityRef = useRef<ShapeValues>({ w: 0, h: 0, flare: 0, r: 0, topR: 0 });
  const targetRef = useRef<ShapeValues>(target);
  const isFloatingRef = useRef(isFloating);
  const frameRef = useRef(0);
  const mountedRef = useRef(false);

  const applyGeometry = (vals: ShapeValues, floating: boolean) => {
    const geom = buildNotchPath(vals.w, vals.h, vals.flare, vals.r, floating, vals.topR);
    const body = bodyRef.current;
    const clip = clipRef.current;
    const svg = rimSvgRef.current;
    const clipPath = clipPathRef.current;
    const rim = rimPathRef.current;
    if (body) {
      body.style.width = `${geom.totalWidth}px`;
      body.style.height = `${geom.height}px`;
    }
    if (clip) {
      clip.style.clipPath = `path("${geom.fillPath}")`;
    }
    if (svg) {
      svg.setAttribute('width', String(geom.totalWidth));
      svg.setAttribute('height', String(geom.height));
      svg.setAttribute('viewBox', `0 0 ${geom.totalWidth} ${geom.height}`);
    }
    if (clipPath) {
      clipPath.setAttribute('d', geom.fillPath);
    }
    if (rim) {
      rim.setAttribute('d', geom.rimPath);
    }
  };

  useLayoutEffect(() => {
    targetRef.current = target;
    isFloatingRef.current = isFloating;

    const reducedMotion = typeof window !== 'undefined'
      && window.matchMedia('(prefers-reduced-motion: reduce)').matches;

    if (!mountedRef.current || reducedMotion) {
      mountedRef.current = true;
      currentRef.current = { ...target };
      velocityRef.current = { w: 0, h: 0, flare: 0, r: 0, topR: 0 };
      applyGeometry(target, isFloating);
      return;
    }

    // Framerate-independent fixed sub-step spring tuned to macOS SwiftUI Motion.panel.
    const stiffness = 420;
    const damping = 32;
    const SUB_DT = 0.004;
    let lastTime = performance.now();

    const step = (now: number) => {
      const frameDt = Math.min(Math.max((now - lastTime) / 1000, 0.001), 0.064);
      lastTime = now;

      const cur = currentRef.current;
      const vel = velocityRef.current;
      const tgt = targetRef.current;
      const steps = Math.max(1, Math.ceil(frameDt / SUB_DT));
      const dt = frameDt / steps;

      for (let i = 0; i < steps; i++) {
        (['w', 'h', 'flare', 'r', 'topR'] as const).forEach((key) => {
          const force = (tgt[key] - cur[key]) * stiffness - vel[key] * damping;
          vel[key] += force * dt;
          cur[key] += vel[key] * dt;
        });
      }

      let settled = true;
      (['w', 'h', 'flare', 'r', 'topR'] as const).forEach((key) => {
        if (Math.abs(tgt[key] - cur[key]) > 0.12 || Math.abs(vel[key]) > 0.3) {
          settled = false;
        } else {
          cur[key] = tgt[key];
          vel[key] = 0;
        }
      });

      applyGeometry(cur, isFloatingRef.current);

      if (!settled) {
        frameRef.current = requestAnimationFrame(step);
      } else {
        frameRef.current = 0;
      }
    };

    if (!frameRef.current) {
      frameRef.current = requestAnimationFrame(step);
    }
  }, [target.w, target.h, target.flare, target.r, target.topR, isFloating]); // eslint-disable-line react-hooks/exhaustive-deps

  useEffect(() => () => {
    if (frameRef.current) {
      cancelAnimationFrame(frameRef.current);
      frameRef.current = 0;
    }
  }, []);

  const { geom: mountGeom, bodyStyle: mountBodyStyle, clipStyle: mountClipStyle } = mountSnapshot;
  const theme = demo.themeMeta;
  const isCustomTheme = theme.id !== 'obsidian';
  const radii = cardRadiiFor(theme.cardStyle);
  const rimTint = shownState === 'peek' && peek
    ? peekGlowColor(demo, peek)
    : (isCustomTheme ? theme.accentHex : demo.ambientAccentHex);
  const isHud = shownState === 'peek' && peek?.kind === 'systemHUD';
  const rimStrokeWidth = dropTargeted ? 1.8 : (isHud || demo.hasAttention ? 1.25 : (isCustomTheme ? 1.25 : 1.05));

  return (
    <div
      {...rest}
      className={`ap-surface${rest.className ? ` ${rest.className}` : ''}`}
      data-state={shownState}
      data-style={demo.panelStyle}
      data-silhouette={demo.silhouette}
      data-theme={theme.id}
      data-surface-light={theme.isLight ? 'true' : undefined}
      data-card-style={theme.cardStyle}
      data-font-design={theme.fontDesign}
      data-attention={demo.hasAttention || undefined}
      data-hud={isHud ? 'true' : undefined}
      data-drop={dropTargeted || undefined}
      style={{
        '--accent': demo.accentHex,
        '--ambient': isCustomTheme ? theme.accentHex : demo.ambientAccentHex,
        '--rim-tint': rimTint,
        '--theme-top': theme.panelTop,
        '--theme-mid': theme.panelMid,
        '--theme-bottom': theme.panelBottom,
        '--theme-card-raised': theme.cardRaised,
        '--theme-card-elevated': theme.cardElevated,
        '--theme-card-floor': theme.cardFloor,
        '--theme-tab-tray': theme.tabTray,
        '--theme-secondary': theme.secondaryHex,
        '--ap-card-radius': radii.card,
        '--ap-tray-radius': radii.tray,
        '--ap-tile-radius': radii.tile,
        ...(isCustomTheme ? {
          '--ap-primary': theme.primaryInk,
          '--ap-secondary': theme.secondaryInk,
          '--ap-tertiary': theme.isLight
            ? `color-mix(in srgb, ${theme.secondaryInk} 78%, transparent)`
            : `color-mix(in srgb, ${theme.secondaryInk} 74%, transparent)`,
          '--ap-elevated': theme.cardElevated,
          '--ap-raised': theme.cardRaised,
          '--ap-hairline': theme.isLight
            ? `color-mix(in srgb, ${theme.primaryInk} 14%, transparent)`
            : `color-mix(in srgb, ${theme.secondaryHex} 24%, rgba(255,255,255,.12))`,
        } : {}),
        ...rest.style,
      } as CSSProperties}
      onDragOver={onDropFiles ? (event) => { event.preventDefault(); setDropTargeted(true); } : undefined}
      onDragLeave={onDropFiles ? () => setDropTargeted(false) : undefined}
      onDrop={onDropFiles ? (event) => {
        event.preventDefault();
        setDropTargeted(false);
        const files = Array.from(event.dataTransfer.files).map((file) => file.name);
        if (files.length > 0) onDropFiles(files);
        else {
          const text = event.dataTransfer.getData('text/plain').trim();
          if (text) onDropFiles([text.slice(0, 32)]);
        }
      } : undefined}
    >
      <div
        ref={bodyRef}
        className="ap-surface__body"
        style={mountBodyStyle}
      >
        <div
          ref={clipRef}
          className="ap-surface__clip"
          style={mountClipStyle}
        >
          <NotchThemeBackdrop theme={theme} expanded={shownState === 'expanded'} />
          <div className="ap-surface__peek" aria-hidden={shownState !== 'peek'}>
            {peek && <PeekContent demo={demo} peek={peek} width={currentPeekWidth} isFloating={isFloating} />}
          </div>
          <div className="ap-surface__panel" ref={panel} aria-hidden={shownState !== 'expanded'} inert={shownState !== 'expanded'}>
            <AppPanel demo={demo} onClose={onClose} />
          </div>
        </div>

        {/* Exact clipped inner-stroke rim hugging the G2 concave fillets & squircle bottom corners */}
        <svg
          ref={rimSvgRef}
          className="ap-surface__rim-svg"
          width={mountGeom.totalWidth}
          height={mountGeom.height}
          viewBox={`0 0 ${mountGeom.totalWidth} ${mountGeom.height}`}
          fill="none"
          aria-hidden="true"
        >
          <defs>
            <clipPath id={clipId}>
              <path ref={clipPathRef} d={mountGeom.fillPath} />
            </clipPath>
            <linearGradient id={rimGradId} x1="0" y1="0" x2="0" y2="1">
              {dropTargeted ? (
                <>
                  <stop offset="0%" stopColor={demo.accentHex} stopOpacity="0.95" />
                  <stop offset="100%" stopColor={demo.accentHex} stopOpacity="0.95" />
                </>
              ) : isHud || demo.hasAttention ? (
                <>
                  <stop offset="0%" stopColor="#ffffff" stopOpacity={isFloating ? '0.28' : '0.04'} />
                  <stop offset="38%" stopColor={rimTint} stopOpacity="0.45" />
                  <stop offset="100%" stopColor={rimTint} stopOpacity="0.72" />
                </>
              ) : (
                <>
                  <stop offset="0%" stopColor="#ffffff" stopOpacity={isFloating ? '0.32' : (isGlass ? '0.06' : '0.04')} />
                  <stop offset="46%" stopColor={rimTint} stopOpacity={isGlass || isFloating ? '0.22' : '0.14'} />
                  <stop offset="86%" stopColor="#ffffff" stopOpacity={isGlass || isFloating ? '0.24' : '0.18'} />
                  <stop offset="100%" stopColor={rimTint} stopOpacity={isGlass || isFloating ? '0.42' : '0.30'} />
                </>
              )}
            </linearGradient>
          </defs>
          <path
            ref={rimPathRef}
            d={mountGeom.rimPath}
            clipPath={`url(#${clipId})`}
            stroke={`url(#${rimGradId})`}
            strokeWidth={rimStrokeWidth * 2}
            strokeLinecap="butt"
            strokeLinejoin="round"
          />
        </svg>
      </div>
      {!isFloating && <span className="ap-surface__camera" aria-hidden="true" />}
    </div>
  );
}

/* ── PeekView ────────────────────────────────────────────── */

function systemHUDSymbol(hud: SystemHUDPresentation): string {
  if (hud.symbolName) return hud.symbolName;
  switch (hud.kind) {
    case 'volume':
      if (hud.isMuted || hud.level <= 0.001) return 'speaker.slash.fill';
      if (hud.level < 0.34) return 'speaker.wave.1.fill';
      if (hud.level < 0.67) return 'speaker.wave.2.fill';
      return 'speaker.wave.3.fill';
    case 'brightness':
      return hud.level < 0.35 ? 'sun.min.fill' : 'sun.max.fill';
    case 'keyboardBrightness': return 'keyboard.fill';
    case 'battery': return hud.isActive ? 'bolt.fill' : 'battery.100percent';
    case 'bluetooth': return 'dot.radiowaves.left.and.right';
    case 'focusMode': return hud.isActive ? 'moon.fill' : 'moon';
    case 'capsLock': return 'capslock.fill';
    case 'keepAwake': return hud.isActive ? 'cup.and.saucer.fill' : 'cup.and.saucer';
    case 'microphone': return hud.isMuted ? 'mic.slash.fill' : 'mic.fill';
  }
}

function systemHUDTitle(hud: SystemHUDPresentation): string {
  switch (hud.kind) {
    case 'volume': return hud.isMuted ? 'Muted' : 'Volume';
    case 'brightness': return 'Brightness';
    case 'keyboardBrightness': return 'Keys';
    case 'battery': return hud.detail ?? (hud.isActive ? 'Charging' : 'Battery');
    case 'bluetooth': return 'Bluetooth';
    case 'focusMode': return 'Focus';
    case 'capsLock': return 'Caps Lock';
    case 'keepAwake': return 'Keep Awake';
    case 'microphone': return hud.detail ?? 'Microphone';
  }
}

function PeekContent({ demo, peek, width, isFloating }: { demo: Demo; peek: Peek; width: number; isFloating: boolean }) {
  const centerWidth = isFloating ? 190 : NOTCH_WIDTH;
  const wing = Math.max((width - centerWidth) / 2, 0);
  const accent = demo.accentHex;
  const centersLeading = peek.kind === 'media' || peek.kind === 'focus' || peek.kind === 'agent';
  const centersTrailing = peek.kind === 'media';

  let leading: React.ReactNode = null;
  let center: React.ReactNode = null;
  let trailing: React.ReactNode = null;

  switch (peek.kind) {
    case 'systemHUD': {
      const { hud } = peek;
      const tint = systemHUDTint(hud);
      const pct = Math.round(Math.min(Math.max(hud.level, 0), 1) * 100);
      leading = (
        <span className="ap-hud-lead" style={{ '--tint': tint } as CSSProperties}>
          <span className="ap-hud-lead__orb">
            <Sym name={systemHUDSymbol(hud)} size={10.5} />
          </span>
          <small>{systemHUDTitle(hud)}</small>
        </span>
      );
      if (systemHUDShowsRail(hud.kind)) {
        const railValue = hud.isMuted ? 0 : Math.min(Math.max(hud.level, 0), 1);
        trailing = (
          <span className="ap-hud-meter" style={{ '--tint': tint } as CSSProperties}>
            <span className="ap-hud-rail">
              <i style={{ width: `${railValue * 100}%` }} />
              {railValue > 0.01 && <u style={{ left: `calc(${railValue * 100}% - 2.5px)` }} />}
            </span>
            {hud.isMuted ? (
              <b className="is-muted">MUTED</b>
            ) : (
              <b style={hud.kind === 'battery' && hud.isActive ? { color: tint } : undefined}>
                {pct}<small>%</small>
              </b>
            )}
          </span>
        );
      } else if (hud.kind === 'capsLock' || hud.kind === 'keepAwake' || hud.kind === 'microphone') {
        const badgeText = hud.kind === 'capsLock'
          ? (hud.isActive ? 'ON' : 'OFF')
          : hud.kind === 'microphone'
            ? (hud.isMuted ? 'MUTED' : 'LIVE')
            : (hud.isActive ? (hud.detail ?? 'ON') : 'OFF');
        const active = hud.kind === 'microphone' ? true : Boolean(hud.isActive);
        trailing = (
          <span className={`ap-hud-badge${active ? ' is-active' : ''}`} style={{ '--tint': tint } as CSSProperties}>
            {badgeText}
          </span>
        );
      } else {
        const sub = hud.kind === 'bluetooth'
          ? (hud.isActive ? 'Connected' : 'Disconnected')
          : (hud.isActive ? 'On' : 'Off');
        trailing = (
          <span className="ap-peek__lines">
            <b className="is-footnote">{hud.detail ?? systemHUDTitle(hud)}</b>
            <small style={{ color: hud.isActive ? tint : 'var(--ap-tertiary)' }}>{sub}</small>
          </span>
        );
      }
      break;
    }

    case 'privacy':
      leading = <PrivacyMarks state={peek.privacy} />;
      trailing = <b className="ap-peek__privacy-label">{privacyLabel(peek.privacy)}</b>;
      break;

    case 'banner': {
      const kind = EVENT_KINDS[peek.event.kind];
      leading = (
        <span className="ap-peek__badge" style={{ background: `color-mix(in srgb, ${kind.tint} 16%, transparent)` }}>
          <EventIcon event={peek.event} size={12} />
        </span>
      );
      trailing = (
        <span className="ap-peek__lines ap-peek__lines--banner">
          <b>{peek.event.title}</b>
          {peek.event.subtitle && <small>{peek.event.subtitle}</small>}
        </span>
      );
      break;
    }

    case 'agent': {
      const agents = peek.agents;
      leading = agents.length <= 1 && agents[0]
        ? <AgentOrb id={agents[0].id} size={21} attention={agents[0].attention} />
        : <AgentLogoStack agents={agents} />;

      if (peek.needsAttention) {
        trailing = <b className="ap-peek__attention">Needs you</b>;
      } else if (agents.length === 1 && agents[0]) {
        trailing = (
          <b className="ap-peek__timer" style={{ color: agentTint(agents[0].id) }}>
            {clockString(demo.tick - agents[0].since)}
          </b>
        );
      } else {
        const leadTint = agents[0] ? agentTint(agents[0].id) : accent;
        trailing = (
          <span className="ap-peek__active-count">
            <i style={{ background: leadTint, boxShadow: `0 0 6px ${leadTint}` }} />
            <b>{agents.length} active</b>
          </span>
        );
      }
      break;
    }

    case 'focus':
      leading = (
        <span className="ap-peek__ring" style={{ color: accent }}>
          <PeekRing value={demo.focus ? 1 - demo.focus.remaining / (25 * 60) : 0} tint={accent} />
          <Sym name="timer" size={8} />
        </span>
      );
      trailing = <b className="ap-peek__value">{clockString(demo.focus?.remaining ?? 0)}</b>;
      break;

    case 'meeting':
      leading = <span className="ap-peek__icon" style={{ color: '#4a9efa' }}><Sym name="calendar.badge.clock" size={11} /></span>;
      trailing = (
        <span className="ap-peek__lines">
          <b className="is-footnote">Upcoming meeting</b>
          <small>In {Math.ceil(demo.meetingIn / 60)} min</small>
        </span>
      );
      break;

    case 'buddy':
      leading = (
        <span className="ap-peek__buddy">
          <BuddyMascot energy={demo.buddyEnergy} size={24} fps={12} />
        </span>
      );
      trailing = (
        <span className="ap-peek__lines">
          <b className="is-footnote">Break time</b>
          <small>{buddyDuration(demo.buddy.stretch)}</small>
        </span>
      );
      break;

    case 'live':
      leading = (
        <span className="ap-peek__ring ap-peek__ring--filled" style={{ color: accent }}>
          <PeekRing value={demo.build?.progress ?? 0} tint={accent} inset />
        </span>
      );
      trailing = (
        <span className="ap-peek__lines">
          <b>Building release</b>
          <small>Running tests</small>
        </span>
      );
      break;

    case 'media':
      leading = (
        <span
          className={`ap-peek__art${demo.music.playing ? ' is-playing' : ''}`}
          style={{ '--media-tint': demo.track.ambientHex } as CSSProperties}
        >
          <Image src={demo.track.artwork} alt="" width={42} height={42} />
        </span>
      );
      if (isFloating) {
        center = <span className="ap-peek__floating-title">{demo.track.title}</span>;
      }
      trailing = <AudioBars playing={demo.music.playing} tint={demo.track.ambientHex} />;
      break;
  }

  return (
    <div className="ap-peek" style={{ width, gridTemplateColumns: `${wing}px ${centerWidth}px ${wing}px` }}>
      <span className={`ap-peek__wing${centersLeading ? ' is-centered' : ''}`}>{leading}</span>
      <span className="ap-peek__center" aria-hidden={!center}>{center}</span>
      <span className={`ap-peek__wing ap-peek__wing--trailing${centersTrailing ? ' is-centered' : ''}`}>{trailing}</span>
    </div>
  );
}

function PeekRing({ value, tint, inset = false }: { value: number; tint: string; inset?: boolean }) {
  const size = inset ? 16 : 22;
  const line = 2.2;
  const r = (size - line) / 2;
  const c = 2 * Math.PI * r;
  return (
    <svg width={size} height={size} viewBox={`0 0 ${size} ${size}`} aria-hidden="true">
      <circle cx={size / 2} cy={size / 2} r={r} fill="none" strokeWidth={line} stroke="rgba(255,255,255,.12)" />
      <circle cx={size / 2} cy={size / 2} r={r} fill="none" strokeWidth={line} stroke={tint} strokeDasharray={`${c * value} ${c}`} strokeLinecap="round" transform={`rotate(-90 ${size / 2} ${size / 2})`} />
    </svg>
  );
}
