part of 'live_scene.dart';

// User themes only (Summer, Rainy…, chosen in Settings → Themes): see
// docs/THEMES.md. Occasion themes' scenes are in occasion_scenes.dart.
//
// Every theme has a signature of its own, so no two look alike (Winter is
// frost and icicles, Snowfall is the snow coming down, Avalanche is the
// slide). User themes are worn in light and in dark, for as long as the
// user likes: every particle needs a colour that shows on a pale page too
// (lightColors), and the overlay stays light enough to read through.

final Map<ThemeScene, _Scene> _themeScenes = {
  // Summer: the sun blazing, a few clouds, pollen glinting in the light.
  ThemeScene.summer: _Scene(
    back: [
      const Sun(),
      const Clouds(count: 3, size: (40, 70), dark: Color(0x40FDE68A)),
    ],
    front: [
      const Drift(
        Glyphs.sparkle,
        colors: [Color(0xFFFDE68A), Color(0xFFFBBF24)],
        lightColors: [Color(0xFFF59E0B), Color(0xFFEA580C)],
        up: true,
        density: 1.4,
        max: 18,
        size: (3, 5),
        speed: (8, 18),
        sway: 30,
        opacity: (0.45, 0.85),
      ),
    ],
  ),
  // Winter: frost growing on the glass, icicles, mist. No falling snow
  // (that's Snowfall).
  ThemeScene.winter: _Scene(
    back: [
      const Mist(),
      const Twinkle(colors: [_white, Color(0xFFBAE6FD)], density: 1.6),
    ],
    front: [const Frost(), const Icicles()],
  ),
  // Autumn: a maple branch letting go of its leaves, a pile of them below.
  ThemeScene.autumn: _Scene(
    back: [
      const Branch(
        left: false,
        glyph: NatureGlyphs.leaf,
        colors: [Color(0xFFEA580C), Color(0xFFDC2626), Color(0xFFF59E0B), Color(0xFFB45309)],
        count: 13,
        size: 12,
      ),
    ],
    ground: [
      const LeafPile(colors: [Color(0xFFEA580C), Color(0xFFB91C1C), Color(0xFFD97706), Color(0xFF92400E)]),
    ],
    front: [
      const Drift(
        NatureGlyphs.leaf,
        colors: [Color(0xFFEA580C), Color(0xFFDC2626), Color(0xFFF59E0B), Color(0xFF92400E)],
        density: 1.4,
        max: 18,
        size: (7, 12),
        speed: (22, 40),
        sway: 34,
        tumble: true,
        spin: 0.8,
        opacity: (0.7, 0.95),
        wind: 18,
      ),
    ],
  ),
  // Spring: a cherry branch in blossom, petals on the breeze, butterflies.
  ThemeScene.spring: _Scene(
    back: [
      const Branch(
        left: false,
        glyph: Glyphs.blossom,
        colors: [Color(0xFFF9A8D4), Color(0xFFFBCFE8), Color(0xFFF472B6)],
        count: 14,
        size: 10,
      ),
    ],
    front: [
      const Drift(
        Glyphs.petal,
        colors: [Color(0xFFFBCFE8), Color(0xFFF9A8D4)],
        lightColors: [Color(0xFFF472B6), Color(0xFFEC4899)],
        density: 1.6,
        max: 20,
        size: (4, 7),
        speed: (16, 30),
        tumble: true,
        opacity: (0.6, 0.9),
        wind: -14,
      ),
      const Floaters(
        NatureGlyphs.butterfly,
        colors: [Color(0xFFF59E0B), Color(0xFF38BDF8), Color(0xFF16A34A)],
        count: 3,
        size: (9, 12),
        opacity: (0.85, 0.95),
        wander: 70,
        spin: 0.3,
      ),
    ],
  ),
  // Rainy: a gentle grey day, raindrops clinging to the glass and running
  // down, ripples below. (Thunderstorm is the heavy, slanting kind.)
  ThemeScene.rainy: _Scene(
    back: [
      const Clouds(
        count: 5,
        top: 0.0,
        bottom: 0.18,
        size: (60, 110),
        dark: Color(0x6664748B),
        light: Color(0xE6E2E8F0),
      ),
      const Rain(density: 3, max: 40, slant: 0.05, speed: (420, 560), length: (10, 18)),
    ],
    ground: [const Splashes()],
    front: [const Droplets()],
  ),
  // Snowfall: snow coming down thick, near flakes soft and big, pines heavy
  // with it, banks along the ground.
  ThemeScene.snowfall: _Scene(
    back: [
      const Drift(
        Glyphs.dot,
        colors: [_white],
        lightColors: [Color(0xFFBFDBFE)],
        density: 6,
        max: 70,
        size: (1.2, 2.4),
        speed: (12, 24),
        sway: 14,
        opacity: (0.35, 0.7),
        wind: 10,
        seed: 5,
      ),
      const SnowyPines(),
    ],
    ground: [const SnowDrifts()],
    front: [
      const Drift(
        Glyphs.dot,
        colors: [_white],
        lightColors: [Color(0xFF93C5FD), Color(0xFFBFDBFE)],
        density: 5,
        max: 60,
        size: (2.5, 5),
        speed: (30, 60),
        sway: 24,
        opacity: (0.5, 0.95),
        wind: 16,
      ),
      const Drift(
        NatureGlyphs.softFlake,
        colors: [Color(0xCCFFFFFF)],
        lightColors: [Color(0x9993C5FD)],
        density: 0.35,
        max: 5,
        size: (12, 20),
        speed: (60, 90),
        sway: 30,
        opacity: (0.4, 0.7),
        wind: 24,
        seed: 6,
      ),
    ],
  ),
  // Thunderstorm: heavy clouds, lightning, driving rain.
  ThemeScene.thunderstorm: _Scene(
    back: [
      const Clouds(count: 6, top: 0.0, bottom: 0.2, size: (70, 120), dark: Color(0x8C1E293B), light: Color(0xE694A3B8)),
      const Lightning(),
    ],
    ground: [const Splashes()],
    front: [const Rain(density: 9, max: 130, slant: 0.32, speed: (700, 950))],
  ),
  // Avalanche: distant ranges, a great snowy peak, and the slide coming
  // down its slope; snow blowing off the ridges.
  ThemeScene.avalanche: _Scene(
    back: [const Avalanche()],
    front: [
      const Drift(
        Glyphs.dot,
        colors: [_white],
        lightColors: [Color(0xFF94A3B8), Color(0xFFCBD5E1)],
        density: 2.4,
        max: 30,
        size: (1.5, 3),
        speed: (30, 60),
        opacity: (0.4, 0.85),
        wind: -90,
      ),
    ],
  ),
  // Volcano: the crater glowing, embers rising, ash falling.
  ThemeScene.volcano: _Scene(
    back: [const VolcanoMountain()],
    front: [
      const Drift(
        Glyphs.ember,
        colors: [Color(0xFFF97316), Color(0xFFFBBF24), Color(0xFFEF4444)],
        up: true,
        density: 2,
        max: 26,
        size: (1.5, 3),
        speed: (20, 44),
        sway: 18,
        opacity: (0.55, 0.95),
      ),
      const Drift(
        Glyphs.dot,
        colors: [Color(0xFF78716C), Color(0xFFA8A29E)],
        lightColors: [Color(0xFF57534E), Color(0xFF78716C)],
        density: 2,
        max: 26,
        size: (1.5, 3),
        speed: (10, 22),
        sway: 26,
        opacity: (0.35, 0.7),
        seed: 2,
      ),
    ],
  ),
  // Desert: dunes under a hazy sun, a caravan crossing, sand on the wind.
  ThemeScene.desert: _Scene(
    back: [
      const Sun(at: Offset(0.72, 0.2), radius: 54, rays: false, color: Color(0xFFFCD34D)),
      const Dunes(),
    ],
    front: [
      const Drift(
        Glyphs.dot,
        colors: [Color(0xFFFCD34D), Color(0xFFFBBF24)],
        lightColors: [Color(0xFFD97706), Color(0xFFB45309)],
        density: 3,
        max: 40,
        size: (1.2, 2.6),
        speed: (14, 28),
        sway: 10,
        opacity: (0.35, 0.75),
        wind: 140,
      ),
    ],
  ),
  // Forest: pines, light through the trees, fireflies.
  ThemeScene.forest: _Scene(
    back: [
      const LightRays(from: 0.1, lightColor: Color(0xFFFEF9C3)),
      const PineTrees(),
    ],
    front: [
      const Drift(
        NatureGlyphs.firefly,
        colors: [Color(0xFFD9F99D), Color(0xFFFDE047)],
        lightColors: [Color(0xFF65A30D), Color(0xFFCA8A04)],
        up: true,
        density: 1.6,
        max: 20,
        size: (1.6, 2.6),
        speed: (6, 14),
        sway: 40,
        opacity: (0.8, 1),
      ),
      const Drift(
        NatureGlyphs.leaf,
        colors: [Color(0xFF4ADE80), Color(0xFF22C55E)],
        lightColors: [Color(0xFF16A34A), Color(0xFF15803D)],
        density: 0.5,
        max: 6,
        size: (6, 9),
        speed: (16, 28),
        tumble: true,
        opacity: (0.6, 0.85),
        seed: 4,
      ),
    ],
  ),
  // Ocean: under the sea: sunbeams from the surface, fish, seaweed,
  // bubbles rising.
  ThemeScene.ocean: _Scene(
    back: [
      const LightRays(from: 0.25, darkColor: Color(0xFFA5F3FC), lightColor: Color(0xFFFFFFFF)),
      const Underwater(),
    ],
    front: [
      const Drift(
        NatureGlyphs.bubble,
        colors: [Color(0xFFA5F3FC), Color(0xFFE0F2FE)],
        lightColors: [Color(0xFF0891B2), Color(0xFF0284C7)],
        up: true,
        density: 1.6,
        max: 20,
        size: (3, 8),
        speed: (16, 36),
        sway: 12,
        spin: 0.05,
        opacity: (0.45, 0.8),
      ),
    ],
  ),
  // Sunset: the sun going down, pink clouds, birds flying home.
  ThemeScene.sunset: _Scene(
    back: [
      const Sun(at: Offset(0.5, 0.72), radius: 70, rays: false, color: Color(0xFFFB923C)),
      const Clouds(
        count: 4,
        top: 0.08,
        bottom: 0.4,
        size: (60, 100),
        dark: Color(0x55F472B6),
        light: Color(0xCCFBCFE8),
      ),
      const Birds(),
    ],
    front: [
      const Drift(
        Glyphs.ember,
        colors: [Color(0xFFFDBA74), Color(0xFFF9A8D4)],
        lightColors: [Color(0xFFEA580C), Color(0xFFDB2777)],
        up: true,
        density: 1,
        max: 12,
        size: (1.2, 2.2),
        speed: (6, 14),
        sway: 30,
        opacity: (0.4, 0.8),
      ),
    ],
  ),
  // Galaxy: a ringed planet among nebulae and stars, shooting stars.
  ThemeScene.galaxy: _Scene(
    back: [
      const GlowClouds(
        colors: [Color(0xFF6366F1), Color(0xFFD946EF), Color(0xFF22D3EE)],
        darkAlpha: 0.22,
        lightAlpha: 0.2,
      ),
      const Twinkle(colors: [_white, Color(0xFFA5F3FC), Color(0xFFF0ABFC)], density: 6, top: 1),
      const Planet(),
      const ShootingStars(),
    ],
    front: [
      const Drift(
        Glyphs.sparkle,
        colors: [_white, Color(0xFFA5F3FC)],
        lightColors: [Color(0xFF6366F1), Color(0xFFC026D3)],
        density: 0.8,
        max: 10,
        size: (2.5, 4.5),
        speed: (4, 10),
        sway: 20,
        opacity: (0.5, 0.9),
      ),
    ],
  ),
  // Aurora: northern lights rippling over a dark ridge, under the stars.
  ThemeScene.aurora: _Scene(
    back: [
      const Twinkle(colors: [_white], density: 3, top: 0.6),
      const AuroraCurtains(),
      const Mountains(snow: false, height: 0.22),
    ],
    front: [
      const Drift(
        Glyphs.sparkle,
        colors: [Color(0xFFA7F3D0), Color(0xFFC4B5FD)],
        lightColors: [Color(0xFF059669), Color(0xFF7C3AED)],
        up: true,
        density: 0.6,
        max: 8,
        size: (2.5, 4),
        speed: (4, 9),
        sway: 24,
        opacity: (0.5, 0.85),
      ),
    ],
  ),
};
