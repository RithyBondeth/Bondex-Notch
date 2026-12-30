/* Ribbon Field — live macOS-grade liquid silk wallpaper.

   Preserves the exact signature Bondex Notch 135° Ribbon Field palette
   (Lagoon Blue → Silk Mauve → Glazed Azure → Deep Lapis → Cobalt), upgraded
   into a GPU-accelerated WebGL fragment shader with multi-harmonic flowing
   silk folds, 3D satin crest highlights, pointer-reactive liquid refraction,
   scroll-linked depth drift, and zero-banding dithering.

   Falls back transparently to a smooth animated 2D canvas whenever WebGL is
   unavailable or context is lost, and renders a crisp static frame when
   prefers-reduced-motion is active. */

export const RIBBON_FIELD = {
  angle: 135,
  wave: 12,
  seed: 1,
  maxSide: 1100,
  webglMaxSide: 1280,
  fallbackAnimatedMaxSide: 380,
} as const;

/** Base colour, used until the canvas has painted. */
export const FIELD_BACKDROP = '#1D62D7';

const STOPS: ReadonlyArray<{ p: number; c: string }> = [
  { p: 0.0091, c: '#1D62D7' }, // Lagoon blue
  { p: 0.4259, c: '#1D62D7' },
  { p: 0.4389, c: '#C3CFEA' }, // Mauve
  { p: 0.4811, c: '#C3CFEA' },
  { p: 0.4889, c: '#3CC1F6' }, // Glazed azure
  { p: 0.5611, c: '#3CC1F6' },
  { p: 0.5819, c: '#1839A7' }, // Lapis
  { p: 0.7981, c: '#1839A7' },
  { p: 0.815, c: '#1E788A' }, // Cobalt
  { p: 1.0, c: '#1E788A' },
];

const RAMP_N = 2048;
const TWO_PI = Math.PI * 2;
const clamp01 = (v: number) => (v < 0 ? 0 : v > 1 ? 1 : v);

function buildRamp(): Uint8ClampedArray {
  const rgb = STOPS.map(({ p, c }) => ({
    p,
    r: parseInt(c.slice(1, 3), 16),
    g: parseInt(c.slice(3, 5), 16),
    b: parseInt(c.slice(5, 7), 16),
  }));
  const out = new Uint8ClampedArray(RAMP_N * 3);
  let i = 0;

  for (let n = 0; n < RAMP_N; n++) {
    const t = n / (RAMP_N - 1);
    while (i < rgb.length - 2 && t > rgb[i + 1].p) i++;
    const a = rgb[i];
    const b = rgb[i + 1];
    const span = b.p - a.p;
    const f = span <= 0 ? 0 : clamp01((t - a.p) / span);
    out[n * 3] = a.r + (b.r - a.r) * f;
    out[n * 3 + 1] = a.g + (b.g - a.g) * f;
    out[n * 3 + 2] = a.b + (b.b - a.b) * f;
  }
  return out;
}

let ramp: Uint8ClampedArray | null = null;

export interface RibbonRenderState {
  time: number;
  pointerX: number;
  pointerY: number;
  pointerStrength: number;
  scroll: number;
}

export interface RibbonFieldEngine {
  readonly mode: 'webgl' | '2d';
  resize: (viewportWidth: number, viewportHeight: number, animated: boolean) => void;
  render: (state: RibbonRenderState) => void;
  destroy: () => void;
}

/* ── WebGL GPU Shader ───────────────────────────────────────────────────── */

const VERT_SRC = `
attribute vec2 a_pos;
void main() {
  gl_Position = vec4(a_pos, 0.0, 1.0);
}
`;

const FRAG_SRC = `
#ifdef GL_FRAGMENT_PRECISION_HIGH
precision highp float;
#else
precision mediump float;
#endif

uniform vec2 u_res;
uniform float u_time;
uniform vec2 u_pointer;
uniform float u_pointerStrength;
uniform float u_scroll;

const float TWO_PI = 6.28318530718;

// Exact Bondex Notch Ribbon Field colour ramp with velvety smoothstep edges
vec3 sampleRibbonRamp(float t) {
  vec3 lagoon = vec3(0.1137, 0.3843, 0.8431); // #1D62D7
  vec3 mauve  = vec3(0.7647, 0.8118, 0.9176); // #C3CFEA
  vec3 azure  = vec3(0.2353, 0.7569, 0.9647); // #3CC1F6
  vec3 lapis  = vec3(0.0941, 0.2235, 0.6549); // #1839A7
  vec3 cobalt = vec3(0.1176, 0.4706, 0.5412); // #1E788A

  vec3 col = lagoon;
  col = mix(col, mauve,  smoothstep(0.422, 0.443, t));
  col = mix(col, azure,  smoothstep(0.478, 0.494, t));
  col = mix(col, lapis,  smoothstep(0.558, 0.586, t));
  col = mix(col, cobalt, smoothstep(0.794, 0.822, t));
  return col;
}

void main() {
  // Screen space coordinates with top-left origin matching CSS & 2D canvas
  vec2 frag = vec2(gl_FragCoord.x, u_res.y - gl_FragCoord.y);
  vec2 uv = frag / u_res;
  vec2 o = frag - u_res * 0.5;

  // 135deg gradient axis + perpendicular cross axis
  float angle = 2.35619449 + sin(u_time * 0.14) * 0.035;
  vec2 axis = vec2(sin(angle), -cos(angle));
  vec2 perp = vec2(-axis.y, axis.x);

  float axisLen  = abs(u_res.x * axis.x) + abs(u_res.y * axis.y);
  float crossLen = abs(u_res.x * perp.x) + abs(u_res.y * perp.y);

  float tAxis = 0.5 + dot(o, axis) / max(axisLen, 1.0);
  float crossCoord = 0.5 + dot(o, perp) / max(crossLen, 1.0);

  // Multi-harmonic flowing liquid silk waves
  float clock = 1.7 + u_time * 0.46;
  float wave1 = sin(crossCoord * 2.4 * TWO_PI + clock);
  float wave2 = sin(crossCoord * 1.18 * TWO_PI - u_time * 0.31 + tAxis * 2.8);
  float wave3 = cos(crossCoord * 4.1 * TWO_PI + u_time * 0.62 - tAxis * 3.6);
  float breathe = sin(u_time * 0.23) * 0.028 + sin(crossCoord * 1.5 * TWO_PI + u_time * 0.18) * 0.014;

  // Pointer-reactive liquid silk deflection (aspect-corrected Gaussian ripple)
  vec2 pDelta = uv - u_pointer;
  pDelta.x *= u_res.x / max(u_res.y, 1.0);
  float pDist2 = dot(pDelta, pDelta);
  float pField = exp(-pDist2 * 5.2) * u_pointerStrength;
  float pRipple = sin(sqrt(pDist2) * 11.0 - u_time * 1.9) * pField * 0.015;
  float pBend = (pDelta.x * 0.024 - pDelta.y * 0.024) * pField;

  float bent = tAxis
    + 0.044 * wave1
    + 0.024 * wave2
    + 0.008 * wave3
    + breathe
    + u_scroll * 0.055
    + pBend
    + pRipple;

  float t = clamp(bent, 0.0, 1.0);
  vec3 col = sampleRibbonRamp(t);

  // 3D folded-silk satin sheen & subtle valley depth along the flowing wave crests
  float slope = cos(crossCoord * 2.4 * TWO_PI + clock) * 0.65
              + cos(crossCoord * 1.18 * TWO_PI - u_time * 0.31 + tAxis * 2.8) * 0.35;
  float crestLight = pow(clamp(0.5 + 0.5 * slope, 0.0, 1.0), 2.6);
  float troughShade = pow(clamp(0.5 - 0.5 * slope, 0.0, 1.0), 2.2);

  // Soft pearl-azure sheen rides across the ribbon folds
  float ribbonBand = exp(-pow((t - 0.495) / 0.14, 2.0));
  col += vec3(0.16, 0.24, 0.36) * crestLight * (0.13 + 0.24 * ribbonBand);
  col *= 1.0 - troughShade * 0.12;

  // Flowing underwater caustic luminosity across the deep Lagoon & Lapis fields
  float causticA = sin(uv.x * 5.2 + uv.y * 3.4 - u_time * 0.42);
  float causticB = cos(uv.x * 3.8 - uv.y * 6.1 + u_time * 0.35);
  float caustic = smoothstep(0.32, 0.98, 0.5 + 0.5 * causticA * causticB);
  col += vec3(0.05, 0.15, 0.26) * caustic * 0.22;

  // Gentle satin illumination beneath pointer
  col += vec3(0.08, 0.15, 0.24) * pField * 0.38;

  // Interleaved micro-dither to eliminate 8-bit gradient banding on Retina displays
  float dither = (fract(sin(dot(gl_FragCoord.xy, vec2(12.9898, 78.233))) * 43758.5453) - 0.5) / 255.0;
  col = clamp(col + dither, 0.0, 1.0);

  gl_FragColor = vec4(col, 1.0);
}
`;

function compileShader(gl: WebGLRenderingContext, type: number, source: string): WebGLShader | null {
  const shader = gl.createShader(type);
  if (!shader) return null;
  gl.shaderSource(shader, source);
  gl.compileShader(shader);
  if (!gl.getShaderParameter(shader, gl.COMPILE_STATUS)) {
    gl.deleteShader(shader);
    return null;
  }
  return shader;
}

function createWebGLEngine(canvas: HTMLCanvasElement): RibbonFieldEngine | null {
  let gl: WebGLRenderingContext | null = null;
  try {
    gl = canvas.getContext('webgl', {
      alpha: false,
      antialias: false,
      depth: false,
      stencil: false,
      preserveDrawingBuffer: false,
      powerPreference: 'low-power',
    });
  } catch {
    return null;
  }
  if (!gl) return null;

  const vert = compileShader(gl, gl.VERTEX_SHADER, VERT_SRC);
  const frag = compileShader(gl, gl.FRAGMENT_SHADER, FRAG_SRC);
  if (!vert || !frag) {
    if (vert) gl.deleteShader(vert);
    if (frag) gl.deleteShader(frag);
    return null;
  }

  const program = gl.createProgram();
  if (!program) {
    gl.deleteShader(vert);
    gl.deleteShader(frag);
    return null;
  }
  gl.attachShader(program, vert);
  gl.attachShader(program, frag);
  gl.linkProgram(program);
  gl.deleteShader(vert);
  gl.deleteShader(frag);

  if (!gl.getProgramParameter(program, gl.LINK_STATUS)) {
    gl.deleteProgram(program);
    return null;
  }

  const buffer = gl.createBuffer();
  if (!buffer) {
    gl.deleteProgram(program);
    return null;
  }

  gl.bindBuffer(gl.ARRAY_BUFFER, buffer);
  gl.bufferData(
    gl.ARRAY_BUFFER,
    new Float32Array([-1, -1, 1, -1, -1, 1, 1, 1]),
    gl.STATIC_DRAW,
  );

  const posLoc = gl.getAttribLocation(program, 'a_pos');
  const uRes = gl.getUniformLocation(program, 'u_res');
  const uTime = gl.getUniformLocation(program, 'u_time');
  const uPointer = gl.getUniformLocation(program, 'u_pointer');
  const uPointerStrength = gl.getUniformLocation(program, 'u_pointerStrength');
  const uScroll = gl.getUniformLocation(program, 'u_scroll');

  gl.useProgram(program);
  gl.enableVertexAttribArray(posLoc);
  gl.vertexAttribPointer(posLoc, 2, gl.FLOAT, false, 0, 0);

  let width = 2;
  let height = 2;
  let contextLost = false;

  const onContextLost = (event: Event) => {
    event.preventDefault();
    contextLost = true;
  };
  const onContextRestored = () => {
    contextLost = false;
  };
  canvas.addEventListener('webglcontextlost', onContextLost, false);
  canvas.addEventListener('webglcontextrestored', onContextRestored, false);

  return {
    mode: 'webgl',
    resize(viewportWidth: number, viewportHeight: number) {
      const vw = Math.max(1, viewportWidth);
      const vh = Math.max(1, viewportHeight);
      const dpr = Math.min(window.devicePixelRatio || 1, 1.5);
      const targetW = vw * dpr;
      const targetH = vh * dpr;
      const ratio = Math.min(1, RIBBON_FIELD.webglMaxSide / Math.max(targetW, targetH));
      width = Math.max(2, Math.round(targetW * ratio));
      height = Math.max(2, Math.round(targetH * ratio));
      canvas.width = width;
      canvas.height = height;
      if (!contextLost) {
        gl.viewport(0, 0, width, height);
      }
    },
    render(state: RibbonRenderState) {
      if (contextLost) return;
      gl.useProgram(program);
      gl.uniform2f(uRes, width, height);
      gl.uniform1f(uTime, state.time);
      gl.uniform2f(uPointer, state.pointerX, state.pointerY);
      gl.uniform1f(uPointerStrength, state.pointerStrength);
      gl.uniform1f(uScroll, state.scroll);
      gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4);
    },
    destroy() {
      canvas.removeEventListener('webglcontextlost', onContextLost);
      canvas.removeEventListener('webglcontextrestored', onContextRestored);
      if (!contextLost) {
        gl.deleteBuffer(buffer);
        gl.deleteProgram(program);
      }
    },
  };
}

/* ── 2D Canvas Fallback ─────────────────────────────────────────────────── */

/**
 * Paints the field into `canvas`, sized to the given viewport. Returns false if
 * the 2D context is unavailable, so the caller can fall back to the flat
 * backdrop colour.
 */
export function renderRibbonField(
  canvas: HTMLCanvasElement,
  viewportWidth: number,
  viewportHeight: number,
  time = 0,
  scroll = 0,
  maxSide: number = RIBBON_FIELD.maxSide,
): boolean {
  const ctx = canvas.getContext('2d', { alpha: false });
  if (!ctx) return false;

  ramp ??= buildRamp();

  const vw = Math.max(1, viewportWidth);
  const vh = Math.max(1, viewportHeight);
  const ratio = Math.min(1, maxSide / Math.max(vw, vh));
  const w = Math.max(2, Math.round(vw * ratio));
  const h = Math.max(2, Math.round(vh * ratio));

  if (canvas.width !== w || canvas.height !== h) {
    canvas.width = w;
    canvas.height = h;
  }

  const rad = (RIBBON_FIELD.angle * Math.PI) / 180 + Math.sin(time * 0.14) * 0.035;
  const dx = Math.sin(rad);
  const dy = -Math.cos(rad);
  const px = -dy;
  const py = dx;

  const axisLen = Math.abs(w * dx) + Math.abs(h * dy);
  const crossLen = Math.abs(w * px) + Math.abs(h * py);
  const cx = w / 2;
  const cy = h / 2;

  const clock = RIBBON_FIELD.seed * 1.7 + time * 0.46;
  const breathe = Math.sin(time * 0.23) * 0.028 + scroll * 0.055;

  const img = ctx.createImageData(w, h);
  const data = img.data;
  let o = 0;

  for (let y = 0; y < h; y++) {
    const oy = y - cy;
    const axisY = oy * dy;
    const crossY = oy * py;

    for (let x = 0; x < w; x++) {
      const ox = x - cx;
      const t = 0.5 + (ox * dx + axisY) / axisLen;
      const cross = 0.5 + (ox * px + crossY) / crossLen;

      const wave1 = Math.sin(cross * 2.4 * TWO_PI + clock);
      const wave2 = Math.sin(cross * 1.18 * TWO_PI - time * 0.31 + t * 2.8);
      const bent = t + 0.044 * wave1 + 0.024 * wave2 + breathe;
      const s = ((clamp01(bent) * (RAMP_N - 1)) | 0) * 3;

      data[o] = ramp[s];
      data[o + 1] = ramp[s + 1];
      data[o + 2] = ramp[s + 2];
      data[o + 3] = 255;
      o += 4;
    }
  }

  ctx.putImageData(img, 0, 0);
  return true;
}

function create2DEngine(canvas: HTMLCanvasElement): RibbonFieldEngine {
  let vw = 1;
  let vh = 1;
  let maxSide: number = RIBBON_FIELD.maxSide;

  return {
    mode: '2d',
    resize(viewportWidth: number, viewportHeight: number, animated: boolean) {
      vw = Math.max(1, viewportWidth);
      vh = Math.max(1, viewportHeight);
      maxSide = animated ? RIBBON_FIELD.fallbackAnimatedMaxSide : RIBBON_FIELD.maxSide;
    },
    render(state: RibbonRenderState) {
      renderRibbonField(canvas, vw, vh, state.time, state.scroll, maxSide);
    },
    destroy() {
      // Nothing to release for 2D canvas.
    },
  };
}

export function createRibbonFieldEngine(canvas: HTMLCanvasElement): RibbonFieldEngine {
  return createWebGLEngine(canvas) ?? create2DEngine(canvas);
}
