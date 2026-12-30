# Bondex Notch — marketing site

Next.js 16 (App Router, React 19, TypeScript), deployed on Vercel. Bondex Notch
is free and open source under the MIT License, so the site has no checkout —
only a live 1:1 interactive replica of the macOS notch app, a 6-chapter
interactive product tour, and direct `.dmg` + Homebrew Cask downloads.

```text
app/layout.tsx              metadata, self-hosted fonts, live wallpaper, and notch nav bar
app/page.tsx                landing page section order
app/download/page.tsx       release .dmg download + one-paste Homebrew Cask pill + install guide
app/globals.css             global design tokens, Ribbon Field atmosphere, and page layout
app/panel.css               1:1 macOS notch UI, Liquid Glass, recessed tab tray, and widgets
components/
  RibbonField.tsx           live GPU WebGL Liquid Silk wallpaper host (with 2D fallback)
  NotchBar.tsx              top viewport navigation rendered as a seamless NotchShape
  NotchDemo.tsx             hero macOS desktop mockup + hardware HUD & surface simulator bar
  ShowcaseDemos.tsx         6 live interactive product tour chapters
  AgentPlayground.tsx       7-agent interactive showcase with official logos & Needs You alerts
  BrewInstallPill.tsx       one-click copy pill (copies full brew tap + brew install --cask)
  panel/
    notchPath.ts            TypeScript port of NotchShape.swift G2 cubic Bézier silhouette
    NotchSurface.tsx        spring-morphed clip-path + clipped SVG specular rim host
    AppPanel.tsx            full 12-widget interactive notch UI + Inline Live Notch Switcher
    HardwareControls.tsx    Bluetooth drawer, audio/mic/brightness sliders, Camera Mirror, sparklines
    useDemo.ts              full NotchViewModel state machine, peek precedence, and live ticks
content/site.ts             features, panel states, FAQ, and pricing as typed data
lib/ribbonField.ts          WebGL Liquid Silk fragment shader + 2D canvas fallback engine
```

## Run it

```bash
cd bondex-notch-web && npm install && npm run dev
```

Then open <http://localhost:4173>.

```bash
npm run build
```

`npm start` serves the production build locally after `npm run build`.

## Quality gates

Run the same checks as CI before opening a pull request:

```bash
npm run audit
npm run lint
npm run typecheck
npm run build
npx playwright install chromium # first local run only
npm test
```

The Playwright suite checks the landing page, full interactive notch simulator
flows (multi-agent stack, hardware HUDs, Floating Island, Camera Mirror,
Bluetooth drawer, 3 usage providers, Command Palette), zero console errors,
every legal/support route, canonical metadata, security headers, and zero
horizontal overflow on 390px mobile viewports.

`.github/workflows/web-ci.yml` runs these checks for web pull requests and every
push to `main`. A high-severity dependency advisory fails CI.

## Deployment and rollback

Vercel is the only production hosting path for this site. The Vercel project
must use `bondex-notch-web` as its **Root Directory** and the repository default
branch (`main`) as its production branch. Pull requests receive Preview
deployments; merges to `main` produce Production deployments. `vercel.json`
keeps framework detection explicit.

`vercel.json` also applies the production security boundary to every route:
Content Security Policy, MIME sniffing protection, a strict cross-origin
referrer policy, a restrictive browser Permissions Policy (`camera=()`,
`microphone=()`), and framing protection.

## Environment

Copy `.env.example` to `.env.local` for local work and set the same values in
Vercel:

- `NEXT_PUBLIC_SITE_URL` — the canonical site origin, without a path;
- `NEXT_PUBLIC_SUPPORT_EMAIL` — the public address used by support and legal links.

## Rollback

If a production deployment is unhealthy:

1. Verify the problem on the production domain.
2. In Vercel, open **Deployments**, select **Instant Rollback**, and restore the
   previous healthy production deployment. From a linked CLI, `vercel rollback`
   performs the same immediate rollback.
3. Verify the production domain again, then fix the source on a pull request so
   `main` matches the restored behavior.

## Design & motion architecture

The product is a Liquid Glass & obsidian panel that lives on top of your
wallpaper, so the page *is* the wallpaper:

- **Live Liquid Silk Wallpaper (`lib/ribbonField.ts`, `components/RibbonField.tsx`):**
  A GPU-accelerated WebGL fragment shader rendering Bondex Notch's 135° Ribbon
  Field palette (`Lagoon Blue → Mauve → Glazed Azure → Lapis → Cobalt`) with
  multi-harmonic flowing silk waves, 3D satin crest lighting, pointer-reactive
  Gaussian refraction, scroll-linked depth drift, and micro-dithering to prevent
  banding. Layered beneath dual counter-drifting aurora blooms, diagonal satin
  shimmer, rotating specular orbital arcs, starlight parallax, grain, and
  vignette. Automatically falls back to a 24fps 2D canvas if WebGL is
  unavailable, pauses when the tab is hidden, and renders a static frame under
  `prefers-reduced-motion: reduce`.
- **Seamless G2 Cubic Bézier Silhouettes (`components/panel/notchPath.ts`):**
  Direct TypeScript port of native `NotchShape.swift` (`filletTension = 0.60`,
  `cornerTension = 0.64`, `cornerLead = 1.08`). Every notch surface — the hero
  panel, all 6 product tour chapters, the top `NotchBar`, and the `States`
  diagrams — uses a single unified `clip-path: path(...)` for Liquid Glass
  vibrancy and fills plus a clipped inner SVG `<path>` specular rim stroke with
  zero corner seams. `NotchSurface` drives width, height, flare, and top/bottom
  radii in lockstep via a framerate-independent sub-stepped spring.
- **1:1 Native App Parity (`components/panel/`):**
  The hero stage and 6 interactive tour chapters run the same state machine and
  peek precedence as the macOS app: `collapsed → peek → expanded`, hover to
  open, click to pin, `Escape` to dismiss, official logos for all 7 AI agents,
  recessed dark-glass tab tray, Inline Live Notch Switcher, Dynamic-Island
  hardware HUDs, Floating Island mode, Bluetooth drawer, audio/mic/brightness
  sliders, simulated Camera Mirror, and Command Palette.
- **Zero-reflow mobile scaling (`useFitZoom.ts`):**
  Below 900px, notch panels zoom cleanly as a unit rather than reflowing into a
  layout the macOS app never has, and outer glass slabs drop expensive full-page
  backdrop blur for smooth mobile scrolling.

## Release links

- `/download/` links directly to the repository's latest GitHub Release carrying
  `Bondex.Notch.dmg` and offers one-click copy of the full Homebrew tap + Cask
  install command.
