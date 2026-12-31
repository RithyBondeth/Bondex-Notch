import { expect, test } from '@playwright/test';
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';

type HeaderDefinition = { key: string; value: string };

const vercelConfig = JSON.parse(
  readFileSync(resolve(process.cwd(), 'vercel.json'), 'utf8'),
) as {
  headers?: Array<{ source: string; headers: HeaderDefinition[] }>;
};

const globalHeaders = vercelConfig.headers?.find(
  ({ source }) => source === '/(.*)',
)?.headers;

const securityHeaders = new Map(
  globalHeaders?.map(({ key, value }) => [key.toLowerCase(), value]),
);

test('environment templates cover web and app build configuration', () => {
  const webEnvironment = readFileSync(resolve(process.cwd(), '.env.example'), 'utf8');
  for (const name of ['NEXT_PUBLIC_SITE_URL', 'NEXT_PUBLIC_SUPPORT_EMAIL']) {
    expect(webEnvironment).toContain(`${name}=`);
  }
  expect(webEnvironment).not.toContain('STRIPE_');

  const appEnvironment = readFileSync(
    resolve(process.cwd(), '../bondex-notch-app/.env.example'),
    'utf8',
  );
  expect(appEnvironment).not.toContain('BONDEX_CHECKOUT_URL');
  expect(appEnvironment).toContain('DEVELOPER_DIR=');
});

test('Vercel applies the required security headers to every route', () => {
  expect(securityHeaders.get('x-content-type-options')).toBe('nosniff');
  expect(securityHeaders.get('referrer-policy')).toBe(
    'strict-origin-when-cross-origin',
  );
  expect(securityHeaders.get('permissions-policy')).toContain('camera=()');
  expect(securityHeaders.get('permissions-policy')).toContain('microphone=()');
  expect(securityHeaders.get('permissions-policy')).toContain('payment=()');

  const csp = securityHeaders.get('content-security-policy');
  expect(csp).toContain("default-src 'self'");
  expect(csp).toContain("object-src 'none'");
  expect(csp).toContain("frame-ancestors 'none'");
  expect(csp).toContain("base-uri 'self'");
  expect(csp).toContain("form-action 'self'");
  expect(csp).not.toContain("'unsafe-eval'");
});

test('landing page exposes the release and policy paths', async ({ page }) => {
  await page.goto('/');

  await expect(page).toHaveTitle(/Bondex Notch/);
  await expect(page.getByRole('heading', { level: 1 })).toContainText(
    "Your Mac's notch",
  );

  const footer = page.locator('footer.footer');
  await expect(footer.getByRole('link', { name: 'Privacy' }).first()).toHaveAttribute(
    'href',
    '/privacy/',
  );
  await expect(footer.getByRole('link', { name: 'Terms' }).first()).toHaveAttribute(
    'href',
    '/terms/',
  );
  await expect(footer.getByRole('link', { name: 'Source code' })).toHaveAttribute(
    'href',
    'https://github.com/RithyBondeth/Bondex-Notch',
  );
  await expect(page.getByRole('link', { name: 'Download for Mac' }).first()).toHaveAttribute(
    'href',
    '/download/',
  );
  await expect(page.getByText('$14.99')).toHaveCount(0);
});

test('download page exposes direct latest DMG and Homebrew Cask install', async ({ page }) => {
  await page.goto('/download/');

  await expect(page.getByRole('heading', { level: 1 })).toHaveText('Download Bondex Notch');
  await expect(page.getByRole('link', { name: /Download v1\.4\.0 \(\.dmg\)/ })).toHaveAttribute(
    'href',
    'https://github.com/RithyBondeth/Bondex-Notch/releases/latest/download/Bondex.Notch.dmg',
  );
  await expect(page.getByRole('link', { name: /Release Notes/ })).toHaveAttribute(
    'href',
    'https://github.com/RithyBondeth/Bondex-Notch/releases/latest',
  );
  await expect(page.getByText('brew install --cask rithybondeth/bondex-notch/bondex-notch')).toBeVisible();
});

const policyRoutes = [
  { path: '/privacy/', title: 'Privacy Policy' },
  { path: '/terms/', title: 'Terms of Use' },
];

for (const route of policyRoutes) {
  test(`${route.title} is published with canonical metadata`, async ({ page }) => {
    await page.goto(route.path);

    await expect(page.getByRole('heading', { level: 1 })).toHaveText(route.title);
    await expect(page.locator('link[rel="canonical"]')).toHaveAttribute(
      'href',
      `https://bondex-notch.bondeth.site${route.path}`,
    );
    await expect(page.locator('.legal-sidebar nav a')).toHaveCount(2);
    await expect(page.locator('.legal-article section').first()).toBeVisible();
  });
}

test('paid checkout routes are gone', async ({ request }) => {
  for (const path of ['/checkout/', '/refunds/', '/license-support/']) {
    const response = await request.get(path);
    expect(response.status(), path).toBe(404);
  }
  const api = await request.post('/api/stripe/checkout');
  expect(api.status()).toBe(404);
});

test('legal pages do not overflow a phone viewport', async ({ page }) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await page.goto('/privacy/');

  const dimensions = await page.evaluate(() => ({
    viewport: document.documentElement.clientWidth,
    content: document.documentElement.scrollWidth,
  }));

  expect(dimensions.content).toBeLessThanOrEqual(dimensions.viewport);
  await expect(page.locator('.legal-sidebar nav')).toBeVisible();
});

test('landing page notch simulator supports full native app interactions with zero console errors', async ({ page }) => {
  const errors: string[] = [];
  page.on('pageerror', (err) => errors.push(err.message));
  page.on('console', (msg) => {
    if (msg.type() === 'error') errors.push(msg.text());
  });

  await page.setViewportSize({ width: 1440, height: 900 });
  await page.goto('/');

  const heroNotch = page.getByRole('region', { name: 'Interactive demo of the Bondex Notch panel' });
  await expect(heroNotch).toBeVisible();
  await expect(heroNotch).toHaveAttribute('data-state', 'peek');
  await expect(heroNotch).toHaveAttribute('data-style', 'glass');

  // Overlapping multi-agent stack + active count in compact peek
  await expect(heroNotch.locator('.ap-logo-stack__item')).toHaveCount(2);
  await expect(heroNotch.getByText('2 active')).toBeVisible();

  // Trigger a Dynamic-Island Hardware HUD peek (Volume)
  const sim = page.getByRole('toolbar', { name: 'Simulate macOS notch actions and hardware HUDs' });
  await sim.getByRole('button', { name: 'Volume' }).click();
  await expect(heroNotch).toHaveAttribute('data-hud', 'true');
  await expect(heroNotch.getByText('Volume')).toBeVisible();

  // Toggle Floating Island mode
  await sim.getByRole('button', { name: 'Hardware Notch' }).click();
  await expect(heroNotch).toHaveAttribute('data-silhouette', 'floating');

  // Open Camera Mirror directly inside the notch
  await sim.getByRole('button', { name: 'Camera Mirror' }).click();
  await expect(heroNotch).toHaveAttribute('data-state', 'expanded');
  await expect(heroNotch.getByRole('region', { name: 'Pre-meeting camera mirror' })).toBeVisible();

  // Close Camera Mirror and verify Recessed Tab Tray + Inline Live Notch Switcher
  await heroNotch.getByRole('region', { name: 'Pre-meeting camera mirror' }).getByRole('button', { name: 'Close camera mirror' }).click();
  await expect(heroNotch.getByRole('tablist', { name: 'Widgets' })).toBeVisible();
  await expect(heroNotch.getByRole('group', { name: 'Choose active compact notch' })).toBeVisible();

  // Switch to System tab and open Bluetooth drawer
  await heroNotch.getByRole('tab', { name: 'System' }).click();
  await expect(heroNotch.getByRole('slider', { name: 'Display brightness' })).toBeVisible();
  await expect(heroNotch.getByRole('slider', { name: 'Microphone input level' })).toBeVisible();
  await heroNotch.getByRole('button', { name: /Bluetooth/ }).click();
  await expect(heroNotch.getByText('Bluetooth devices')).toBeVisible();

  // Switch to Agents tab and verify 3 providers (Claude, Codex, Antigravity)
  await heroNotch.getByRole('tab', { name: 'Agents' }).click();
  await expect(heroNotch.getByText('Antigravity').first()).toBeVisible();
  await expect(heroNotch.getByText('Ultra')).toBeVisible();

  // Open Command Palette
  await heroNotch.getByRole('button', { name: /Command Palette/ }).click();
  await expect(heroNotch.getByRole('dialog', { name: 'Command Palette' })).toBeVisible();

  // Switch full-notch theme styles live from the Hero simulator bar
  await sim.getByRole('button', { name: 'Pixel Arcade' }).click();
  await expect(heroNotch).toHaveAttribute('data-theme', 'pixelArcade');
  await expect(heroNotch).toHaveAttribute('data-card-style', 'pixelBlock');

  await sim.getByRole('button', { name: 'Starlight Princess' }).click();
  await expect(heroNotch).toHaveAttribute('data-theme', 'princess');
  await expect(heroNotch).toHaveAttribute('data-surface-light', 'true');

  // Verify the dedicated 14-Theme Styles Studio in the Product Tour
  const themeSection = page.locator('#themes');
  const studioNotch = themeSection.getByLabel('Live Theme Styles studio notch preview');
  await expect(studioNotch).toHaveAttribute('data-theme', 'pixelArcade');
  await expect(themeSection.locator('.theme-card')).toHaveCount(14);

  // Filter to the 4-theme Pixel & 8-Bit collection
  await themeSection.getByRole('tab', { name: 'Pixel' }).click();
  await expect(themeSection.locator('.theme-card')).toHaveCount(4);

  // Switch back to All and test a luminous light theme & Hero theme live
  await themeSection.getByRole('tab', { name: 'All (14)' }).click();
  await themeSection.getByRole('button', { name: 'Sakura Dream' }).click();
  await expect(studioNotch).toHaveAttribute('data-theme', 'sakura');
  await expect(studioNotch).toHaveAttribute('data-surface-light', 'true');

  await themeSection.getByRole('button', { name: 'Reactor HUD' }).click();
  await expect(studioNotch).toHaveAttribute('data-theme', 'reactor');

  expect(errors).toEqual([]);
});

test('landing page does not overflow on mobile viewport', async ({ page }) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await page.goto('/');

  const dimensions = await page.evaluate(() => ({
    viewport: document.documentElement.clientWidth,
    content: document.documentElement.scrollWidth,
  }));

  expect(dimensions.content).toBeLessThanOrEqual(dimensions.viewport);
});
