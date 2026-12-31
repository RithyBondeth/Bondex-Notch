/* Every claim the page makes, in one place — kept strictly accurate to what
   the native macOS Swift 6 app actually implements today. */

export type FeatureIcon =
  | 'music'
  | 'browser'
  | 'agent'
  | 'capture'
  | 'clipboard'
  | 'shortcuts'
  | 'focus'
  | 'buddy'
  | 'profiles'
  | 'privacy'
  | 'live'
  | 'files'
  | 'system'
  | 'bell'
  | 'tray'
  | 'tune'
  | 'bolt';

export interface Feature {
  icon: FeatureIcon;
  title: string;
  body: string;
}

export const features: Feature[] = [
  {
    icon: 'music',
    title: 'Music & audio routing',
    body:
      'Blurred album-art cards with dominant-color glow, interactive timeline ' +
      'scrubbing, remaining-time toggle, inline system volume slider, and ' +
      'one-click audio output switching for Music and Spotify — without stealing focus.',
  },
  {
    icon: 'browser',
    title: 'Zero-setup browser media',
    body:
      'Automatically detects playing tabs across Dia, Chrome, Arc, Brave, Edge, ' +
      'Safari and Firefox via CoreAudio, plus an optional Companion Browser Extension ' +
      'for permanent artwork, scrubbing and transport controls without launch flags.',
  },
  {
    icon: 'agent',
    title: '7 AI coding agents',
    body:
      'Official logos and auto-sync hooks for Claude Code, Codex, Antigravity, ' +
      'Cursor, Gemini, opencode and Ollama. Multiple agents collapse into a crisp ' +
      'overlapping logo stack beside the notch, turn amber when one needs approval, ' +
      'and click straight back to their terminal or IDE.',
  },
  {
    icon: 'agent',
    title: 'Agent usage & limits',
    body:
      'Track Claude Code, Codex and Antigravity plan limits, tier badges (Pro, Ultra, ' +
      'Team), reset countdowns, API-equivalent spend over 1, 7 or 30 days, and ' +
      'hover-scrubbing trend charts — read strictly from local logs with zero sign-in.',
  },
  {
    icon: 'privacy',
    title: 'Hardware HUDs & controls',
    body:
      'Dynamic-Island HUD peeks with color-matched rim glow for Volume, Display ' +
      'Brightness, Keyboard Backlight, Charging, Bluetooth, Do Not Disturb, Caps Lock, ' +
      'Keep Awake and Mic Mute — plus inline sliders, mic gain, and Bluetooth drawers.',
  },
  {
    icon: 'focus',
    title: 'Meetings & Camera Mirror',
    body:
      'Run a restart-safe focus timer, expand today’s calendar agenda with one-click ' +
      'Zoom, Meet, Teams or Webex join links, and open a live pre-meeting Camera Mirror ' +
      'right inside the notch to check framing, lighting and microphone mute status.',
  },
  {
    icon: 'capture',
    title: 'Quick Capture + AI tags',
    body:
      'Save a note or link from above any app. Search, pin and click to copy with ' +
      'instant feedback, plus optional on-device Apple Intelligence enhancement that ' +
      'extracts clean titles, #tags and expandable action checklists.',
  },
  {
    icon: 'clipboard',
    title: 'Smart clipboard history',
    body:
      'Session-only history for text, links and images with ⌘1–⌘9 quick-copy, pinned ' +
      'filtering, and one-click UTM tracking-parameter removal. Concealed content is ' +
      'ignored, history is never written to disk, and nothing is read until allowed.',
  },
  {
    icon: 'tray',
    title: 'Drop shelf + AirDrop',
    body:
      'Drag files, links or text onto the notch to park them above every app, preview ' +
      'with Quick Look, send straight via AirDrop or macOS Share Sheet, or drag them ' +
      'back out anywhere — referencing your real files without duplicating them.',
  },
  {
    icon: 'tune',
    title: '14 Notch Themes & Liquid Glass',
    body:
      'Transform the entire notch with 14 custom Theme Styles — Classic Dark bezel match, ' +
      '4 Pixel & 8-Bit editions, Hero, Royal and Cozy collections — plus Liquid Glass ' +
      'vibrancy and a detached Floating Island capsule on external monitors.',
  },
  {
    icon: 'live',
    title: 'Live switcher & activities',
    body:
      'Send live build or script progress straight from a terminal or Shortcut. When ' +
      'multiple activities run together, an inline Notch Switcher bar lets you pin ' +
      'Agents, Playing, Focus, Meeting or Buddy to the compact notch on the fly.',
  },
  {
    icon: 'buddy',
    title: 'Wellness buddy & 14 skins',
    body:
      'An interactive Canvas companion with 14 theme-matched skins (including pixel, hero, ' +
      'royal and cozy editions) that tracks your pointer, wilts when you need a break, ' +
      'and celebrates water and stretch goals — driven solely by idle time with zero permissions.',
  },
  {
    icon: 'system',
    title: 'System metrics & sparklines',
    body:
      'Real-time CPU, memory pressure, battery charging state and network throughput ' +
      'with rolling sparklines — alongside connected AirPods, keyboard, mouse and ' +
      'trackpad battery bars.',
  },
  {
    icon: 'shortcuts',
    title: 'Actions & command palette',
    body:
      'Build a personal action grid for apps, websites, Apple Shortcuts, Keep Awake ' +
      'and widget toggles. Press your global shortcut to search every command, capture, ' +
      'clipboard item, hardware toggle and profile from one keyboard-first palette.',
  },
  {
    icon: 'profiles',
    title: 'Smart profiles',
    body:
      'Automatically switch widgets, accents, panel material and width for Work, ' +
      'Meeting, Media or Gaming based on your active app, schedule, power source, ' +
      'connected displays or ongoing calendar meetings.',
  },
  {
    icon: 'files',
    title: 'File activity',
    body:
      'Watches Downloads and custom folders as transfers land with live byte counts ' +
      'and throughput, posts completion banners beside the notch, and reveals files ' +
      'in Finder with one click.',
  },
  {
    icon: 'bell',
    title: 'Privacy marks & activity feed',
    body:
      'Event-driven green camera and orange microphone indicators work without asking ' +
      'for camera or mic access, while the Activity feed logs tracks, downloads, power ' +
      'transitions and finished agent runs.',
  },
  {
    icon: 'bolt',
    title: 'Native Swift 6 & Shortcuts',
    body:
      'Full Apple Shortcuts App Intents, Sparkle EdDSA-signed automatic updates, ' +
      'zero Electron or web views, fullscreen & Mission Control awareness, and a ' +
      'universal binary built natively for Apple Silicon and Intel Macs.',
  },
];

/* ── Panel states ─────────────────────────────────────────
   Real ScreenGeometry dimensions in points, drawn at 0.4×:
   185×32pt hardware notch, tightened 257pt/305pt peek, 540pt expanded panel. */

export const STATE_SCALE = 0.4;

export interface PanelState {
  id: 'collapsed' | 'peek' | 'expanded';
  title: string;
  body: string;
  width: number;
  height: number;
  radius: number;
}

export const panelStates: PanelState[] = [
  {
    id: 'collapsed',
    title: 'Collapsed',
    body:
      'Exactly the size of your hardware notch and invisible against it — or a ' +
      'minimal floating capsule on external displays. Zero distraction.',
    width: 185,
    height: 32,
    radius: 10,
  },
  {
    id: 'peek',
    title: 'Peek',
    body:
      'Tight wings hug the camera cutout for music, overlapping agent logos, ' +
      'focus countdowns, hardware HUDs, privacy dots or break nudges.',
    width: 285,
    height: 32,
    radius: 15,
  },
  {
    id: 'expanded',
    title: 'Expanded',
    body:
      'Move your pointer to the notch and Liquid Glass springs open to the ' +
      'recessed tab tray and active widget. Pin it open or click outside to dismiss.',
    width: 540,
    height: 256,
    radius: 22,
  },
];

/* ── Pricing ──────────────────────────────────────────────
   Bondex Notch is free and open source under the MIT License. */

export interface Plan {
  name: string;
  price: string;
  cadence?: string;
  note: string;
  items: string[];
  featured?: boolean;
  badge?: string;
  cta?: { label: string; href: string; style: 'solid' | 'ghost' };
  unavailable?: string;
}

export const plans: Plan[] = [
  {
    name: 'Bondex Notch',
    price: 'Free',
    cadence: 'MIT licensed',
    note: 'The complete native macOS app, free for everyone. No trial, account, or telemetry.',
    featured: true,
    badge: 'Open source',
    items: [
      '14 full-notch Theme Styles (Classic Dark, 4 Pixel & 8-Bit, Hero, Royal & Cozy)',
      'Liquid Glass, Soft Gradient, Accent Tint & Pure Black materials',
      'Hardware Notch & detached Floating Island modes for every display',
      '7 AI coding agents with official logos, logo stack & click-to-focus',
      'Claude Code, Codex & Antigravity local usage, limits & spend charts',
      'Dynamic-Island HUDs & inline sliders for Volume, Brightness, Mic & Bluetooth',
      'Pre-meeting Camera Mirror with framing check & one-click mic mute',
      'Music, Spotify & zero-setup browser audio bridge + Companion Extension',
      'Inline Live Notch Switcher, Smart Profiles & Command Palette',
      'Quick Capture with Apple Intelligence tags & Smart Clipboard (⌘1–⌘9)',
      'Drag-and-drop Shelf with Quick Look, AirDrop & macOS Share Sheet',
      'Focus timer, expandable Calendar agenda & 14-skin Wellness Buddy mascot',
      'Homebrew Cask, EdDSA-signed Sparkle updates & full Swift 6 source',
    ],
    cta: { label: 'Download for Mac', href: '/download/', style: 'solid' },
  },
];

export const faqIds = [
  'music-apps',
  'notifications',
  'memory',
  'permissions',
  'displays',
] as const;

export type FaqId = (typeof faqIds)[number];
