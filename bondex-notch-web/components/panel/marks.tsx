import Image from 'next/image';
import { type CSSProperties } from 'react';
import { type AgentId, agentLogo, agentTint } from './model';

/* Official high-resolution logos matching AgentLogoStore + AgentOrb +
   AgentLogoStack from the native Mac app. */

export function PixelMark({ id, width, style }: { id: AgentId; width: number; style?: CSSProperties }) {
  const src = agentLogo(id);
  return (
    <Image
      src={src}
      alt=""
      width={Math.max(Math.round(width * 2), 32)}
      height={Math.max(Math.round(width * 2), 32)}
      className="ap-agent-logo"
      style={{ width, height: width, ...style }}
      aria-hidden="true"
    />
  );
}

/**
 * The app's AgentOrb: official agent logo inside a ring whose arc sweeps while
 * the agent works. Waiting on you, the ring is whole, amber and pulsing.
 */
export function AgentOrb({
  id,
  size,
  working = true,
  attention = false,
}: {
  id: AgentId;
  size: number;
  working?: boolean;
  attention?: boolean;
}) {
  const line = Math.max(size * 0.075, 1.2);
  const radius = (size - line) / 2;
  const circumference = 2 * Math.PI * radius;
  const mode = attention ? 'attention' : working ? 'working' : 'still';
  return (
    <span
      className="ap-orb"
      data-mode={mode}
      style={{ width: size, height: size, '--tint': agentTint(id) } as CSSProperties}
      aria-hidden="true"
    >
      <svg width={size} height={size} viewBox={`0 0 ${size} ${size}`}>
        <circle className="ap-orb__track" cx={size / 2} cy={size / 2} r={radius} strokeWidth={line} />
        <circle
          className="ap-orb__sweep"
          cx={size / 2}
          cy={size / 2}
          r={radius}
          strokeWidth={line}
          strokeDasharray={attention ? undefined : `${circumference * 0.28} ${circumference}`}
        />
      </svg>
      <span className="ap-orb__glyph">
        <PixelMark id={id} width={size * 0.64} />
      </span>
    </span>
  );
}

/**
 * Overlapping circular logo medallions for 2+ concurrent agents (capped at 3),
 * mirroring PeekView.AgentLogoStack. Each medallion sits on a crisp black
 * cutout ring so overlapping logos stay clean without competing animated arcs.
 */
export function AgentLogoStack({ agents }: { agents: Array<{ id: AgentId; attention: boolean }> }) {
  const shown = agents.slice(0, 3);
  return (
    <span className="ap-logo-stack" aria-hidden="true">
      {shown.map((agent, index) => (
        <span
          key={agent.id}
          className={`ap-logo-stack__item${agent.attention ? ' is-attention' : ''}`}
          style={{ '--tint': agentTint(agent.id), zIndex: shown.length - index } as CSSProperties}
        >
          <PixelMark id={agent.id} width={12} />
        </span>
      ))}
    </span>
  );
}
