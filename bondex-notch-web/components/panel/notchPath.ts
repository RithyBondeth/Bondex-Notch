/* Direct TypeScript port of bondex-notch-app's NotchShape.swift:
   one continuous G2 cubic Bézier silhouette with concave top bezel fillets
   and Apple-style continuous squircle bottom corners (or a continuous
   rounded capsule in Floating Island mode). Zero pseudo-element seams. */

export interface NotchPathGeometry {
  totalWidth: number;
  height: number;
  flare: number;
  /** Closed SVG path for CSS clip-path, SVG clipPath, and fills. */
  fillPath: string;
  /** Exact boundary path for a clipped inner rim stroke (open along top bezel when attached). */
  rimPath: string;
}

const f = (n: number) => Number(n.toFixed(2));

export function buildNotchPath(
  bodyWidth: number,
  height: number,
  flareRadius: number,
  bottomRadius: number,
  isFloating: boolean,
  topRadius?: number,
): NotchPathGeometry {
  const w = Math.max(bodyWidth, 1);
  const h = Math.max(height, 1);

  if (isFloating) {
    const rb = Math.min(Math.max(bottomRadius, 0), w / 2, h / 2);
    const rt = Math.min(Math.max(topRadius ?? bottomRadius, 0), w / 2, h / 2);
    const closed = squircleRectPath(0, 0, w, h, rt, rb);
    return { totalWidth: w, height: h, flare: 0, fillPath: closed, rimPath: closed };
  }

  const flare = Math.min(Math.max(flareRadius, 0), h * 0.48);
  const totalWidth = w + flare * 2;
  const bodyHalfWidth = Math.max(w / 2, 0);
  const verticalBudget = Math.max(h - flare, 0);
  const bottom = Math.min(Math.max(bottomRadius, 0), verticalBudget, bodyHalfWidth);

  const filletTension = 0.6;
  const cornerTension = 0.64;
  const cornerLeadY = Math.min(bottom * 1.08, verticalBudget);
  const cornerLeadX = Math.min(bottom * 1.08, bodyHalfWidth);

  const leftX = flare;
  const rightX = totalWidth - flare;

  // Exact NotchShape.swift contour: left concave fillet → left wall →
  // bottom-left squircle → bottom edge → bottom-right squircle → right wall → right concave fillet.
  const openContour = [
    `M 0 0`,
    flare > 0
      ? `C ${f(flare * filletTension)} 0 ${f(leftX)} ${f(flare * (1 - filletTension))} ${f(leftX)} ${f(flare)}`
      : '',
    `L ${f(leftX)} ${f(h - cornerLeadY)}`,
    cornerLeadX > 0 && cornerLeadY > 0
      ? `C ${f(leftX)} ${f(h - cornerLeadY * (1 - cornerTension))} ${f(leftX + cornerLeadX * (1 - cornerTension))} ${f(h)} ${f(leftX + cornerLeadX)} ${f(h)}`
      : '',
    `L ${f(rightX - cornerLeadX)} ${f(h)}`,
    cornerLeadX > 0 && cornerLeadY > 0
      ? `C ${f(rightX - cornerLeadX * (1 - cornerTension))} ${f(h)} ${f(rightX)} ${f(h - cornerLeadY * (1 - cornerTension))} ${f(rightX)} ${f(h - cornerLeadY)}`
      : '',
    `L ${f(rightX)} ${f(flare)}`,
    flare > 0
      ? `C ${f(rightX)} ${f(flare * (1 - filletTension))} ${f(totalWidth - flare * filletTension)} 0 ${f(totalWidth)} 0`
      : '',
  ].filter(Boolean).join(' ');

  // Closing with Z completes the top bezel edge for fills/clipping; omitting Z on rimPath
  // lets a clipped 2× stroke hug ONLY the visible outer contour with zero top bezel seam.
  return {
    totalWidth,
    height: h,
    flare,
    fillPath: `${openContour} Z`,
    rimPath: openContour,
  };
}

function squircleRectPath(
  x: number,
  y: number,
  w: number,
  h: number,
  topRadius: number,
  bottomRadius: number,
): string {
  const halfH = h / 2;
  const halfW = w / 2;
  const rt = Math.min(Math.max(topRadius, 0), halfW, halfH);
  const rb = Math.min(Math.max(bottomRadius, 0), halfW, halfH);

  const isTopPill = rt >= halfH - 0.5 || rt >= halfW - 0.5;
  const isBotPill = rb >= halfH - 0.5 || rb >= halfW - 0.5;
  const tTop = isTopPill ? 0.5523 : 0.62;
  const tBot = isBotPill ? 0.5523 : 0.62;

  const ltx = isTopPill ? rt : Math.min(rt * 1.06, halfW);
  const lty = isTopPill ? rt : Math.min(rt * 1.06, halfH);
  const lbx = isBotPill ? rb : Math.min(rb * 1.06, halfW);
  const lby = isBotPill ? rb : Math.min(rb * 1.06, halfH);

  const x2 = x + w;
  const y2 = y + h;

  return [
    `M ${f(x + ltx)} ${f(y)}`,
    `L ${f(x2 - ltx)} ${f(y)}`,
    ltx > 0 && lty > 0
      ? `C ${f(x2 - ltx * (1 - tTop))} ${f(y)} ${f(x2)} ${f(y + lty * (1 - tTop))} ${f(x2)} ${f(y + lty)}`
      : '',
    `L ${f(x2)} ${f(y2 - lby)}`,
    lbx > 0 && lby > 0
      ? `C ${f(x2)} ${f(y2 - lby * (1 - tBot))} ${f(x2 - lbx * (1 - tBot))} ${f(y2)} ${f(x2 - lbx)} ${f(y2)}`
      : '',
    `L ${f(x + lbx)} ${f(y2)}`,
    lbx > 0 && lby > 0
      ? `C ${f(x + lbx * (1 - tBot))} ${f(y2)} ${f(x)} ${f(y2 - lby * (1 - tBot))} ${f(x)} ${f(y2 - lby)}`
      : '',
    `L ${f(x)} ${f(y + lty)}`,
    ltx > 0 && lty > 0
      ? `C ${f(x)} ${f(y + lty * (1 - tTop))} ${f(x + ltx * (1 - tTop))} ${f(y)} ${f(x + ltx)} ${f(y)}`
      : '',
    `Z`,
  ].filter(Boolean).join(' ');
}
