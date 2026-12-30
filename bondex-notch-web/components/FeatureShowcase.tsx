import AgentPlayground from './AgentPlayground';
import {
  AppearanceShowcase, BuddyShowcase, MediaMirrorShowcase, SystemShowcase, WorkflowShowcase,
} from './ShowcaseDemos';

const trustItems = [
  ['7 AI Agents', 'Official logos + hooks'],
  ['Liquid Glass', 'Obsidian vibrancy + rim'],
  ['Floating Island', 'Notched & external displays'],
  ['Hardware HUDs', 'Vol · Bright · Mic · BT'],
  ['Camera Mirror', 'Pre-meeting check + mute'],
  ['Media Bridge', 'Spotify · Music · Browsers'],
];

export default function FeatureShowcase() {
  return (
    <section id="showcase" className="section showcase">
      <div className="wrap">
        <header className="head head--center showcase__head">
          <p className="label label--light">Interactive product tour</p>
          <h2 className="title title--light title--xl">Try the real Mac panel, right here.</h2>
          <p className="lede lede--light">
            Every demo below runs the exact layout, controls, hardware HUDs, and state
            machine of Bondex Notch — zero static mockups.
          </p>
        </header>

        <div className="trust-strip" aria-label="Highlights">
          {trustItems.map(([name, detail]) => (
            <span className="trust-item" key={name}>
              <b>{name}</b>
              <small>{detail}</small>
            </span>
          ))}
        </div>

        <div className="stories">
          <article className="story story--agents">
            <div className="story__copy">
              <p className="label">01 · AI agent awareness</p>
              <h3>Let your agents work. Know the second they need you.</h3>
              <p>
                Official logos for Claude Code, Codex, Antigravity, Cursor, Gemini,
                opencode and Ollama stack cleanly beside the notch when multiple sessions
                run concurrently. Click any agent row to jump straight to its terminal or
                IDE, and inspect Claude, Codex &amp; Antigravity plan limits, API spend
                and interactive trend bars — all from local logs.
              </p>
              <ul className="story__points">
                <li>Overlapping multi-agent logo stack with single-line active count or amber Needs you</li>
                <li>Inline Live Notch Switcher lets you pin Agents, Music, Focus or Buddy to the compact notch</li>
                <li>Automatic hook syncing on launch and Antigravity plan tier badges (Pro, Ultra, Team)</li>
              </ul>
            </div>

            <AgentPlayground />
          </article>

          <article className="story story--media">
            <div className="story__copy">
              <p className="label">02 · Hardware controls + HUDs</p>
              <h3>Volume, brightness, Bluetooth and mic mute—without opening Control Center.</h3>
              <p>
                Every hardware key press glides out from behind the camera as a color-matched
                Dynamic Island HUD. Open the System tab for rolling CPU, memory and network
                sparklines, inline display brightness, audio output and input sliders, an
                expandable Bluetooth accessory drawer, Do Not Disturb, and Keep Awake.
              </p>
              <ul className="story__points">
                <li>Color-matched HUD peeks for Volume, Brightness, Keys, Charging, Bluetooth, DND, Mic &amp; Caps Lock</li>
                <li>One-click global microphone mute with red top-band indicator and input gain slider</li>
                <li>Event-driven camera and microphone privacy marks without requesting recording access</li>
              </ul>
            </div>

            <SystemShowcase />
          </article>

          <article className="story story--context">
            <div className="story__copy">
              <p className="label">03 · Media, meetings &amp; mirror</p>
              <h3>Scrub tracks, expand today&apos;s agenda, and check your camera before joining.</h3>
              <p>
                Atmospheric blurred album-art cards pull dominant colors straight from
                what&apos;s playing across Apple Music, Spotify, and browser tabs via the
                zero-setup media bridge and Companion Extension. Before a call, tap the
                Camera Mirror right in the top band to check lighting and mic status.
              </p>
              <ul className="story__points">
                <li>Interactive timeline scrubbing, remaining-time toggle, and inline audio output picker</li>
                <li>Pre-meeting Camera Mirror with camera cycling and synced live mic mute button</li>
                <li>Expandable today&apos;s calendar agenda with one-click Zoom, Meet, Teams &amp; Webex links</li>
              </ul>
            </div>

            <MediaMirrorShowcase />
          </article>

          <article className="story story--productivity">
            <div className="story__copy">
              <p className="label">04 · Capture, clipboard &amp; shelf</p>
              <h3>Catch the thought. Clean the link. AirDrop the file.</h3>
              <p>
                Quick Capture saves notes and links above any app with optional on-device
                Apple Intelligence tags and action checklists. Session-only Clipboard history
                adds ⌘1–⌘9 quick-copy, pinned filtering, and one-click UTM tracking removal,
                while the Drop Shelf holds files, links and snippets for Quick Look and AirDrop.
              </p>
              <ul className="story__points">
                <li>On-device Apple Intelligence capture enhancement with expandable action items</li>
                <li>Memory-only clipboard with ⌘1–⌘9 shortcuts and one-click clean URL stripping</li>
                <li>Drag-and-drop shelf with Quick Look preview, direct AirDrop, and macOS Share Sheet</li>
              </ul>
            </div>

            <WorkflowShowcase />
          </article>

          <article className="story story--buddy">
            <div className="story__copy">
              <p className="label">05 · Wellness buddy</p>
              <h3>A tiny plant that wants you to take a break.</h3>
              <p>
                Your buddy wilts the longer you work without stepping away, and perks up
                when you rest your eyes or drink a glass of water. No alarms to swipe away:
                when a break is due, the drooping buddy quietly appears beside the notch.
              </p>
              <ul className="story__points">
                <li>Daily water and break goals, streaks, and six unlockable milestone badges</li>
                <li>Follows your pointer and hops with hearts whenever you click to say hi</li>
                <li>Reads only idle time since your last keystroke — zero permissions required</li>
              </ul>
            </div>

            <BuddyShowcase />
          </article>

          <article className="story story--personalize">
            <div className="story__copy">
              <p className="label">06 · Liquid Glass &amp; Floating Island</p>
              <h3>Sculpted obsidian glass for notched and external displays alike.</h3>
              <p>
                Switch between Liquid Glass behind-window vibrancy, Soft Gradient, Accent
                Tint, or Pure Black. On external monitors or pre-2021 Macs, detach into a
                Floating Island capsule with full specular rims and centered media titles,
                or automate layouts with Smart Profiles.
              </p>
              <ul className="story__points">
                <li>Four native materials including Liquid Glass with recessed glass tab channel</li>
                <li>Detached Floating Island mode + sub-point camera-fit calibration for scaled displays</li>
                <li>Automatic Smart Profiles for Work, Meeting, Media and Gaming contexts</li>
              </ul>
            </div>

            <AppearanceShowcase />
          </article>
        </div>
      </div>
    </section>
  );
}
