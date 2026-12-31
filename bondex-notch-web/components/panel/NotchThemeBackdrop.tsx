'use client';

import { useId } from 'react';
import { type ThemeStyleMeta } from './model';

/**
 * Full-notch procedural theme backdrop rendered inside the clipped NotchShape
 * silhouette, mirroring NotchThemeOverlay.swift across all 14 curated styles.
 */
export default function NotchThemeBackdrop({
  theme,
  expanded,
}: {
  theme: ThemeStyleMeta;
  expanded: boolean;
}) {
  const uid = useId().replace(/:/g, '');

  if (theme.id === 'obsidian') return null;

  return (
    <div
      className={`ap-theme-backdrop ap-theme-backdrop--${theme.id}${expanded ? ' is-expanded' : ''}`}
      aria-hidden="true"
    >
      <svg
        className="ap-theme-backdrop__svg"
        viewBox="0 0 540 270"
        preserveAspectRatio="xMidYMid slice"
        fill="none"
      >
        {theme.id === 'titanium' && (
          <>
            <defs>
              <linearGradient id={`${uid}-sheen`} x1="0" y1="0" x2="1" y2="1">
                <stop offset="0%" stopColor="#ffffff" stopOpacity="0.65" />
                <stop offset="32%" stopColor="#ffffff" stopOpacity="0.06" />
                <stop offset="56%" stopColor="#ffffff" stopOpacity="0.32" />
                <stop offset="100%" stopColor="#8da0bc" stopOpacity="0.16" />
              </linearGradient>
              <pattern id={`${uid}-brush`} width="8" height="4" patternUnits="userSpaceOnUse">
                <line x1="0" y1="1.5" x2="8" y2="1.5" stroke="#ffffff" strokeOpacity="0.22" strokeWidth="0.6" />
              </pattern>
            </defs>
            <rect width="540" height="270" fill={`url(#${uid}-brush)`} />
            <rect width="540" height="270" fill={`url(#${uid}-sheen)`} />
            <path d="M18 36 H522" stroke="#ffffff" strokeOpacity="0.55" strokeWidth="0.8" />
            <circle cx="22" cy="252" r="2.2" fill="#7a91b3" fillOpacity="0.55" />
            <circle cx="518" cy="252" r="2.2" fill="#7a91b3" fillOpacity="0.55" />
          </>
        )}

        {theme.id === 'pixelArcade' && (
          <>
            <defs>
              <pattern id={`${uid}-crt`} width="4" height="4" patternUnits="userSpaceOnUse">
                <rect width="4" height="2" fill="#000000" fillOpacity="0.18" />
              </pattern>
            </defs>
            <rect width="540" height="270" fill={`url(#${uid}-crt)`} />
            {/* 8-bit starfield */}
            <rect x="34" y="42" width="4" height="4" fill="#4cff9e" fillOpacity="0.85" />
            <rect x="92" y="24" width="3" height="3" fill="#ffd93d" fillOpacity="0.9" />
            <rect x="448" y="26" width="3" height="3" fill="#ffd93d" fillOpacity="0.9" />
            <rect x="502" y="48" width="4" height="4" fill="#4cff9e" fillOpacity="0.85" />
            <rect x="488" y="232" width="4" height="4" fill="#ff54a8" fillOpacity="0.8" />
            <rect x="46" y="236" width="4" height="4" fill="#4cff9e" fillOpacity="0.7" />
            {/* Pixel corner HUD brackets */}
            <path d="M14 252 V236 H18 V248 H30 V252 Z" fill="#4cff9e" fillOpacity="0.7" />
            <path d="M526 252 V236 H522 V248 H510 V252 Z" fill="#ffd93d" fillOpacity="0.7" />
            {/* Tiny pixel heart + coin accents */}
            <path d="M18 14 h3 v3 h3 v-3 h3 v6 h-3 v3 h-3 v-3 h-3 z" fill="#ff54a8" fillOpacity="0.75" />
            <rect x="512" y="13" width="6" height="8" fill="#ffd93d" fillOpacity="0.82" />
            <rect x="514" y="15" width="2" height="4" fill="#151238" />
          </>
        )}

        {theme.id === 'pixelPastel' && (
          <>
            <defs>
              <pattern id={`${uid}-pgrid`} width="8" height="8" patternUnits="userSpaceOnUse">
                <rect width="8" height="8" fill="none" stroke="#e43d8e" strokeOpacity="0.06" strokeWidth="0.6" />
              </pattern>
            </defs>
            <rect width="540" height="270" fill={`url(#${uid}-pgrid)`} />
            {/* Pixel pastel rainbow ribbon along top */}
            <rect x="16" y="256" width="508" height="3" fill="#ff94c8" fillOpacity="0.55" />
            <rect x="28" y="259" width="484" height="3" fill="#ffe17d" fillOpacity="0.65" />
            <rect x="40" y="262" width="460" height="3" fill="#89e8dc" fillOpacity="0.65" />
            {/* Fluffy pixel clouds */}
            <g fill="#ffffff" fillOpacity="0.72">
              <rect x="26" y="226" width="28" height="8" />
              <rect x="32" y="220" width="16" height="6" />
              <rect x="480" y="224" width="32" height="8" />
              <rect x="488" y="218" width="16" height="6" />
            </g>
            {/* Pixel berry hearts & sparkles */}
            <path d="M22 14 h3 v3 h3 v-3 h3 v6 h-3 v3 h-3 v-3 h-3 z" fill="#e43d8e" fillOpacity="0.62" />
            <path d="M506 14 h3 v3 h3 v-3 h3 v6 h-3 v3 h-3 v-3 h-3 z" fill="#38c4b0" fillOpacity="0.62" />
            <rect x="78" y="20" width="4" height="4" fill="#e43d8e" fillOpacity="0.45" />
            <rect x="462" y="22" width="4" height="4" fill="#38c4b0" fillOpacity="0.5" />
          </>
        )}

        {theme.id === 'pixelPocket' && (
          <>
            <defs>
              <pattern id={`${uid}-lcd`} width="4" height="4" patternUnits="userSpaceOnUse">
                <rect x="0" y="0" width="3" height="3" fill="#14331a" fillOpacity="0.045" />
              </pattern>
            </defs>
            <rect width="540" height="270" fill={`url(#${uid}-lcd)`} />
            {/* Handheld LCD inner frame & power LED */}
            <rect x="10" y="8" width="520" height="254" stroke="#14331a" strokeOpacity="0.22" strokeWidth="1.5" />
            <rect x="18" y="14" width="5" height="5" fill="#d93829" fillOpacity="0.88" />
            {/* Pixel D-pad & A/B corner emblems */}
            <g fill="#14331a" fillOpacity="0.25">
              <rect x="22" y="236" width="14" height="4" />
              <rect x="27" y="231" width="4" height="14" />
              <rect x="504" y="236" width="6" height="6" />
              <rect x="514" y="230" width="6" height="6" />
            </g>
          </>
        )}

        {theme.id === 'pixelKingdom' && (
          <>
            <defs>
              <pattern id={`${uid}-rpg`} width="6" height="6" patternUnits="userSpaceOnUse">
                <rect width="6" height="3" fill="#000000" fillOpacity="0.12" />
              </pattern>
            </defs>
            <rect width="540" height="270" fill={`url(#${uid}-rpg)`} />
            {/* 16-bit twilight stars */}
            <rect x="44" y="18" width="4" height="4" fill="#f5c942" fillOpacity="0.85" />
            <rect x="116" y="34" width="3" height="3" fill="#ffffff" fillOpacity="0.7" />
            <rect x="424" y="24" width="3" height="3" fill="#ffffff" fillOpacity="0.7" />
            <rect x="492" y="18" width="4" height="4" fill="#f5c942" fillOpacity="0.85" />
            {/* Pixel castle battlements silhouette along the bottom */}
            <path
              d="M0 270 V252 H18 V244 H30 V252 H44 V244 H56 V252 H78 V258 H462 V252 H484 V244 H496 V252 H510 V244 H522 V252 H540 V270 Z"
              fill="#0b1432"
              fillOpacity="0.72"
            />
            <rect x="0" y="264" width="540" height="6" fill="#4de38c" fillOpacity="0.28" />
          </>
        )}

        {theme.id === 'reactor' && (
          <>
            <defs>
              <radialGradient id={`${uid}-arc`} cx="50%" cy="10%" r="48%">
                <stop offset="0%" stopColor="#35e8ff" stopOpacity="0.42" />
                <stop offset="48%" stopColor="#35e8ff" stopOpacity="0.10" />
                <stop offset="100%" stopColor="#35e8ff" stopOpacity="0" />
              </radialGradient>
            </defs>
            <rect width="540" height="270" fill={`url(#${uid}-arc)`} />
            {/* Concentric Arc Reactor telemetry rings */}
            <circle cx="270" cy="24" r="54" stroke="#35e8ff" strokeOpacity="0.28" strokeWidth="1" strokeDasharray="8 5" />
            <circle cx="270" cy="24" r="82" stroke="#fac442" strokeOpacity="0.22" strokeWidth="0.9" strokeDasharray="14 8" />
            {/* Armor chamfer plate lines & corner HUD reticles */}
            <path d="M14 54 L28 40 H96" stroke="#fac442" strokeOpacity="0.46" strokeWidth="1.2" />
            <path d="M526 54 L512 40 H444" stroke="#fac442" strokeOpacity="0.46" strokeWidth="1.2" />
            <path d="M14 236 L26 250 H78" stroke="#35e8ff" strokeOpacity="0.58" strokeWidth="1.2" />
            <path d="M526 236 L514 250 H462" stroke="#35e8ff" strokeOpacity="0.58" strokeWidth="1.2" />
          </>
        )}

        {theme.id === 'shadowKnight' && (
          <>
            <defs>
              <pattern id={`${uid}-carbon`} width="10" height="10" patternUnits="userSpaceOnUse" patternTransform="rotate(45)">
                <rect width="5" height="5" fill="#ffffff" fillOpacity="0.045" />
                <rect x="5" y="5" width="5" height="5" fill="#ffffff" fillOpacity="0.03" />
              </pattern>
            </defs>
            <rect width="540" height="270" fill={`url(#${uid}-carbon)`} />
            {/* Tactical angular armor chevrons */}
            <path d="M14 248 L30 232 H72" stroke="#f5b82e" strokeOpacity="0.52" strokeWidth="1.3" />
            <path d="M526 248 L510 232 H468" stroke="#f5b82e" strokeOpacity="0.52" strokeWidth="1.3" />
            <path d="M232 256 L270 246 L308 256" stroke="#f5b82e" strokeOpacity="0.42" strokeWidth="1.2" />
          </>
        )}

        {theme.id === 'cyberNeon' && (
          <>
            <defs>
              <linearGradient id={`${uid}-gridglow`} x1="0" y1="0" x2="1" y2="1">
                <stop offset="0%" stopColor="#00f0ff" stopOpacity="0.34" />
                <stop offset="100%" stopColor="#ff2999" stopOpacity="0.36" />
              </linearGradient>
            </defs>
            {/* Synthwave horizon & perspective grid */}
            <line x1="0" y1="210" x2="540" y2="210" stroke={`url(#${uid}-gridglow)`} strokeWidth="1.2" />
            <line x1="0" y1="232" x2="540" y2="232" stroke="#ff2999" strokeOpacity="0.24" strokeWidth="0.9" />
            <line x1="0" y1="254" x2="540" y2="254" stroke="#00f0ff" strokeOpacity="0.24" strokeWidth="0.9" />
            <path d="M270 210 L80 270 M270 210 L175 270 M270 210 L270 270 M270 210 L365 270 M270 210 L460 270" stroke="#00f0ff" strokeOpacity="0.22" strokeWidth="0.9" />
            {/* Circuit accents */}
            <path d="M18 42 H62 L74 54" stroke="#00f0ff" strokeOpacity="0.55" strokeWidth="1.1" />
            <circle cx="74" cy="54" r="2.2" fill="#00f0ff" />
            <path d="M522 42 H478 L466 54" stroke="#ff2999" strokeOpacity="0.55" strokeWidth="1.1" />
            <circle cx="466" cy="54" r="2.2" fill="#ff2999" />
          </>
        )}

        {theme.id === 'princess' && (
          <>
            <defs>
              <radialGradient id={`${uid}-pearl`} cx="50%" cy="0%" r="72%">
                <stop offset="0%" stopColor="#ffffff" stopOpacity="0.72" />
                <stop offset="55%" stopColor="#ffd4ef" stopOpacity="0.22" />
                <stop offset="100%" stopColor="#d9368b" stopOpacity="0" />
              </radialGradient>
            </defs>
            <rect width="540" height="270" fill={`url(#${uid}-pearl)`} />
            {/* Royal gold tiara filigree corners & 4-point starlight sparkles */}
            <path d="M16 244 Q28 256 48 256 H120" stroke="#dba32e" strokeOpacity="0.65" strokeWidth="1.2" />
            <path d="M524 244 Q512 256 492 256 H420" stroke="#dba32e" strokeOpacity="0.65" strokeWidth="1.2" />
            <path d="M46 22 Q46 30 54 30 Q46 30 46 38 Q46 30 38 30 Q46 30 46 22 Z" fill="#dba32e" fillOpacity="0.72" />
            <path d="M494 20 Q494 28 502 28 Q494 28 494 36 Q494 28 486 28 Q494 28 494 20 Z" fill="#dba32e" fillOpacity="0.72" />
            <path d="M510 226 Q510 232 516 232 Q510 232 510 238 Q510 232 504 232 Q510 232 510 226 Z" fill="#d9368b" fillOpacity="0.52" />
            <path d="M30 228 Q30 233 35 233 Q30 233 30 238 Q30 233 25 233 Q30 233 30 228 Z" fill="#d9368b" fillOpacity="0.52" />
          </>
        )}

        {theme.id === 'sakura' && (
          <>
            <defs>
              <radialGradient id={`${uid}-blush`} cx="82%" cy="15%" r="55%">
                <stop offset="0%" stopColor="#ff8fb5" stopOpacity="0.34" />
                <stop offset="100%" stopColor="#ff8fb5" stopOpacity="0" />
              </radialGradient>
            </defs>
            <rect width="540" height="270" fill={`url(#${uid}-blush)`} />
            {/* Drifting cherry blossom petals */}
            <ellipse cx="42" cy="24" rx="6" ry="3.2" transform="rotate(-24 42 24)" fill="#ff8fb5" fillOpacity="0.62" />
            <ellipse cx="86" cy="48" rx="4.5" ry="2.4" transform="rotate(18 86 48)" fill="#e64c82" fillOpacity="0.4" />
            <ellipse cx="494" cy="30" rx="6.5" ry="3.4" transform="rotate(28 494 30)" fill="#ff8fb5" fillOpacity="0.68" />
            <ellipse cx="468" cy="238" rx="5.5" ry="2.8" transform="rotate(-16 468 238)" fill="#e64c82" fillOpacity="0.42" />
            <ellipse cx="52" cy="242" rx="6" ry="3" transform="rotate(32 52 242)" fill="#ff8fb5" fillOpacity="0.56" />
          </>
        )}

        {theme.id === 'roseGold' && (
          <>
            <defs>
              <linearGradient id={`${uid}-champagne`} x1="0" y1="0" x2="1" y2="1">
                <stop offset="0%" stopColor="#ffffff" stopOpacity="0.58" />
                <stop offset="50%" stopColor="#cc9470" stopOpacity="0.12" />
                <stop offset="100%" stopColor="#b66a52" stopOpacity="0.18" />
              </linearGradient>
            </defs>
            <rect width="540" height="270" fill={`url(#${uid}-champagne)`} />
            {/* Art Deco editorial double hairline & diamond accents */}
            <rect x="10" y="10" width="520" height="250" rx="18" stroke="#b66a52" strokeOpacity="0.34" strokeWidth="0.9" />
            <rect x="14" y="14" width="512" height="242" rx="15" stroke="#cc9470" strokeOpacity="0.22" strokeWidth="0.7" />
            <path d="M270 251 L274 255 L270 259 L266 255 Z" fill="#b66a52" fillOpacity="0.52" />
          </>
        )}

        {theme.id === 'matcha' && (
          <>
            <defs>
              <radialGradient id={`${uid}-sage`} cx="16%" cy="88%" r="58%">
                <stop offset="0%" stopColor="#8fad70" stopOpacity="0.30" />
                <stop offset="100%" stopColor="#8fad70" stopOpacity="0" />
              </radialGradient>
            </defs>
            <rect width="540" height="270" fill={`url(#${uid}-sage)`} />
            {/* Golden kintsugi vein & botanical leaf silhouettes */}
            <path d="M18 258 Q74 236 126 248 T218 262" stroke="#c9a554" strokeOpacity="0.46" strokeWidth="1" />
            <path d="M482 26 Q504 16 520 34 Q500 44 482 26 Z" fill="#3a7b49" fillOpacity="0.22" />
            <path d="M498 44 Q516 40 526 56 Q508 60 498 44 Z" fill="#8fad70" fillOpacity="0.28" />
          </>
        )}

        {theme.id === 'enchanted' && (
          <>
            <defs>
              <radialGradient id={`${uid}-aurora1`} cx="24%" cy="18%" r="52%">
                <stop offset="0%" stopColor="#3ce8a5" stopOpacity="0.32" />
                <stop offset="100%" stopColor="#3ce8a5" stopOpacity="0" />
              </radialGradient>
              <radialGradient id={`${uid}-aurora2`} cx="82%" cy="86%" r="54%">
                <stop offset="0%" stopColor="#fad66b" stopOpacity="0.24" />
                <stop offset="100%" stopColor="#fad66b" stopOpacity="0" />
              </radialGradient>
            </defs>
            <rect width="540" height="270" fill={`url(#${uid}-aurora1)`} />
            <rect width="540" height="270" fill={`url(#${uid}-aurora2)`} />
            {/* Floating golden fireflies */}
            <circle cx="48" cy="30" r="2.2" fill="#fad66b" fillOpacity="0.88" />
            <circle cx="488" cy="40" r="2.5" fill="#fad66b" fillOpacity="0.82" />
            <circle cx="468" cy="236" r="2" fill="#3ce8a5" fillOpacity="0.8" />
            <circle cx="62" cy="238" r="2.4" fill="#fad66b" fillOpacity="0.78" />
          </>
        )}
      </svg>
    </div>
  );
}
