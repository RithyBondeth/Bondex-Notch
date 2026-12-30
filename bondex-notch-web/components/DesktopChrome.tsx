'use client';

import Image from 'next/image';

/* Furniture for the mock desktop the demo panel sits on: a menu bar that
   mirrors live notch hardware state (DND, Keep Awake, Mic Mute), desktop
   widgets, and an interactive macOS Dock that opens the matching notch view. */

const MENUS = ['File', 'Edit', 'View', 'Go', 'Window', 'Help'];

export function Menubar({
  dndActive = false,
  keepAwake = false,
  micMuted = false,
  onOpenControlCenter,
}: {
  dndActive?: boolean;
  keepAwake?: boolean;
  micMuted?: boolean;
  onOpenControlCenter?: () => void;
}) {
  return (
    <div className="menubar" aria-hidden="true">
      <div className="menubar__group">
        <b>Finder</b>
        {MENUS.map((m) => (
          <span key={m}>{m}</span>
        ))}
      </div>
      <div className="menubar__group menubar__group--right">
        {micMuted && <span className="menubar__pill is-danger">Mic muted</span>}
        {keepAwake && <span className="menubar__pill is-amber">Awake</span>}
        {dndActive && <span className="menubar__pill is-violet">DND</span>}
        <span className="menubar__icon" data-icon="battery" />
        <span className="menubar__icon" data-icon="wifi" />
        <span className="menubar__icon" data-icon="search" />
        <button
          type="button"
          className="menubar__btn"
          tabIndex={-1}
          title="Open System controls in Bondex Notch"
          onClick={onOpenControlCenter}
        >
          <span className="menubar__icon" data-icon="control" />
        </button>
        <span className="menubar__clock">Wed 2:53 PM</span>
      </div>
    </div>
  );
}

export type DockAction = 'shelf' | 'music' | 'capture' | 'agents' | 'settings' | 'mirror';

const DOCK_APPS: Array<{ id: string; label: string; icon: string; running?: boolean; action?: DockAction }> = [
  { id: 'finder', label: 'Open Shelf in Notch', icon: '/macos-icons/finder.png', running: true, action: 'shelf' },
  { id: 'safari', label: 'Browser Media Bridge', icon: '/macos-icons/safari.png', action: 'music' },
  { id: 'mail', label: 'Mail', icon: '/macos-icons/mail.png' },
  { id: 'notes', label: 'Open Quick Capture', icon: '/macos-icons/notes.png', action: 'capture' },
  { id: 'music', label: 'Open Music Player', icon: '/macos-icons/music.png', running: true, action: 'music' },
  { id: 'photos', label: 'Open Camera Mirror', icon: '/macos-icons/photos.png', action: 'mirror' },
  { id: 'terminal', label: 'Open AI Agents', icon: '/macos-icons/terminal.png', running: true, action: 'agents' },
  { id: 'settings', label: 'Open Notch Appearance', icon: '/macos-icons/settings.png', action: 'settings' },
];

export function Dock({ onSelect }: { onSelect?: (action: DockAction) => void }) {
  return (
    <div className="dock" aria-label="Interactive mock desktop Dock">
      {DOCK_APPS.map(({ id, label, icon, running, action }) => (
        action && onSelect ? (
          <button
            key={id}
            type="button"
            className={`dock__app${running ? ' is-running' : ''} is-interactive`}
            title={label}
            aria-label={label}
            onClick={(event) => {
              event.stopPropagation();
              onSelect(action);
            }}
          >
            <Image src={icon} alt="" width={68} height={68} />
          </button>
        ) : (
          <span key={id} className={`dock__app${running ? ' is-running' : ''}`} aria-hidden="true">
            <Image src={icon} alt="" width={68} height={68} />
          </span>
        )
      ))}
      <span className="dock__sep" aria-hidden="true" />
      <span className="dock__app dock__app--trash" aria-hidden="true">
        <Image src="/macos-icons/trash.png" alt="" width={68} height={68} />
      </span>
    </div>
  );
}

export function DesktopWidgets() {
  return (
    <div className="widgets" aria-hidden="true">
      <div className="widget widget--date">
        <span className="widget__label">Wednesday</span>
        <span className="widget__date">30</span>
      </div>
      <div className="widget widget--weather">
        <span className="widget__label">Phnom Penh</span>
        <span className="widget__temp">31°</span>
        <span className="widget__sub">Humid · 33° / 26°</span>
      </div>
    </div>
  );
}
