import BrewInstallPill from './BrewInstallPill';
import NotchDemo from './NotchDemo';
import { GITHUB_REPO_URL, LATEST_RELEASE_TAG } from '@/lib/public-config';

export default function Hero() {
  return (
    <section className="hero">
      <div className="wrap">
        <p className="label label--light">
          {LATEST_RELEASE_TAG} · 14 Notch Themes · Liquid Glass · Native Swift 6
        </p>

        {/* The headline opens with a pure CSS animation, so it needs no JS and
            reduced motion lands it on the end state. */}
        <h1 className="hero__title">
          Your Mac&apos;s notch,
          <br />
          <span className="hero__title-b">finally useful.</span>
        </h1>

        <p className="hero__lede">
          Follow 7 AI coding agents, style your notch with 14 themes including Pixel &amp; 8-Bit,
          control volume, brightness, Bluetooth and mic mute, check your camera mirror before
          calls, scrub music, capture notes, and drop files — all inside a Liquid Glass notch
          that melts back when you don&apos;t need it.
        </p>

        <div className="actions">
          <a className="btn" href="/download/">
            Download for Mac
          </a>
          <a className="btn btn--ghost" href={GITHUB_REPO_URL}>
            View source on GitHub
          </a>
        </div>

        <div className="hero__brew">
          <BrewInstallPill compact />
        </div>

        <p className="meta">
          {LATEST_RELEASE_TAG} · macOS 14+ · Apple Silicon &amp; Intel · Free &amp; MIT open source · 100% on-device
        </p>

        <div className="hero__signals" aria-label="Highlights">
          <span><i className="pulse-dot" /> 7 AI coding agents</span>
          <span>✦ 14 Notch &amp; Pixel Themes</span>
          <span>◐ Liquid Glass &amp; Floating Island</span>
          <span>◉ Hardware HUDs &amp; Camera Mirror</span>
        </div>

        <NotchDemo />
      </div>
    </section>
  );
}
