'use client';

import { useEffect, useId, useLayoutEffect, useRef, useState } from 'react';
import Link from 'next/link';
import BrandMark from '@/components/BrandMark';
import { buildNotchPath } from '@/components/panel/notchPath';

const links = [
  { href: '/#showcase', label: 'Tour' },
  { href: '/#themes', label: 'Themes' },
  { href: '/#features', label: 'Features' },
  { href: '/#pricing', label: 'Free' },
  { href: '/#faq', label: 'FAQ' },
  { href: '/about/', label: 'About' },
];

const NAV_FLARE = 16;
const NAV_RADIUS = 20;

/**
 * The navigation is the product: one seamless NotchShape silhouette hanging
 * off the top edge of the viewport with continuous G2 concave fillets and a
 * clipped inner specular rim — zero corner seams.
 */
export default function NotchBar() {
  const rimId = useId();
  const clipId = useId();
  const [stuck, setStuck] = useState(false);
  const innerRef = useRef<HTMLDivElement>(null);
  const [box, setBox] = useState<{ w: number; h: number } | null>(null);

  useEffect(() => {
    const onScroll = () => setStuck(window.scrollY > 24);
    onScroll();
    window.addEventListener('scroll', onScroll, { passive: true });
    return () => window.removeEventListener('scroll', onScroll);
  }, []);

  useLayoutEffect(() => {
    const el = innerRef.current;
    if (!el) return;
    const measure = () => {
      const rect = el.getBoundingClientRect();
      const w = Math.round(rect.width * 2) / 2;
      const h = Math.round(rect.height * 2) / 2;
      if (w <= 0 || h <= 0) return;
      setBox((prev) => (prev && prev.w === w && prev.h === h ? prev : { w, h }));
    };
    measure();
    const observer = new ResizeObserver(measure);
    observer.observe(el);
    return () => observer.disconnect();
  }, []);

  const geom = box ? buildNotchPath(box.w, box.h, NAV_FLARE, stuck ? 17 : NAV_RADIUS, false) : null;

  return (
    <header className={`notchbar${stuck ? ' is-stuck' : ''}`}>
      <div
        className="notchbar__shell"
        style={geom ? { width: geom.totalWidth, height: geom.height } : undefined}
      >
        <div
          className="notchbar__glass"
          style={geom ? { clipPath: `path("${geom.fillPath}")` } : undefined}
        >
          <div className="notchbar__body" ref={innerRef}>
            <Link className="brand" href="/" aria-label="Bondex Notch home">
              <BrandMark />
              <span className="brand__name">Bondex&nbsp;Notch</span>
            </Link>
            <span className="notchbar__lens" aria-hidden="true" />
            <nav className="notchbar__links" aria-label="Primary">
              {links.map(({ href, label }) => (
                <a key={href} href={href}>
                  {label}
                </a>
              ))}
            </nav>
            <Link className="btn btn--small" href="/#contact">
              Contact
            </Link>
          </div>
        </div>

        {geom && (
          <svg
            className="notchbar__rim"
            width={geom.totalWidth}
            height={geom.height}
            viewBox={`0 0 ${geom.totalWidth} ${geom.height}`}
            fill="none"
            aria-hidden="true"
          >
            <defs>
              <clipPath id={clipId}>
                <path d={geom.fillPath} />
              </clipPath>
              <linearGradient id={rimId} x1="0" y1="0" x2="0" y2="1">
                <stop offset="0%" stopColor="#ffffff" stopOpacity="0.04" />
                <stop offset="52%" stopColor="#3cc1f6" stopOpacity="0.16" />
                <stop offset="100%" stopColor="#c3cfea" stopOpacity="0.28" />
              </linearGradient>
            </defs>
            <path
              d={geom.rimPath}
              clipPath={`url(#${clipId})`}
              stroke={`url(#${rimId})`}
              strokeWidth="2"
              strokeLinecap="butt"
              strokeLinejoin="round"
            />
          </svg>
        )}
      </div>
    </header>
  );
}
