'use client';

import { type CSSProperties, useId, useRef, useState } from 'react';
import {
  type PrivacyActivityState,
  ACCENTS, AUDIO_INPUT_DEVICES, AUDIO_OUTPUT_DEVICES, HUD_TINTS, PANEL_STYLES, PROFILES, THEME_STYLES,
} from './model';
import Sym from './Symbol';
import { type Demo } from './useDemo';

const css = (values: Record<string, string | number>) => values as CSSProperties;

/* ── Privacy Activity Marks · NotchComponents.PrivacyActivityMarks ── */

export function PrivacyMarks({ state }: { state: PrivacyActivityState }) {
  return (
    <span className="ap-privacy-marks">
      {state.cameraActive && (
        <span className="ap-privacy-mark" style={css({ '--tint': '#40d17a' })} title="Camera in use">
          <Sym name="video.fill" size={8.5} />
        </span>
      )}
      {state.microphoneActive && (
        <span className="ap-privacy-mark" style={css({ '--tint': '#ff9429' })} title="Microphone in use">
          <Sym name="mic.fill" size={8.5} />
        </span>
      )}
    </span>
  );
}

/* ── Rolling Sparkline · NotchComponents.SparklineView ───── */

export function Sparkline({
  values,
  tint,
  maxValue = 1,
  dynamicFloor = 0.55,
}: {
  values: number[];
  tint: string;
  maxValue?: number | null;
  dynamicFloor?: number;
}) {
  const gradId = useId();
  const width = 96;
  const height = 16;
  const peak = maxValue ?? Math.max(...values, dynamicFloor);
  const denom = Math.max(peak, 0.0001);
  const topPad = 2.5;
  const bottomPad = 1.5;
  const usable = height - topPad - bottomPad;
  const step = width / Math.max(values.length - 1, 1);

  const pts = values.map((v, i) => ({
    x: i * step,
    y: topPad + usable * (1 - Math.min(Math.max(v / denom, 0), 1)),
  }));

  let lineD = `M${pts[0].x.toFixed(1)} ${pts[0].y.toFixed(1)}`;
  for (let i = 1; i < pts.length; i += 1) {
    const prev = pts[i - 1];
    const curr = pts[i];
    const midX = ((prev.x + curr.x) / 2).toFixed(1);
    lineD += ` C${midX} ${prev.y.toFixed(1)} ${midX} ${curr.y.toFixed(1)} ${curr.x.toFixed(1)} ${curr.y.toFixed(1)}`;
  }
  const last = pts[pts.length - 1];
  const areaD = `${lineD} L${last.x.toFixed(1)} ${height} L${pts[0].x.toFixed(1)} ${height} Z`;

  return (
    <svg className="ap-sparkline" viewBox={`0 0 ${width} ${height}`} preserveAspectRatio="none" aria-hidden="true">
      <defs>
        <linearGradient id={gradId} x1="0" y1="0" x2="0" y2="1">
          <stop offset="0%" stopColor={tint} stopOpacity="0.35" />
          <stop offset="78%" stopColor={tint} stopOpacity="0.06" />
          <stop offset="100%" stopColor={tint} stopOpacity="0" />
        </linearGradient>
      </defs>
      <path d={areaD} fill={`url(#${gradId})`} />
      <path d={lineD} fill="none" stroke={tint} strokeWidth="1.5" strokeLinecap="round" strokeLinejoin="round" />
      <circle cx={last.x} cy={last.y} r="2.2" fill={tint} />
    </svg>
  );
}

/* ── Interactive Drag Slider · ScrubBar / Volume / Input / Brightness ── */

export function InteractiveSlider({
  value,
  tint,
  label,
  muted = false,
  onChange,
  onCommit,
}: {
  value: number;
  tint: string;
  label: string;
  muted?: boolean;
  onChange: (fraction: number) => void;
  onCommit?: (fraction: number) => void;
}) {
  const trackRef = useRef<HTMLDivElement>(null);
  const [dragging, setDragging] = useState(false);
  const clamped = muted ? 0 : Math.min(Math.max(value, 0), 1);

  const fractionFor = (clientX: number) => {
    const rect = trackRef.current?.getBoundingClientRect();
    if (!rect || rect.width <= 0) return clamped;
    return Math.min(Math.max((clientX - rect.left) / rect.width, 0), 1);
  };

  return (
    <div
      ref={trackRef}
      className={`ap-slider${dragging ? ' is-dragging' : ''}${muted ? ' is-muted' : ''}`}
      style={css({ '--tint': tint })}
      role="slider"
      tabIndex={0}
      aria-label={label}
      aria-valuemin={0}
      aria-valuemax={100}
      aria-valuenow={Math.round(clamped * 100)}
      onClick={(event) => event.stopPropagation()}
      onPointerDown={(event) => {
        event.stopPropagation();
        event.currentTarget.setPointerCapture(event.pointerId);
        setDragging(true);
        onChange(fractionFor(event.clientX));
      }}
      onPointerMove={(event) => {
        if (!dragging) return;
        onChange(fractionFor(event.clientX));
      }}
      onPointerUp={(event) => {
        if (!dragging) return;
        setDragging(false);
        const target = fractionFor(event.clientX);
        onChange(target);
        onCommit?.(target);
      }}
      onKeyDown={(event) => {
        if (event.key === 'ArrowRight') { event.preventDefault(); onChange(Math.min(clamped + 0.06, 1)); }
        else if (event.key === 'ArrowLeft') { event.preventDefault(); onChange(Math.max(clamped - 0.06, 0)); }
      }}
    >
      <span className="ap-slider__rail">
        <i style={{ width: `${clamped * 100}%` }} />
      </span>
      <span className="ap-slider__thumb" style={{ left: `calc(${clamped * 100}% - 5px)` }} />
    </div>
  );
}

/* ── Audio Output Strip · AudioOutputStrip.swift ─────────── */

export function AudioOutputStrip({ demo, pickerFixed = false }: { demo: Demo; pickerFixed?: boolean }) {
  const [open, setOpen] = useState(false);
  const current = AUDIO_OUTPUT_DEVICES.find((d) => d.id === demo.outputDeviceId) ?? AUDIO_OUTPUT_DEVICES[0];
  const effectiveVol = demo.outputMuted ? 0 : demo.volume;
  const speakerSymbol = demo.outputMuted || effectiveVol <= 0.001
    ? 'speaker.slash.fill'
    : effectiveVol < 0.34
      ? 'speaker.wave.1.fill'
      : effectiveVol < 0.67
        ? 'speaker.wave.2.fill'
        : 'speaker.wave.3.fill';

  return (
    <div className="ap-hw-strip">
      <div className="ap-hw-strip__row">
        <button
          type="button"
          className="ap-hw-icon-btn"
          aria-label={demo.outputMuted ? 'Unmute audio' : 'Mute audio'}
          title={demo.outputMuted ? 'Unmute' : 'Mute'}
          onClick={(event) => { event.stopPropagation(); demo.toggleOutputMute(false); }}
        >
          <Sym name={speakerSymbol} size={10} />
        </button>

        <InteractiveSlider
          value={demo.volume}
          muted={demo.outputMuted}
          tint={demo.accentHex}
          label="Output volume"
          onChange={(fraction) => demo.setVolume(fraction, false)}
        />

        <span className="ap-hw-strip__pct ap-digits">
          {demo.outputMuted ? 'Muted' : `${Math.round(effectiveVol * 100)}%`}
        </span>

        <button
          type="button"
          className={`ap-hw-picker${open ? ' is-open' : ''}${pickerFixed ? ' is-fixed' : ''}`}
          aria-expanded={open}
          onClick={(event) => { event.stopPropagation(); setOpen((v) => !v); }}
        >
          <Sym name={current.symbol} size={9} className="ap-accent" />
          <span>{current.name}</span>
          <Sym name="chevron.down" size={7.5} className="ap-hw-picker__chev" />
        </button>
      </div>

      {open && (
        <div className="ap-hw-drawer">
          {AUDIO_OUTPUT_DEVICES.map((device) => {
            const active = device.id === demo.outputDeviceId;
            return (
              <button
                key={device.id}
                type="button"
                className={`ap-hw-device${active ? ' is-active' : ''}`}
                onClick={(event) => {
                  event.stopPropagation();
                  demo.selectOutputDevice(device.id);
                  setOpen(false);
                }}
              >
                <span className="ap-hw-device__icon"><Sym name={device.symbol} size={9.5} /></span>
                <span>{device.name}</span>
                <span className="ap-spacer" />
                {active && <Sym name="checkmark" size={8.5} className="ap-accent" />}
              </button>
            );
          })}
        </div>
      )}
    </div>
  );
}

/* ── Audio Input / Mic Strip · AudioInputStrip.swift ─────── */

export function AudioInputStrip({ demo, pickerFixed = false }: { demo: Demo; pickerFixed?: boolean }) {
  const [open, setOpen] = useState(false);
  const current = AUDIO_INPUT_DEVICES.find((d) => d.id === demo.inputDeviceId) ?? AUDIO_INPUT_DEVICES[0];
  const effectiveVol = demo.micMuted ? 0 : demo.inputVolume;

  return (
    <div className="ap-hw-strip">
      <div className="ap-hw-strip__row">
        <button
          type="button"
          className={`ap-hw-icon-btn${demo.micMuted ? ' is-mic-muted' : ''}`}
          aria-label={demo.micMuted ? 'Unmute microphone' : 'Mute microphone'}
          title={demo.micMuted ? 'Unmute microphone' : 'Mute microphone'}
          onClick={(event) => { event.stopPropagation(); demo.toggleMicMute(false); }}
        >
          <Sym name={demo.micMuted ? 'mic.slash.fill' : 'mic.fill'} size={10} />
        </button>

        <InteractiveSlider
          value={demo.inputVolume}
          muted={demo.micMuted}
          tint={demo.micMuted ? HUD_TINTS.micMuted : HUD_TINTS.charging}
          label="Microphone input level"
          onChange={demo.setInputVolume}
        />

        <span className={`ap-hw-strip__pct ap-digits${demo.micMuted ? ' is-mic-muted' : ''}`}>
          {demo.micMuted ? 'Muted' : `${Math.round(effectiveVol * 100)}%`}
        </span>

        <button
          type="button"
          className={`ap-hw-picker${open ? ' is-open' : ''}${pickerFixed ? ' is-fixed' : ''}`}
          aria-expanded={open}
          onClick={(event) => { event.stopPropagation(); setOpen((v) => !v); }}
        >
          <Sym name={current.symbol} size={9} className={demo.micMuted ? 'ap-mic-muted-tint' : 'ap-charging-tint'} />
          <span>{current.name}</span>
          <Sym name="chevron.down" size={7.5} className="ap-hw-picker__chev" />
        </button>
      </div>

      {open && (
        <div className="ap-hw-drawer">
          {AUDIO_INPUT_DEVICES.map((device) => {
            const active = device.id === demo.inputDeviceId;
            return (
              <button
                key={device.id}
                type="button"
                className={`ap-hw-device${active ? ' is-active' : ''}`}
                style={css({ '--accent': HUD_TINTS.charging })}
                onClick={(event) => {
                  event.stopPropagation();
                  demo.selectInputDevice(device.id);
                  setOpen(false);
                }}
              >
                <span className="ap-hw-device__icon"><Sym name={device.symbol} size={9.5} /></span>
                <span>{device.name}</span>
                <span className="ap-spacer" />
                {active && <Sym name="checkmark" size={8.5} className="ap-charging-tint" />}
              </button>
            );
          })}
        </div>
      )}
    </div>
  );
}

/* ── Display Brightness Strip · BrightnessControlStrip ───── */

export function BrightnessStrip({ demo }: { demo: Demo }) {
  const pct = Math.round(demo.brightness * 100);
  return (
    <div className="ap-hw-strip">
      <div className="ap-hw-strip__row">
        <span className="ap-hw-sun" style={css({ '--tint': HUD_TINTS.brightness })}>
          <Sym name={demo.brightness < 0.4 ? 'sun.min.fill' : 'sun.max.fill'} size={10} />
        </span>

        <InteractiveSlider
          value={demo.brightness}
          tint={HUD_TINTS.brightness}
          label="Display brightness"
          onChange={(fraction) => demo.setBrightness(Math.max(fraction, 0.2), false)}
        />

        <span className="ap-hw-strip__pct ap-digits">{pct}%</span>
      </div>
    </div>
  );
}

/* ── Control Center Quick Toggles · SystemQuickTogglesRow ── */

export function SystemQuickTogglesRow({ demo }: { demo: Demo }) {
  const [btOpen, setBtOpen] = useState(false);
  const connected = demo.bluetoothDevices.filter((d) => d.connected);
  const btSub = demo.busyBluetoothIds.size > 0
    ? 'Updating…'
    : connected.length === 1
      ? connected[0].name
      : connected.length > 1
        ? `${connected.length} connected`
        : 'On';

  return (
    <div className="ap-stack">
      <div className="ap-quick-toggles">
        <button
          type="button"
          className={`ap-quick-pill${connected.length > 0 || btOpen ? ' is-active' : ''}`}
          style={css({ '--tint': HUD_TINTS.bluetooth })}
          aria-expanded={btOpen}
          onClick={(event) => { event.stopPropagation(); setBtOpen((v) => !v); }}
        >
          <span className="ap-quick-pill__orb">
            <Sym name={connected[0]?.symbol ?? 'dot.radiowaves.left.and.right'} size={10.5} />
          </span>
          <span className="ap-text">
            <b>Bluetooth</b>
            <small>{btSub}</small>
          </span>
          <Sym name="chevron.down" size={8} className={`ap-quick-pill__chev${btOpen ? ' is-open' : ''}`} />
        </button>

        <button
          type="button"
          className={`ap-quick-pill${demo.dndActive ? ' is-active' : ''}`}
          style={css({ '--tint': HUD_TINTS.focusMode })}
          aria-pressed={demo.dndActive}
          onClick={(event) => { event.stopPropagation(); demo.toggleDnd(false); }}
        >
          <span className="ap-quick-pill__orb">
            <Sym name={demo.dndActive ? 'moon.fill' : 'moon'} size={10.5} />
          </span>
          <span className="ap-text">
            <b>Do Not Disturb</b>
            <small>{demo.dndActive ? 'On' : 'Off'}</small>
          </span>
        </button>

        <button
          type="button"
          className={`ap-quick-pill${demo.keepAwake.active ? ' is-active' : ''}`}
          style={css({ '--tint': HUD_TINTS.attention })}
          aria-pressed={demo.keepAwake.active}
          onClick={(event) => { event.stopPropagation(); demo.toggleKeepAwake(undefined, false); }}
        >
          <span className="ap-quick-pill__orb">
            <Sym name={demo.keepAwake.active ? 'cup.and.saucer.fill' : 'cup.and.saucer'} size={10.5} />
          </span>
          <span className="ap-text">
            <b>Keep Awake</b>
            <small>{demo.keepAwake.active ? demo.keepAwake.label : 'Off'}</small>
          </span>
        </button>
      </div>

      {btOpen && (
        <div className="ap-card ap-card--tinted ap-bt-drawer" style={css({ '--card-tint': HUD_TINTS.bluetooth })}>
          <div className="ap-bt-drawer__head">
            <Sym name="dot.radiowaves.left.and.right" size={9} />
            <b>Bluetooth devices</b>
            <span className="ap-spacer" />
            <small>{connected.length} connected</small>
          </div>
          <div className="ap-bt-drawer__list">
            {demo.bluetoothDevices.map((device) => {
              const busy = demo.busyBluetoothIds.has(device.id);
              return (
                <button
                  key={device.id}
                  type="button"
                  disabled={busy}
                  className={`ap-bt-row${device.connected ? ' is-connected' : ''}`}
                  onClick={(event) => {
                    event.stopPropagation();
                    demo.toggleBluetoothDevice(device.id);
                  }}
                >
                  <span className="ap-bt-row__orb"><Sym name={device.symbol} size={9.5} /></span>
                  <span className="ap-text">
                    <b>{device.name}</b>
                    <small>
                      {busy
                        ? (device.connected ? 'Disconnecting…' : 'Connecting…')
                        : device.connected
                          ? `Connected${device.battery ? ` · ${device.battery}%` : ''}`
                          : 'Paired'}
                    </small>
                  </span>
                  <span className="ap-bt-row__pill">
                    {busy ? '…' : device.connected ? 'Connected' : 'Connect'}
                  </span>
                </button>
              );
            })}
          </div>
        </div>
      )}
    </div>
  );
}

/* ── Pre-Meeting Camera Mirror · CameraMirrorCard.swift ──── */

export function CameraMirrorCard({ demo }: { demo: Demo }) {
  const [studioLight, setStudioLight] = useState<'studio' | 'warm' | 'cool'>('studio');

  return (
    <div className={`ap-mirror ap-mirror--${studioLight}`} role="region" aria-label="Pre-meeting camera mirror">
      <div className="ap-mirror__backdrop" aria-hidden="true">
        <div className="ap-mirror__grid" />
        <div className="ap-mirror__halo" />
        <div className="ap-mirror__subject">
          <span className="ap-mirror__avatar">
            <Sym name="person.crop.circle.fill" size={42} />
          </span>
          <b>Live mirrored preview</b>
          <small>Local only · {demo.currentCamera.resolution} · nothing is recorded</small>
        </div>
      </div>

      <div className="ap-mirror__bar">
        <span className="ap-mirror__cam-pill">
          <i className="ap-mirror__dot" />
          <span>{demo.currentCamera.name}</span>
        </span>
        <span className="ap-spacer" />

        <button
          type="button"
          className="ap-mirror__btn"
          title="Switch camera"
          aria-label="Switch camera"
          onClick={(event) => { event.stopPropagation(); demo.cycleCamera(); }}
        >
          <Sym name="arrow.triangle.2.circlepath.camera" size={9.5} />
        </button>

        <button
          type="button"
          className={`ap-mirror__mic${demo.micMuted ? ' is-muted' : ''}`}
          onClick={(event) => { event.stopPropagation(); demo.toggleMicMute(false); }}
        >
          <Sym name={demo.micMuted ? 'mic.slash.fill' : 'mic.fill'} size={9} />
          <span>{demo.micMuted ? 'Muted' : 'Mic live'}</span>
        </button>

        <button
          type="button"
          className="ap-mirror__btn"
          title="Close mirror"
          aria-label="Close camera mirror"
          onClick={(event) => { event.stopPropagation(); demo.closeCameraMirror(); }}
        >
          <Sym name="xmark" size={9} />
        </button>
      </div>

      <div className="ap-mirror__footer">
        <span className="ap-mirror__light-chips">
          {(['studio', 'warm', 'cool'] as const).map((preset) => (
            <button
              key={preset}
              type="button"
              className={studioLight === preset ? 'is-selected' : undefined}
              onClick={(event) => { event.stopPropagation(); setStudioLight(preset); }}
            >
              {preset === 'studio' ? 'Studio light' : preset === 'warm' ? 'Warm' : 'Daylight'}
            </button>
          ))}
        </span>
        <span className="ap-mirror__privacy">On-device preview</span>
      </div>
    </div>
  );
}

/* ── Inline Quick Settings · Live Appearance Customizer ──── */

export function QuickSettingsCard({ demo }: { demo: Demo }) {
  return (
    <div className="ap-card ap-settings-inline" role="region" aria-label="Notch appearance settings">
      <div className="ap-settings-inline__head">
        <Sym name="paintbrush.pointed.fill" size={11} className="ap-accent" />
        <b>Appearance &amp; Mode</b>
        <span className="ap-spacer" />
        <button
          type="button"
          className="ap-text-button"
          onClick={(event) => { event.stopPropagation(); demo.setSettingsOpen(false); }}
        >
          Done
        </button>
      </div>

      <div className="ap-settings-inline__group">
        <small>Theme style ({demo.themeMeta.name})</small>
        <div className="ap-settings-inline__pills">
          {THEME_STYLES.slice(0, 10).map((item) => (
            <button
              key={item.id}
              type="button"
              className={demo.themeStyle === item.id ? 'is-active' : undefined}
              onClick={(event) => {
                event.stopPropagation();
                demo.setThemeStyle(item.id);
              }}
            >
              <span
                className="ap-theme-dot"
                style={{ background: `linear-gradient(135deg, ${item.panelTop}, ${item.accentHex})` }}
                aria-hidden="true"
              />
              {item.name}
            </button>
          ))}
        </div>
      </div>

      <div className="ap-settings-inline__grid">
        <div className="ap-settings-inline__group">
          <small>Panel material</small>
          <div className="ap-settings-inline__pills">
            {PANEL_STYLES.map((style) => (
              <button
                key={style.id}
                type="button"
                className={demo.panelStyle === style.id ? 'is-active' : undefined}
                onClick={(event) => {
                  event.stopPropagation();
                  demo.selectProfile(null);
                  demo.setPanelStyle(style.id);
                }}
              >
                {style.name}
              </button>
            ))}
          </div>
        </div>

        <div className="ap-settings-inline__group">
          <small>Silhouette</small>
          <div className="ap-settings-inline__pills">
            <button
              type="button"
              className={demo.silhouette === 'attached' ? 'is-active' : undefined}
              onClick={(event) => { event.stopPropagation(); demo.setSilhouette('attached'); }}
            >
              Hardware notch
            </button>
            <button
              type="button"
              className={demo.silhouette === 'floating' ? 'is-active' : undefined}
              onClick={(event) => { event.stopPropagation(); demo.setSilhouette('floating'); }}
            >
              Floating island
            </button>
          </div>
        </div>

        <div className="ap-settings-inline__group">
          <small>Accent</small>
          <div className="ap-settings-inline__swatches">
            {ACCENTS.map((item) => (
              <button
                key={item.id}
                type="button"
                className={demo.accent === item.id ? 'is-active' : undefined}
                style={css({ '--swatch': item.hex })}
                title={item.name}
                aria-label={`${item.name} accent`}
                onClick={(event) => {
                  event.stopPropagation();
                  demo.selectProfile(null);
                  demo.setAccent(item.id);
                }}
              />
            ))}
          </div>
        </div>

        <div className="ap-settings-inline__group">
          <small>Smart profiles</small>
          <div className="ap-settings-inline__pills">
            {PROFILES.map((item) => (
              <button
                key={item.id}
                type="button"
                className={demo.activeProfile?.id === item.id ? 'is-active' : undefined}
                onClick={(event) => {
                  event.stopPropagation();
                  demo.selectProfile(demo.activeProfile?.id === item.id ? null : item.id);
                }}
              >
                {item.name}
              </button>
            ))}
          </div>
        </div>
      </div>
    </div>
  );
}
