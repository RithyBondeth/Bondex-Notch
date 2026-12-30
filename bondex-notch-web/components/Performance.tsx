const efficiencyFacts = [
  {
    value: '0%',
    label: 'Idle GPU churn',
    detail: 'Equalizer bars and agent orbs run on detached Core Animation layers — zero SwiftUI frame redraws.',
  },
  {
    value: '0',
    label: 'Web runtimes',
    detail: 'Pure Swift 6, SwiftUI and AppKit — no Electron helper, no hidden Chromium tab sitting behind the notch.',
  },
  {
    value: 'Off',
    label: 'Means stopped',
    detail: 'Disable any widget and its service shuts down completely instead of merely hiding its tab.',
  },
  {
    value: 'Local',
    label: 'By default',
    detail: 'Agent usage, clipboard history, captures and Camera Mirror stay 100% on your Mac with zero telemetry.',
  },
];

export default function Performance() {
  return (
    <section id="efficiency" className="section efficiency">
      <div className="wrap">
        <div className="efficiency__panel">
          <div className="efficiency__copy">
            <p className="label">Small footprint</p>
            <h2 className="title">Useful at a glance. Quiet the rest of the time.</h2>
            <p className="lede">
              Bondex is engineered for 120Hz ProMotion smoothness and minimal CPU from
              day one. Mask-only silhouette animations avoid per-frame layout passes,
              services update on deliberate cadences, and disabled widgets stop completely.
            </p>
            <div className="efficiency__status">
              <span aria-hidden="true"><i /></span>
              <div>
                <b>Low-overhead native architecture</b>
                <small>Swift 6 + SwiftUI + detached Core Animation layers</small>
              </div>
            </div>
          </div>

          <div className="efficiency__facts" aria-label="Bondex efficiency details">
            {efficiencyFacts.map(({ value, label, detail }) => (
              <article className="efficiency__fact" key={label}>
                <strong>{value}</strong>
                <span>{label}</span>
                <p>{detail}</p>
              </article>
            ))}
          </div>
        </div>
      </div>
    </section>
  );
}
