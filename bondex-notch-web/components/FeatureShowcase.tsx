import AgentPlayground from './AgentPlayground';
import {
  AppearanceShowcase, BuddyShowcase, MediaMirrorShowcase, SystemShowcase, WorkflowShowcase,
} from './ShowcaseDemos';

const trustItems = [
  ['14 Notch Themes', 'Classic · Pixel · Hero · Royal'],
  ['7 AI Agents', 'Official logos + hooks'],
  ['Liquid Glass', 'Vibrancy + Floating Island'],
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
            Every demo below runs the exact layout, 14 themes, controls, hardware HUDs, and
            state machine of Bondex Notch — zero static mockups.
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

          <article id="themes" className="story story--personalize">
            <div className="story__copy">
              <p className="label">02 · 14 Full-Notch Theme Styles</p>
              <h3>One notch. Fourteen worlds — from Classic Dark to 8-Bit Pixel &amp; Royal Silk.</h3>
              <p>
                Every theme transforms the entire notch — backdrop art, light or dark glass,
                card geometry, typography, recessed tab tray, and matching Wellness Buddy
                skin. Keep the true-black Classic Dark bezel match, switch into 4 retro
                Pixel &amp; 8-Bit worlds, or explore Hero, Royal and Cozy collections —
                attached to your MacBook notch or detached as a Floating Island.
              </p>
              <ul className="story__points">
                <li>5 curated collections: Minimal &amp; Pro, Pixel &amp; 8-Bit, Hero &amp; Sci-Fi, Royal &amp; Aesthetic, Cozy &amp; Nature</li>
                <li>14 theme-matched Wellness Buddy skins plus Liquid Glass, Floating Island &amp; Smart Profiles</li>
                <li>Switch instantly from Settings, Menu Bar, right-click menu, or Command Palette</li>
              </ul>
            </div>

            <AppearanceShowcase />
          </article>

          <article className="story story--media">
            <div className="story__copy">
              <p className="label">03 · Hardware controls + HUDs</p>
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
              <p className="label">04 · Media, meetings &amp; mirror</p>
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
              <p className="label">05 · Capture, clipboard &amp; shelf</p>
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
              <p className="label">06 · Wellness buddy</p>
              <h3>A tiny companion that wants you to take a break.</h3>
              <p>
                Your buddy wilts the longer you work without stepping away, and perks up
                when you rest your eyes or drink a glass of water. Pairs automatically with
                14 custom theme skins — from 8-Bit Pixel Pet and Reactor Droid to Starlight
                Tiara and Matcha Sprout.
              </p>
              <ul className="story__points">
                <li>Daily water and break goals, streaks, 14 theme skins, and six unlockable badges</li>
                <li>Follows your pointer and hops with hearts whenever you click to say hi</li>
                <li>Reads only idle time since your last keystroke — zero permissions required</li>
              </ul>
            </div>

            <BuddyShowcase />
          </article>
        </div>
      </div>
    </section>
  );
}
