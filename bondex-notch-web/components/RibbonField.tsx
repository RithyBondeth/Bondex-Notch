'use client';

import { useEffect, useRef } from 'react';
import { createRibbonFieldEngine } from '@/lib/ribbonField';

/**
 * Live macOS-style Liquid Silk wallpaper.
 *
 * Drives the GPU WebGL Ribbon Field shader (with automatic 2D canvas fallback),
 * layered beneath dual drifting aurora blooms, diagonal silk shimmer, rotating
 * specular orbital rings, micro-starlight parallax, grain, and pointer optics.
 *
 * Respects `prefers-reduced-motion` (static high-res frame, zero rAF loop)
 * and automatically pauses while the tab is hidden to conserve battery.
 */
export default function RibbonField() {
  const canvasRef = useRef<HTMLCanvasElement>(null);

  useEffect(() => {
    const canvas = canvasRef.current;
    if (!canvas) return;

    const engine = createRibbonFieldEngine(canvas);
    const motionQuery = window.matchMedia('(prefers-reduced-motion: reduce)');
    const finePointer = window.matchMedia('(hover: hover) and (pointer: fine)');

    let lastW = 0;
    let lastH = 0;
    let resizeTimer: ReturnType<typeof setTimeout> | undefined;
    let rafId = 0;
    let lastFrameMs = 0;
    let lastPaintMs = 0;
    let elapsed = 0;

    // Smoothly damped interaction targets for velvety liquid silk response
    let targetPx = 0.5;
    let targetPy = 0.5;
    let currentPx = 0.5;
    let currentPy = 0.5;
    let targetStrength = 0;
    let currentStrength = 0;
    let targetScroll = 0;
    let currentScroll = 0;

    const readScroll = () => {
      const maxScroll = Math.max(document.documentElement.scrollHeight - window.innerHeight, 1);
      targetScroll = Math.min(Math.max(window.scrollY / maxScroll, 0), 1);
    };

    const resize = () => {
      lastW = window.innerWidth;
      lastH = window.innerHeight;
      engine.resize(lastW, lastH, !motionQuery.matches);
      engine.render({
        time: elapsed,
        pointerX: currentPx,
        pointerY: currentPy,
        pointerStrength: currentStrength,
        scroll: currentScroll,
      });
    };

    const onResize = () => {
      if (
        window.innerWidth === lastW &&
        Math.abs(window.innerHeight - lastH) < 120
      ) {
        return;
      }
      clearTimeout(resizeTimer);
      resizeTimer = setTimeout(resize, 160);
    };

    const onPointerMove = (event: PointerEvent) => {
      if (!finePointer.matches) return;
      targetPx = Math.min(Math.max(event.clientX / Math.max(window.innerWidth, 1), 0), 1);
      targetPy = Math.min(Math.max(event.clientY / Math.max(window.innerHeight, 1), 0), 1);
      targetStrength = 1;
    };

    const onPointerLeave = () => {
      targetStrength = 0;
    };

    const stopLoop = () => {
      if (rafId) {
        window.cancelAnimationFrame(rafId);
        rafId = 0;
      }
      lastFrameMs = 0;
    };

    const tick = (now: number) => {
      rafId = 0;
      if (document.hidden || motionQuery.matches) return;

      const dt = lastFrameMs ? Math.min(Math.max((now - lastFrameMs) / 1000, 0.001), 0.05) : 0.016;
      lastFrameMs = now;
      elapsed += dt;

      // Throttle 2D CPU fallback to ~24fps; run GPU WebGL at full display refresh rate.
      const minInterval = engine.mode === 'webgl' ? 0 : 42;
      if (now - lastPaintMs >= minInterval) {
        lastPaintMs = now;
        const ease = 1 - Math.exp(-dt * 4.5);
        currentPx += (targetPx - currentPx) * ease;
        currentPy += (targetPy - currentPy) * ease;
        currentStrength += (targetStrength - currentStrength) * (1 - Math.exp(-dt * 2.8));
        currentScroll += (targetScroll - currentScroll) * ease;

        engine.render({
          time: elapsed,
          pointerX: currentPx,
          pointerY: currentPy,
          pointerStrength: currentStrength,
          scroll: currentScroll,
        });
      }

      rafId = window.requestAnimationFrame(tick);
    };

    const syncLoop = () => {
      if (motionQuery.matches || document.hidden) {
        stopLoop();
        if (motionQuery.matches) {
          elapsed = 0;
          currentStrength = 0;
          resize();
        }
        return;
      }
      if (!rafId) {
        lastFrameMs = 0;
        rafId = window.requestAnimationFrame(tick);
      }
    };

    readScroll();
    currentScroll = targetScroll;
    resize();
    syncLoop();

    window.addEventListener('resize', onResize, { passive: true });
    window.addEventListener('scroll', readScroll, { passive: true });
    window.addEventListener('pointermove', onPointerMove, { passive: true });
    document.addEventListener('pointerleave', onPointerLeave, { passive: true });
    document.addEventListener('visibilitychange', syncLoop);
    motionQuery.addEventListener('change', syncLoop);

    return () => {
      stopLoop();
      clearTimeout(resizeTimer);
      window.removeEventListener('resize', onResize);
      window.removeEventListener('scroll', readScroll);
      window.removeEventListener('pointermove', onPointerMove);
      document.removeEventListener('pointerleave', onPointerLeave);
      document.removeEventListener('visibilitychange', syncLoop);
      motionQuery.removeEventListener('change', syncLoop);
      engine.destroy();
    };
  }, []);

  return (
    <div className="field" aria-hidden="true">
      <canvas ref={canvasRef} />
      <div className="field__aurora field__aurora--a" />
      <div className="field__aurora field__aurora--b" />
      <div className="field__shimmer" />
      <div className="field__orbit field__orbit--one" />
      <div className="field__orbit field__orbit--two" />
      <div className="field__starlight field__starlight--a" />
      <div className="field__starlight field__starlight--b" />
      <div className="field__spot" />
    </div>
  );
}
