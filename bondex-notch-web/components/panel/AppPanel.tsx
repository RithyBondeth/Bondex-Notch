'use client';

import Image from 'next/image';
import { type CSSProperties, Fragment, type ReactNode, useEffect, useLayoutEffect, useRef, useState } from 'react';
import BuddyMascot from './BuddyMascot';
import {
  AudioInputStrip, AudioOutputStrip, BrightnessStrip, CameraMirrorCard,
  InteractiveSlider, PrivacyMarks, QuickSettingsCard, Sparkline, SystemQuickTogglesRow,
} from './HardwareControls';
import { AgentOrb, PixelMark } from './marks';
import {
  type AgentId, type LivePeekSource, type Provider, type TabId,
  BUDDY_BADGES, BUDDY_GOALS, BUDDY_MOOD_TITLES, CUSTOM_ACTIONS, HUD_TINTS,
  LIVE_PEEK_SOURCES, PALETTE_SHORTCUT, PROVIDERS, RANGES, TABS, TODAY_MEETINGS,
  USAGE_BREAKDOWNS, USAGE_PROVIDERS, USAGE_SESSIONS,
  actionSubtitle, actionSymbol, agentMeta, agentName, agentTint, agoString,
  buddyDuration, buddyMood, clockString, countdownString, liveSession,
  timeOfDay, tokenString, usageSummaries, usdString,
} from './model';
import Sym from './Symbol';
import {
  type Demo, type NotchEvent, type ShelfItem,
  EVENT_KINDS, byteString, captureDetail, cleanTrackingUrl, clipboardDetail,
  clipboardSymbol, isLink,
} from './useDemo';

/* The expanded panel, matching ExpandedView.swift + all 12 widgets + Camera
   Mirror + Inline Live Notch Switcher + Command Palette + Quick Settings. */

export const NOTCH_WIDTH = 185;
const SECONDARY = 'var(--ap-secondary)';

const css = (values: Record<string, string | number>) => values as CSSProperties;

/* ── Shared controls ─────────────────────────────────────── */

function NotchButton({
  symbol, size, label, onClick, prominent = false, tint, disabled = false, className,
}: {
  symbol: string; size: number; label: string; onClick?: () => void;
  prominent?: boolean; tint?: string; disabled?: boolean; className?: string;
}) {
  return (
    <button
      type="button"
      className={`ap-button${prominent ? ' is-prominent' : ''}${className ? ` ${className}` : ''}`}
      style={css({ '--size': `${size + 15}px`, ...(tint ? { '--tint': tint } : {}) })}
      aria-label={label}
      title={label}
      disabled={disabled}
      onClick={(event) => {
        event.stopPropagation();
        onClick?.();
      }}
    >
      <Sym name={symbol} size={size} />
    </button>
  );
}

function TextButton({ children, onClick, warning = false, accent = false }: {
  children: ReactNode; onClick: () => void; warning?: boolean; accent?: boolean;
}) {
  return (
    <button
      type="button"
      className={`ap-text-button${warning ? ' is-warning' : ''}${accent ? ' is-accent' : ''}`}
      onClick={(event) => { event.stopPropagation(); onClick(); }}
    >
      {children}
    </button>
  );
}

function ListHeader({ title, children }: { title: string; children?: ReactNode }) {
  return (
    <div className="ap-list-header">
      <span>{title}</span>
      {children && <span className="ap-list-header__actions">{children}</span>}
    </div>
  );
}

function EmptyState({ symbol, title, subtitle }: { symbol: string; title: string; subtitle?: string }) {
  return (
    <div className="ap-empty">
      <Sym name={symbol} size={20} />
      <b>{title}</b>
      {subtitle && <small>{subtitle}</small>}
    </div>
  );
}

function Ring({ value, tint, line, size }: { value: number; tint: string; line: number; size: number }) {
  const r = (size - line) / 2;
  const c = 2 * Math.PI * r;
  const v = Math.min(Math.max(value, 0), 1);
  return (
    <svg className="ap-ring" width={size} height={size} viewBox={`0 0 ${size} ${size}`} aria-hidden="true">
      <circle cx={size / 2} cy={size / 2} r={r} strokeWidth={line} stroke="rgba(255,255,255,.11)" />
      <circle
        cx={size / 2}
        cy={size / 2}
        r={r}
        strokeWidth={line}
        stroke={tint}
        strokeDasharray={`${c * v} ${c}`}
        strokeLinecap={v > 0 ? 'round' : 'butt'}
        transform={`rotate(-90 ${size / 2} ${size / 2})`}
      />
    </svg>
  );
}

function Meter({ value, tint, height }: { value: number; tint: string; height: number }) {
  const v = Math.min(Math.max(value, 0), 1);
  return (
    <span className="ap-meter" style={{ height }}>
      <i style={{ width: `max(${v * 100}%, ${v > 0 ? 3 : 0}px)`, background: `linear-gradient(90deg, color-mix(in srgb, ${tint} 72%, transparent), ${tint})` }} />
    </span>
  );
}

export function AudioBars({ playing, tint }: { playing: boolean; tint: string }) {
  return (
    <span className={`ap-bars${playing ? ' is-playing' : ''}`} style={css({ '--tint': tint })} aria-hidden="true">
      <i /><i /><i /><i />
    </span>
  );
}

function Artwork({ src, width, height, radius, playing = true, tint }: {
  src: string; width: number; height: number; radius: number; playing?: boolean; tint?: string;
}) {
  return (
    <span
      className={`ap-artwork${playing ? ' is-playing' : ' is-paused'}`}
      style={{
        width,
        height,
        borderRadius: radius,
        ...(tint ? { '--art-tint': tint } : {}),
      } as CSSProperties}
    >
      <Image src={src} alt="" width={width * 2} height={height * 2} />
    </span>
  );
}

/* ── Main Expanded Panel ─────────────────────────────────── */

export default function AppPanel({ demo, onClose }: { demo: Demo; onClose: () => void }) {
  const centerGap = demo.silhouette === 'floating' ? 140 : NOTCH_WIDTH;
  const wing = Math.max((demo.panelWidth - centerGap) / 2 - 14, 70);
  const strip = useRef<HTMLDivElement>(null);
  const pill = useRef<HTMLElement>(null);
  const [hoveredTab, setHoveredTab] = useState<TabId | null>(null);
  const isDense = demo.tabs.length >= 10;

  /* Sliding frosted-glass selector tile (matchedGeometryEffect) inside the
     full-width recessed glass tray. Re-places whenever tab or hover expands a
     neighboring slot. */
  useLayoutEffect(() => {
    const chip = strip.current?.querySelector<HTMLElement>(`[data-tab="${demo.tab}"]`);
    const indicator = pill.current;
    if (!chip || !indicator) return;
    const place = () => {
      indicator.style.transform = `translateX(${chip.offsetLeft}px)`;
      indicator.style.width = `${chip.offsetWidth}px`;
    };
    if (!indicator.dataset.placed) {
      indicator.style.transition = 'none';
      place();
      void indicator.offsetWidth;
      indicator.style.transition = '';
      indicator.dataset.placed = 'true';
    } else {
      place();
    }
  }, [demo.tab, demo.tabs, hoveredTab, demo.paletteOpen, demo.cameraMirrorOpen, demo.settingsOpen, demo.panelWidth]);

  const liveIndicatorTint = (tab: TabId): string | null => {
    switch (tab) {
      case 'agents':
        if (demo.hasAttention) return HUD_TINTS.attention;
        if (demo.agents.length > 0) return demo.accentHex;
        return null;
      case 'music':
        return demo.music.playing ? demo.track.ambientHex : null;
      case 'live':
        return demo.build ? demo.accentHex : null;
      case 'buddy':
        return demo.buddyNeedsBreak ? HUD_TINTS.attention : null;
      case 'shelf':
        return demo.shelf.length > 0 ? demo.accentHex : null;
      default:
        return null;
    }
  };

  const showLiveSwitcher = !demo.paletteOpen && !demo.cameraMirrorOpen && !demo.settingsOpen && demo.activeLivePeekSources.length >= 2;

  return (
    <div className="ap" style={css({ '--accent': demo.accentHex, '--ambient': demo.ambientAccentHex, width: demo.panelWidth })}>
      {/* Top band either side of the hardware notch */}
      <div className="ap-band" style={css({ '--wing': `${wing}px`, '--notch': `${centerGap}px` })}>
        <div className="ap-band__wing">
          <NotchButton
            symbol="gearshape.fill"
            size={9}
            label={demo.settingsOpen ? 'Close settings' : 'Appearance settings'}
            tint={demo.settingsOpen ? demo.accentHex : SECONDARY}
            onClick={demo.toggleSettings}
          />
          {demo.activeProfile && (
            <button
              type="button"
              className="ap-profile-mark"
              title={`${demo.activeProfile.name} profile active — click to reset`}
              aria-label={`${demo.activeProfile.name} profile active`}
              onClick={(event) => { event.stopPropagation(); demo.selectProfile(null); }}
            >
              <Sym name={demo.activeProfile.symbol} size={9} />
            </button>
          )}
          {(demo.privacy.cameraActive || demo.privacy.microphoneActive) && (
            <PrivacyMarks state={demo.privacy} />
          )}
          {demo.keepAwake.active && (
            <NotchButton
              symbol="cup.and.saucer.fill"
              size={8.5}
              label={`Keep Awake active (${demo.keepAwake.label}) — click to turn off`}
              tint={HUD_TINTS.attention}
              onClick={() => demo.toggleKeepAwake(undefined, false)}
            />
          )}
          {demo.dndActive && (
            <NotchButton
              symbol="moon.fill"
              size={8.5}
              label="Do Not Disturb active — click to turn off"
              tint={HUD_TINTS.focusMode}
              onClick={() => demo.toggleDnd(false)}
            />
          )}
          {demo.micMuted && (
            <NotchButton
              symbol="mic.slash.fill"
              size={8.5}
              label="Microphone muted — click to unmute"
              tint={HUD_TINTS.micMuted}
              onClick={() => demo.toggleMicMute(false)}
            />
          )}
        </div>
        <span aria-hidden="true" />
        <div className="ap-band__wing ap-band__wing--trailing">
          <NotchButton
            symbol={demo.cameraMirrorOpen ? 'video.fill' : 'video'}
            size={8.5}
            label={demo.cameraMirrorOpen ? 'Close camera mirror' : 'Open pre-meeting camera mirror'}
            tint={demo.cameraMirrorOpen ? demo.accentHex : SECONDARY}
            onClick={demo.toggleCameraMirror}
          />
          <NotchButton
            symbol={demo.lockedOpen ? 'pin.fill' : 'pin'}
            size={8.5}
            label={demo.lockedOpen ? 'Unpin panel' : 'Pin panel open'}
            tint={demo.lockedOpen ? demo.accentHex : SECONDARY}
            onClick={demo.toggleLockOpen}
          />
          <NotchButton
            symbol="magnifyingglass"
            size={9}
            label={demo.paletteOpen ? 'Close Command Palette' : `Command Palette (${PALETTE_SHORTCUT})`}
            tint={demo.paletteOpen ? demo.accentHex : SECONDARY}
            onClick={() => (demo.paletteOpen ? demo.closePalette() : demo.openPalette())}
          />
          <NotchButton symbol="xmark" size={9} label="Close" tint={SECONDARY} onClick={onClose} />
        </div>
      </div>

      <div className="ap-body">
        {demo.paletteOpen ? (
          <Palette demo={demo} />
        ) : demo.cameraMirrorOpen ? (
          <CameraMirrorCard demo={demo} />
        ) : demo.settingsOpen ? (
          <QuickSettingsCard demo={demo} />
        ) : (
          <>
            {/* Recessed dark-glass channel tab strip with hover-expanding labels */}
            <div
              className={`ap-tabs${isDense ? ' is-dense' : ''}`}
              role="tablist"
              aria-label="Widgets"
              ref={strip}
              onMouseLeave={() => setHoveredTab(null)}
            >
              <i className="ap-tabs__pill" ref={pill} aria-hidden="true">
                <em className="ap-tabs__pill-bar" />
              </i>
              {demo.tabs.map((item) => {
                const isSelected = demo.tab === item;
                const isHovered = hoveredTab === item && !isSelected;
                const showsLabel = isSelected || isHovered;
                const dot = !isSelected ? liveIndicatorTint(item) : null;
                return (
                  <button
                    key={item}
                    type="button"
                    role="tab"
                    data-tab={item}
                    className={`ap-tab${isSelected ? ' is-selected' : ''}${isHovered ? ' is-hovered' : ''}`}
                    aria-selected={isSelected}
                    aria-label={TABS[item].title}
                    title={TABS[item].title}
                    onMouseEnter={() => setHoveredTab(item)}
                    onClick={(event) => {
                      event.stopPropagation();
                      setHoveredTab(null);
                      demo.setTab(item);
                    }}
                  >
                    <span className="ap-tab__icon">
                      <Sym name={TABS[item].symbol} size={isDense ? 10 : 10.5} />
                      {dot && <i className="ap-tab__dot" style={{ background: dot, boxShadow: `0 0 5px ${dot}` }} />}
                    </span>
                    {showsLabel && <span className="ap-tab__label">{TABS[item].title}</span>}
                  </button>
                );
              })}
            </div>

            <div
              key={demo.tab}
              className={`ap-widget${CAPPED.has(demo.tab) ? ' is-capped' : ''}`}
              data-from={demo.tabAdvances ? 'trailing' : 'leading'}
              role="tabpanel"
            >
              <Widget demo={demo} tab={demo.tab} />
            </div>

            {showLiveSwitcher && <LivePeekSwitcherBar demo={demo} />}
          </>
        )}
      </div>

      {demo.feedback && (
        <span className={`ap-feedback${demo.feedback.error ? ' is-error' : ''}`} role="status">
          <Sym name={demo.feedback.error ? 'exclamationmark.triangle.fill' : 'checkmark.circle.fill'} size={9.5} />
          {demo.feedback.message}
        </span>
      )}
    </div>
  );
}

/* ── Inline Live Notch Switcher · LivePeekSwitcherBar ────── */

function LivePeekSwitcherBar({ demo }: { demo: Demo }) {
  const tintFor = (source: LivePeekSource) => {
    switch (source) {
      case 'media': return demo.track.ambientHex;
      case 'agent': return demo.hasAttention ? HUD_TINTS.attention : demo.accentHex;
      case 'meeting': return '#4a9efa';
      case 'buddy': return '#57cc8f';
      default: return demo.accentHex;
    }
  };
  const activeTint = demo.resolvedLivePeekSource ? tintFor(demo.resolvedLivePeekSource) : demo.accentHex;

  return (
    <div className="ap-switcher" role="group" aria-label="Choose active compact notch">
      <span className="ap-switcher__label" title="Choose which live activity appears in the compact notch">
        <i style={{ background: activeTint, boxShadow: `0 0 6px ${activeTint}` }} />
        <span>Notch</span>
      </span>

      <div className="ap-switcher__pills">
        {demo.activeLivePeekSources.map((source) => {
          const isActive = demo.resolvedLivePeekSource === source;
          const isPinned = demo.preferredPeekSource === source;
          const needsAttention = source === 'agent' && demo.hasAttention;
          const tint = tintFor(source);
          return (
            <button
              key={source}
              type="button"
              className={`ap-switcher__pill${isActive ? ' is-active' : ''}`}
              style={css({ '--pill-tint': tint })}
              aria-pressed={isActive}
              onClick={(event) => {
                event.stopPropagation();
                demo.selectPreferredPeekSource(source);
              }}
            >
              <Sym name={LIVE_PEEK_SOURCES[source].symbol} size={8.5} />
              <span>{LIVE_PEEK_SOURCES[source].title}</span>
              {isPinned && <Sym name="pin.fill" size={7} className="ap-switcher__pin" />}
              {!isPinned && needsAttention && !isActive && <i className="ap-switcher__attn-dot" />}
            </button>
          );
        })}
      </div>

      <button
        type="button"
        className={`ap-switcher__auto${demo.preferredPeekSource === null ? ' is-current' : ''}`}
        disabled={demo.preferredPeekSource === null}
        onClick={(event) => {
          event.stopPropagation();
          demo.selectPreferredPeekSource(null);
        }}
      >
        Auto
      </button>
    </div>
  );
}

const CAPPED = new Set<TabId>(['capture', 'shortcuts', 'live', 'files', 'activity', 'clipboard', 'shelf']);

function Widget({ demo, tab }: { demo: Demo; tab: TabId }) {
  switch (tab) {
    case 'home': return <HomeWidget demo={demo} />;
    case 'agents': return <AgentsWidget demo={demo} />;
    case 'capture': return <CaptureWidget demo={demo} />;
    case 'shortcuts': return <ShortcutsWidget demo={demo} />;
    case 'music': return <MusicWidget demo={demo} />;
    case 'system': return <SystemWidget demo={demo} />;
    case 'buddy': return <BuddyWidget demo={demo} />;
    case 'live': return <LiveWidget demo={demo} />;
    case 'files': return <FilesWidget demo={demo} />;
    case 'activity': return <ActivityWidget demo={demo} />;
    case 'clipboard': return <ClipboardWidget demo={demo} />;
    case 'shelf': return <ShelfWidget demo={demo} />;
  }
}

/* ── Home · HomeWidget ───────────────────────────────────── */

function HomeWidget({ demo }: { demo: Demo }) {
  const [agendaOpen, setAgendaOpen] = useState(false);
  const { focus, accentHex: accent } = demo;
  const showsMedia = demo.isEnabled('music');
  const showsLive = demo.isEnabled('live') && demo.build !== null;
  const showsAgents = demo.agents.length > 0;
  const visible = demo.agents.slice(0, 3);
  const overflow = demo.agents.length - visible.length;
  const primaryMeeting = TODAY_MEETINGS[0];
  const extraMeetings = TODAY_MEETINGS.slice(1);
  const mediaTint = demo.track.ambientHex;

  return (
    <div className="ap-stack">
      {focus && (
        <div className="ap-card ap-card--compact ap-card--tinted ap-row-card" style={css({ '--card-tint': accent })}>
          <span className="ap-focus-ring">
            <Ring value={1 - focus.remaining / (25 * 60)} tint={accent} line={2.5} size={30} />
            <Sym name="timer" size={10} />
          </span>
          <span className="ap-text">
            <b className="ap-body-strong">Focus session</b>
            <small className="ap-footnote ap-digits">{clockString(focus.remaining)}</small>
          </span>
          <NotchButton symbol={focus.running ? 'pause.fill' : 'play.fill'} size={10} prominent tint={accent} label={focus.running ? 'Pause focus timer' : 'Resume focus timer'} onClick={demo.toggleFocusRunning} />
          <NotchButton symbol="xmark" size={9} label="Cancel focus timer" tint={SECONDARY} onClick={demo.cancelFocus} />
        </div>
      )}

      {demo.meeting && demo.meetingIn > 0 && (
        <div className="ap-card ap-card--compact ap-card--tinted ap-meeting-card" style={css({ '--card-tint': primaryMeeting.color })}>
          <div className="ap-row-card">
            <span className="ap-meeting-icon" style={{ color: primaryMeeting.color }}>
              <Sym name="calendar.badge.clock" size={13} />
            </span>
            <span className="ap-text">
              <span className="ap-meeting-title">
                <b className="ap-body-strong">{primaryMeeting.title}</b>
                <em>{primaryMeeting.calendar}</em>
              </span>
              <small className="ap-footnote">In {Math.ceil(demo.meetingIn / 60)} min · {primaryMeeting.startTime}</small>
            </span>

            <button
              type="button"
              className="ap-agenda-toggle"
              aria-expanded={agendaOpen}
              title={agendaOpen ? 'Hide today’s agenda' : 'Show rest of today’s agenda'}
              onClick={(event) => { event.stopPropagation(); setAgendaOpen((v) => !v); }}
            >
              <span>+{extraMeetings.length}</span>
              <Sym name={agendaOpen ? 'chevron.up' : 'chevron.down'} size={7.5} />
            </button>

            <NotchButton
              symbol="video.fill"
              size={9}
              label="Check camera mirror before joining"
              tint={SECONDARY}
              onClick={demo.openCameraMirror}
            />

            <button
              type="button"
              className="ap-system-button"
              onClick={(event) => { event.stopPropagation(); demo.showToast(`Joining ${primaryMeeting.provider}…`); }}
            >
              Join
            </button>
          </div>

          {agendaOpen && (
            <div className="ap-agenda-list">
              <i className="ap-hairline" aria-hidden="true" />
              {extraMeetings.map((item) => (
                <div className="ap-agenda-row" key={item.id}>
                  <i className="ap-agenda-row__dot" style={{ background: item.color }} />
                  <time>{item.startTime}</time>
                  <b>{item.title}</b>
                  <span className="ap-spacer" />
                  <button
                    type="button"
                    className="ap-agenda-row__join"
                    title={`Join ${item.title}`}
                    onClick={(event) => { event.stopPropagation(); demo.showToast(`Joining ${item.provider}…`); }}
                  >
                    <Sym name="video.fill" size={8.5} />
                  </button>
                </div>
              ))}
            </div>
          )}
        </div>
      )}

      {showsLive && demo.build && (
        <div className="ap-card ap-card--compact">
          <LiveRow title="Building release" subtitle="Running swift test" progress={demo.build.progress} accent={accent} />
        </div>
      )}

      {showsAgents && (
        <div className={`ap-card ap-card--compact ap-agents${demo.hasAttention ? ' ap-card--tinted' : ''}`} style={demo.hasAttention ? css({ '--card-tint': HUD_TINTS.attention }) : undefined}>
          {visible.map((agent, index) => {
            const session = liveSession(agent.id, demo.tick);
            const meta = agentMeta(agent.id);
            return (
              <Fragment key={agent.id}>
                {index > 0 && <i className="ap-hairline" aria-hidden="true" />}
                <button
                  type="button"
                  className={`ap-agent${agent.attention ? ' is-attention' : ''}`}
                  title={`Jump to ${meta.hostApp}`}
                  onClick={(event) => { event.stopPropagation(); demo.focusAgent(agent.id); }}
                >
                  <AgentOrb id={agent.id} size={26} attention={agent.attention} />
                  <span className="ap-text">
                    <span className="ap-agent__title">
                      <b>{agentName(agent.id)}</b>
                      {session && <em>{session.project}</em>}
                      {session && <strong style={css({ '--tint': agentTint(agent.id) })}>{session.model}</strong>}
                    </span>
                    <small className={agent.attention ? 'is-attention' : undefined}>{demo.agentStatus(agent)}</small>
                  </span>
                  {agent.attention ? (
                    <span className="ap-needs-you">Needs you</span>
                  ) : (
                    <time className="ap-agent__clock" style={{ color: agentTint(agent.id) }}>{clockString(demo.tick - agent.since)}</time>
                  )}
                  <span className="ap-agent__jump" aria-hidden="true"><Sym name="arrow.up.forward" size={8.5} /></span>
                </button>
              </Fragment>
            );
          })}
          {overflow > 0 && <small className="ap-overflow">+{overflow} more working</small>}
        </div>
      )}

      {showsMedia && (
        <div className="ap-card ap-media-card ap-home-media" style={css({ '--media-tint': mediaTint })}>
          <span className="ap-media-card__blur" aria-hidden="true">
            <Image src={demo.track.artwork} alt="" fill sizes="540px" />
          </span>
          <div className="ap-home-media__row">
            <Artwork
              src={demo.track.artwork}
              width={demo.track.isBrowser ? 66 : 44}
              height={44}
              radius={8}
              playing={demo.music.playing}
              tint={mediaTint}
            />
            <span className="ap-text ap-home-media__text">
              <b>{demo.track.title}</b>
              <small>{demo.track.artist}<i aria-hidden="true" />{demo.track.source}</small>
            </span>
            <span className="ap-transport">
              <NotchButton symbol="backward.fill" size={10} label="Previous" onClick={demo.previousTrack} />
              <NotchButton symbol={demo.music.playing ? 'pause.fill' : 'play.fill'} size={12} prominent tint={mediaTint} label={demo.music.playing ? 'Pause' : 'Play'} onClick={demo.playPause} />
              <NotchButton symbol="forward.fill" size={10} label="Next" onClick={demo.nextTrack} />
            </span>
          </div>
          <Meter value={demo.music.position / demo.track.duration} tint={mediaTint} height={2.5} />
        </div>
      )}

      <div className="ap-home-chips">
        {!focus && (
          <button type="button" className="ap-focus-chip" title="Start a 25-minute focus session" onClick={(event) => { event.stopPropagation(); demo.startFocus(); }}>
            <Sym name="timer" size={9} />
            <b>Focus</b>
            <span>25 min</span>
          </button>
        )}
        <button
          type="button"
          className={`ap-focus-chip ap-awake-chip${demo.keepAwake.active ? ' is-active' : ''}`}
          title={demo.keepAwake.active ? 'Keep Awake is on — click to turn off' : 'Keep display awake'}
          onClick={(event) => { event.stopPropagation(); demo.toggleKeepAwake(undefined, false); }}
        >
          <Sym name={demo.keepAwake.active ? 'cup.and.saucer.fill' : 'cup.and.saucer'} size={9} />
          <b>Awake</b>
          {demo.keepAwake.active && <span className="ap-awake-chip__val">{demo.keepAwake.label}</span>}
        </button>
      </div>
    </div>
  );
}

function LiveRow({ title, subtitle, progress, accent }: { title: string; subtitle: string; progress: number; accent: string }) {
  return (
    <div className="ap-live">
      <span className="ap-live__icon">
        <Ring value={progress} tint={accent} line={2.5} size={21} />
      </span>
      <span className="ap-text">
        <b className="ap-body-strong">{title}</b>
        <small className="ap-caption ap-secondary">{subtitle}</small>
      </span>
      <strong className="ap-live__value">{Math.floor(progress * 100)}%</strong>
    </div>
  );
}

/* ── Agents · AgentUsageWidget (3 providers + interactive scrub) ── */

function CardHeader({ title, mark, symbol, detail, children }: { title: string; mark?: Provider; symbol?: string; detail?: string; children?: ReactNode }) {
  return (
    <div className="ap-card-header">
      {mark ? <PixelMark id={mark} width={15} /> : symbol && <span className="ap-card-header__icon"><Sym name={symbol} size={11} /></span>}
      <b>{title}</b>
      {detail && <em>{detail}</em>}
      <span className="ap-spacer" />
      {children}
    </div>
  );
}

function ChipPicker<T extends string>({ options, value, onChange, label, size = 9.5 }: { options: Array<{ id: T; title: string }>; value: T; onChange: (value: T) => void; label: string; size?: number }) {
  return (
    <span className="ap-chips" role="group" aria-label={label} style={{ fontSize: size }}>
      {options.map((option) => (
        <button
          key={option.id}
          type="button"
          aria-pressed={value === option.id}
          className={value === option.id ? 'is-selected' : undefined}
          onClick={(event) => {
            event.stopPropagation();
            onChange(option.id);
          }}
        >
          {option.title}
        </button>
      ))}
    </span>
  );
}

type Breakdown = 'trend' | 'projects' | 'models';
const BREAKDOWNS: Array<{ id: Breakdown; title: string; symbol: string }> = [
  { id: 'trend', title: 'Trend', symbol: 'chart.bar.fill' },
  { id: 'projects', title: 'Projects', symbol: 'folder.fill' },
  { id: 'models', title: 'Models', symbol: 'cpu' },
];

function AgentsWidget({ demo }: { demo: Demo }) {
  const [breakdown, setBreakdown] = useState<Breakdown>('trend');
  const [hoveredBarIdx, setHoveredBarIdx] = useState<number | null>(null);
  const { loadedAt, tick } = demo;

  if (!loadedAt) {
    return <div className="ap-loading"><span className="ap-spinner" />Reading agent logs…</div>;
  }

  const summaries = usageSummaries(loadedAt);
  const summary = summaries[demo.usageRange];
  const range = RANGES.find((item) => item.id === demo.usageRange)!;
  const total = {
    tokens: summary.claude.tokens + summary.codex.tokens + summary.antigravity.tokens,
    cost: summary.claude.cost + summary.codex.cost + summary.antigravity.cost,
  };
  const todayTotal = summaries.today.claude.tokens + summaries.today.codex.tokens + summaries.today.antigravity.tokens;
  const scale = total.tokens / todayTotal;

  const working = demo.agents;
  const claimed = new Set<AgentId>();
  const rows: Array<{ id: string; agent: AgentId; project?: string; model?: string; ago?: number; live?: string; attention?: boolean }> = USAGE_SESSIONS.map((session) => {
    const ago = session.ago + tick;
    const agent = working.find((item) => item.id === session.agent);
    if (agent && !claimed.has(agent.id) && ago < 15 * 60) {
      claimed.add(agent.id);
      return { ...session, ago, live: demo.agentStatus(agent), attention: agent.attention };
    }
    return { ...session, ago };
  });
  working.filter((agent) => !claimed.has(agent.id)).forEach((agent) => {
    const meta = agentMeta(agent.id);
    rows.push({ id: `live:${agent.id}`, agent: agent.id, project: meta.project, model: meta.model, live: demo.agentStatus(agent), attention: agent.attention });
  });
  const sessions = rows
    .sort((a, b) => (a.live ? 0 : 1) - (b.live ? 0 : 1) || (a.ago ?? Infinity) - (b.ago ?? Infinity))
    .slice(0, 3);

  const peak = Math.max(...summary.trend.map((bar) => bar.claude + bar.codex + bar.antigravity), 1);
  const dense = summary.trend.length > 12;
  const step = demo.usageRange === 'today' ? 6 : demo.usageRange === 'week' ? 1 : 5;
  const label = (date: Date) => {
    if (demo.usageRange === 'today') {
      const hour = date.getHours();
      return `${hour % 12 === 0 ? 12 : hour % 12}${hour < 12 ? 'a' : 'p'}`;
    }
    if (demo.usageRange === 'week') return 'SMTWTFS'[date.getDay()];
    return String(date.getDate());
  };

  const activeBar = breakdown === 'trend' && hoveredBarIdx !== null ? summary.trend[hoveredBarIdx] : null;
  const headerSummary = activeBar
    ? (() => {
      const barTokens = activeBar.claude + activeBar.codex + activeBar.antigravity;
      const barCost = (barTokens / Math.max(total.tokens, 1)) * total.cost;
      const when = demo.usageRange === 'today'
        ? activeBar.start.toLocaleTimeString('en-US', { hour: 'numeric', minute: '2-digit' })
        : activeBar.start.toLocaleDateString('en-US', { month: 'short', day: 'numeric' });
      return `${when}: ${tokenString(barTokens)} tokens · ${usdString(barCost)}`;
    })()
    : `${range.title} · ${tokenString(total.tokens)} tokens`;

  return (
    <div className="ap-stack">
      {/* 3-provider row: Claude Pro, Codex Plus, Antigravity Ultra */}
      <div className="ap-dashboard-row ap-dashboard-row--three">
        {USAGE_PROVIDERS.map((provider) => {
          const tint = agentTint(provider.id);
          return (
            <div className="ap-card ap-card--tinted ap-dashboard-card" key={provider.id} style={css({ '--card-tint': tint })}>
              <div className="ap-provider-head">
                <CardHeader title={agentName(provider.id)} mark={provider.id}>
                  <span className="ap-plan" style={css({ '--tint': tint })}>{provider.plan}</span>
                </CardHeader>
                <small className="ap-provider-model">{provider.model}</small>
              </div>
              {provider.limits ? (
                provider.limits.map((limit) => {
                  const remaining = Math.max(limit.resets - tick, 0);
                  const pace = Math.min(Math.max(1 - remaining / limit.window, 0), 1);
                  const near = limit.used >= 90;
                  return (
                    <div className="ap-limit" key={limit.label} aria-label={`${limit.label} limit, ${limit.used} percent used`}>
                      <span className="ap-limit__line">
                        <span className="ap-limit__label">{limit.label}</span>
                        <span className="ap-limit__reset"><Sym name="arrow.clockwise" size={7.5} />{countdownString(remaining)}</span>
                        <span className="ap-spacer" />
                        <b className={near ? 'is-warning' : undefined}>{limit.used}%</b>
                      </span>
                      <span className="ap-limit__bar">
                        <i style={{ width: `max(${limit.used}%, 5px)`, background: near ? '#fa5959' : tint }} />
                        <u style={{ left: `calc(${pace * 100}% - .75px)` }} />
                      </span>
                    </div>
                  );
                })
              ) : provider.activity && (
                <>
                  <div className="ap-limit">
                    <span className="ap-limit__line">
                      <span className="ap-limit__label">5h</span>
                      <span className="ap-limit__reset"><Sym name="arrow.clockwise" size={7.5} />{countdownString(Math.max(provider.activity.fiveHourResets - tick, 0))}</span>
                      <span className="ap-spacer" />
                      <b>{tokenString(provider.activity.fiveHourTokens)}</b>
                    </span>
                    <span className="ap-limit__bar">
                      <i style={{ width: `${provider.activity.fiveHourFraction * 100}%`, background: tint }} />
                    </span>
                  </div>
                  <div className="ap-limit">
                    <span className="ap-limit__line">
                      <span className="ap-limit__label">Week</span>
                      <span className="ap-limit__reset">{provider.activity.chatsWeek} chats</span>
                      <span className="ap-spacer" />
                      <b>{tokenString(provider.activity.weekTokens)}</b>
                    </span>
                    <span className="ap-limit__bar">
                      <i style={{ width: `${provider.activity.weekOfMonthFraction * 100}%`, background: tint }} />
                      <u style={{ left: `calc(${(7 / 30) * 100}% - .75px)` }} />
                    </span>
                  </div>
                </>
              )}
            </div>
          );
        })}
      </div>

      <div className="ap-dashboard-row">
        <div className="ap-card ap-dashboard-card ap-spending">
          <CardHeader title="Spending" symbol="dollarsign.circle">
            <ChipPicker label="Spending range" options={RANGES.map((item) => ({ id: item.id, title: item.short }))} value={demo.usageRange} onChange={(val) => { setHoveredBarIdx(null); demo.setUsageRange(val); }} />
          </CardHeader>
          <span className="ap-spend"><b>{usdString(total.cost)}</b><small>API value</small></span>
          <span className="ap-share" aria-hidden="true">
            {PROVIDERS.map((id) => <i key={id} style={{ flexGrow: summary[id].cost, background: agentTint(id) }} />)}
          </span>
          <span className="ap-legend ap-legend--stacked">
            {PROVIDERS.map((id) => (
              <span key={id}>
                <small><i style={{ background: agentTint(id) }} />{agentName(id)}</small>
                <b>{usdString(summary[id].cost)}</b>
              </span>
            ))}
          </span>
          <small className="ap-footnote ap-tertiary">{tokenString(total.tokens)} tokens · 96% from cache</small>
        </div>

        <div className="ap-card ap-dashboard-card ap-sessions">
          <CardHeader title="Sessions" symbol="waveform.path.ecg" />
          {sessions.map((row) => (
            <button
              type="button"
              className={`ap-session${row.live ? ' is-clickable' : ''}`}
              key={row.id}
              onClick={(event) => {
                event.stopPropagation();
                if (row.live) demo.focusAgent(row.agent);
              }}
            >
              <span className="ap-session__mark">
                {row.live ? <AgentOrb id={row.agent} size={20} attention={row.attention} /> : <PixelMark id={row.agent} width={14} />}
              </span>
              <span className="ap-text">
                <b>{row.project ?? agentName(row.agent)}</b>
                {row.live
                  ? <small style={{ color: row.attention ? 'var(--ap-attention)' : agentTint(row.agent), fontWeight: 500 }}>{row.live}</small>
                  : row.model && <small className="ap-tertiary">{row.model}</small>}
              </span>
              <time className={row.attention ? 'is-attention' : undefined}>
                {row.attention ? 'Needs you' : row.live ? (row.model ?? 'Working') : row.ago !== undefined ? agoString(row.ago) : '—'}
              </time>
            </button>
          ))}
        </div>
      </div>

      <div className="ap-card ap-breakdown">
        <div className="ap-card-header">
          <span className="ap-card-header__icon"><Sym name={BREAKDOWNS.find((item) => item.id === breakdown)!.symbol} size={11} /></span>
          <ChipPicker label="Breakdown" options={BREAKDOWNS} value={breakdown} onChange={(val) => { setHoveredBarIdx(null); setBreakdown(val); }} size={10.5} />
          <span className="ap-spacer" />
          <small className={`ap-footnote ap-digits${activeBar ? ' ap-secondary' : ' ap-tertiary'}`}>{headerSummary}</small>
        </div>
        <div className="ap-breakdown__body">
          {breakdown === 'trend' ? (
            <div
              className={`ap-trend${dense ? ' is-dense' : ''}`}
              aria-label={`Usage trend, ${range.title}`}
              onMouseLeave={() => setHoveredBarIdx(null)}
            >
              <div className="ap-trend__bars">
                {summary.trend.map((bar, index) => {
                  const totalBar = bar.claude + bar.codex + bar.antigravity;
                  const isHovered = hoveredBarIdx === index;
                  const isDimmed = hoveredBarIdx !== null && !isHovered;
                  return (
                    <span
                      key={index}
                      className={`${isHovered ? 'is-hovered' : ''}${isDimmed ? ' is-dimmed' : ''}`}
                      onMouseEnter={() => setHoveredBarIdx(index)}
                    >
                      {totalBar === 0 ? <i className="is-empty" /> : (
                        <>
                          {bar.antigravity > 0 && <i style={{ height: `max(2px, ${(bar.antigravity / peak) * 44}px)`, background: agentTint('antigravity') }} />}
                          {bar.codex > 0 && <i style={{ height: `max(2px, ${(bar.codex / peak) * 44}px)`, background: agentTint('codex') }} />}
                          {bar.claude > 0 && <i style={{ height: `max(2px, ${(bar.claude / peak) * 44}px)`, background: agentTint('claude') }} />}
                        </>
                      )}
                    </span>
                  );
                })}
              </div>
              <div className="ap-trend__labels">
                {summary.trend.map((bar, index) => <small key={index}>{index % step === 0 ? label(bar.start) : ''}</small>)}
              </div>
            </div>
          ) : (
            <div className="ap-breakdown__list">
              {USAGE_BREAKDOWNS[breakdown].slice(0, 3).map((row) => (
                <div className="ap-breakdown__row" key={row.name}>
                  <i style={{ background: agentTint(row.agent) }} />
                  <b>{row.name}</b>
                  <span className="ap-spacer" />
                  <span className="ap-breakdown__bar"><i style={{ width: `${(row.cost / USAGE_BREAKDOWNS[breakdown][0].cost) * 100}%`, background: agentTint(row.agent) }} /></span>
                  <small>{tokenString(row.tokens * scale)}</small>
                  <strong>{usdString(row.cost * scale)}</strong>
                </div>
              ))}
              {USAGE_BREAKDOWNS[breakdown].length > 3 && (() => {
                const rest = USAGE_BREAKDOWNS[breakdown].slice(3);
                const tokens = rest.reduce((sum, row) => sum + row.tokens, 0) * scale;
                const cost = rest.reduce((sum, row) => sum + row.cost, 0) * scale;
                return <small className="ap-caption ap-tertiary">+{rest.length} more · {tokenString(tokens)} tokens · {usdString(cost)}</small>;
              })()}
            </div>
          )}
        </div>
      </div>
    </div>
  );
}

/* ── Capture · QuickCaptureWidget (with Apple Intelligence) ── */

function CaptureWidget({ demo }: { demo: Demo }) {
  const [searching, setSearching] = useState(false);
  const [query, setQuery] = useState('');
  const [expandedId, setExpandedId] = useState<number | null>(null);
  const [copiedId, setCopiedId] = useState<number | null>(null);
  const field = useRef<HTMLInputElement>(null);
  const accent = demo.accentHex;
  const canSave = demo.draft.trim().length > 0;
  const items = demo.captures.filter((item) => !query.trim() || item.text.toLowerCase().includes(query.trim().toLowerCase()));

  useEffect(() => {
    if (searching) field.current?.focus();
  }, [searching]);

  const copyItem = (itemId: number, text: string) => {
    navigator.clipboard?.writeText(text).catch(() => undefined);
    setCopiedId(itemId);
    window.setTimeout(() => setCopiedId((cur) => (cur === itemId ? null : cur)), 1150);
  };

  return (
    <div className="ap-list-widget">
      <div className="ap-input-row">
        <label className="ap-field">
          <Sym name={searching ? 'magnifyingglass' : 'square.and.pencil'} size={9} className={searching ? 'ap-tertiary' : 'ap-accent'} />
          {searching ? (
            <input ref={field} value={query} onChange={(event) => setQuery(event.target.value)} placeholder="Search captures" aria-label="Search Quick Captures" onClick={(event) => event.stopPropagation()} />
          ) : (
            <input
              value={demo.draft}
              onChange={(event) => demo.setDraft(event.target.value)}
              onKeyDown={(event) => { if (event.key === 'Enter') demo.saveDraft(); }}
              placeholder="Capture a note or link…"
              aria-label="Quick Capture text"
              onClick={(event) => event.stopPropagation()}
            />
          )}
        </label>
        {searching ? (
          <NotchButton symbol="xmark" size={9} label="Close capture search" tint={SECONDARY} onClick={() => { setSearching(false); setQuery(''); }} />
        ) : (
          <>
            <NotchButton
              symbol="sparkles"
              size={9}
              label="Enhance with Apple Intelligence"
              tint={accent}
              onClick={demo.enhanceDraft}
            />
            <NotchButton symbol="doc.on.clipboard" size={9} label="Paste clipboard" tint={SECONDARY} onClick={demo.pasteIntoDraft} />
            <NotchButton symbol="arrow.up" size={9} label="Save capture" tint={canSave ? accent : 'var(--ap-tertiary)'} disabled={!canSave} onClick={demo.saveDraft} />
          </>
        )}
      </div>

      {demo.draftEnhancement && (
        <div className="ap-ai-preview">
          <Sym name="sparkles" size={8.5} className="ap-accent" />
          <b>{demo.draftEnhancement.title}</b>
          <span className="ap-ai-tags">{demo.draftEnhancement.tags.map((tag) => `#${tag}`).join(' ')}</span>
          <span className="ap-ai-pill">
            <Sym name="checklist" size={8} />
            {demo.draftEnhancement.actionItems.length}
          </span>
        </div>
      )}

      {demo.captures.length === 0 ? (
        <EmptyState symbol="square.and.pencil" title="Capture something" subtitle="Type a note or paste selected text, then press Return." />
      ) : items.length === 0 ? (
        <EmptyState symbol="magnifyingglass" title="No matches" subtitle="Try a different search." />
      ) : (
        <>
          <ListHeader title={`${items.length} capture${items.length === 1 ? '' : 's'}`}>
            {!searching && <TextButton onClick={() => setSearching(true)}>Search</TextButton>}
            <TextButton onClick={() => demo.setCaptures([])}>Clear</TextButton>
          </ListHeader>
          <div className="ap-scroll">
            {items.map((item) => {
              const tags = item.enhancement?.tags ?? [];
              const actionItems = item.enhancement?.actionItems ?? [];
              const isExpanded = expandedId === item.id && actionItems.length > 0;
              const isCopied = copiedId === item.id;
              return (
                <div className="ap-row ap-capture-row" key={item.id}>
                  <div className="ap-capture-row__top">
                    <button
                      type="button"
                      className="ap-item__main"
                      onClick={(event) => { event.stopPropagation(); copyItem(item.id, item.text); }}
                    >
                      <span className="ap-thumb"><Sym name={isLink(item.text) ? 'link' : 'note.text'} size={10.5} /></span>
                      <span className="ap-text">
                        <b>{item.enhancement?.title ?? item.text}</b>
                        <small className="ap-capture-detail">
                          <span>{captureDetail(item, demo.loadedAt) || '\u00a0'}</span>
                          {tags.length > 0 && <em className="ap-capture-tags">{tags.map((t) => `#${t}`).join(' ')}</em>}
                        </small>
                      </span>
                      {isCopied && (
                        <span className="ap-copied-pill">
                          <Sym name="checkmark" size={8} />Copied
                        </span>
                      )}
                    </button>

                    {actionItems.length > 0 && (
                      <button
                        type="button"
                        className={`ap-action-count${isExpanded ? ' is-open' : ''}`}
                        title={isExpanded ? 'Hide action items' : 'Show action items'}
                        onClick={(event) => { event.stopPropagation(); setExpandedId(isExpanded ? null : item.id); }}
                      >
                        <Sym name="checklist" size={8} />
                        <span>{actionItems.length}</span>
                      </button>
                    )}

                    <NotchButton
                      symbol={item.pinned ? 'pin.fill' : 'pin'}
                      size={8.5}
                      label={item.pinned ? 'Unpin capture' : 'Pin capture'}
                      tint={item.pinned ? accent : 'var(--ap-tertiary)'}
                      onClick={() => demo.setCaptures((current) => current.map((capture) => (capture.id === item.id ? { ...capture, pinned: !capture.pinned } : capture)))}
                    />
                    <NotchButton symbol="xmark" size={8} label="Remove capture" tint="var(--ap-tertiary)" onClick={() => demo.setCaptures((current) => current.filter((capture) => capture.id !== item.id))} />
                  </div>

                  {isExpanded && (
                    <div className="ap-action-items">
                      {actionItems.map((action, idx) => (
                        <button
                          key={idx}
                          type="button"
                          onClick={(event) => { event.stopPropagation(); demo.showToast('Copied action item'); }}
                        >
                          <Sym name="circle" size={7.5} className="ap-accent" />
                          <span>{action}</span>
                        </button>
                      ))}
                    </div>
                  )}
                </div>
              );
            })}
          </div>
        </>
      )}
    </div>
  );
}

/* ── Shortcuts · CustomShortcutsWidget ───────────────────── */

function ShortcutsWidget({ demo }: { demo: Demo }) {
  return (
    <div className="ap-shortcuts">
      <div className="ap-shortcut-grid">
        {CUSTOM_ACTIONS.map((action) => (
          <button
            key={action.id}
            type="button"
            className="ap-shortcut"
            title={`${action.title} · ${actionSubtitle(action)}`}
            onClick={(event) => {
              event.stopPropagation();
              demo.perform(action);
            }}
          >
            {action.kind === 'app' ? (
              <Image className="ap-shortcut__app" src={action.icon} alt="" width={52} height={52} />
            ) : (
              <span className="ap-shortcut__icon"><Sym name={actionSymbol(action)} size={12} /></span>
            )}
            <span className="ap-text">
              <b>{action.title}</b>
              <small>{actionSubtitle(action)}</small>
            </span>
          </button>
        ))}
      </div>
    </div>
  );
}

/* ── Music · MusicWidget (blurred art + scrubber + AudioOutputStrip) ── */

function MusicWidget({ demo }: { demo: Demo }) {
  const [showRemaining, setShowRemaining] = useState(false);
  const { track, music } = demo;
  const mediaTint = track.ambientHex;
  const remaining = Math.max(track.duration - music.position, 0);

  return (
    <div className="ap-stack">
      <div className="ap-card ap-media-card ap-player" style={css({ '--media-tint': mediaTint })}>
        <span className="ap-media-card__blur" aria-hidden="true">
          <Image src={track.artwork} alt="" fill sizes="540px" />
        </span>

        <div className="ap-player__head">
          <Artwork
            src={track.artwork}
            width={track.isBrowser ? 94 : 58}
            height={58}
            radius={9}
            playing={music.playing}
            tint={mediaTint}
          />
          <span className="ap-text">
            <b>{track.title}</b>
            <span className="ap-player__subtitle">
              <small>{track.artist} — {track.album}</small>
              <em style={css({ '--tint': mediaTint })}>{track.source}</em>
            </span>
          </span>
        </div>

        <div className="ap-player__progress">
          <InteractiveSlider
            value={music.position / track.duration}
            tint={mediaTint}
            label="Playback position"
            onChange={demo.seekMusic}
          />
          <span className="ap-player__times">
            <small>{clockString(music.position)}</small>
            <button
              type="button"
              className="ap-time-toggle"
              title={showRemaining ? 'Show total duration' : 'Show time remaining'}
              onClick={(event) => { event.stopPropagation(); setShowRemaining((v) => !v); }}
            >
              {showRemaining ? `-${clockString(remaining)}` : clockString(track.duration)}
            </button>
          </span>
        </div>

        <div className="ap-player__controls">
          <NotchButton symbol="backward.fill" size={11} label="Previous" onClick={demo.previousTrack} />
          <NotchButton symbol={music.playing ? 'pause.fill' : 'play.fill'} size={12} prominent tint={mediaTint} label={music.playing ? 'Pause' : 'Play'} onClick={demo.playPause} />
          <NotchButton symbol="forward.fill" size={11} label="Next" onClick={demo.nextTrack} />
          <span className="ap-spacer" />
          <AudioBars playing={music.playing} tint={mediaTint} />
        </div>
      </div>

      <div className="ap-card ap-card--compact">
        <AudioOutputStrip demo={demo} />
      </div>
    </div>
  );
}

/* ── System · SystemWidget (Sparklines + Quick Toggles + Hardware Sliders + Batteries) ── */

function SystemWidget({ demo }: { demo: Demo }) {
  const accent = demo.accentHex;
  const load = (value: number) => (value < 0.6 ? accent : value < 0.85 ? '#fcb840' : '#fa5959');
  const batteryTint = (level: number, charging: boolean) =>
    (charging ? HUD_TINTS.charging : level < 0.15 ? '#fa5959' : level < 0.3 ? '#fcb840' : accent);
  const rate = (value: number) => `${byteString(value)}/s`;

  const btBatteries = demo.bluetoothDevices
    .filter((d) => d.connected && d.battery !== undefined)
    .map((d) => ({ name: d.name, level: (d.battery ?? 80) / 100, charging: false, symbol: d.symbol }));

  const devices = [
    { name: 'This Mac', level: demo.batteryLevel, charging: demo.isCharging, symbol: 'laptopcomputer' },
    ...btBatteries,
  ].slice(0, 4);

  return (
    <div className="ap-stack">
      <div className="ap-gauges">
        <div className="ap-card ap-gauge">
          <span className="ap-gauge__ring">
            <Ring value={demo.currentCpu} tint={load(demo.currentCpu)} line={3.5} size={38} />
            <b>{Math.floor(demo.currentCpu * 100)}%</b>
          </span>
          <small>CPU</small>
          <Sparkline values={demo.cpuHistory} tint={load(demo.currentCpu)} maxValue={null} dynamicFloor={0.55} />
        </div>

        <div className="ap-card ap-gauge">
          <span className="ap-gauge__ring">
            <Ring value={demo.currentMemory} tint={load(demo.currentMemory)} line={3.5} size={38} />
            <b>{Math.floor(demo.currentMemory * 100)}%</b>
          </span>
          <small>Memory</small>
          <Sparkline values={demo.memoryHistory} tint={load(demo.currentMemory)} maxValue={null} dynamicFloor={0.55} />
        </div>

        <button
          type="button"
          className={`ap-card ap-gauge ap-gauge--btn${demo.isCharging ? ' ap-card--tinted' : ''}`}
          style={demo.isCharging ? css({ '--card-tint': HUD_TINTS.charging }) : undefined}
          title="Click to simulate plugging/unplugging charger"
          onClick={(event) => { event.stopPropagation(); demo.toggleCharging(); }}
        >
          <span className="ap-gauge__ring" style={{ color: batteryTint(demo.batteryLevel, demo.isCharging) }}>
            <Ring value={demo.batteryLevel} tint={batteryTint(demo.batteryLevel, demo.isCharging)} line={3.5} size={38} />
            <Sym name={demo.isCharging ? 'bolt.fill' : 'battery.100percent'} size={11} />
          </span>
          <small>{Math.round(demo.batteryLevel * 100)}%</small>
          <em className="ap-gauge__foot" style={demo.isCharging ? { color: HUD_TINTS.charging } : undefined}>
            {demo.isCharging ? 'Charging' : 'On battery'}
          </em>
        </button>

        <div className="ap-card ap-network">
          <span><Sym name="arrow.down" size={8} className="ap-accent" />{rate(demo.currentDown)}</span>
          <span><Sym name="arrow.up" size={8} className="ap-secondary" />{rate(demo.currentUp)}</span>
          <small>Network</small>
          <Sparkline values={demo.downloadHistory} tint={accent} maxValue={null} dynamicFloor={64 * 1024} />
        </div>
      </div>

      {/* Control-Center Quick Toggles Row (Bluetooth drawer + DND + Keep Awake) */}
      <SystemQuickTogglesRow demo={demo} />

      {/* Hardware Sliders Card (Audio Output + Mic Input + Display Brightness) */}
      <div className="ap-card ap-hw-card">
        <AudioOutputStrip demo={demo} pickerFixed />
        <i className="ap-hairline" aria-hidden="true" />
        <AudioInputStrip demo={demo} pickerFixed />
        <i className="ap-hairline" aria-hidden="true" />
        <BrightnessStrip demo={demo} />
      </div>

      {/* Device batteries with per-device progress bars */}
      <div className="ap-card ap-devices">
        <div className="ap-devices__head">
          <Sym name="battery.100percent" size={9} className="ap-accent" />
          <b>Device batteries</b>
          <span className="ap-spacer" />
          <small>{devices.length} device{devices.length === 1 ? '' : 's'}</small>
        </div>
        <div className="ap-devices__cells">
          {devices.map((device) => {
            const tint = batteryTint(device.level, device.charging);
            return (
              <span className="ap-device" key={device.name} title={`${device.name}: ${Math.round(device.level * 100)}%${device.charging ? ' · Charging' : ''}`}>
                <span className="ap-device__top">
                  <i style={css({ '--tint': tint })}><Sym name={device.charging ? 'bolt.fill' : device.symbol} size={9} /></i>
                  <span className="ap-text">
                    <b>{device.name}</b>
                    <small style={{ color: tint }}>{Math.round(device.level * 100)}%</small>
                  </span>
                </span>
                <Meter value={device.level} tint={tint} height={2.5} />
              </span>
            );
          })}
        </div>
      </div>
    </div>
  );
}

/* ── Buddy · BuddyWidget ─────────────────────────────────── */

const WATER = '#5cb8ff';
const MOVEMENT = '#5cd180';

function buddyMessage(demo: Demo) {
  const { buddy } = demo;
  if (demo.buddyNeedsBreak) return 'Let’s stretch and look away for a few minutes.';
  if (buddy.glasses < BUDDY_GOALS.water && buddy.lastWaterAgo >= 90) return 'I could use a sip of water.';
  if (buddy.glasses >= BUDDY_GOALS.water && buddy.breaks >= BUDDY_GOALS.breaks) return 'Every goal met today. Lovely work.';
  switch (buddyMood(demo.buddyEnergy)) {
    case 'thriving': return 'Feeling fresh — keep going!';
    case 'content': return 'A break is coming up soon.';
    default: return 'Getting tired — a short break would help.';
  }
}

function BuddyWidget({ demo }: { demo: Demo }) {
  const { buddy } = demo;
  const energy = demo.buddyEnergy;
  const mood = buddyMood(energy);
  const energyTint = { thriving: MOVEMENT, content: '#b8d65c', droopy: 'var(--ap-attention)', wilting: '#fa7359' }[mood];
  const thirsty = buddy.glasses < BUDDY_GOALS.water && buddy.lastWaterAgo >= 90;
  const today = buddy.glasses >= BUDDY_GOALS.water && buddy.breaks >= BUDDY_GOALS.breaks;
  const streak = 4 + (today ? 1 : 0);
  const best = Math.max(streak, 4);
  const next = BUDDY_BADGES.find((badge) => best < badge.days);
  const remaining = next ? next.days - streak : 0;

  return (
    <div className="ap-stack">
      <div className="ap-buddy">
        <div className="ap-card ap-buddy__mascot">
          <BuddyMascot energy={energy} thirsty={thirsty} waterTick={buddy.waterTick} interactive size={84} />
          <b>{BUDDY_MOOD_TITLES[mood]}</b>
          <small>{buddyMessage(demo)}</small>
          <span className="ap-buddy__energy" style={css({ '--tint': energyTint })} aria-label={`Energy ${Math.round(energy * 100)} percent`}>
            <Sym name="bolt.heart.fill" size={8} />
            <Meter value={energy} tint={energyTint} height={3} />
            <em>{Math.round(energy * 100)}%</em>
          </span>
          {demo.buddyNeedsBreak && <TextButton onClick={demo.snoozeBuddy}>Remind me later</TextButton>}
        </div>
        <div className="ap-buddy__goals">
          <GoalCard title="Water" symbol="drop.fill" tint={WATER} count={buddy.glasses} goal={BUDDY_GOALS.water}
            detail={buddy.lastWaterAgo < 1 ? 'Last glass just now' : `Last glass ${buddyDuration(buddy.lastWaterAgo)} ago`}>
            <NotchButton symbol="minus" size={8} label="Remove a glass of water" tint={SECONDARY} disabled={buddy.glasses === 0} onClick={demo.removeWater} />
            <button type="button" className="ap-pill is-prominent" style={css({ '--tint': WATER })} onClick={(event) => { event.stopPropagation(); demo.logWater(); }} aria-label="Log a glass of water">
              <Sym name="plus" size={10} />Glass
            </button>
          </GoalCard>
          <GoalCard title="Breaks" symbol="figure.walk" tint={MOVEMENT} count={buddy.breaks} goal={BUDDY_GOALS.breaks}
            detail={buddy.stretch < 1 ? 'Just started' : `At your Mac for ${buddyDuration(buddy.stretch)}`}>
            <button type="button" className={`ap-pill${demo.buddyNeedsBreak ? ' is-prominent' : ''}`} style={css({ '--tint': MOVEMENT })} onClick={(event) => { event.stopPropagation(); demo.takeBreak(); }} title="Log a break taken at your desk">
              Stretched
            </button>
          </GoalCard>
        </div>
      </div>
      <div className="ap-card ap-card--compact ap-buddy__streak">
        <Sym name="flame.fill" size={11} className="ap-buddy__flame" />
        <span className="ap-text">
          <b>{streak}-day streak</b>
          <small>{next ? `Meet both goals ${remaining === 1 ? '1 more day' : `${remaining} more days`} for ${next.title}` : 'Every badge earned'}</small>
        </span>
        <span className="ap-spacer" />
        <span className="ap-buddy__badges">
          {BUDDY_BADGES.map((badge) => {
            const earned = best >= badge.days;
            return (
              <i key={badge.days} className={earned ? 'is-earned' : undefined} title={earned ? `${badge.title} — a ${badge.days}-day streak` : `${badge.title}: reach a ${badge.days}-day streak`}>
                <Sym name={earned ? badge.symbol : 'lock.fill'} size={earned ? 9 : 7} />
              </i>
            );
          })}
        </span>
      </div>
    </div>
  );
}

function GoalCard({ title, symbol, tint, count, goal, detail, children }: {
  title: string; symbol: string; tint: string; count: number; goal: number; detail: string; children: ReactNode;
}) {
  const met = count >= goal;
  return (
    <div className="ap-card ap-goal" style={css({ '--tint': tint })} aria-label={`${title}: ${count} of ${goal}`}>
      <div className="ap-goal__head">
        <Sym name={symbol} size={10} className="ap-goal__icon" />
        <b>{title}</b>
        <span className="ap-goal__count"><b className={met ? 'is-met' : undefined}>{count}</b><small>/{goal}</small></span>
        {met && <Sym name="checkmark.circle.fill" size={10} className="ap-goal__icon" />}
        <span className="ap-spacer" />
        {children}
      </div>
      <span className="ap-goal__pips" aria-hidden="true">
        {Array.from({ length: goal }, (_, index) => <i key={index} className={index < count ? 'is-filled' : undefined} />)}
      </span>
      <small>{detail}</small>
    </div>
  );
}

/* ── Live · LiveActivityWidget ───────────────────────────── */

function LiveWidget({ demo }: { demo: Demo }) {
  if (!demo.build) {
    return <EmptyState symbol="waveform.path.ecg" title="No live activities" subtitle="Start one from a script, Shortcut, or terminal." />;
  }
  return (
    <div className="ap-scroll">
      <div className="ap-row">
        <LiveRow title="Building release" subtitle="Running swift test" progress={demo.build.progress} accent={demo.accentHex} />
      </div>
    </div>
  );
}

/* ── Files · FileActivityWidget ──────────────────────────── */

function FilesWidget({ demo }: { demo: Demo }) {
  if (demo.files.length === 0) {
    return <EmptyState symbol="arrow.down.circle" title="No recent transfers" subtitle="Downloads appear here as they arrive." />;
  }
  const finished = demo.files.some((file) => file.complete);
  return (
    <div className="ap-list-widget">
      <ListHeader title={`${demo.files.length} transfer${demo.files.length === 1 ? '' : 's'}`}>
        {finished && <TextButton onClick={() => demo.setFiles((current) => current.filter((file) => !file.complete))}>Clear finished</TextButton>}
      </ListHeader>
      <div className="ap-scroll">
        {demo.files.map((file) => (
          <div className="ap-row ap-file" key={file.id}>
            <Image src={`/file-icons/${file.icon}.png`} alt="" width={48} height={48} />
            <span className="ap-text">
              <b>{file.name}</b>
              {file.complete
                ? <small className="ap-tertiary">{byteString(file.bytes)}</small>
                : <small className="ap-secondary ap-digits">{byteString(file.bytes)}{file.rate > 1024 ? ` · ${byteString(file.rate)}/s` : ''}</small>}
            </span>
            {file.complete
              ? <NotchButton symbol="magnifyingglass" size={10} label={`Reveal ${file.name} in Finder`} tint={SECONDARY} onClick={() => demo.showToast(`Revealed ${file.name} in Finder`)} />
              : <span className="ap-spinner" aria-label="Downloading" />}
          </div>
        ))}
      </div>
    </div>
  );
}

/* ── Activity · ActivityWidget ───────────────────────────── */

function eventTime(event: NotchEvent, loadedAt: Date | null) {
  if (!loadedAt) return '';
  const at = 'ago' in event.at ? loadedAt.getTime() - event.at.ago * 1000 : loadedAt.getTime() + event.at.tick * 1000;
  return timeOfDay(new Date(at));
}

export function EventIcon({ event, size }: { event: NotchEvent; size: number }) {
  if (event.agent) return <PixelMark id={event.agent} width={size * 1.15} />;
  const kind = EVENT_KINDS[event.kind];
  return <span style={{ color: kind.tint, display: 'inline-flex' }}><Sym name={kind.symbol} size={size} /></span>;
}

function ActivityWidget({ demo }: { demo: Demo }) {
  if (demo.events.length === 0) {
    return <EmptyState symbol="bell.slash" title="Nothing yet" subtitle="Track changes, downloads and power events land here." />;
  }
  return (
    <div className="ap-list-widget">
      <ListHeader title="Recent">
        <TextButton onClick={() => demo.setEvents([])}>Clear</TextButton>
      </ListHeader>
      <div className="ap-scroll">
        {demo.events.map((event) => (
          <div className="ap-row ap-event" key={event.id}>
            <span className="ap-event__icon"><EventIcon event={event} size={11} /></span>
            <span className="ap-text">
              <b>{event.title}</b>
              {event.subtitle && <small className="ap-tertiary">{event.subtitle}</small>}
            </span>
            <time>{eventTime(event, demo.loadedAt)}</time>
          </div>
        ))}
      </div>
    </div>
  );
}

/* ── Clipboard · ClipboardWidget (Pin filter + Clean URL + ⌘1–9) ── */

function ClipboardWidget({ demo }: { demo: Demo }) {
  const [query, setQuery] = useState('');
  const [pinnedOnly, setPinnedOnly] = useState(false);
  const [feedbackRow, setFeedbackRow] = useState<{ id: number; label: string } | null>(null);
  const accent = demo.accentHex;
  const hasPinned = demo.clipboard.some((item) => item.pinned);
  const items = demo.clipboard.filter((item) =>
    (!pinnedOnly || item.pinned) && (!query.trim() || item.text.toLowerCase().includes(query.trim().toLowerCase())),
  );

  const flash = (itemId: number, label: string, text?: string) => {
    if (text) navigator.clipboard?.writeText(text).catch(() => undefined);
    setFeedbackRow({ id: itemId, label });
    window.setTimeout(() => setFeedbackRow((cur) => (cur?.id === itemId ? null : cur)), 1150);
  };

  return (
    <div className="ap-list-widget ap-list-widget--loose">
      <div className="ap-input-row">
        <label className="ap-field ap-field--short">
          <Sym name="magnifyingglass" size={9} className="ap-tertiary" />
          <input value={query} onChange={(event) => setQuery(event.target.value)} placeholder="Search clipboard" aria-label="Search clipboard history" onClick={(event) => event.stopPropagation()} />
        </label>
        <NotchButton
          symbol={pinnedOnly ? 'pin.fill' : 'pin'}
          size={8.5}
          label={pinnedOnly ? 'Show all items' : 'Filter pinned items'}
          tint={pinnedOnly ? accent : SECONDARY}
          disabled={!pinnedOnly && !hasPinned}
          onClick={() => setPinnedOnly((v) => !v)}
        />
        <NotchButton
          symbol={demo.clipboardPaused ? 'play.fill' : 'pause.fill'}
          size={9}
          label={demo.clipboardPaused ? 'Resume capture' : 'Pause capture'}
          tint={demo.clipboardPaused ? accent : SECONDARY}
          onClick={() => demo.setClipboardPaused(!demo.clipboardPaused)}
        />
        <NotchButton symbol="trash" size={9} label="Clear history" tint={SECONDARY} disabled={demo.clipboard.length === 0} onClick={() => demo.setClipboard([])} />
      </div>
      {demo.clipboard.length === 0 ? (
        <EmptyState
          symbol={demo.clipboardPaused ? 'pause.fill' : 'doc.on.clipboard'}
          title={demo.clipboardPaused ? 'Capture paused' : 'Clipboard is empty'}
          subtitle={demo.clipboardPaused ? 'Resume when you want to capture again.' : 'Copy text, links or images to keep them here.'}
        />
      ) : items.length === 0 ? (
        <EmptyState
          symbol={pinnedOnly && !query ? 'pin' : 'magnifyingglass'}
          title={pinnedOnly && !query ? 'No pinned items' : 'No matches'}
          subtitle={pinnedOnly && !query ? 'Pin items you reuse often to filter them here.' : 'Try a different search.'}
        />
      ) : (
        <div className="ap-scroll">
          {items.map((item, index) => {
            const cleanable = item.kind === 'link' && cleanTrackingUrl(item.text) !== null;
            const badge = feedbackRow?.id === item.id ? feedbackRow.label : null;
            return (
              <div className="ap-row ap-item" key={item.id}>
                <button
                  type="button"
                  className="ap-item__main"
                  onClick={(event) => { event.stopPropagation(); flash(item.id, 'Copied', item.text); }}
                >
                  {item.kind === 'image'
                    ? <span className="ap-thumb ap-thumb--image"><Image src="/og.jpg" alt="" width={50} height={50} /></span>
                    : <span className="ap-thumb"><Sym name={clipboardSymbol(item.kind)} size={11} /></span>}
                  <span className="ap-text">
                    <b>{item.kind === 'image' ? 'Image' : item.text}</b>
                    <small>{clipboardDetail(item)}</small>
                  </span>
                  {badge ? (
                    <span className="ap-copied-pill"><Sym name="checkmark" size={8} />{badge}</span>
                  ) : index < 9 && (
                    <kbd className="ap-shortcut-kbd">⌘{index + 1}</kbd>
                  )}
                </button>
                {cleanable && (
                  <NotchButton
                    symbol="sparkles"
                    size={8.5}
                    label="Copy clean URL without tracking parameters"
                    tint={accent}
                    onClick={() => {
                      demo.cleanClipboardItem(item.id);
                      flash(item.id, 'Cleaned');
                    }}
                  />
                )}
                <NotchButton
                  symbol={item.pinned ? 'pin.fill' : 'pin'}
                  size={8.5}
                  label={item.pinned ? 'Unpin item' : 'Pin item'}
                  tint={item.pinned ? accent : 'var(--ap-tertiary)'}
                  onClick={() => demo.setClipboard((current) => current.map((entry) => (entry.id === item.id ? { ...entry, pinned: !entry.pinned } : entry)))}
                />
                <NotchButton symbol="xmark" size={8} label="Remove item" tint="var(--ap-tertiary)" onClick={() => demo.setClipboard((current) => current.filter((entry) => entry.id !== item.id))} />
              </div>
            );
          })}
        </div>
      )}
    </div>
  );
}

/* ── Shelf · ShelfWidget (AirDrop + Share + Quick Look + Files/Links/Text) ── */

function ShelfWidget({ demo }: { demo: Demo }) {
  const [copiedId, setCopiedId] = useState<number | null>(null);

  if (demo.quickLookItem) {
    const item: ShelfItem = demo.quickLookItem;
    return (
      <div className="ap-card ap-quicklook">
        <div className="ap-quicklook__head">
          <Sym name="eye.fill" size={10} className="ap-accent" />
          <b>Quick Look · {item.name}</b>
          <span className="ap-spacer" />
          <TextButton onClick={() => demo.setQuickLookItem(null)}>Close</TextButton>
        </div>
        <div className="ap-quicklook__body">
          {item.icon === 'png' ? (
            <div className="ap-quicklook__img">
              <Image src="/og.jpg" alt={item.name} width={220} height={116} />
            </div>
          ) : (
            <p className="ap-quicklook__text">
              {item.previewText ?? item.url ?? `${item.name} · ${item.sizeLabel ?? 'Ready to drag or AirDrop'}`}
            </p>
          )}
          <div className="ap-quicklook__actions">
            <button type="button" className="ap-pill is-prominent" style={css({ '--tint': demo.accentHex })} onClick={(event) => { event.stopPropagation(); demo.showToast(`AirDrop ready for ${item.name}`); }}>
              AirDrop
            </button>
            <button type="button" className="ap-pill" onClick={(event) => { event.stopPropagation(); demo.showToast(`Copied path for ${item.name}`); }}>
              Copy Path
            </button>
          </div>
        </div>
      </div>
    );
  }

  if (demo.shelf.length === 0) {
    return <EmptyState symbol="tray" title="Shelf is empty" subtitle="Drag files, links, or text onto the notch to park them here." />;
  }

  return (
    <div className="ap-list-widget ap-list-widget--loose">
      <ListHeader title={`${demo.shelf.length} item${demo.shelf.length === 1 ? '' : 's'}`}>
        <TextButton accent onClick={() => demo.showToast(`AirDrop sheet opened (${demo.shelf.length} items)`)}>AirDrop</TextButton>
        <TextButton onClick={() => demo.showToast(`Share sheet opened (${demo.shelf.length} items)`)}>Share</TextButton>
        <TextButton onClick={() => demo.setShelf([])}>Clear</TextButton>
      </ListHeader>
      <div className="ap-shelf">
        {demo.shelf.map((item) => {
          const isCopied = copiedId === item.id;
          return (
            <div
              className="ap-shelf__tile"
              key={item.id}
              title={`${item.name}${item.sizeLabel ? ` · ${item.sizeLabel}` : ''} — click Quick Look or double-click to copy`}
              onDoubleClick={(event) => {
                event.stopPropagation();
                setCopiedId(item.id);
                window.setTimeout(() => setCopiedId((cur) => (cur === item.id ? null : cur)), 1000);
              }}
            >
              {item.kind === 'link' ? (
                <span className="ap-shelf__kind-icon is-link"><Sym name="link" size={14} /></span>
              ) : item.kind === 'text' ? (
                <span className="ap-shelf__kind-icon"><Sym name="text.quote" size={13} /></span>
              ) : (
                <Image src={`/file-icons/${item.icon}.png`} alt="" width={68} height={68} />
              )}
              <small className={isCopied ? 'is-copied' : undefined}>{isCopied ? 'Copied' : item.name}</small>

              <NotchButton
                symbol={item.kind === 'link' ? 'safari.fill' : 'eye.fill'}
                size={8}
                label={`Quick Look ${item.name}`}
                tint={demo.accentHex}
                className="ap-shelf__ql"
                onClick={() => demo.setQuickLookItem(item)}
              />
              <NotchButton
                symbol="xmark.circle.fill"
                size={9}
                label={`Remove ${item.name} from shelf`}
                tint="var(--ap-tertiary)"
                className="ap-shelf__remove"
                onClick={() => demo.setShelf((current) => current.filter((entry) => entry.id !== item.id))}
              />
            </div>
          );
        })}
      </div>
    </div>
  );
}

/* ── Command palette · CommandPaletteView ────────────────── */

function Palette({ demo }: { demo: Demo }) {
  const input = useRef<HTMLInputElement>(null);
  const [focused, setFocused] = useState(false);
  useEffect(() => {
    input.current?.focus({ preventScroll: true });
  }, []);

  return (
    <div className="ap-palette" role="dialog" aria-label="Command Palette">
      <div className={`ap-palette__field${focused ? ' is-focused' : ''}`}>
        <Sym name="magnifyingglass" size={13} className="ap-accent" />
        <input
          ref={input}
          value={demo.query}
          onChange={(event) => demo.setQuery(event.target.value)}
          onFocus={() => setFocused(true)}
          onBlur={() => setFocused(false)}
          onClick={(event) => event.stopPropagation()}
          onKeyDown={(event) => {
            if (event.key === 'ArrowDown') { event.preventDefault(); demo.moveSelection(1); }
            else if (event.key === 'ArrowUp') { event.preventDefault(); demo.moveSelection(-1); }
            else if (event.key === 'Enter') { const command = demo.results[demo.selected]; if (command) demo.runCommand(command); }
            else if (event.key === 'Escape') { event.stopPropagation(); demo.closePalette(); }
          }}
          placeholder="Search commands, hardware, captures, files…"
          aria-label="Search commands, captures, files"
        />
        {demo.query ? (
          <button type="button" className="ap-palette__clear" aria-label="Clear search" onClick={(event) => { event.stopPropagation(); demo.setQuery(''); input.current?.focus(); }}>
            <Sym name="xmark.circle.fill" size={11} />
          </button>
        ) : (
          <kbd>{PALETTE_SHORTCUT}</kbd>
        )}
      </div>

      {demo.results.length === 0 ? (
        <div className="ap-palette__empty">
          <Sym name="sparkle.magnifyingglass" size={17} />
          <b>No matching command</b>
          <small>Try camera mirror, liquid glass, keep awake, or a widget</small>
        </div>
      ) : (
        <div className="ap-palette__results" role="listbox" aria-label="Commands">
          {demo.results.map((command, index) => (
            <button
              key={command.id}
              type="button"
              role="option"
              aria-selected={index === demo.selected}
              className={`ap-command${index === demo.selected ? ' is-selected' : ''}`}
              onMouseEnter={() => demo.setSelected(index)}
              onClick={(event) => { event.stopPropagation(); demo.runCommand(command); }}
            >
              <span className="ap-command__icon"><Sym name={command.symbol} size={11} /></span>
              <span className="ap-text">
                <b>{command.title}</b>
                <small>{command.subtitle}</small>
              </span>
              <em>{command.category}</em>
              {index === demo.selected && <Sym name="return" size={8} className="ap-tertiary" />}
            </button>
          ))}
        </div>
      )}

      <div className="ap-palette__footer">
        <span><Sym name="arrow.up.arrow.down" size={9.5} />Navigate</span>
        <span><Sym name="return" size={9.5} />Run</span>
        <span className="ap-spacer" />
        <button type="button" onClick={(event) => { event.stopPropagation(); demo.closePalette(); }}>Close</button>
      </div>
    </div>
  );
}
