'use client';

import { useState } from 'react';
import { buildNotchPath } from '@/components/panel/notchPath';
import { STATE_SCALE, panelStates } from '@/content/site';

/**
 * The three states drawn to scale using the exact NotchShape cubic Bézier
 * silhouette, with a live toggle between Hardware Notch and Floating Island.
 */
export default function States() {
  const [floating, setFloating] = useState(false);

  return (
    <section id="how" className="section">
      <div className="wrap">
        <header className="head head--center">
          <p className="label label--light">One fluid silhouette</p>
          <h2 className="title title--light">Three states, drawn to scale</h2>
          <p className="lede lede--light">
            One continuous shape that springs effortlessly from hardware bezel — or
            detaches into a Floating Island capsule on external monitors.
          </p>

          <div className="states-toggle" role="group" aria-label="Notch silhouette preview">
            <button
              type="button"
              className={!floating ? 'is-active' : undefined}
              aria-pressed={!floating}
              onClick={() => setFloating(false)}
            >
              Hardware Notch
            </button>
            <button
              type="button"
              className={floating ? 'is-active' : undefined}
              aria-pressed={floating}
              onClick={() => setFloating(true)}
            >
              Floating Island
            </button>
          </div>
        </header>

        <ol className="states">
          {panelStates.map(({ id, title, body, width, height, radius }) => {
            const scaledW = Math.round(width * STATE_SCALE);
            const scaledH = Math.round(height * STATE_SCALE);
            const scaledR = floating && id !== 'expanded' ? scaledH / 2 : radius * STATE_SCALE;
            const scaledFlare = floating ? 0 : 11 * STATE_SCALE;
            const geom = buildNotchPath(scaledW, scaledH, scaledFlare, scaledR, floating);

            return (
              <li className="state" key={id}>
                <div className={`state__art${floating ? ' is-floating' : ''}`} aria-hidden="true">
                  <span className="state__menubar" />
                  <div
                    className={`mini-wrap${floating ? ' is-floating' : ''}`}
                    style={{ width: geom.totalWidth, height: geom.height }}
                  >
                    <svg
                      width={geom.totalWidth}
                      height={geom.height}
                      viewBox={`0 0 ${geom.totalWidth} ${geom.height}`}
                      className="mini-svg"
                    >
                      <defs>
                        <clipPath id={`mini-clip-${id}`}>
                          <path d={geom.fillPath} />
                        </clipPath>
                        <linearGradient id={`mini-fill-${id}`} x1="0" y1="0" x2="0" y2="1">
                          <stop offset="0%" stopColor="#04050a" />
                          <stop offset="100%" stopColor="#0c101b" />
                        </linearGradient>
                        <linearGradient id={`mini-rim-${id}`} x1="0" y1="0" x2="0" y2="1">
                          <stop offset="0%" stopColor="#ffffff" stopOpacity={floating ? '0.32' : '0.06'} />
                          <stop offset="100%" stopColor="#3cc1f6" stopOpacity="0.45" />
                        </linearGradient>
                      </defs>
                      <path d={geom.fillPath} fill={`url(#mini-fill-${id})`} />
                      <path
                        d={geom.rimPath}
                        clipPath={`url(#mini-clip-${id})`}
                        fill="none"
                        stroke={`url(#mini-rim-${id})`}
                        strokeWidth="2"
                        strokeLinecap="butt"
                        strokeLinejoin="round"
                      />
                    </svg>
                    {id === 'peek' && (
                      <span className="mini__peek-dots" style={{ left: geom.flare + 6, right: geom.flare + 6 }}>
                        <i />
                        <em />
                      </span>
                    )}
                    {id === 'expanded' && (
                      <span className="mini__expanded-glow" style={{ left: geom.flare + 10, right: geom.flare + 10 }} />
                    )}
                  </div>
                </div>
                <h3>{title}</h3>
                <p>{body}</p>
              </li>
            );
          })}
        </ol>

        <div className="callout">
          <p className="label">Multi-display &amp; calibration</p>
          <h3>Notched MacBook or 5K external display — pixel-aligned everywhere.</h3>
          <p>
            On notched MacBooks, Bondex hugs the physical camera housing and even offers
            sub-point Camera-Fit calibration for scaled resolutions. On external displays
            and pre-2021 Macs, it draws an attached bezel pill or detached Floating Island
            that follows your pointer, respects fullscreen apps and Mission Control, and
            re-measures automatically whenever your displays change.
          </p>
        </div>
      </div>
    </section>
  );
}
