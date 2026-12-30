import type { ReactNode } from 'react';

const answers: Array<{ q: string; a: ReactNode; plainText: string; open?: boolean }> = [
  {
    q: 'Which music apps and browsers are supported?',
    open: true,
    plainText:
      'Apple Music, Spotify, Dia, Chrome, Arc, Brave, Edge, Safari and Firefox. Bondex uses native scripting interfaces for desktop players and automatic CoreAudio tab detection for browsers, plus an optional one-time Companion Browser Extension for permanent artwork, scrubbing and playback controls without browser launch flags.',
    a: (
      <>
        Apple Music, Spotify, Dia, Chrome, Arc, Brave, Edge, Safari and Firefox. macOS has
        no public system-wide &quot;now playing&quot; API — <code>MPNowPlayingInfoCenter</code>{' '}
        only reports the calling process, and the private framework was locked down in
        macOS 15.4. For browsers, Bondex automatically detects playing tabs with zero setup
        via CoreAudio, and includes an optional one-time <b>Companion Browser Extension</b>{' '}
        in <b>Settings › Widgets › Media</b> for permanent artwork, scrubbing and transport
        controls without launch flags.
      </>
    ),
  },
  {
    q: 'How do the 7 AI coding agents and usage tracking work?',
    plainText:
      'Lightweight lifecycle hooks tell Bondex when Claude Code, Codex, Antigravity, Cursor, Gemini, opencode or Ollama starts working, what it is doing, when it stops for approval, and when a turn finishes. Hooks sync automatically on launch. The Agents tab reads Claude Code, Codex and Antigravity plan limits, tier badges, spend and trend charts strictly from local log files on your Mac.',
    a: (
      <>
        Lightweight lifecycle hooks tell Bondex when <b>Claude Code</b>, <b>Codex</b>,{' '}
        <b>Antigravity</b>, <b>Cursor</b>, <b>Gemini</b>, <b>opencode</b> or <b>Ollama</b>{' '}
        starts a tool, what it is doing, when it stops for your approval, and when the
        turn ends. Hooks sync automatically on launch, and multiple concurrent agents
        stack into clean overlapping logos beside the notch (turning amber with{' '}
        <b>Needs you</b> whenever one blocks on input).
        <br />
        <br />
        The <b>Agents</b> tab reads Claude Code, Codex and Antigravity usage — plan
        limits, Antigravity tier badges, API-equivalent spend and hoverable trend charts —
        directly from the local log files on your Mac. Bondex never signs in, reads no
        credentials and sends nothing.
      </>
    ),
  },
  {
    q: 'How do hardware controls, Bluetooth and Camera Mirror work?',
    plainText:
      'Volume, audio output/input routing, global microphone mute, display brightness, Bluetooth accessory connect/disconnect, Do Not Disturb and Keep Awake all run natively inside the System tab and fire Dynamic-Island HUD peeks beside the notch. Camera Mirror is local-only and only requests Camera access if you open it.',
    a: (
      <>
        Volume, audio output &amp; microphone routing, global mic mute, display brightness,
        paired Bluetooth device toggling, Do Not Disturb and Keep Awake are built natively
        into the <b>System</b> tab and mirror every hardware key press with a color-matched
        Dynamic-Island HUD peek. The pre-meeting <b>Camera Mirror</b> stays completely
        local, never records a frame, and only asks for Camera access if you choose to
        open it.
      </>
    ),
  },
  {
    q: 'How private are Quick Capture and clipboard history?',
    plainText:
      'Captures stay on your Mac. Clipboard history is memory-only, is never written to disk, ignores concealed or transient content, supports ⌘1–⌘9 quick-copy and UTM tracking removal, and can be paused. Optional Apple Intelligence enhancement is user-triggered and runs on-device.',
    a: (
      <>
        Captures stay on your Mac. Clipboard history is session-only, never written to
        disk, ignores concealed or transient password-manager entries, and includes{' '}
        <code>⌘1</code>–<code>⌘9</code> quick-copy plus one-click tracking URL cleaning.
        On macOS 15.4+, it reads nothing until allowed under{' '}
        <b>Privacy &amp; Security › Paste from Other Apps</b>. Apple Intelligence capture
        enhancement is user-triggered and runs on-device.
      </>
    ),
  },
  {
    q: 'Can I automate Bondex with Apple Shortcuts or scripts?',
    plainText:
      'Yes. Bondex exposes native App Intents to Apple Shortcuts for switching profiles, creating quick captures, starting focus timers, toggling Keep Awake and showing widgets, plus a zero-SDK CLI signal for custom live activities from builds and scripts.',
    a: (
      <>
        Yes. Bondex exposes native App Intents to Apple Shortcuts for switching profiles,
        creating captures, starting focus timers, toggling Keep Awake and showing widgets.
        Scripts and CI builds can also stream custom live activities straight to the peek
        with zero SDK required.
      </>
    ),
  },
  {
    q: "Does it show my other apps' notifications?",
    plainText:
      'No. macOS does not provide an API for reading other apps’ Notification Center items. Bondex instead shows an activity feed for events it observes directly, including track changes, completed downloads, finished agents, power events and shelf drops.',
    a: (
      <>
        No, and no Mac app can. Notification Center&apos;s database is protected by System
        Integrity Protection and there&apos;s no public API to read it. Rather than pretend
        otherwise, Bondex provides an honest <em>activity feed</em> of events it observes
        directly — track changes, completed downloads, finished agents, power events and
        shelf drops.
      </>
    ),
  },
  {
    q: 'How light is it on CPU and memory?',
    plainText:
      'Bondex is a native Swift 6 and SwiftUI app with no Electron runtime or web views. Animated bars and agent orbs run on detached Core Animation layers, system metrics sample every two seconds on a background utility task, and disabled widgets stop their services completely.',
    a: (
      <>
        It&apos;s a native Swift 6 and SwiftUI app with zero Electron runtime or embedded
        web views. Equalizer bars and agent orbs are handed off to detached Core Animation
        layers so continuous motion costs virtually zero CPU; system metrics sample every
        two seconds on a utility task; and turning off a widget stops its service completely.
      </>
    ),
  },
  {
    q: 'What permissions does it ask for?',
    plainText:
      'Every permission is optional and requested only for the feature that uses it: Automation for Music/Spotify, Files and Folders for Downloads, Calendar for upcoming meetings, Paste from Other Apps for clipboard history, and Camera only if you open the Camera Mirror. Privacy indicators require no camera or microphone permission.',
    a: (
      <>
        Every permission is optional and only requested when you turn on its feature:
        <b> Automation</b> for Music and Spotify, <b>Files and Folders</b> to watch
        Downloads, <b>Calendar</b> for upcoming meetings, <b>Paste from Other Apps</b> for
        clipboard history, and <b>Camera</b> only if you open the pre-meeting Camera Mirror.
        Passive camera &amp; mic privacy indicators require zero camera or microphone
        access.
      </>
    ),
  },
  {
    q: 'Will it work on external monitors or non-notched Macs?',
    plainText:
      'Yes. Bondex supports macOS 14 Sonoma or later on Apple Silicon and Intel. On external monitors and pre-2021 Macs, it draws an attached bezel pill or detached Floating Island capsule and follows your pointer across displays.',
    a: (
      <>
        Yes — macOS 14 Sonoma or later on Apple Silicon and Intel. On external displays
        and pre-2021 Macs, choose either an attached bezel pill or detached{' '}
        <b>Floating Island</b> mode with full Liquid Glass vibrancy, fullscreen awareness,
        and sub-point Camera-Fit calibration on notched displays.
      </>
    ),
  },
];

export const faqJsonLd = {
  '@context': 'https://schema.org',
  '@type': 'FAQPage',
  mainEntity: answers.map(({ q, plainText }) => ({
    '@type': 'Question',
    name: q,
    acceptedAnswer: {
      '@type': 'Answer',
      text: plainText,
    },
  })),
};

export default function Faq() {
  return (
    <section id="faq" className="section">
      <div className="wrap wrap--narrow">
        <div className="slab">
          <header className="slab__head">
            <p className="label">The honest answers</p>
            <h2 className="title">What it can and can&apos;t do</h2>
          </header>

          {answers.map(({ q, a, open }) => (
            <details className="qa" key={q} open={open}>
              <summary>{q}</summary>
              <p>{a}</p>
            </details>
          ))}
        </div>
      </div>
    </section>
  );
}
