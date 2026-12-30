'use client';

import { useState } from 'react';

const BREW_COMMAND = 'brew install --cask rithybondeth/bondex-notch/bondex-notch';

export default function BrewInstallPill({ compact = false }: { compact?: boolean }) {
  const [copied, setCopied] = useState(false);

  const copy = () => {
    navigator.clipboard?.writeText(BREW_COMMAND).catch(() => undefined);
    setCopied(true);
    window.setTimeout(() => setCopied(false), 1800);
  };

  return (
    <button
      type="button"
      className={`brew-pill${compact ? ' is-compact' : ''}${copied ? ' is-copied' : ''}`}
      onClick={copy}
      title="Copy Homebrew install command"
      aria-label={copied ? 'Copied Homebrew command' : 'Copy Homebrew install command'}
    >
      <span className="brew-pill__prompt" aria-hidden="true">$</span>
      <code>{BREW_COMMAND}</code>
      <span className="brew-pill__action">{copied ? 'Copied ✓' : 'Copy'}</span>
    </button>
  );
}
