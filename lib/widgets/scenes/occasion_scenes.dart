part of 'live_scene.dart';

// Occasion themes only (Christmas, Durga Puja…): see docs/THEMES.md.
// User themes' scenes are in theme_scenes.dart.

final Map<OccasionScene, _Scene> _occasionScenes = {
  // Christmas: fairy lights, snow on the ground, snowfall.
  OccasionScene.snow: _Scene(
    ground: [const SnowDrifts()],
    back: [
      const StringLights(),
      const Drift(
        Glyphs.snowflake,
        colors: [_white],
        lightColors: [Color(0xFF93C5FD)],
        density: 1.2,
        max: 16,
        size: (10, 18),
        speed: (14, 26),
        opacity: (0.35, 0.6),
        spin: 0.3,
      ),
    ],
    front: [
      const Drift(
        Glyphs.dot,
        colors: [_white],
        lightColors: [Color(0xFFBFDBFE)],
        density: 5,
        max: 70,
        size: (2, 5),
        speed: (22, 55),
        sway: 22,
        opacity: (0.45, 0.9),
      ),
      const Drift(
        Glyphs.snowflake,
        colors: [_white],
        lightColors: [Color(0xFF93C5FD)],
        density: 0.8,
        max: 10,
        size: (6, 9),
        speed: (30, 50),
        opacity: (0.6, 0.9),
        seed: 3,
      ),
    ],
  ),
  // New Year: fireworks in a starry sky, falling glitter.
  OccasionScene.fireworks: _Scene(
    back: [
      const Twinkle(colors: [_white, _gold]),
      const Fireworks(
        colors: [_gold, Color(0xFFF472B6), Color(0xFF60A5FA), Color(0xFFA78BFA), Color(0xFF34D399)],
        count: 4,
      ),
    ],
    front: [
      const Drift(
        Glyphs.sparkle,
        colors: [_gold, Color(0xFFFDE68A)],
        density: 1.6,
        max: 22,
        size: (3, 6),
        speed: (18, 34),
        opacity: (0.5, 0.95),
        spin: 0.8,
      ),
    ],
  ),
  // Republic Day: the tricolour waving, the Ashoka Chakra, a shower of petals.
  OccasionScene.tricolour: _Scene(
    back: [const TricolourRibbons(), const Chakra()],
    front: [
      const Drift(
        Glyphs.petal,
        colors: [_saffron, _white, _indiaGreen],
        lightColors: [_saffron, Color(0xFFE5E7EB), _indiaGreen],
        density: 2.4,
        max: 30,
        size: (5, 9),
        speed: (24, 46),
        tumble: true,
        opacity: (0.6, 0.95),
      ),
    ],
  ),
  // Independence Day: kites in the sky, tricolour confetti.
  OccasionScene.kites: _Scene(
    back: [const Kites(), const Chakra(faint: true)],
    front: [
      const Drift(
        Glyphs.confetti,
        colors: [_saffron, _white, _indiaGreen],
        lightColors: [_saffron, Color(0xFF93C5FD), _indiaGreen],
        density: 2.2,
        max: 28,
        size: (5, 8),
        speed: (26, 50),
        tumble: true,
        spin: 1.2,
        opacity: (0.6, 0.95),
      ),
    ],
  ),
  // Women's Day: blossoms.
  OccasionScene.blossoms: _Scene(
    back: [
      const Floaters(
        Glyphs.blossom,
        colors: [Color(0xFFF472B6), Color(0xFFC084FC), Color(0xFFF9A8D4)],
        count: 6,
        size: (34, 70),
        opacity: (0.16, 0.3),
      ),
    ],
    front: [
      const Drift(
        Glyphs.petal,
        colors: [Color(0xFFF9A8D4), Color(0xFFF472B6), Color(0xFFD8B4FE)],
        density: 2.6,
        max: 32,
        size: (5, 9),
        speed: (20, 40),
        tumble: true,
        opacity: (0.55, 0.9),
      ),
    ],
  ),
  // Rose Day: big roses, red petals.
  OccasionScene.roses: _Scene(
    back: [
      const Floaters(
        Glyphs.rose,
        colors: [Color(0xFFE11D48), Color(0xFFBE123C)],
        count: 5,
        size: (40, 74),
        opacity: (0.2, 0.34),
      ),
    ],
    front: [
      const Drift(
        Glyphs.rosePetal,
        colors: [Color(0xFFE11D48), Color(0xFFBE123C), Color(0xFFF43F5E)],
        density: 2.6,
        max: 32,
        size: (6, 11),
        speed: (22, 44),
        tumble: true,
        opacity: (0.6, 0.95),
      ),
    ],
  ),
  // Propose Day: rings with their diamonds, sparkles.
  OccasionScene.rings: _Scene(
    back: [
      const Twinkle(colors: [_gold, _white], density: 2),
      const Floaters(
        Glyphs.ring,
        colors: [_gold, Color(0xFFFDE68A)],
        count: 6,
        size: (20, 36),
        opacity: (0.3, 0.5),
        spin: 0.25,
      ),
    ],
    front: [
      const Drift(
        Glyphs.sparkle,
        colors: [_gold, Color(0xFFF9A8D4), _white],
        up: true,
        density: 1.8,
        max: 24,
        size: (3, 7),
        speed: (14, 30),
        opacity: (0.5, 0.95),
      ),
      const Drift(
        Glyphs.heart,
        colors: [Color(0xFFDB2777), Color(0xFFF472B6)],
        up: true,
        density: 0.8,
        max: 10,
        size: (6, 10),
        speed: (16, 28),
        spin: 0.2,
        opacity: (0.5, 0.8),
        seed: 2,
      ),
    ],
  ),
  // Chocolate Day: chocolates and chocolate hearts.
  OccasionScene.chocolates: _Scene(
    back: [
      const ChocolateDrip(),
      const Floaters(
        Glyphs.heart,
        colors: [Color(0xFF7C2D12), Color(0xFF92400E)],
        count: 5,
        size: (26, 50),
        opacity: (0.16, 0.28),
      ),
    ],
    front: [
      const Drift(
        Glyphs.chocolate,
        colors: [Color(0xFF5C2E14), Color(0xFF7C2D12), Color(0xFF92400E)],
        density: 1.6,
        max: 20,
        size: (7, 11),
        speed: (24, 44),
        tumble: true,
        spin: 0.5,
        opacity: (0.75, 0.95),
      ),
      const Drift(
        Glyphs.heart,
        colors: [Color(0xFF92400E), Color(0xFFDB2777)],
        density: 1,
        max: 12,
        size: (5, 8),
        speed: (20, 38),
        spin: 0.3,
        opacity: (0.6, 0.9),
        seed: 4,
      ),
    ],
  ),
  // Teddy Day: teddies drifting, little hearts.
  OccasionScene.teddies: _Scene(
    back: [
      const Floaters(
        Glyphs.teddy,
        colors: [Color(0xFFB45309), Color(0xFFC2410C), Color(0xFFD6A77A)],
        count: 5,
        size: (24, 40),
        opacity: (0.32, 0.5),
        spin: 0.12,
      ),
    ],
    front: [
      const Drift(
        Glyphs.heart,
        colors: [Color(0xFFF472B6), Color(0xFFFB7185)],
        up: true,
        density: 1.6,
        max: 20,
        size: (5, 9),
        speed: (16, 32),
        spin: 0.2,
        opacity: (0.5, 0.85),
      ),
    ],
  ),
  // Promise Day: heart lanterns rising into a starry sky.
  OccasionScene.lanterns: _Scene(
    back: [
      const Twinkle(colors: [_white, Color(0xFFBFDBFE)]),
      const Drift(
        Glyphs.lantern,
        colors: [Color(0xFFFBBF24), Color(0xFFFB923C), Color(0xFFF472B6)],
        up: true,
        density: 1.2,
        max: 16,
        size: (7, 14),
        speed: (10, 22),
        sway: 26,
        spin: 0.08,
        opacity: (0.5, 0.85),
      ),
    ],
    front: [
      const Drift(
        Glyphs.lantern,
        colors: [Color(0xFFFBBF24), Color(0xFFF472B6)],
        up: true,
        density: 0.4,
        max: 5,
        size: (10, 14),
        speed: (16, 24),
        sway: 30,
        spin: 0.08,
        opacity: (0.7, 0.9),
        seed: 5,
      ),
    ],
  ),
  // Hug Day: pairs of hearts that keep coming together.
  OccasionScene.hugs: _Scene(
    back: [
      const Floaters(
        Glyphs.heartPair,
        colors: [Color(0xFFFB923C), Color(0xFFF43F5E), Color(0xFFF472B6)],
        count: 6,
        size: (26, 46),
        opacity: (0.28, 0.45),
        spin: 0.1,
      ),
    ],
    front: [
      const Drift(
        Glyphs.heartPair,
        colors: [Color(0xFFF43F5E), Color(0xFFFB923C)],
        up: true,
        density: 1,
        max: 12,
        size: (8, 12),
        speed: (16, 30),
        spin: 0.1,
        opacity: (0.55, 0.85),
      ),
    ],
  ),
  // Kiss Day: bubbles with hearts.
  OccasionScene.kisses: _Scene(
    back: [
      const Drift(
        Glyphs.bubble,
        colors: [Color(0xFFF472B6), Color(0xFFFB7185), Color(0xFFE879F9)],
        up: true,
        density: 1.2,
        max: 16,
        size: (14, 26),
        speed: (10, 22),
        sway: 24,
        spin: 0.05,
        opacity: (0.5, 0.8),
      ),
    ],
    front: [
      const Drift(
        Glyphs.heart,
        colors: [Color(0xFFDB2777), Color(0xFFE11D48)],
        up: true,
        density: 1.4,
        max: 18,
        size: (4, 7),
        speed: (18, 34),
        spin: 0.3,
        opacity: (0.55, 0.9),
      ),
    ],
  ),
  // Valentine's Day: a beating heart, hearts rising, sparkles.
  OccasionScene.hearts: _Scene(
    back: [
      const BeatingHeart(),
      const Drift(
        Glyphs.heart,
        colors: [Color(0xFFF43F5E), Color(0xFFEC4899), Color(0xFFFDA4AF)],
        up: true,
        density: 1.6,
        max: 20,
        size: (8, 16),
        speed: (14, 28),
        spin: 0.15,
        opacity: (0.3, 0.55),
      ),
    ],
    front: [
      const Drift(
        Glyphs.heart,
        colors: [Color(0xFFE11D48), Color(0xFFDB2777)],
        up: true,
        density: 1.4,
        max: 18,
        size: (4, 8),
        speed: (20, 38),
        spin: 0.3,
        opacity: (0.55, 0.9),
        seed: 6,
      ),
      const Drift(
        Glyphs.sparkle,
        colors: [_gold, _white],
        up: true,
        density: 0.8,
        max: 10,
        size: (3, 5),
        speed: (12, 24),
        opacity: (0.5, 0.9),
        seed: 7,
      ),
    ],
  ),
  // Mahalaya: the sky before dawn, kash flowers, shiuli falling.
  OccasionScene.dawn: _Scene(
    back: [
      const Twinkle(colors: [_white], top: 0.45),
      const DawnHorizon(),
    ],
    ground: [const KashGrass()],
    front: [
      const Drift(
        Glyphs.shiuli,
        colors: [_white],
        density: 1.8,
        max: 22,
        size: (5, 8),
        speed: (14, 28),
        spin: 0.6,
        opacity: (0.8, 1),
      ),
    ],
  ),
  // Durga Puja: dhunuchi smoke, kash flowers, shiuli and marigold.
  OccasionScene.pujo: _Scene(
    back: [
      const DhunuchiSmoke(),
      const Twinkle(colors: [_gold], density: 1.2, top: 0.5),
    ],
    ground: [const KashGrass()],
    front: [
      const Drift(
        Glyphs.shiuli,
        colors: [_white],
        density: 1.6,
        max: 20,
        size: (5, 8),
        speed: (16, 30),
        spin: 0.6,
        opacity: (0.8, 1),
      ),
      const Drift(
        Glyphs.petal,
        colors: [Color(0xFFF59E0B), Color(0xFFF97316)],
        density: 1.4,
        max: 18,
        size: (4, 7),
        speed: (22, 40),
        tumble: true,
        opacity: (0.65, 0.95),
        seed: 8,
      ),
    ],
  ),
  // Bijoya Dashami: sindoor in the air.
  OccasionScene.sindoor: _Scene(
    back: [const SindoorClouds()],
    ground: [const KashGrass()],
    front: [
      const Drift(
        Glyphs.dot,
        colors: [Color(0xFFDC2626), Color(0xFFEF4444), Color(0xFFB91C1C)],
        up: true,
        density: 4,
        max: 50,
        size: (1.5, 3.5),
        speed: (8, 22),
        sway: 30,
        opacity: (0.4, 0.8),
      ),
      const Drift(
        Glyphs.shiuli,
        colors: [_white],
        density: 0.7,
        max: 9,
        size: (5, 7),
        speed: (14, 24),
        spin: 0.6,
        opacity: (0.8, 1),
        seed: 9,
      ),
    ],
  ),
  // Bhoot Chaturdashi / Choti Diwali: a row of lamps, embers.
  OccasionScene.diyas: _Scene(
    back: [
      const Twinkle(colors: [_gold, _white]),
    ],
    ground: [const DiyaRow()],
    front: [
      const Drift(
        Glyphs.ember,
        colors: [_gold, Color(0xFFF97316)],
        up: true,
        density: 1.8,
        max: 24,
        size: (1.5, 3),
        speed: (14, 30),
        sway: 14,
        opacity: (0.5, 0.95),
      ),
    ],
  ),
  // Kali Puja: night, fireworks, lamps, hibiscus.
  OccasionScene.kaliNight: _Scene(
    back: [
      const Twinkle(colors: [_white]),
      const Fireworks(colors: [Color(0xFFF43F5E), _gold, Color(0xFFFB923C), _white], count: 3),
    ],
    ground: [const DiyaRow()],
    front: [
      const Drift(
        Glyphs.joba,
        colors: [Color(0xFFDC2626), Color(0xFFE11D48)],
        density: 0.9,
        max: 11,
        size: (7, 11),
        speed: (16, 28),
        spin: 0.5,
        opacity: (0.8, 1),
      ),
      const Drift(
        Glyphs.ember,
        colors: [_gold, Color(0xFFF97316)],
        up: true,
        density: 1.4,
        max: 18,
        size: (1.5, 3),
        speed: (14, 30),
        sway: 14,
        opacity: (0.5, 0.95),
        seed: 10,
      ),
    ],
  ),
  // Diwali: lanterns, fireworks, lamps, golden sparks.
  OccasionScene.diwali: _Scene(
    back: [
      const HangingLanterns(),
      const Fireworks(colors: [_gold, Color(0xFFF472B6), Color(0xFFFB923C), Color(0xFF34D399)], count: 2),
    ],
    ground: [const DiyaRow()],
    front: [
      const Drift(
        Glyphs.ember,
        colors: [_gold, Color(0xFFFDE68A), Color(0xFFF97316)],
        up: true,
        density: 2,
        max: 26,
        size: (1.5, 3),
        speed: (14, 30),
        sway: 14,
        opacity: (0.5, 0.95),
      ),
      const Drift(
        Glyphs.sparkle,
        colors: [_gold],
        up: true,
        density: 0.6,
        max: 8,
        size: (3, 5),
        speed: (10, 20),
        opacity: (0.6, 0.95),
        seed: 11,
      ),
    ],
  ),
  // Children's Day: balloons, confetti.
  OccasionScene.balloons: _Scene(
    back: [
      const Drift(
        Glyphs.balloon,
        colors: [
          Color(0xFFEF4444),
          Color(0xFFF59E0B),
          Color(0xFF22C55E),
          Color(0xFF3B82F6),
          Color(0xFFA855F7),
          Color(0xFFEC4899),
        ],
        up: true,
        density: 1.3,
        max: 16,
        size: (14, 24),
        speed: (14, 28),
        sway: 20,
        spin: 0.05,
        opacity: (0.55, 0.85),
      ),
    ],
    front: [
      // A few balloons over the page too: behind it they'd mostly hide
      // behind the cards.
      const Drift(
        Glyphs.balloon,
        colors: [Color(0xFFEF4444), Color(0xFFF59E0B), Color(0xFF3B82F6), Color(0xFFEC4899)],
        up: true,
        density: 0.45,
        max: 6,
        size: (11, 15),
        speed: (18, 30),
        sway: 20,
        spin: 0.05,
        opacity: (0.75, 0.9),
        seed: 12,
      ),
      const Drift(
        Glyphs.confetti,
        colors: [Color(0xFFEF4444), Color(0xFFF59E0B), Color(0xFF22C55E), Color(0xFF3B82F6), Color(0xFFEC4899)],
        density: 2.4,
        max: 30,
        size: (4, 7),
        speed: (26, 50),
        tumble: true,
        spin: 1.2,
        opacity: (0.65, 0.95),
      ),
    ],
  ),
  // Men's Day: soft bokeh and a slow constellation.
  OccasionScene.bokeh: _Scene(
    back: [
      const Floaters(
        Glyphs.orb,
        colors: [Color(0xFF2DD4BF), Color(0xFF60A5FA), Color(0xFF818CF8)],
        count: 9,
        size: (30, 80),
        opacity: (0.18, 0.32),
        wander: 60,
      ),
      const Constellation(),
    ],
    front: [
      const Drift(
        Glyphs.ember,
        colors: [Color(0xFF5EEAD4), Color(0xFF93C5FD)],
        up: true,
        density: 1.4,
        max: 18,
        size: (1.2, 2.4),
        speed: (10, 22),
        sway: 16,
        opacity: (0.4, 0.8),
      ),
    ],
  ),
  // The holidays (26–30 Dec): baubles hanging from the top, presents along
  // the bottom, slow snowflakes and silver glints.
  OccasionScene.holidays: _Scene(
    back: [
      const Twinkle(colors: [_white, Color(0xFFBAE6FD)], density: 2),
      const Baubles(),
    ],
    ground: [const GiftRow()],
    front: [
      const Drift(
        Glyphs.snowflake,
        colors: [_white],
        density: 0.9,
        max: 12,
        size: (7, 12),
        speed: (14, 28),
        opacity: (0.45, 0.8),
        spin: 0.3,
      ),
      const Drift(
        Glyphs.sparkle,
        colors: [Color(0xFFE2E8F0), _gold],
        density: 1,
        max: 14,
        size: (3, 5),
        speed: (10, 22),
        opacity: (0.4, 0.85),
        spin: 0.6,
        seed: 5,
      ),
    ],
  ),
  // New Year's Eve: a calm starry night, shooting stars, gold sparks rising
  // and glitter falling: waiting for midnight, when the fireworks begin
  // (New Year's Day is OccasionScene.fireworks).
  OccasionScene.countdown: _Scene(
    back: [
      const Twinkle(colors: [_white, _gold], density: 4.5),
      const ShootingStars(),
    ],
    front: [
      const Drift(
        Glyphs.ember,
        colors: [_gold, Color(0xFFFDE68A)],
        up: true,
        density: 1.4,
        max: 18,
        size: (2, 3.5),
        speed: (12, 26),
        sway: 14,
        opacity: (0.45, 0.9),
      ),
      const Drift(
        Glyphs.sparkle,
        colors: [_gold, Color(0xFFFDE68A)],
        density: 0.9,
        max: 12,
        size: (3, 5),
        speed: (10, 20),
        opacity: (0.4, 0.85),
        spin: 0.8,
        seed: 7,
      ),
    ],
  ),
};
