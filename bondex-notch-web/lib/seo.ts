import { LATEST_DMG_URL, LATEST_RELEASE_VERSION, SITE_URL } from '@/lib/public-config';

export { SITE_URL };
export const SITE_NAME = 'Bondex Notch';
export const SITE_TITLE = "Bondex Notch — Your Mac's notch, finally useful";
export const SITE_DESCRIPTION =
  'Bondex Notch is a free, open-source native macOS utility with 14 Notch Theme Styles, ' +
  'Liquid Glass, Floating Island, 7 AI coding agents, hardware HUDs, audio & mic controls, ' +
  'Camera Mirror, music scrubbing, captures, clipboard and drop shelf.';

export const websiteJsonLd = {
  '@context': 'https://schema.org',
  '@type': 'WebSite',
  name: SITE_NAME,
  url: SITE_URL,
  description: SITE_DESCRIPTION,
  inLanguage: 'en',
};

export const softwareApplicationJsonLd = {
  '@context': 'https://schema.org',
  '@type': 'SoftwareApplication',
  name: SITE_NAME,
  softwareVersion: LATEST_RELEASE_VERSION,
  applicationCategory: 'UtilitiesApplication',
  operatingSystem: 'macOS 14 or later',
  description: SITE_DESCRIPTION,
  url: SITE_URL,
  downloadUrl: LATEST_DMG_URL,
  image: `${SITE_URL}/og.jpg`,
  screenshot: [
    `${SITE_URL}/app-previews/productivity.png`,
    `${SITE_URL}/app-previews/music.png`,
    `${SITE_URL}/app-previews/system.png`,
  ],
  offers: {
    '@type': 'Offer',
    price: '0',
    priceCurrency: 'USD',
    description: 'Free and open source under the MIT License',
    url: `${SITE_URL}/#pricing`,
  },
  featureList: [
    '14 full-notch Theme Styles including Classic Dark, 4 Pixel & 8-Bit themes, Hero, Royal and Cozy collections',
    'Liquid Glass and Floating Island macOS notch UI',
    '7 AI coding agents with official logos, overlapping logo stack and click-to-focus',
    'Claude Code, Codex and Antigravity local usage, limits and spend charts',
    'Dynamic-Island hardware HUDs for Volume, Brightness, Bluetooth, DND, Mic Mute and Keep Awake',
    'Pre-meeting Camera Mirror with framing and microphone mute controls',
    'Music, Spotify and zero-setup browser audio controls with timeline scrubbing',
    'Quick Capture with on-device Apple Intelligence tags and Smart Clipboard history',
    'Drop shelf with Quick Look, AirDrop and macOS Share Sheet',
  ],
};

/** Keep structured data safe if any future copy contains HTML-like text. */
export function serializeJsonLd(value: unknown) {
  return JSON.stringify(value).replace(/</g, '\\u003c');
}
