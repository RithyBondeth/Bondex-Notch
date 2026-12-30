'use client';

import { type CSSProperties, useRef, useState } from 'react';
import { ACCENTS, AGENTS } from './panel/model';
import { PixelMark } from './panel/marks';
import NotchSurface, { type SurfaceState, peekFor } from './panel/NotchSurface';
import useFitZoom from './panel/useFitZoom';
import { useDemo } from './panel/useDemo';

/**
 * Interactive AI coding agent & usage playground: all 7 official agents,
 * overlapping multi-agent logo stack in the compact peek, inline Live Notch
 * Switcher, and 3-provider usage dashboard (Claude, Codex, Antigravity).
 */
export default function AgentPlayground() {
  const [run, setRun] = useState(0);
  return <Playground key={run} onReset={() => setRun((current) => current + 1)} />;
}

function Playground({ onReset }: { onReset: () => void }) {
  const { setRoot, ...demo } = useDemo({
    agents: ['claude', 'codex', 'antigravity'],
    build: true,
    meeting: false,
    initialStyle: 'glass',
    initialAccent: 'ocean',
  });
  const [state, setState] = useState<SurfaceState>('expanded');
  const stage = useRef<HTMLDivElement>(null);
  const zoom = useFitZoom(stage, 580);

  const idle: SurfaceState = peekFor(demo) ? 'peek' : 'collapsed';
  const shown: SurfaceState = state === 'expanded' ? 'expanded' : idle;
  const open = () => setState('expanded');
  const show = (tab: Parameters<typeof demo.setTab>[0]) => {
    demo.closePalette();
    demo.closeCameraMirror();
    demo.setSettingsOpen(false);
    demo.setTab(tab);
    open();
  };

  return (
    <div ref={setRoot} className="product-shot product-shot--agents real-product" style={{ '--demo-accent': demo.accentHex } as CSSProperties} aria-label="Interactive Bondex Notch AI Agents demo">
      <div className="real-demo-top">
        <span className="real-demo-top__status">
          <i />
          <span>
            <b>Live AI Agent Lab</b>
            <small>7 official agents · auto-sync hooks · local logs</small>
          </span>
        </span>
        <div className="real-demo-top__btns">
          <button
            type="button"
            className={shown !== 'expanded' ? 'is-active' : undefined}
            onClick={() => setState((s) => (s === 'expanded' ? 'peek' : 'expanded'))}
          >
            {shown === 'expanded' ? 'Preview Peek' : 'Expand Panel'}
          </button>
          <button type="button" onClick={onReset}>↺ Reset</button>
        </div>
      </div>

      <div className="real-stage" ref={stage}>
        <div className="real-stage__notch" style={{ zoom }}>
          <NotchSurface
            demo={demo}
            state={shown}
            onClose={() => {
              demo.closePalette();
              setState('peek');
            }}
            onClick={() => {
              if (shown !== 'expanded') open();
            }}
            onKeyDown={(event) => {
              if (event.key === 'Escape' && demo.paletteOpen) demo.closePalette();
            }}
            onDropFiles={(names) => {
              demo.addToShelf(names);
              show('shelf');
            }}
          />
        </div>
        {shown !== 'expanded' && (
          <button type="button" className="real-stage__reopen" onClick={open}>
            Click the notch to expand · showing compact overlapping logo stack
          </button>
        )}
      </div>

      <div className="real-controls" aria-label="Agent demo controls">
        <div className="real-control-block real-control-block--agents">
          <span className="real-control-label">Active coding agents (toggle to stack up to 3 logos in peek)</span>
          <div className="real-agent-toggles real-agent-toggles--seven">
            {AGENTS.map((agent) => {
              const on = demo.agents.some((item) => item.id === agent.id);
              return (
                <button
                  type="button"
                  aria-pressed={on}
                  className={on ? 'is-active' : ''}
                  onClick={() => demo.toggleAgent(agent.id)}
                  key={agent.id}
                >
                  <PixelMark id={agent.id} width={12} />
                  <span>{agent.name}</span>
                </button>
              );
            })}
            <button
              type="button"
              aria-pressed={demo.hasAttention}
              className={`real-needs-you${demo.hasAttention ? ' is-active' : ''}`}
              onClick={demo.toggleAttention}
            >
              Needs you
            </button>
          </div>
        </div>

        <div className="real-control-block real-control-block--actions">
          <span className="real-control-label">Explore views</span>
          <div>
            <button type="button" className={demo.tab === 'home' && shown === 'expanded' ? 'is-active' : undefined} onClick={() => show('home')}>Live Home</button>
            <button type="button" className={demo.tab === 'agents' && shown === 'expanded' ? 'is-active' : undefined} onClick={() => show('agents')}>Usage &amp; Limits</button>
            <button type="button" onClick={() => { demo.runBuild(); show('live'); }}>Run build</button>
            <button type="button" onClick={() => { open(); demo.openPalette(); }}>Commands</button>
          </div>
        </div>

        <div className="real-control-block real-control-block--accent">
          <span className="real-control-label">Accent</span>
          <span className="real-swatches" role="group" aria-label="Accent colour">
            {ACCENTS.map((accent) => (
              <button
                type="button"
                className={demo.accent === accent.id ? 'is-active' : ''}
                aria-pressed={demo.accent === accent.id}
                style={{ '--swatch': accent.hex } as CSSProperties}
                onClick={() => { demo.selectProfile(null); demo.setAccent(accent.id); }}
                aria-label={`${accent.name} accent`}
                title={accent.name}
                key={accent.id}
              />
            ))}
          </span>
        </div>
      </div>

      <p className="real-demo-note">
        Click any agent row to jump to its IDE · Hover bars in Usage to scrub · Pin active peeks with the bottom Notch bar
      </p>
    </div>
  );
}
