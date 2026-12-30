/* The panel's vocabulary, mirroring the native macOS Swift app 1:1 so the web
   notch behaves and speaks identically to Bondex Notch on macOS. */

import { ROBOT } from './Symbol';

/* ── Tabs · NotchTab ─────────────────────────────────────── */

export type TabId =
  | 'home' | 'agents' | 'capture' | 'shortcuts' | 'music' | 'system'
  | 'buddy' | 'live' | 'files' | 'activity' | 'clipboard' | 'shelf';

/** `NotchTab.allCases`: the default widget order. */
export const TAB_ORDER: TabId[] = [
  'home', 'agents', 'capture', 'shortcuts', 'music', 'system',
  'buddy', 'live', 'files', 'activity', 'clipboard', 'shelf',
];

export const TABS: Record<TabId, { title: string; symbol: string }> = {
  home: { title: 'Home', symbol: 'square.grid.2x2.fill' },
  agents: { title: 'Agents', symbol: ROBOT },
  capture: { title: 'Capture', symbol: 'square.and.pencil' },
  shortcuts: { title: 'Shortcuts', symbol: 'bolt.square.fill' },
  music: { title: 'Music', symbol: 'music.note' },
  system: { title: 'System', symbol: 'gauge.medium' },
  buddy: { title: 'Buddy', symbol: 'leaf.fill' },
  live: { title: 'Live', symbol: 'waveform.path.ecg' },
  files: { title: 'Files', symbol: 'arrow.down.circle.fill' },
  activity: { title: 'Activity', symbol: 'bell.fill' },
  clipboard: { title: 'Clipboard', symbol: 'doc.on.clipboard.fill' },
  shelf: { title: 'Shelf', symbol: 'tray.full.fill' },
};

/* ── Panel style & silhouette · Theme.PanelStyle, NotchSilhouette ── */

export type PanelStyle = 'gradient' | 'glass' | 'tinted' | 'black';

export const PANEL_STYLES: Array<{ id: PanelStyle; name: string; detail: string }> = [
  { id: 'glass', name: 'Liquid glass', detail: 'Frosted obsidian vibrancy + sheen' },
  { id: 'gradient', name: 'Soft gradient', detail: 'Seam-free black with subtle depth' },
  { id: 'tinted', name: 'Accent tint', detail: 'Ambient accent wash below notch' },
  { id: 'black', name: 'Pure black', detail: 'True OLED matte black' },
];

export type NotchSilhouette = 'attached' | 'floating';

/* ── Live peek switcher · LivePeekSource ─────────────────── */

export type LivePeekSource = 'media' | 'agent' | 'focus' | 'meeting' | 'buddy' | 'live';

export const LIVE_PEEK_SOURCES: Record<LivePeekSource, { title: string; symbol: string }> = {
  media: { title: 'Playing', symbol: 'music.note' },
  agent: { title: 'Agents', symbol: ROBOT },
  focus: { title: 'Focus', symbol: 'timer' },
  meeting: { title: 'Meeting', symbol: 'calendar.badge.clock' },
  buddy: { title: 'Buddy', symbol: 'leaf.fill' },
  live: { title: 'Live', symbol: 'waveform.path.ecg' },
};

/* ── System Hardware HUDs · SystemHUDPresentation ────────── */

export type SystemHUDKind =
  | 'volume'
  | 'brightness'
  | 'keyboardBrightness'
  | 'battery'
  | 'bluetooth'
  | 'focusMode'
  | 'capsLock'
  | 'keepAwake'
  | 'microphone';

export interface SystemHUDPresentation {
  kind: SystemHUDKind;
  level: number;
  isMuted?: boolean;
  isActive?: boolean;
  detail?: string;
  symbolName?: string;
}

export const HUD_TINTS = {
  attention: '#ffb838',
  bluetooth: '#4d9eff',
  focusMode: '#9473fa',
  charging: '#4cd68a',
  brightness: '#ffc247',
  micMuted: '#fa5c5c',
} as const;

export function systemHUDTint(hud: SystemHUDPresentation): string {
  switch (hud.kind) {
    case 'battery':
      if (hud.level < 0.15 && !hud.isActive) return '#fa5959';
      return hud.isActive ? HUD_TINTS.charging : '#52cc8c';
    case 'brightness':
    case 'keyboardBrightness':
      return HUD_TINTS.brightness;
    case 'volume':
      return hud.isMuted ? 'rgba(255,255,255,.68)' : '#ffffff';
    case 'bluetooth':
      return hud.isActive ? HUD_TINTS.bluetooth : 'rgba(255,255,255,.68)';
    case 'focusMode':
      return hud.isActive ? HUD_TINTS.focusMode : 'rgba(255,255,255,.68)';
    case 'capsLock':
      return hud.isActive ? '#ffffff' : 'rgba(255,255,255,.68)';
    case 'keepAwake':
      return hud.isActive ? HUD_TINTS.attention : 'rgba(255,255,255,.68)';
    case 'microphone':
      return hud.isMuted ? HUD_TINTS.micMuted : HUD_TINTS.charging;
  }
}

export function systemHUDShowsRail(kind: SystemHUDKind): boolean {
  return kind === 'volume' || kind === 'brightness' || kind === 'keyboardBrightness' || kind === 'battery';
}

/* ── Privacy activity · PrivacyActivityState ─────────────── */

export interface PrivacyActivityState {
  cameraActive: boolean;
  microphoneActive: boolean;
}

export function privacyLabel(state: PrivacyActivityState): string {
  if (state.cameraActive && state.microphoneActive) return 'Camera & Mic';
  if (state.cameraActive) return 'Camera in use';
  if (state.microphoneActive) return 'Mic in use';
  return '';
}

/* ── Hardware audio, Bluetooth, Keep Awake, Cameras ──────── */

export interface AudioDevice {
  id: string;
  name: string;
  symbol: string;
}

export const AUDIO_OUTPUT_DEVICES: AudioDevice[] = [
  { id: 'macbook-speakers', name: 'MacBook Pro Speakers', symbol: 'laptopcomputer' },
  { id: 'airpods-pro', name: 'AirPods Pro', symbol: 'airpodspro' },
  { id: 'studio-display', name: 'Studio Display', symbol: 'display' },
  { id: 'usb-dac', name: 'Desktop DAC', symbol: 'headphones' },
];

export const AUDIO_INPUT_DEVICES: AudioDevice[] = [
  { id: 'macbook-mic', name: 'MacBook Pro Mic', symbol: 'mic.fill' },
  { id: 'airpods-mic', name: 'AirPods Pro', symbol: 'airpodspro' },
  { id: 'shure-mv7', name: 'Shure MV7 USB', symbol: 'mic.fill' },
];

export interface BluetoothAccessory {
  id: string;
  name: string;
  symbol: string;
  connected: boolean;
  battery?: number;
}

export const INITIAL_BLUETOOTH_DEVICES: BluetoothAccessory[] = [
  { id: 'airpods-pro', name: 'AirPods Pro', symbol: 'airpodspro', connected: true, battery: 84 },
  { id: 'magic-keyboard', name: 'Magic Keyboard', symbol: 'keyboard', connected: true, battery: 82 },
  { id: 'magic-mouse', name: 'Magic Mouse', symbol: 'computermouse', connected: true, battery: 21 },
  { id: 'sony-xm5', name: 'WH-1000XM5', symbol: 'headphones', connected: false, battery: 63 },
];

export const KEEP_AWAKE_PRESETS = [
  { id: 'indefinite', label: 'Indefinitely', short: 'On' },
  { id: '30m', label: '30 minutes', short: '30m' },
  { id: '1h', label: '1 hour', short: '1h' },
  { id: '2h', label: '2 hours', short: '2h' },
] as const;

export const CAMERAS = [
  { id: 'facetime', name: 'FaceTime HD Camera', resolution: '1080p' },
  { id: 'continuity', name: 'iPhone Continuity Camera', resolution: 'Desk View · 4K' },
] as const;

/* ── Wellness buddy · BuddyState, BuddyGoals, BuddyBadge ─── */

export const BUDDY_GOALS = { water: 8, breaks: 6, breakMinutes: 50 };
/** Minutes a glass of water winds the stretch back. */
export const BUDDY_WATER_CREDIT = 10;

export type BuddyMood = 'thriving' | 'content' | 'droopy' | 'wilting';

export const BUDDY_MOOD_TITLES: Record<BuddyMood, string> = {
  thriving: 'Thriving', content: 'Doing fine', droopy: 'A little droopy', wilting: 'Wilting',
};

/** `BuddyState.energy`: 1 after a break, a little under a third left when one is due. */
export const buddyEnergy = (stretchMinutes: number) =>
  Math.min(Math.max(1 - stretchMinutes / (BUDDY_GOALS.breakMinutes * 1.4), 0), 1);

/** `BuddyMood(energy:)`. */
export function buddyMood(energy: number): BuddyMood {
  if (energy >= 0.7) return 'thriving';
  if (energy >= 0.45) return 'content';
  if (energy >= 0.2) return 'droopy';
  return 'wilting';
}

export const BUDDY_BADGES = [
  { days: 1, title: 'First sprout', symbol: 'sparkle' },
  { days: 3, title: 'Seedling', symbol: 'leaf.fill' },
  { days: 7, title: 'Sapling', symbol: 'camera.macro' },
  { days: 14, title: 'In bloom', symbol: 'laurel.leading' },
  { days: 30, title: 'Evergreen', symbol: 'tree.fill' },
  { days: 100, title: 'Ancient oak', symbol: 'crown.fill' },
];

/** `BuddyWidget.duration`: "22 min", "1 h 4 min". */
export const buddyDuration = (minutes: number) =>
  minutes < 60 ? `${minutes} min` : `${Math.floor(minutes / 60)} h ${minutes % 60} min`;

/* ── Accents · Theme.Accent ──────────────────────────────── */

export type AccentId = 'graphite' | 'ocean' | 'sunset' | 'forest' | 'violet';

export const ACCENTS: Array<{ id: AccentId; name: string; hex: string }> = [
  { id: 'graphite', name: 'Graphite', hex: '#c7ccd4' },
  { id: 'ocean', name: 'Ocean', hex: '#4a9efa' },
  { id: 'sunset', name: 'Sunset', hex: '#fc7357' },
  { id: 'forest', name: 'Forest', hex: '#52cc8c' },
  { id: 'violet', name: 'Violet', hex: '#ad78fa' },
];

export const accentHex = (id: AccentId) => ACCENTS.find((accent) => accent.id === id)!.hex;

/* ── Agents · AgentKind (all 7 official agents) ──────────── */

export type AgentId = 'claude' | 'codex' | 'antigravity' | 'cursor' | 'gemini' | 'opencode' | 'ollama';

export interface AgentMeta {
  id: AgentId;
  name: string;
  tint: string;
  status: string;
  project: string;
  model: string;
  hostApp: string;
  logo: string;
}

/** Display names, tints and official logos from AgentKind & AgentLogoStore. */
export const AGENTS: AgentMeta[] = [
  { id: 'claude', name: 'Claude', tint: '#d97757', status: 'Editing PeekView.swift', project: 'Bondex-Notch', model: 'Opus 4.6', hostApp: 'Ghostty', logo: '/agent-logos/claude.png' },
  { id: 'codex', name: 'Codex', tint: '#6b73fa', status: 'Running swift test', project: 'Portfolio', model: 'GPT-5.3 Codex', hostApp: 'Terminal', logo: '/agent-logos/codex.png' },
  { id: 'antigravity', name: 'Antigravity', tint: '#4d8ffa', status: 'Refactoring NotchSurface.tsx', project: 'Bondex-Notch', model: 'Gemini 3.1 Pro', hostApp: 'Antigravity', logo: '/agent-logos/antigravity.png' },
  { id: 'cursor', name: 'Cursor', tint: '#e6ebf5', status: 'Applying composer diff', project: 'Design-System', model: 'Composer', hostApp: 'Cursor', logo: '/agent-logos/cursor.png' },
  { id: 'gemini', name: 'Gemini', tint: '#5c9eff', status: 'Auditing API schema', project: 'Edge-API', model: 'Gemini 2.5 Pro', hostApp: 'iTerm2', logo: '/agent-logos/gemini.png' },
  { id: 'opencode', name: 'opencode', tint: '#f0f0f5', status: 'Checking git diff', project: 'CLI-Tools', model: 'Sonnet 4.6', hostApp: 'WezTerm', logo: '/agent-logos/opencode.png' },
  { id: 'ollama', name: 'Ollama', tint: '#dbdbe0', status: 'Summarising local changes', project: 'Local-RAG', model: 'Qwen3 32B', hostApp: 'Terminal', logo: '/agent-logos/ollama.png' },
];

export const agentMeta = (id: AgentId) => AGENTS.find((agent) => agent.id === id)!;
export const agentName = (id: AgentId) => agentMeta(id).name;
export const agentTint = (id: AgentId) => agentMeta(id).tint;
export const agentLogo = (id: AgentId) => agentMeta(id).logo;

/* ── Smart profiles · NotchProfile.defaults ──────────────── */

export type ProfileId = 'meeting' | 'work' | 'media' | 'gaming';

export interface Profile {
  id: ProfileId;
  name: string;
  symbol: string;
  order: TabId[];
  accent: AccentId;
  style: PanelStyle;
  width: number;
}

export const PROFILES: Profile[] = [
  { id: 'meeting', name: 'Meeting', symbol: 'video.fill', order: ['home', 'capture', 'activity', 'system'], accent: 'violet', style: 'glass', width: 520 },
  { id: 'work', name: 'Work', symbol: 'briefcase.fill', order: ['home', 'agents', 'capture', 'shortcuts', 'clipboard', 'system'], accent: 'ocean', style: 'gradient', width: 560 },
  { id: 'media', name: 'Media', symbol: 'play.circle.fill', order: ['home', 'music', 'system'], accent: 'sunset', style: 'tinted', width: 500 },
  { id: 'gaming', name: 'Gaming', symbol: 'gamecontroller.fill', order: ['home', 'system'], accent: 'forest', style: 'black', width: 480 },
];

/* ── Meetings · UpcomingMeetingCard expandable agenda ────── */

export interface MeetingItem {
  id: string;
  title: string;
  calendar: string;
  color: string;
  startTime: string;
  inMinutes: number;
  provider: 'Zoom' | 'Google Meet' | 'Teams';
}

export const TODAY_MEETINGS: MeetingItem[] = [
  { id: 'm1', title: 'Product design review', calendar: 'Work', color: '#4a9efa', startTime: '4:20 PM', inMinutes: 7, provider: 'Google Meet' },
  { id: 'm2', title: 'Release 1.4 sign-off', calendar: 'Engineering', color: '#ad78fa', startTime: '5:15 PM', inMinutes: 62, provider: 'Zoom' },
  { id: 'm3', title: 'Weekly demo & triage', calendar: 'Team', color: '#52cc8c', startTime: '6:00 PM', inMinutes: 107, provider: 'Google Meet' },
];

/* ── Settings pages · SettingsPage ───────────────────────── */

export const SETTINGS_PAGES = [
  { id: 'general', title: 'General', subtitle: 'Interaction, keyboard, and accessibility', symbol: 'slider.horizontal.3' },
  { id: 'widgets', title: 'Widgets', subtitle: 'Choose what appears in your notch', symbol: 'square.grid.2x2.fill' },
  { id: 'profiles', title: 'Profiles', subtitle: 'Adapt widgets and appearance to your context', symbol: 'person.crop.circle.badge.clock.fill' },
  { id: 'shortcuts', title: 'Shortcuts', subtitle: 'Build your personal quick-action grid', symbol: 'bolt.square.fill' },
  { id: 'appearance', title: 'Appearance', subtitle: 'Liquid glass, floating island, accent, and motion', symbol: 'paintbrush.pointed.fill' },
  { id: 'permissions', title: 'Permissions', subtitle: 'Review access used by integrations', symbol: 'lock.shield.fill' },
] as const;

/** The default Command Palette shortcut, as `HotKey.displayName` writes it. */
export const PALETTE_SHORTCUT = '⌃⌥ P';

/* ── Custom actions · the sample quick-action grid ───────── */

export type CustomAction =
  | { id: string; title: string; kind: 'app'; icon: string }
  | { id: string; title: string; kind: 'shortcut' }
  | { id: string; title: string; kind: 'keepAwake' }
  | { id: string; title: string; kind: 'cameraMirror' }
  | { id: string; title: string; kind: 'widget'; tab: TabId };

export const CUSTOM_ACTIONS: CustomAction[] = [
  { id: 'calculator', title: 'Calculator', kind: 'app', icon: '/macos-icons/calculator.png' },
  { id: 'start-my-day', title: 'Start my day', kind: 'shortcut' },
  { id: 'keep-awake', title: 'Keep Awake', kind: 'keepAwake' },
  { id: 'camera-mirror', title: 'Camera Mirror', kind: 'cameraMirror' },
  { id: 'system', title: 'System', kind: 'widget', tab: 'system' },
  { id: 'clipboard', title: 'Clipboard', kind: 'widget', tab: 'clipboard' },
  { id: 'music', title: 'Music', kind: 'widget', tab: 'music' },
  { id: 'capture', title: 'Capture', kind: 'widget', tab: 'capture' },
];

export const actionSubtitle = (action: CustomAction) => {
  switch (action.kind) {
    case 'app': return 'Open app';
    case 'shortcut': return 'Run Shortcut';
    case 'keepAwake': return 'Prevent sleep';
    case 'cameraMirror': return 'Pre-call check';
    case 'widget': return 'Toggle widget';
  }
};

export const actionSymbol = (action: CustomAction) => {
  switch (action.kind) {
    case 'app': return 'app.fill';
    case 'shortcut': return 'command';
    case 'keepAwake': return 'cup.and.saucer.fill';
    case 'cameraMirror': return 'video.fill';
    case 'widget': return TABS[action.tab].symbol;
  }
};

/* ── Formatting · the app's string helpers ───────────────── */

/** `TimeInterval.clockString`: "6:14", "62:05". */
export function clockString(seconds: number) {
  const total = Math.max(Math.round(seconds), 0);
  return `${Math.floor(total / 60)}:${String(total % 60).padStart(2, '0')}`;
}

/** `Int.compactTokenString`: "52M", "9.0M", "640K". */
export function tokenString(value: number) {
  const [scale, unit] = value >= 1e9 ? [1e9, 'B'] : value >= 1e6 ? [1e6, 'M'] : value >= 1e3 ? [1e3, 'K'] : [1, ''];
  if (!unit) return String(Math.round(value));
  const scaled = value / scale;
  return `${scaled < 10 ? scaled.toFixed(1) : Math.round(scaled)}${unit}`;
}

/** `TimeInterval.countdownString`: "3d 19h", "4h 12m", "38m". */
export function countdownString(seconds: number) {
  const total = Math.floor(Math.max(seconds, 0) / 60);
  const days = Math.floor(total / 1440);
  const hours = Math.floor((total % 1440) / 60);
  if (days > 0) return `${days}d ${hours}h`;
  if (hours > 0) return `${hours}h ${total % 60}m`;
  return `${Math.max(total % 60, 1)}m`;
}

/** `Date.shortRelativeString`: "now", "12 min ago", "2 hr ago". */
export function agoString(seconds: number) {
  if (seconds < 60) return 'now';
  if (seconds < 3600) return `${Math.floor(seconds / 60)} min ago`;
  if (seconds < 86400) return `${Math.floor(seconds / 3600)} hr ago`;
  const days = Math.floor(seconds / 86400);
  return days === 1 ? '1 day ago' : `${days} days ago`;
}

export const usdString = (value: number) =>
  `$${value.toLocaleString('en-US', { minimumFractionDigits: 2, maximumFractionDigits: 2 })}`;

/** `Text(date, style: .time)`. */
export const timeOfDay = (date: Date) =>
  date.toLocaleTimeString('en-US', { hour: 'numeric', minute: '2-digit' });

/* ── Agent usage · Claude, Codex & Antigravity ───────────── */

export type UsageRange = 'today' | 'week' | 'month';
export const RANGES: Array<{ id: UsageRange; short: string; title: string }> = [
  { id: 'today', short: '1D', title: 'Today' },
  { id: 'week', short: '7D', title: '7 Days' },
  { id: 'month', short: '30D', title: '30 Days' },
];

export type Provider = 'claude' | 'codex' | 'antigravity';
export const PROVIDERS: Provider[] = ['claude', 'codex', 'antigravity'];

export interface ProviderUsageSpec {
  id: Provider;
  model: string;
  plan: string;
  observedAgo: number;
  limits?: Array<{ label: string; used: number; window: number; resets: number }>;
  activity?: {
    fiveHourTokens: number;
    fiveHourFraction: number;
    fiveHourResets: number;
    weekTokens: number;
    weekOfMonthFraction: number;
    chatsWeek: number;
    cachePercent: number;
  };
}

export const USAGE_PROVIDERS: ProviderUsageSpec[] = [
  {
    id: 'claude',
    model: 'Opus 4.6',
    plan: 'Pro',
    observedAgo: 180,
    limits: [
      { label: 'Session', used: 62, window: 300 * 60, resets: 1.8 * 3600 },
      { label: 'Week', used: 34, window: 7 * 86400, resets: 3 * 86400 + 19 * 3600 },
    ],
  },
  {
    id: 'codex',
    model: 'GPT-5.3 Codex',
    plan: 'Plus',
    observedAgo: 900,
    limits: [
      { label: 'Session', used: 28, window: 300 * 60, resets: 3.2 * 3600 },
      { label: 'Week', used: 14, window: 7 * 86400, resets: 5 * 86400 },
    ],
  },
  {
    id: 'antigravity',
    model: 'Gemini 3.1 Pro',
    plan: 'Ultra',
    observedAgo: 45,
    activity: {
      fiveHourTokens: 18.4e6,
      fiveHourFraction: 0.68,
      fiveHourResets: 2.4 * 3600,
      weekTokens: 94e6,
      weekOfMonthFraction: 0.36,
      chatsWeek: 19,
      cachePercent: 94,
    },
  },
];

export type TrendBar = { claude: number; codex: number; antigravity: number; start: Date };
export type RangeSummary = {
  claude: { tokens: number; cost: number };
  codex: { tokens: number; cost: number };
  antigravity: { tokens: number; cost: number };
  trend: TrendBar[];
};

const claudeByHour = [0, 0, 0, 0, 0, 0, 0, 0, 1, 3, 5, 4, 2, 4, 6, 5, 3, 2, 1, 0, 0, 0, 0, 0];
const codexByHour = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 1, 2, 1, 1, 3, 2, 1, 0, 0, 0, 0];
const agyByHour = [0, 0, 0, 0, 0, 0, 0, 0, 0, 2, 3, 2, 1, 3, 4, 3, 4, 2, 2, 1, 0, 0, 0, 0];

/** Sample daily/weekly/monthly usage across Claude Code, Codex & Antigravity. */
export function usageSummaries(now: Date): Record<UsageRange, RangeSummary> {
  const today = new Date(now);
  today.setHours(0, 0, 0, 0);

  const days = (count: number): RangeSummary => {
    const trend: TrendBar[] = [];
    for (let offset = 0; offset < count; offset += 1) {
      const start = new Date(today);
      start.setDate(today.getDate() + offset - count + 1);
      const weekend = start.getDay() === 0 || start.getDay() === 6;
      const weight = weekend ? 1.2 : 3.5 + ((offset * 7) % 5);
      trend.push({
        claude: weight * 7.5e6,
        codex: weight * 2.2e6,
        antigravity: weight * 5.2e6,
        start,
      });
    }
    const weights = trend.reduce((sum, bar) => sum + bar.claude / 7.5e6, 0);
    return {
      claude: { tokens: weights * 7.5e6, cost: weights * 1.85 },
      codex: { tokens: weights * 2.2e6, cost: weights * 0.65 },
      antigravity: { tokens: weights * 5.2e6, cost: weights * 1.12 },
      trend,
    };
  };

  return {
    today: {
      claude: { tokens: 36e6, cost: 8.61 },
      codex: { tokens: 12e6, cost: 3.55 },
      antigravity: { tokens: 27e6, cost: 5.48 },
      trend: claudeByHour.map((claude, hour) => {
        const start = new Date(today);
        start.setHours(hour);
        return {
          claude: claude * 1e6,
          codex: codexByHour[hour] * 1e6,
          antigravity: agyByHour[hour] * 1e6,
          start,
        };
      }),
    },
    week: days(7),
    month: days(30),
  };
}

export const USAGE_BREAKDOWNS: Record<'projects' | 'models', Array<{ name: string; agent: Provider; tokens: number; cost: number }>> = {
  projects: [
    { name: 'Bondex-Notch', agent: 'antigravity', tokens: 31e6, cost: 6.42 },
    { name: 'Notch-App', agent: 'claude', tokens: 26e6, cost: 6.18 },
    { name: 'Portfolio', agent: 'codex', tokens: 12e6, cost: 3.55 },
    { name: 'Design-System', agent: 'claude', tokens: 6e6, cost: 1.49 },
  ],
  models: [
    { name: 'Opus 4.6', agent: 'claude', tokens: 32e6, cost: 7.94 },
    { name: 'Gemini 3.1 Pro', agent: 'antigravity', tokens: 27e6, cost: 5.48 },
    { name: 'GPT-5.3 Codex', agent: 'codex', tokens: 12e6, cost: 3.55 },
    { name: 'Sonnet 4.6', agent: 'claude', tokens: 4e6, cost: 0.67 },
  ],
};

/** Sessions, newest first. `ago` is seconds before the page loaded. */
export const USAGE_SESSIONS: Array<{ id: string; agent: Provider; project: string; model: string; ago: number }> = [
  { id: 'claude:1', agent: 'claude', project: 'Bondex-Notch', model: 'Opus 4.6', ago: 18 },
  { id: 'antigravity:1', agent: 'antigravity', project: 'Bondex-Notch', model: 'Gemini 3.1 Pro', ago: 42 },
  { id: 'codex:1', agent: 'codex', project: 'Portfolio', model: 'GPT-5.3 Codex', ago: 55 * 60 },
];

/** The session Home names a working agent by: active in the last 15 minutes. */
export function liveSession(agent: AgentId, elapsedSincePageLoad: number) {
  const matched = USAGE_SESSIONS.find((session) => session.agent === agent && session.ago + elapsedSincePageLoad < 15 * 60);
  if (matched) return matched;
  const meta = agentMeta(agent);
  return { id: `${agent}:live`, agent, project: meta.project, model: meta.model, ago: 0 };
}

/* ── Command palette · CommandPaletteCommand ─────────────── */

export interface Command {
  id: string;
  title: string;
  subtitle: string;
  symbol: string;
  category: string;
  keywords: string[];
  priority: number;
}

/** `CommandPaletteCommand.search`, scoring and all. */
export function searchCommands(query: string, commands: Command[], limit = 6) {
  const terms = query.split(/\s+/).filter(Boolean).map((term) => term.toLowerCase());
  return commands
    .flatMap((command): Array<[Command, number]> => {
      if (terms.length === 0) return [[command, -command.priority]];
      const title = command.title.toLowerCase();
      const subtitle = command.subtitle.toLowerCase();
      const category = command.category.toLowerCase();
      const keywords = command.keywords.map((keyword) => keyword.toLowerCase());
      let score = -command.priority;
      for (const term of terms) {
        if (title === term) score += 140;
        else if (title.startsWith(term)) score += 100;
        else if (title.includes(term)) score += 72;
        else if (subtitle.includes(term)) score += 42;
        else if (category.includes(term) || keywords.some((keyword) => keyword.includes(term))) score += 28;
        else return [];
      }
      return [[command, score]];
    })
    .sort((a, b) => b[1] - a[1] || a[0].priority - b[0].priority || a[0].title.localeCompare(b[0].title, 'en', { numeric: true }))
    .slice(0, Math.max(limit, 0))
    .map(([command]) => command);
}
