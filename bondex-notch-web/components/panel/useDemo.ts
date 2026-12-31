'use client';

import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import {
  type AccentId, type AgentId, type BluetoothAccessory, type Command, type CustomAction,
  type LivePeekSource, type NotchSilhouette, type PanelStyle, type PrivacyActivityState,
  type ProfileId, type SystemHUDPresentation, type TabId, type ThemeStyleId, type UsageRange,
  AUDIO_INPUT_DEVICES, AUDIO_OUTPUT_DEVICES, BUDDY_GOALS, BUDDY_WATER_CREDIT, CAMERAS,
  CUSTOM_ACTIONS, INITIAL_BLUETOOTH_DEVICES, PANEL_STYLES, PROFILES, SETTINGS_PAGES,
  TAB_ORDER, TABS, THEME_STYLES, accentHex, actionSubtitle, actionSymbol, agentMeta, agentName,
  buddyEnergy, clockString, searchCommands, themeStyleMeta,
} from './model';

/* Full client-side state machine mirroring NotchViewModel + AppEnvironment
   in the native macOS Swift app. Every control, slider, toggle, HUD, switcher,
   profile, and widget interaction behaves identically to the real app. */

export type EventKind = 'music' | 'download' | 'system' | 'shelf' | 'agent' | 'live' | 'app';

export const EVENT_KINDS: Record<EventKind, { symbol: string; tint: string; banner: boolean }> = {
  music: { symbol: 'music.note', tint: '#fa5473', banner: false },
  download: { symbol: 'arrow.down.circle.fill', tint: '#4a9efa', banner: true },
  system: { symbol: 'cpu', tint: '#fcb840', banner: true },
  shelf: { symbol: 'tray.full.fill', tint: '#52cc8c', banner: true },
  agent: { symbol: 'sparkle', tint: '#d9784a', banner: false },
  live: { symbol: 'waveform.path.ecg', tint: '#9e7afa', banner: true },
  app: { symbol: 'bell.fill', tint: '#bfbfbf', banner: true },
};

export interface NotchEvent {
  id: number;
  kind: EventKind;
  title: string;
  subtitle?: string;
  at: { ago: number } | { tick: number };
  agent?: AgentId;
}

export interface WorkingAgent {
  id: AgentId;
  since: number;
  attention: boolean;
}

export type FileIcon = 'png' | 'xip' | 'dmg' | 'zip' | 'txt' | 'mov';

export interface CaptureEnhancement {
  title: string;
  tags: string[];
  actionItems: string[];
}

export interface CaptureItem {
  id: number;
  text: string;
  ago: number;
  pinned: boolean;
  enhancement?: CaptureEnhancement;
}

export interface ClipboardItem {
  id: number;
  kind: 'text' | 'link' | 'image';
  text: string;
  bytes?: number;
  pinned: boolean;
}

export interface ShelfItem {
  id: number;
  kind: 'file' | 'link' | 'text';
  name: string;
  icon: FileIcon;
  url?: string;
  sizeLabel?: string;
  previewText?: string;
}

export interface TrackItem {
  title: string;
  artist: string;
  album: string;
  source: string;
  duration: number;
  artwork: string;
  ambientHex: string;
  isBrowser?: boolean;
}

export interface DemoSeed {
  agents: AgentId[];
  build: boolean;
  meeting: boolean;
  initialTab?: TabId;
  initialTheme?: ThemeStyleId;
  initialStyle?: PanelStyle;
  initialSilhouette?: NotchSilhouette;
  initialAccent?: AccentId;
  initialPlaying?: boolean;
  initialFocus?: boolean;
  initialDnd?: boolean;
  initialKeepAwake?: boolean;
  initialCameraMirror?: boolean;
  initialLocked?: boolean;
  initialPanelWidth?: number;
  initialCornerRadius?: number;
}

export const TRACKS: TrackItem[] = [
  {
    title: 'Blinding Lights',
    artist: 'The Weeknd',
    album: 'After Hours',
    source: 'Spotify',
    duration: 200,
    artwork: '/album-art/after-hours.jpg',
    ambientHex: '#e64952',
    isBrowser: false,
  },
  {
    title: 'Die With A Smile',
    artist: 'Lady Gaga & Bruno Mars',
    album: 'Die With A Smile',
    source: 'Music',
    duration: 251,
    artwork: '/album-art/die-with-a-smile.jpg',
    ambientHex: '#e2a34f',
    isBrowser: false,
  },
  {
    title: 'Late Night Coding Mix · Chill Synth',
    artist: 'Browser Media Bridge',
    album: 'YouTube Music',
    source: 'Chrome',
    duration: 342,
    artwork: '/og.jpg',
    ambientHex: '#4da8ff',
    isBrowser: true,
  },
];

const RUN_SO_FAR: Record<AgentId, number> = {
  claude: 374,
  codex: 52,
  antigravity: 148,
  cursor: 89,
  gemini: 215,
  opencode: 34,
  ollama: 20,
};

const ATTENTION_STATUS = 'Approve: Running swift test --parallel';
const FOCUS_MINUTES = 25;
const MEETING_IN = 7 * 60;

export function byteString(bytes: number) {
  const trim = (value: string) => value.replace(/\.?0+$/, '');
  if (bytes >= 1e9) return `${trim((bytes / 1e9).toFixed(2))} GB`;
  if (bytes >= 1e6) return `${trim((bytes / 1e6).toFixed(1))} MB`;
  return `${Math.max(Math.round(bytes / 1e3), 0)} KB`;
}

export function cleanTrackingUrl(raw: string): string | null {
  try {
    const url = new URL(raw);
    const trackingPrefixes = ['utm_', 'fbclid', 'gclid', 'mc_', 'ref', 'si'];
    let removed = false;
    Array.from(url.searchParams.keys()).forEach((key) => {
      if (trackingPrefixes.some((prefix) => key.toLowerCase().startsWith(prefix))) {
        url.searchParams.delete(key);
        removed = true;
      }
    });
    return removed ? url.toString() : null;
  } catch {
    return null;
  }
}

function generateSmartEnhancement(text: string): CaptureEnhancement {
  const trimmed = text.trim();
  const lower = trimmed.toLowerCase();
  const tags: string[] = [];
  if (/release|ship|deploy|build|dmg|cask/.test(lower)) tags.push('release');
  if (/design|ui|glass|notch|layout|css/.test(lower)) tags.push('design');
  if (/meet|call|sync|review|demo/.test(lower)) tags.push('meeting');
  if (/bug|fix|test|crash/.test(lower)) tags.push('engineering');
  if (/https?:\/\//i.test(trimmed)) tags.push('reference');
  if (tags.length === 0) tags.push('note', 'followup');

  const cleanTitle = trimmed.length > 42 ? `${trimmed.slice(0, 40).trim()}…` : trimmed;
  const actionItems = /https?:\/\//i.test(trimmed)
    ? ['Review linked reference notes', 'Share key takeaways with team']
    : [
        `Follow up on: ${trimmed.slice(0, 34)}${trimmed.length > 34 ? '…' : ''}`,
        'Confirm completion before end of day',
      ];
  return { title: cleanTitle, tags: tags.slice(0, 3), actionItems };
}

let nextId = 1000;
const id = () => (nextId += 1);

const CPU_SERIES = [0.24, 0.28, 0.31, 0.26, 0.34, 0.39, 0.35, 0.29, 0.33, 0.42, 0.36, 0.30, 0.27, 0.32];
const MEM_SERIES = [0.68, 0.69, 0.70, 0.71, 0.70, 0.72, 0.73, 0.72, 0.71, 0.74, 0.73, 0.72, 0.71, 0.72];
const NET_DOWN_SERIES = [180e3, 420e3, 1.4e6, 3.2e6, 2.1e6, 680e3, 240e3, 510e3, 4.6e6, 2.8e6, 1.1e6, 420e3, 890e3, 2.4e6];
const NET_UP_SERIES = [64e3, 118e3, 92e3, 240e3, 145e3, 78e3, 191e3, 110e3];

export function useDemo(seed: DemoSeed) {
  /* ── Clock & visibility ── */
  const [tick, setTick] = useState(0);
  const [loadedAt, setLoadedAt] = useState<Date | null>(null);
  const [onScreen, setOnScreen] = useState(false);
  const [root, setRoot] = useState<HTMLElement | null>(null);

  /* ── Panel appearance & chrome ── */
  const [tab, setTabState] = useState<TabId>(seed.initialTab ?? 'home');
  const [tabAdvances, setTabAdvances] = useState(true);
  const [disabledTabs, setDisabledTabs] = useState<Set<TabId>>(() => new Set());
  const [themeStyle, setThemeStyleState] = useState<ThemeStyleId>(seed.initialTheme ?? 'obsidian');
  const [accentOverride, setAccentOverride] = useState<boolean>(seed.initialTheme === undefined || seed.initialTheme === 'obsidian');
  const [accent, setAccentState] = useState<AccentId>(seed.initialAccent ?? 'ocean');
  const [panelStyle, setPanelStyle] = useState<PanelStyle>(seed.initialStyle ?? 'glass');
  const [silhouette, setSilhouette] = useState<NotchSilhouette>(seed.initialSilhouette ?? 'attached');
  const [customWidth, setCustomWidth] = useState<number>(seed.initialPanelWidth ?? 540);
  const [cornerRadius, setCornerRadius] = useState<number>(seed.initialCornerRadius ?? 22);
  const [profileMode, setProfileMode] = useState<'off' | 'manual' | 'automatic'>('off');
  const [profile, setProfile] = useState<ProfileId | null>(null);
  const [lockedOpen, setLockedOpen] = useState(seed.initialLocked ?? false);
  const [settingsOpen, setSettingsOpen] = useState(false);
  const [cameraMirrorOpen, setCameraMirrorOpen] = useState(seed.initialCameraMirror ?? false);
  const [cameraIndex, setCameraIndex] = useState(0);

  /* ── Inline live notch switcher ── */
  const [preferredPeekSource, setPreferredPeekSource] = useState<LivePeekSource | null>(null);

  /* ── Live state ── */
  const [agents, setAgents] = useState<WorkingAgent[]>(() =>
    seed.agents.map((agent) => ({ id: agent, since: -RUN_SO_FAR[agent], attention: false })),
  );
  const [build, setBuild] = useState<{ progress: number } | null>(() => (seed.build ? { progress: 0.72 } : null));
  const [meeting, setMeeting] = useState(seed.meeting);
  const [focus, setFocus] = useState<{ remaining: number; running: boolean } | null>(() =>
    seed.initialFocus ? { remaining: FOCUS_MINUTES * 60 - 185, running: true } : null,
  );
  const [music, setMusic] = useState({ playing: seed.initialPlaying ?? true, position: 78, track: 0 });
  const [banner, setBanner] = useState<NotchEvent | null>(null);

  /* ── System hardware controls & HUDs ── */
  const [systemHUD, setSystemHUD] = useState<SystemHUDPresentation | null>(null);
  const hudTimer = useRef<ReturnType<typeof setTimeout>>(undefined);
  const [privacy, setPrivacy] = useState<PrivacyActivityState>({ cameraActive: false, microphoneActive: false });
  const [volume, setVolumeState] = useState(0.72);
  const [outputMuted, setOutputMuted] = useState(false);
  const [outputDeviceId, setOutputDeviceId] = useState(AUDIO_OUTPUT_DEVICES[1].id);
  const [inputVolume, setInputVolumeState] = useState(0.78);
  const [micMuted, setMicMuted] = useState(false);
  const [inputDeviceId, setInputDeviceId] = useState(AUDIO_INPUT_DEVICES[0].id);
  const [brightness, setBrightnessState] = useState(0.86);
  const [dndActive, setDndActive] = useState(seed.initialDnd ?? false);
  const [keepAwake, setKeepAwake] = useState<{ active: boolean; label: string }>({
    active: seed.initialKeepAwake ?? false,
    label: '1h',
  });
  const [bluetoothDevices, setBluetoothDevices] = useState<BluetoothAccessory[]>(INITIAL_BLUETOOTH_DEVICES);
  const [busyBluetoothIds, setBusyBluetoothIds] = useState<Set<string>>(() => new Set());
  const [isCharging, setIsCharging] = useState(false);
  const [batteryLevel, setBatteryLevel] = useState(0.92);

  /* ── Rolling sparkline histories ── */
  const [cpuHistory, setCpuHistory] = useState<number[]>(CPU_SERIES);
  const [memoryHistory, setMemoryHistory] = useState<number[]>(MEM_SERIES);
  const [downloadHistory, setDownloadHistory] = useState<number[]>(NET_DOWN_SERIES);

  /* ── Lists: events, files, captures, clipboard, shelf ── */
  const [events, setEvents] = useState<NotchEvent[]>(() => [
    { id: 1, kind: 'download', title: 'Xcode_26.xip', subtitle: 'Download complete · 7.4 GB', at: { ago: 3 * 60 } },
    { id: 2, kind: 'music', title: 'Blinding Lights', subtitle: 'The Weeknd', at: { ago: 6 * 60 } },
    { id: 3, kind: 'agent', agent: 'codex', title: 'Codex finished', subtitle: 'Worked for 4:12', at: { ago: 14 * 60 } },
  ]);
  const [files, setFiles] = useState<Array<{ id: number; name: string; icon: FileIcon; bytes: number; rate: number; complete: boolean }>>(() => [
    { id: 1, name: 'Xcode_26.xip', icon: 'xip', bytes: 7.4e9, rate: 0, complete: true },
  ]);

  const [captures, setCaptures] = useState<CaptureItem[]>(() => [
    {
      id: 1,
      text: 'Finalize release 1.4 DMG signing and update Homebrew Cask before 4 PM',
      ago: 18 * 60,
      pinned: true,
      enhancement: {
        title: 'Release 1.4 signing & Homebrew Cask',
        tags: ['release', 'ship'],
        actionItems: ['Sign universal DMG with EdDSA key', 'Update Casks/bondex-notch.rb SHA256'],
      },
    },
    {
      id: 2,
      text: 'https://developer.apple.com/design/human-interface-guidelines/',
      ago: 45 * 60,
      pinned: false,
    },
  ]);
  const [draft, setDraft] = useState('');
  const [draftEnhancement, setDraftEnhancement] = useState<CaptureEnhancement | null>(null);

  const [clipboard, setClipboard] = useState<ClipboardItem[]>(() => [
    {
      id: 1,
      kind: 'link',
      text: 'https://developer.apple.com/documentation/vision?utm_source=digest&utm_medium=email',
      pinned: true,
    },
    { id: 2, kind: 'text', text: 'brew install --cask rithybondeth/bondex-notch/bondex-notch', pinned: false },
    { id: 3, kind: 'image', text: 'Image', bytes: 1.2e6, pinned: false },
  ]);
  const [clipboardPaused, setClipboardPaused] = useState(false);

  const [shelf, setShelf] = useState<ShelfItem[]>(() => [
    { id: 1, kind: 'file', name: 'Hero artwork.png', icon: 'png', sizeLabel: '2.8 MB' },
    { id: 2, kind: 'file', name: 'Launch notes.txt', icon: 'txt', sizeLabel: '14 KB', previewText: 'Bondex Notch v1.4 — Liquid Glass, Floating Island, Hardware Controls, Camera Mirror, 7 Agents.' },
    { id: 3, kind: 'file', name: 'Demo reel.mov', icon: 'mov', sizeLabel: '48.2 MB' },
    { id: 4, kind: 'link', name: 'github.com/Bondex', icon: 'txt', url: 'https://github.com/RithyBondeth/Bondex-Notch' },
  ]);
  const [quickLookItem, setQuickLookItem] = useState<ShelfItem | null>(null);
  const [feedback, setFeedback] = useState<{ message: string; error: boolean } | null>(null);

  /* ── Wellness buddy ── */
  const [buddy, setBuddy] = useState({ stretch: 22, glasses: 5, breaks: 3, lastWaterAgo: 25, snoozed: false, waterTick: 0 });
  const [fastForward, setFastForward] = useState(0);

  /* ── Command palette ── */
  const [paletteOpen, setPaletteOpen] = useState(false);
  const [query, setQueryState] = useState('');
  const [selected, setSelected] = useState(0);

  /* ── Agents tab ── */
  const [usageRange, setUsageRange] = useState<UsageRange>('today');

  useEffect(() => {
    const frame = requestAnimationFrame(() => setLoadedAt(new Date()));
    return () => cancelAnimationFrame(frame);
  }, []);

  useEffect(() => {
    if (!root) return;
    const observer = new IntersectionObserver(([entry]) => setOnScreen(entry.isIntersecting));
    observer.observe(root);
    return () => observer.disconnect();
  }, [root]);

  /* ── Transient feedback & HUD timers ── */

  const showToast = useCallback((message: string, error = false) => {
    setFeedback({ message, error });
  }, []);

  useEffect(() => {
    if (!feedback) return;
    const timer = setTimeout(() => setFeedback(null), 2200);
    return () => clearTimeout(timer);
  }, [feedback]);

  const triggerSystemHUD = useCallback((hud: SystemHUDPresentation, duration = 2200) => {
    clearTimeout(hudTimer.current);
    setSystemHUD(hud);
    hudTimer.current = setTimeout(() => setSystemHUD(null), duration);
  }, []);

  useEffect(() => () => clearTimeout(hudTimer.current), []);

  const post = useCallback((event: Omit<NotchEvent, 'id' | 'at'>) => {
    const posted = { ...event, id: id(), at: { tick } } as NotchEvent;
    setEvents((current) => [posted, ...current].slice(0, 40));
    if (EVENT_KINDS[event.kind].banner) setBanner(posted);
  }, [tick]);

  useEffect(() => {
    if (!banner) return;
    const timer = setTimeout(() => setBanner(null), 3200);
    return () => clearTimeout(timer);
  }, [banner]);

  /* ── Per-second tick ── */

  const focusRef = useRef(focus);
  useEffect(() => {
    focusRef.current = focus;
  }, [focus]);

  useEffect(() => {
    if (!onScreen) return;
    const timer = window.setInterval(() => {
      setTick((current) => {
        const next = current + 1;
        if (next % 2 === 0) {
          const idx = Math.floor(next / 2);
          const nextCpu = CPU_SERIES[idx % CPU_SERIES.length];
          const nextMem = MEM_SERIES[idx % MEM_SERIES.length];
          const nextDown = NET_DOWN_SERIES[idx % NET_DOWN_SERIES.length];
          setCpuHistory((h) => [...h.slice(1), nextCpu]);
          setMemoryHistory((h) => [...h.slice(1), nextMem]);
          setDownloadHistory((h) => [...h.slice(1), nextDown]);
        }
        return next;
      });
      setMusic((current) => {
        if (!current.playing) return current;
        const track = TRACKS[current.track];
        if (current.position + 1 < track.duration) return { ...current, position: current.position + 1 };
        return { ...current, track: (current.track + 1) % TRACKS.length, position: 0 };
      });
      const running = focusRef.current;
      if (running?.running) {
        if (running.remaining > 1) {
          setFocus({ ...running, remaining: running.remaining - 1 });
        } else {
          setFocus(null);
          post({ kind: 'app', title: 'Focus complete', subtitle: 'Time for a break' });
        }
      }
    }, 1000);
    return () => window.clearInterval(timer);
  }, [onScreen, post]);

  const announcedTrack = useRef(music.track);
  useEffect(() => {
    if (announcedTrack.current === music.track) return;
    announcedTrack.current = music.track;
    const track = TRACKS[music.track];
    post({ kind: 'music', title: track.title, subtitle: track.artist });
  }, [music.track, post]);

  /* ── Live activity build progress ── */

  const buildRunning = build !== null && build.progress < 1;
  const buildRef = useRef(build);
  useEffect(() => {
    buildRef.current = build;
  }, [build]);

  useEffect(() => {
    if (!buildRunning) return;
    const timer = window.setInterval(() => {
      const current = buildRef.current;
      if (!current) return;
      const progress = Math.min(current.progress + 0.01, 1);
      if (progress < 1) {
        setBuild({ progress });
        return;
      }
      setBuild(null);
      post({ kind: 'live', title: 'Building release finished', subtitle: 'Build succeeded' });
    }, 400);
    return () => window.clearInterval(timer);
  }, [buildRunning, post]);

  const runBuild = useCallback(() => setBuild({ progress: 0 }), []);

  /* ── Wellness buddy ── */

  useEffect(() => {
    if (fastForward <= 0) return;
    const timer = window.setTimeout(() => {
      const step = Math.min(fastForward, 2);
      setBuddy((current) => ({ ...current, stretch: current.stretch + step, lastWaterAgo: current.lastWaterAgo + step }));
      setFastForward((current) => current - step);
    }, 50);
    return () => window.clearTimeout(timer);
  }, [fastForward]);

  const workAnHour = useCallback(() => {
    setBuddy((current) => ({ ...current, snoozed: false }));
    setFastForward(60);
    setMeeting(false);
  }, []);
  const logWater = useCallback(() => {
    setBuddy((current) => ({
      ...current,
      glasses: Math.min(current.glasses + 1, 40),
      stretch: Math.max(current.stretch - BUDDY_WATER_CREDIT, 0),
      lastWaterAgo: 0,
      waterTick: current.waterTick + 1,
    }));
  }, []);
  const removeWater = useCallback(() => setBuddy((current) => ({ ...current, glasses: Math.max(current.glasses - 1, 0) })), []);
  const takeBreak = useCallback(() => {
    setFastForward(0);
    setBuddy((current) => ({ ...current, breaks: current.breaks + 1, stretch: 0, snoozed: false }));
  }, []);
  const snoozeBuddy = useCallback(() => setBuddy((current) => ({ ...current, snoozed: true })), []);
  const buddyNeedsBreak = buddy.stretch >= BUDDY_GOALS.breakMinutes && !buddy.snoozed;

  /* ── Downloads ── */

  const downloading = files.some((file) => !file.complete);
  useEffect(() => {
    if (!downloading) return;
    const total = 2.4e9;
    const timer = window.setInterval(() => {
      setFiles((current) => current.map((file) => {
        if (file.complete) return file;
        const bytes = Math.min(file.bytes + 3.9e7, total);
        return { ...file, bytes, rate: 3.9e8, complete: bytes >= total };
      }));
    }, 100);
    return () => window.clearInterval(timer);
  }, [downloading]);

  const finished = useRef(new Set<number>());
  useEffect(() => {
    files.forEach((file) => {
      if (!file.complete || file.id < 1000 || finished.current.has(file.id)) return;
      finished.current.add(file.id);
      post({ kind: 'download', title: file.name, subtitle: `Download complete · ${byteString(file.bytes)}` });
    });
  }, [files, post]);

  const startDownload = useCallback(() => {
    setFiles((current) => [
      { id: id(), name: 'Bondex_Notch_1.4.dmg', icon: 'dmg', bytes: 0, rate: 0, complete: false },
      ...current.filter((file) => file.complete),
    ]);
  }, []);

  /* ── Agents ── */

  const toggleAgent = useCallback((agent: AgentId) => {
    const running = agents.find((item) => item.id === agent);
    if (!running) {
      setAgents([{ id: agent, since: tick, attention: false }, ...agents]);
      return;
    }
    setAgents(agents.filter((item) => item.id !== agent));
    post({ kind: 'agent', agent, title: `${agentName(agent)} finished`, subtitle: `Worked for ${clockString(tick - running.since)}` });
  }, [agents, post, tick]);

  const toggleAttention = useCallback(() => {
    setAgents((current) => {
      if (current.length === 0) return [{ id: 'claude', since: tick, attention: true }];
      const waiting = current.some((agent) => agent.attention);
      if (waiting) return current.map((agent) => ({ ...agent, attention: false }));
      const [first, ...rest] = current;
      return [{ ...first, attention: true }, ...rest];
    });
  }, [tick]);

  const focusAgent = useCallback((agentId: AgentId) => {
    const meta = agentMeta(agentId);
    showToast(`Focused ${meta.hostApp} · ${meta.name}`);
  }, [showToast]);

  const agentStatus = (agent: WorkingAgent) =>
    agent.attention ? ATTENTION_STATUS : agentMeta(agent.id).status;

  /* ── Focus timer ── */

  const startFocus = useCallback(() => setFocus({ remaining: FOCUS_MINUTES * 60, running: true }), []);
  const toggleFocusRunning = useCallback(() => setFocus((current) => (current ? { ...current, running: !current.running } : current)), []);
  const cancelFocus = useCallback(() => setFocus(null), []);

  /* ── Music & scrubbing ── */

  const playPause = useCallback(() => setMusic((current) => ({ ...current, playing: !current.playing })), []);
  const nextTrack = useCallback(() => setMusic((current) => ({ playing: true, position: 0, track: (current.track + 1) % TRACKS.length })), []);
  const previousTrack = useCallback(() => setMusic((current) => ({ ...current, position: 0 })), []);
  const seekMusic = useCallback((fraction: number) => {
    const clamped = Math.min(Math.max(fraction, 0), 1);
    setMusic((current) => ({ ...current, position: Math.round(clamped * TRACKS[current.track].duration) }));
  }, []);

  /* ── Hardware controls (Volume, Mic, Brightness, Bluetooth, DND, Keep Awake, Privacy, Camera) ── */

  const setVolume = useCallback((next: number, showHud = false) => {
    const clamped = Math.min(Math.max(next, 0), 1);
    setVolumeState(clamped);
    setOutputMuted(clamped <= 0.001);
    if (showHud) triggerSystemHUD({ kind: 'volume', level: clamped, isMuted: clamped <= 0.001 });
  }, [triggerSystemHUD]);

  const toggleOutputMute = useCallback((showHud = false) => {
    setOutputMuted((prev) => {
      const nextMuted = !prev;
      if (showHud) triggerSystemHUD({ kind: 'volume', level: volume, isMuted: nextMuted });
      return nextMuted;
    });
  }, [triggerSystemHUD, volume]);

  const selectOutputDevice = useCallback((deviceId: string) => {
    setOutputDeviceId(deviceId);
    const device = AUDIO_OUTPUT_DEVICES.find((item) => item.id === deviceId);
    if (device) showToast(`Audio output: ${device.name}`);
  }, [showToast]);

  const setInputVolume = useCallback((next: number) => {
    const clamped = Math.min(Math.max(next, 0), 1);
    setInputVolumeState(clamped);
    if (clamped > 0.02 && micMuted) setMicMuted(false);
  }, [micMuted]);

  const toggleMicMute = useCallback((showHud = true) => {
    setMicMuted((prev) => {
      const nextMuted = !prev;
      if (showHud) {
        triggerSystemHUD({
          kind: 'microphone',
          level: nextMuted ? 0 : inputVolume,
          isMuted: nextMuted,
          isActive: !nextMuted,
          detail: AUDIO_INPUT_DEVICES.find((d) => d.id === inputDeviceId)?.name ?? 'Microphone',
        });
      }
      return nextMuted;
    });
  }, [inputDeviceId, inputVolume, triggerSystemHUD]);

  const selectInputDevice = useCallback((deviceId: string) => {
    setInputDeviceId(deviceId);
    const device = AUDIO_INPUT_DEVICES.find((item) => item.id === deviceId);
    if (device) showToast(`Microphone: ${device.name}`);
  }, [showToast]);

  const setBrightness = useCallback((next: number, showHud = false) => {
    const clamped = Math.min(Math.max(next, 0.2), 1);
    setBrightnessState(clamped);
    if (showHud) triggerSystemHUD({ kind: 'brightness', level: clamped });
  }, [triggerSystemHUD]);

  const toggleDnd = useCallback((showHud = true) => {
    setDndActive((prev) => {
      const next = !prev;
      if (showHud) triggerSystemHUD({ kind: 'focusMode', level: next ? 1 : 0, isActive: next, detail: 'Do Not Disturb' });
      return next;
    });
  }, [triggerSystemHUD]);

  const toggleKeepAwake = useCallback((presetLabel?: string, showHud = true) => {
    setKeepAwake((prev) => {
      if (presetLabel) {
        if (showHud) triggerSystemHUD({ kind: 'keepAwake', level: 1, isActive: true, detail: presetLabel });
        return { active: true, label: presetLabel };
      }
      const nextActive = !prev.active;
      if (showHud) triggerSystemHUD({ kind: 'keepAwake', level: nextActive ? 1 : 0, isActive: nextActive, detail: nextActive ? prev.label : undefined });
      return { ...prev, active: nextActive };
    });
  }, [triggerSystemHUD]);

  const toggleBluetoothDevice = useCallback((deviceId: string) => {
    const target = bluetoothDevices.find((device) => device.id === deviceId);
    if (!target || busyBluetoothIds.has(deviceId)) return;
    setBusyBluetoothIds((prev) => new Set(prev).add(deviceId));
    window.setTimeout(() => {
      const nextConnected = !target.connected;
      setBluetoothDevices((current) =>
        current.map((device) => (device.id === deviceId ? { ...device, connected: nextConnected } : device)),
      );
      setBusyBluetoothIds((prev) => {
        const next = new Set(prev);
        next.delete(deviceId);
        return next;
      });
      triggerSystemHUD({
        kind: 'bluetooth',
        level: (target.battery ?? 80) / 100,
        isActive: nextConnected,
        detail: target.name,
        symbolName: target.symbol,
      });
    }, 320);
  }, [bluetoothDevices, busyBluetoothIds, triggerSystemHUD]);

  const toggleCharging = useCallback(() => {
    setIsCharging((prev) => {
      const next = !prev;
      const nextLevel = next ? Math.min(batteryLevel + 0.02, 1) : batteryLevel;
      setBatteryLevel(nextLevel);
      triggerSystemHUD({
        kind: 'battery',
        level: nextLevel,
        isActive: next,
        detail: next ? 'Charging' : 'On battery',
      });
      return next;
    });
  }, [batteryLevel, triggerSystemHUD]);

  const togglePrivacy = useCallback((kind: 'camera' | 'microphone') => {
    setPrivacy((prev) => ({
      cameraActive: kind === 'camera' ? !prev.cameraActive : prev.cameraActive,
      microphoneActive: kind === 'microphone' ? !prev.microphoneActive : prev.microphoneActive,
    }));
  }, []);

  const toggleCameraMirror = useCallback(() => {
    setSettingsOpen(false);
    setPaletteOpen(false);
    setCameraMirrorOpen((prev) => !prev);
  }, []);

  const openCameraMirror = useCallback(() => {
    setSettingsOpen(false);
    setPaletteOpen(false);
    setCameraMirrorOpen(true);
  }, []);

  const closeCameraMirror = useCallback(() => setCameraMirrorOpen(false), []);
  const cycleCamera = useCallback(() => setCameraIndex((prev) => (prev + 1) % CAMERAS.length), []);

  /* ── Tabs & Smart Profiles ── */

  const activeProfile = profile ? PROFILES.find((item) => item.id === profile) ?? null : null;
  const themeMeta = themeStyleMeta(themeStyle);
  const effectiveAccent = activeProfile?.accent ?? accent;
  const resolvedAccentHex = activeProfile
    ? accentHex(activeProfile.accent)
    : (themeStyle !== 'obsidian' && !accentOverride ? themeMeta.accentHex : accentHex(effectiveAccent));
  const effectiveStyle = activeProfile?.style ?? panelStyle;
  const effectiveWidth = activeProfile?.width ?? customWidth;

  const setAccent = useCallback((next: AccentId) => {
    setAccentOverride(true);
    setAccentState(next);
  }, []);

  const setThemeStyle = useCallback((next: ThemeStyleId, announce = false) => {
    const meta = themeStyleMeta(next);
    setProfile(null);
    setProfileMode('off');
    setThemeStyleState(next);
    setAccentOverride(false);
    setPanelStyle(meta.defaultPanelStyle);
    setCornerRadius(meta.defaultCornerRadius);
    if (next === 'obsidian') {
      setAccentState('graphite');
    }
    if (announce) showToast(`${meta.name} theme active`);
  }, [showToast]);

  const tabs = useMemo(() => {
    const order = activeProfile ? activeProfile.order : TAB_ORDER;
    return order.filter((item) => item === 'home' || !disabledTabs.has(item));
  }, [activeProfile, disabledTabs]);
  const isEnabled = useCallback((item: TabId) => tabs.includes(item), [tabs]);

  const setTab = useCallback((next: TabId) => {
    setCameraMirrorOpen(false);
    setSettingsOpen(false);
    setTabAdvances(tabs.indexOf(next) >= tabs.indexOf(tab));
    setTabState(next);
  }, [tab, tabs]);

  const shownTab: TabId = tabs.includes(tab) ? tab : 'home';

  const toggleWidget = useCallback((item: TabId): boolean | null => {
    if (item === 'home' || item === 'shortcuts') return null;
    const enable = !tabs.includes(item);
    setDisabledTabs((current) => {
      const next = new Set(current);
      if (enable) next.delete(item);
      else next.add(item);
      return next;
    });
    return enable;
  }, [tabs]);

  const selectProfile = useCallback((nextProfile: ProfileId | null) => {
    if (!nextProfile) {
      setProfileMode('off');
      setProfile(null);
      showToast('Standard setup restored');
      return;
    }
    setProfileMode('manual');
    setProfile(nextProfile);
    const meta = PROFILES.find((p) => p.id === nextProfile);
    if (meta) showToast(`${meta.name} profile active`);
  }, [showToast]);

  const perform = useCallback((action: CustomAction) => {
    if (action.kind === 'app') showToast(`Opened ${action.title}`);
    else if (action.kind === 'shortcut') showToast(`Running ${action.title}`);
    else if (action.kind === 'keepAwake') {
      toggleKeepAwake(undefined, false);
      showToast(keepAwake.active ? 'Keep Awake turned off' : 'Keep Awake enabled');
    } else if (action.kind === 'cameraMirror') {
      openCameraMirror();
    } else {
      const enabled = toggleWidget(action.tab);
      if (enabled === null) showToast(`${TABS[action.tab].title} can’t be toggled`, true);
      else showToast(`${TABS[action.tab].title} ${enabled ? 'enabled' : 'disabled'}`);
    }
  }, [keepAwake.active, openCameraMirror, showToast, toggleKeepAwake, toggleWidget]);

  /* ── Inline Live Notch Switcher logic (matches NotchViewModel) ── */

  const meetingIn = Math.max(MEETING_IN - tick, 0);

  const activeLivePeekSources = useMemo(() => {
    const sources: LivePeekSource[] = [];
    if (music.playing && isEnabled('music')) sources.push('media');
    if (agents.length > 0) sources.push('agent');
    if (focus !== null) sources.push('focus');
    if (meeting && meetingIn > 0) sources.push('meeting');
    if (buddyNeedsBreak && isEnabled('buddy')) sources.push('buddy');
    if (build !== null && isEnabled('live')) sources.push('live');
    return sources;
  }, [music.playing, isEnabled, agents.length, focus, meeting, meetingIn, buddyNeedsBreak, build]);

  const effectivePreferredPeekSource = useMemo(
    () => (preferredPeekSource && activeLivePeekSources.includes(preferredPeekSource) ? preferredPeekSource : null),
    [preferredPeekSource, activeLivePeekSources],
  );

  const resolvedLivePeekSource: LivePeekSource | null = useMemo(() => {
    if (effectivePreferredPeekSource) return effectivePreferredPeekSource;
    if (focus !== null) return 'focus';
    if (meeting && meetingIn > 0) return 'meeting';
    if (buddyNeedsBreak && isEnabled('buddy')) return 'buddy';
    if (build !== null && isEnabled('live')) return 'live';
    if (agents.length > 0) return 'agent';
    if (music.playing && isEnabled('music')) return 'media';
    return null;
  }, [effectivePreferredPeekSource, focus, meeting, meetingIn, buddyNeedsBreak, isEnabled, build, agents.length, music.playing]);

  const selectPreferredPeekSource = useCallback((source: LivePeekSource | null) => {
    if (source === null) {
      setPreferredPeekSource(null);
      return;
    }
    if (!activeLivePeekSources.includes(source)) return;
    setPreferredPeekSource(source);
  }, [activeLivePeekSources]);

  /* ── Captures, clipboard, shelf ── */

  const updateDraft = useCallback((value: string) => {
    setDraft(value);
    if (!value.trim()) setDraftEnhancement(null);
  }, []);

  const enhanceDraft = useCallback(() => {
    const text = draft.trim() || 'Audit Liquid Glass contrast on external 4K displays';
    if (!draft.trim()) setDraft(text);
    setDraftEnhancement(generateSmartEnhancement(text));
  }, [draft]);

  const saveDraft = useCallback(() => {
    const text = draft.trim();
    if (!text) return;
    setCaptures((current) => [
      { id: id(), text, ago: -tick, pinned: false, enhancement: draftEnhancement ?? undefined },
      ...current,
    ]);
    setDraft('');
    setDraftEnhancement(null);
  }, [draft, draftEnhancement, tick]);

  const pasteIntoDraft = useCallback(() => {
    const first = clipboard.find((item) => item.kind !== 'image');
    if (first) setDraft(first.text);
  }, [clipboard]);

  const cleanClipboardItem = useCallback((itemId: number) => {
    let cleanedText: string | null = null;
    setClipboard((current) =>
      current.map((entry) => {
        if (entry.id !== itemId) return entry;
        const cleaned = cleanTrackingUrl(entry.text);
        if (!cleaned) return entry;
        cleanedText = cleaned;
        return { ...entry, text: cleaned };
      }),
    );
    return cleanedText !== null;
  }, []);

  const addToShelf = useCallback((names: string[]) => {
    if (names.length === 0) return;
    const icon = (name: string): FileIcon => {
      const ext = name.split('.').pop()?.toLowerCase() ?? '';
      if (['png', 'jpg', 'jpeg', 'gif', 'heic', 'webp'].includes(ext)) return 'png';
      if (['mov', 'mp4', 'm4v'].includes(ext)) return 'mov';
      if (ext === 'zip') return 'zip';
      if (ext === 'dmg') return 'dmg';
      return 'txt';
    };
    setShelf((current) => [
      ...names.map((name) => ({ id: id(), kind: 'file' as const, name, icon: icon(name), sizeLabel: '1.4 MB' })),
      ...current.filter((item) => !names.includes(item.name)),
    ]);
    post({ kind: 'shelf', title: names.length === 1 ? names[0] : `${names.length} items added`, subtitle: 'On the shelf' });
  }, [post]);

  /* ── Command palette ── */

  type Run = () => void;
  const commandList = useMemo(() => {
    const list: Array<Command & { run: Run }> = [];
    const add = (command: Command, run: Run) => list.push({ ...command, run });

    if (isEnabled('capture')) {
      add({ id: 'capture-new', title: 'Create quick capture', subtitle: 'Save a note or link', symbol: 'square.and.pencil', category: 'Action', keywords: ['new', 'note', 'write', 'save'], priority: 0 },
        () => setTab('capture'));
    }

    const focusCommand = focus
      ? { title: focus.running ? 'Pause focus timer' : 'Resume focus timer', subtitle: `${clockString(focus.remaining)} remaining` }
      : { title: 'Start focus timer', subtitle: `Focus for ${FOCUS_MINUTES} minutes` };
    add({ id: 'focus-toggle', ...focusCommand, symbol: 'timer', category: 'Action', keywords: ['pomodoro', 'work', 'pause', 'resume'], priority: 1 },
      () => (focus ? toggleFocusRunning() : startFocus()));

    add({ id: 'camera-mirror', title: cameraMirrorOpen ? 'Close camera mirror' : 'Open pre-meeting camera mirror', subtitle: 'Check lighting, framing, and mic status', symbol: 'video.fill', category: 'Hardware', keywords: ['camera', 'mirror', 'webcam', 'call', 'zoom', 'meet'], priority: 2 },
      toggleCameraMirror);

    add({ id: 'keep-awake', title: keepAwake.active ? 'Turn off Keep Awake' : 'Turn on Keep Awake', subtitle: keepAwake.active ? `Active (${keepAwake.label})` : 'Prevent Mac display sleep', symbol: 'cup.and.saucer.fill', category: 'Hardware', keywords: ['caffeine', 'sleep', 'awake', 'display'], priority: 3 },
      () => toggleKeepAwake());

    add({ id: 'dnd-toggle', title: dndActive ? 'Turn off Do Not Disturb' : 'Turn on Do Not Disturb', subtitle: dndActive ? 'Focus mode active' : 'Silence notifications', symbol: 'moon.fill', category: 'Hardware', keywords: ['dnd', 'focus', 'silence', 'moon'], priority: 4 },
      () => toggleDnd());

    add({ id: 'mic-toggle', title: micMuted ? 'Unmute microphone' : 'Mute microphone', subtitle: micMuted ? 'Microphone is muted' : 'Microphone is live', symbol: micMuted ? 'mic.fill' : 'mic.slash.fill', category: 'Hardware', keywords: ['audio', 'mute', 'mic', 'call'], priority: 5 },
      () => toggleMicMute());

    add({ id: 'silhouette-toggle', title: silhouette === 'floating' ? 'Attach to hardware notch' : 'Switch to Floating Island', subtitle: silhouette === 'floating' ? 'Snap back to top bezel' : 'Detached Dynamic Island capsule', symbol: 'display', category: 'Appearance', keywords: ['island', 'floating', 'capsule', 'bezel'], priority: 6 },
      () => setSilhouette((s) => (s === 'floating' ? 'attached' : 'floating')));

    PANEL_STYLES.forEach((styleItem, index) => add(
      { id: `style-${styleItem.id}`, title: `Use ${styleItem.name} style`, subtitle: styleItem.detail, symbol: 'paintbrush.pointed.fill', category: 'Appearance', keywords: ['glass', 'liquid', 'material', 'theme', styleItem.id], priority: 7 + index },
      () => { setProfile(null); setPanelStyle(styleItem.id); showToast(`${styleItem.name} enabled`); },
    ));

    THEME_STYLES.forEach((themeItem, index) => add(
      { id: `theme-${themeItem.id}`, title: `Switch theme to ${themeItem.name}`, subtitle: themeItem.tagline, symbol: 'sparkles', category: 'Theme', keywords: ['theme', 'style', themeItem.category, ...themeItem.keywords], priority: 14 + index },
      () => setThemeStyle(themeItem.id, true),
    ));

    if (isEnabled('buddy')) {
      add({ id: 'buddy-water', title: 'Log a glass of water', subtitle: `${buddy.glasses} of ${BUDDY_GOALS.water} today`, symbol: 'drop.fill', category: 'Action', keywords: ['drink', 'hydrate', 'buddy', 'wellness', 'glass'], priority: 12 },
        logWater);
      add({ id: 'buddy-break', title: 'Log a stretch break', subtitle: `${buddy.breaks} of ${BUDDY_GOALS.breaks} breaks today`, symbol: 'figure.walk', category: 'Action', keywords: ['stretch', 'move', 'rest', 'buddy', 'wellness'], priority: 13 },
        takeBreak);
    }

    if (isEnabled('shortcuts')) {
      CUSTOM_ACTIONS.forEach((action, index) => add(
        { id: `action-${action.id}`, title: action.title, subtitle: actionSubtitle(action), symbol: actionSymbol(action), category: 'Shortcut', keywords: ['app', 'shortcut', 'run', 'open', 'toggle'], priority: 20 + index },
        () => perform(action),
      ));
    }

    tabs.forEach((item, index) => add(
      { id: `widget-${item}`, title: `Show ${TABS[item].title}`, subtitle: `Switch to the ${TABS[item].title} widget`, symbol: TABS[item].symbol, category: 'Widget', keywords: [item, 'tab', 'open', 'switch'], priority: 35 + index },
      () => setTab(item),
    ));

    if (isEnabled('clipboard')) {
      clipboard.forEach((item, index) => add(
        { id: `clipboard-${item.id}`, title: item.kind === 'image' ? 'Image' : item.text, subtitle: `Copy from Clipboard · ${clipboardDetail(item)}`, symbol: clipboardSymbol(item.kind), category: 'Clipboard', keywords: ['paste', 'copy', 'history'], priority: 55 + index },
        () => showToast('Copied from Clipboard'),
      ));
    }
    if (isEnabled('capture')) {
      captures.forEach((item, index) => add(
        { id: `capture-${item.id}`, title: item.enhancement?.title ?? item.text, subtitle: `Copy from Quick Capture · ${captureDetail(item, loadedAt)}`, symbol: isLink(item.text) ? 'link' : 'note.text', category: 'Capture', keywords: ['note', 'saved', 'copy'], priority: 65 + index },
        () => showToast('Copied capture'),
      ));
    }
    if (isEnabled('shelf')) {
      shelf.forEach((item, index) => add(
        { id: `shelf-${item.id}`, title: item.name, subtitle: 'Quick Look or reveal shelf item', symbol: 'doc.fill', category: 'Shelf', keywords: ['file', 'finder', 'reveal'], priority: 75 + index },
        () => { setTab('shelf'); setQuickLookItem(item); },
      ));
    }

    if (profileMode !== 'automatic') {
      add({ id: 'profiles-automatic', title: 'Use Automatic Profiles', subtitle: 'Switch profiles when your context changes', symbol: 'wand.and.stars', category: 'Profile', keywords: ['smart', 'context', 'mode'], priority: 85 },
        () => { setProfileMode('automatic'); setProfile(null); showToast('Automatic profiles active'); });
    }
    PROFILES.forEach((item, index) => add(
      { id: `profile-${item.id}`, title: `Switch to ${item.name} Profile`, subtitle: profile === item.id ? 'Currently active' : 'Use its widgets and appearance', symbol: item.symbol, category: 'Profile', keywords: ['smart', 'mode', item.name], priority: 86 + index },
      () => selectProfile(item.id),
    ));
    if (profileMode !== 'off') {
      add({ id: 'profiles-off', title: 'Turn Smart Profiles Off', subtitle: 'Restore your standard notch setup', symbol: 'circle.slash', category: 'Profile', keywords: ['disable', 'default', 'mode'], priority: 95 },
        () => selectProfile(null));
    }

    SETTINGS_PAGES.forEach((page, index) => add(
      { id: `settings-${page.id}`, title: `Open ${page.title} settings`, subtitle: page.subtitle, symbol: page.symbol, category: 'Settings', keywords: ['preferences', page.id], priority: 110 + index },
      () => { setCameraMirrorOpen(false); setSettingsOpen(true); },
    ));
    return list;
  }, [
    isEnabled, focus, tabs, clipboard, captures, shelf, profileMode, profile, loadedAt,
    setTab, perform, startFocus, toggleFocusRunning, buddy.glasses, buddy.breaks,
    logWater, takeBreak, cameraMirrorOpen, toggleCameraMirror, keepAwake.active,
    keepAwake.label, toggleKeepAwake, dndActive, toggleDnd, micMuted, toggleMicMute,
    silhouette, selectProfile, setThemeStyle, showToast,
  ]);

  const results = useMemo(() => searchCommands(query, commandList) as Array<Command & { run: Run }>, [query, commandList]);

  const setQuery = useCallback((value: string) => {
    setQueryState(value);
    setSelected(0);
  }, []);
  const openPalette = useCallback(() => {
    setCameraMirrorOpen(false);
    setSettingsOpen(false);
    setQueryState('');
    setSelected(0);
    setPaletteOpen(true);
  }, []);
  const closePalette = useCallback(() => {
    setPaletteOpen(false);
    setQueryState('');
    setSelected(0);
  }, []);
  const moveSelection = useCallback((offset: number) => {
    setSelected((current) => {
      if (results.length === 0) return 0;
      const next = (current + offset) % results.length;
      return next >= 0 ? next : next + results.length;
    });
  }, [results.length]);
  const runCommand = useCallback((command: { run: Run }) => {
    command.run();
    closePalette();
  }, [closePalette]);

  /* ── Ambient accent color (matches NotchRootView.ambientAccent) ── */
  const track = TRACKS[music.track];
  const hasAttention = agents.some((agent) => agent.attention);
  const ambientAccentHex = hasAttention
    ? '#ffb838'
    : (music.playing && (shownTab === 'home' || shownTab === 'music') ? track.ambientHex : resolvedAccentHex);

  const sampleIndex = Math.floor(tick / 2);
  const currentCpu = cpuHistory[cpuHistory.length - 1];
  const currentMemory = memoryHistory[memoryHistory.length - 1];
  const currentDown = downloadHistory[downloadHistory.length - 1];
  const currentUp = NET_UP_SERIES[sampleIndex % NET_UP_SERIES.length];

  return {
    setRoot, tick, loadedAt,
    // panel & appearance
    tab: shownTab, setTab, tabAdvances, tabs, isEnabled,
    themeStyle, themeMeta, setThemeStyle,
    accent: effectiveAccent, accentHex: resolvedAccentHex, ambientAccentHex, setAccent,
    panelStyle: effectiveStyle, setPanelStyle,
    silhouette, setSilhouette,
    panelWidth: effectiveWidth, setCustomWidth,
    cornerRadius, setCornerRadius,
    activeProfile, selectProfile, profileMode,
    lockedOpen, setLockedOpen, toggleLockOpen: () => setLockedOpen((v) => !v),
    settingsOpen, setSettingsOpen, toggleSettings: () => {
      setPaletteOpen(false);
      setCameraMirrorOpen(false);
      setSettingsOpen((v) => !v);
    },
    // camera mirror
    cameraMirrorOpen, toggleCameraMirror, openCameraMirror, closeCameraMirror,
    currentCamera: CAMERAS[cameraIndex], cycleCamera,
    // live switcher
    activeLivePeekSources, resolvedLivePeekSource,
    preferredPeekSource: effectivePreferredPeekSource, selectPreferredPeekSource,
    // live state
    agents, hasAttention, agentStatus, toggleAgent, toggleAttention, focusAgent,
    build, runBuild, meeting, setMeeting, meetingIn,
    focus, startFocus, toggleFocusRunning, cancelFocus,
    buddy, buddyEnergy: buddyEnergy(buddy.stretch), buddyNeedsBreak, workAnHour, logWater, removeWater, takeBreak, snoozeBuddy,
    music, track, playPause, nextTrack, previousTrack, seekMusic,
    events, setEvents, banner, files, setFiles, startDownload,
    captures, setCaptures, draft, setDraft: updateDraft, draftEnhancement, enhanceDraft, saveDraft, pasteIntoDraft,
    clipboard, setClipboard, clipboardPaused, setClipboardPaused, cleanClipboardItem,
    shelf, setShelf, addToShelf, quickLookItem, setQuickLookItem,
    feedback, showToast, perform,
    // hardware controls & HUDs
    systemHUD, triggerSystemHUD,
    privacy, togglePrivacy,
    volume, setVolume, outputMuted, toggleOutputMute, outputDeviceId, selectOutputDevice,
    inputVolume, setInputVolume, micMuted, toggleMicMute, inputDeviceId, selectInputDevice,
    brightness, setBrightness,
    dndActive, toggleDnd,
    keepAwake, toggleKeepAwake,
    bluetoothDevices, busyBluetoothIds, toggleBluetoothDevice,
    isCharging, batteryLevel, toggleCharging,
    cpuHistory, memoryHistory, downloadHistory, currentCpu, currentMemory, currentDown, currentUp,
    // palette
    paletteOpen, openPalette, closePalette, query, setQuery, results, selected, setSelected, moveSelection, runCommand,
    // agents tab
    usageRange, setUsageRange,
  };
}

export type Demo = Omit<ReturnType<typeof useDemo>, 'setRoot'>;

export const isLink = (text: string) => /^[a-z][a-z0-9+.-]*:\/\//i.test(text.trim());

export function clipboardDetail(item: { kind: 'text' | 'link' | 'image'; text: string; bytes?: number }) {
  if (item.kind === 'image') return `Image · ${byteString(item.bytes ?? 0)}`;
  if (item.kind === 'link') return cleanTrackingUrl(item.text) ? 'Link · tracking params' : 'Link';
  return `Text · ${item.text.length} character${item.text.length === 1 ? '' : 's'}`;
}

export const clipboardSymbol = (kind: 'text' | 'link' | 'image') =>
  kind === 'image' ? 'photo' : kind === 'link' ? 'link' : 'text.alignleft';

export function captureDetail(item: { text: string; ago: number }, loadedAt: Date | null) {
  if (isLink(item.text)) return 'Link';
  if (!loadedAt) return '';
  const saved = new Date(loadedAt.getTime() - item.ago * 1000);
  return `${saved.toLocaleDateString('en-US', { month: 'short', day: 'numeric', year: 'numeric' })} at ${saved.toLocaleTimeString('en-US', { hour: 'numeric', minute: '2-digit' })}`;
}
