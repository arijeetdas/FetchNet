import 'dart:ui' show Color;

import '../looks/look.dart';

export '../looks/look.dart';

/// A user theme's live wallpaper and overlay (drawn by
/// `widgets/scenes/theme_scenes.dart`). Occasion scenes are separate
/// (`OccasionScene`): don't add those here.
enum ThemeScene {
  summer,
  winter,
  autumn,
  spring,
  rainy,
  snowfall,
  thunderstorm,
  avalanche,
  volcano,
  desert,
  forest,
  ocean,
  sunset,
  galaxy,
  aurora,
}

/// The themes users choose from in Settings → Themes. One is worn whenever
/// no occasion is on (an occasion's theme always wins, see
/// `lib/core/occasions/`), in light or dark as the user picked, so each is
/// made for both. [fetchnet] is the default: FetchNet's own violet.
///
/// Every theme here is listed in `docs/THEMES.md` (a test checks it).
enum UserTheme {
  fetchnet('FetchNet', "FetchNet's own violet", null, null),
  summer(
    'Summer',
    'Sunshine, drifting clouds, warm light',
    BrandSpec(
      deep: Color(0xFF7C2D12),
      base: Color(0xFFC2410C),
      bright: Color(0xFFEA580C),
      mid: Color(0xFFD97706),
      hot: Color(0xFFDB2777),
      soft: Color(0xFFFDE68A),
      primaryLight: Color(0xFFC2410C),
      primaryDark: Color(0xFFFDBA74),
      secondaryLight: Color(0xFF0E7490),
      secondaryDark: Color(0xFF67E8F9),
      hue: 38,
      saturation: 0.9,
      blobs: [Color(0xFFFBBF24), Color(0xFFFB923C), Color(0xFF38BDF8)],
    ),
    ThemeScene.summer,
  ),
  winter(
    'Winter',
    'Icicles, frost and a few slow flakes',
    BrandSpec(
      deep: Color(0xFF172554),
      base: Color(0xFF1E40AF),
      bright: Color(0xFF2563EB),
      mid: Color(0xFF0369A1),
      hot: Color(0xFF0E7490),
      soft: Color(0xFFBAE6FD),
      primaryLight: Color(0xFF1D4ED8),
      primaryDark: Color(0xFF93C5FD),
      secondaryLight: Color(0xFF0E7490),
      secondaryDark: Color(0xFF67E8F9),
      hue: 210,
      saturation: 0.55,
      blobs: [Color(0xFF93C5FD), Color(0xFF38BDF8), Color(0xFFA5B4FC)],
    ),
    ThemeScene.winter,
  ),
  autumn(
    'Autumn',
    'Falling maple leaves in rust and gold',
    BrandSpec(
      deep: Color(0xFF431407),
      base: Color(0xFF9A3412),
      bright: Color(0xFFC2410C),
      mid: Color(0xFFB45309),
      hot: Color(0xFF991B1B),
      soft: Color(0xFFFED7AA),
      primaryLight: Color(0xFFC2410C),
      primaryDark: Color(0xFFFDBA74),
      secondaryLight: Color(0xFFA16207),
      secondaryDark: Color(0xFFFDE047),
      hue: 24,
      saturation: 0.75,
      blobs: [Color(0xFFEA580C), Color(0xFFF59E0B), Color(0xFFB91C1C)],
    ),
    ThemeScene.autumn,
  ),
  spring(
    'Spring',
    'Blossoms, petals and butterflies',
    BrandSpec(
      deep: Color(0xFF052E16),
      base: Color(0xFF15803D),
      bright: Color(0xFF16A34A),
      mid: Color(0xFFDB2777),
      hot: Color(0xFFBE185D),
      soft: Color(0xFFBBF7D0),
      primaryLight: Color(0xFF15803D),
      primaryDark: Color(0xFF86EFAC),
      secondaryLight: Color(0xFFBE185D),
      secondaryDark: Color(0xFFF9A8D4),
      hue: 140,
      saturation: 0.6,
      blobs: [Color(0xFF4ADE80), Color(0xFFF472B6), Color(0xFFFDE047)],
    ),
    ThemeScene.spring,
  ),
  rainy(
    'Rainy',
    'Grey clouds, steady rain, ripples',
    BrandSpec(
      deep: Color(0xFF0F172A),
      base: Color(0xFF334155),
      bright: Color(0xFF0F766E),
      mid: Color(0xFF1E40AF),
      hot: Color(0xFF475569),
      soft: Color(0xFFCBD5E1),
      primaryLight: Color(0xFF0F766E),
      primaryDark: Color(0xFF5EEAD4),
      secondaryLight: Color(0xFF334155),
      secondaryDark: Color(0xFF94A3B8),
      hue: 205,
      saturation: 0.35,
      blobs: [Color(0xFF64748B), Color(0xFF0EA5E9), Color(0xFF2DD4BF)],
    ),
    ThemeScene.rainy,
  ),
  snowfall(
    'Snowfall',
    'Thick snow falling, banks along the ground',
    BrandSpec(
      deep: Color(0xFF1E1B4B),
      base: Color(0xFF1E3A8A),
      bright: Color(0xFF3B82F6),
      mid: Color(0xFF6366F1),
      hot: Color(0xFF0284C7),
      soft: Color(0xFFE0F2FE),
      primaryLight: Color(0xFF2563EB),
      primaryDark: Color(0xFFBFDBFE),
      secondaryLight: Color(0xFF4F46E5),
      secondaryDark: Color(0xFFC7D2FE),
      hue: 218,
      saturation: 0.45,
      blobs: [Color(0xFFBFDBFE), Color(0xFFA5B4FC), Color(0xFFE0F2FE)],
    ),
    ThemeScene.snowfall,
  ),
  thunderstorm(
    'Thunderstorm',
    'Dark clouds, driving rain, lightning',
    BrandSpec(
      deep: Color(0xFF0F172A),
      base: Color(0xFF1E293B),
      bright: Color(0xFF3730A3),
      mid: Color(0xFF4338CA),
      hot: Color(0xFF1D4ED8),
      soft: Color(0xFFFDE68A),
      primaryLight: Color(0xFF4338CA),
      primaryDark: Color(0xFFA5B4FC),
      secondaryLight: Color(0xFFA16207),
      secondaryDark: Color(0xFFFDE047),
      hue: 232,
      saturation: 0.5,
      blobs: [Color(0xFF6366F1), Color(0xFFFACC15), Color(0xFF38BDF8)],
    ),
    ThemeScene.thunderstorm,
  ),
  avalanche(
    'Avalanche',
    'Snowy peaks and a slide of snow',
    BrandSpec(
      deep: Color(0xFF082F49),
      base: Color(0xFF0C4A6E),
      bright: Color(0xFF0369A1),
      mid: Color(0xFF075985),
      hot: Color(0xFF475569),
      soft: Color(0xFFF0F9FF),
      primaryLight: Color(0xFF0369A1),
      primaryDark: Color(0xFFBAE6FD),
      secondaryLight: Color(0xFF475569),
      secondaryDark: Color(0xFFE2E8F0),
      hue: 200,
      saturation: 0.3,
      blobs: [Color(0xFFE0F2FE), Color(0xFF7DD3FC), Color(0xFFCBD5E1)],
    ),
    ThemeScene.avalanche,
  ),
  volcano(
    'Volcano',
    'A glowing crater, embers and ash',
    BrandSpec(
      deep: Color(0xFF1C0A05),
      base: Color(0xFF7F1D1D),
      bright: Color(0xFFB91C1C),
      mid: Color(0xFFC2410C),
      hot: Color(0xFF9A3412),
      soft: Color(0xFFFDBA74),
      primaryLight: Color(0xFFB91C1C),
      primaryDark: Color(0xFFFCA5A5),
      secondaryLight: Color(0xFFC2410C),
      secondaryDark: Color(0xFFFDBA74),
      hue: 10,
      saturation: 0.5,
      blobs: [Color(0xFFEF4444), Color(0xFFF97316), Color(0xFFFACC15)],
    ),
    ThemeScene.volcano,
  ),
  desert(
    'Desert',
    'Dunes, a hazy sun, blowing sand',
    BrandSpec(
      deep: Color(0xFF451A03),
      base: Color(0xFF92400E),
      bright: Color(0xFFB45309),
      mid: Color(0xFFA16207),
      hot: Color(0xFF9A3412),
      soft: Color(0xFFFDE68A),
      primaryLight: Color(0xFFB45309),
      primaryDark: Color(0xFFFCD34D),
      secondaryLight: Color(0xFF0F766E),
      secondaryDark: Color(0xFF5EEAD4),
      hue: 36,
      saturation: 0.6,
      blobs: [Color(0xFFF59E0B), Color(0xFFFDBA74), Color(0xFFEA580C)],
    ),
    ThemeScene.desert,
  ),
  forest(
    'Forest',
    'Pines, light through the trees, fireflies',
    BrandSpec(
      deep: Color(0xFF052E16),
      base: Color(0xFF14532D),
      bright: Color(0xFF166534),
      mid: Color(0xFF15803D),
      hot: Color(0xFF3F6212),
      soft: Color(0xFFBBF7D0),
      primaryLight: Color(0xFF166534),
      primaryDark: Color(0xFF86EFAC),
      secondaryLight: Color(0xFF3F6212),
      secondaryDark: Color(0xFFD9F99D),
      hue: 145,
      saturation: 0.55,
      blobs: [Color(0xFF22C55E), Color(0xFFA3E635), Color(0xFFFDE047)],
    ),
    ThemeScene.forest,
  ),
  ocean(
    'Ocean',
    'Waves, sunbeams and rising bubbles',
    BrandSpec(
      deep: Color(0xFF082F49),
      base: Color(0xFF0C4A6E),
      bright: Color(0xFF0369A1),
      mid: Color(0xFF0E7490),
      hot: Color(0xFF1D4ED8),
      soft: Color(0xFFA5F3FC),
      primaryLight: Color(0xFF0E7490),
      primaryDark: Color(0xFF67E8F9),
      secondaryLight: Color(0xFF1D4ED8),
      secondaryDark: Color(0xFF93C5FD),
      hue: 195,
      saturation: 0.7,
      blobs: [Color(0xFF22D3EE), Color(0xFF3B82F6), Color(0xFF2DD4BF)],
    ),
    ThemeScene.ocean,
  ),
  sunset(
    'Sunset',
    'A setting sun, pink clouds, birds flying home',
    BrandSpec(
      deep: Color(0xFF4A044E),
      base: Color(0xFF9D174D),
      bright: Color(0xFFDB2777),
      mid: Color(0xFFEA580C),
      hot: Color(0xFFC2410C),
      soft: Color(0xFFFED7AA),
      primaryLight: Color(0xFFBE185D),
      primaryDark: Color(0xFFF9A8D4),
      secondaryLight: Color(0xFFC2410C),
      secondaryDark: Color(0xFFFDBA74),
      hue: 340,
      saturation: 0.7,
      blobs: [Color(0xFFF97316), Color(0xFFEC4899), Color(0xFFA855F7)],
    ),
    ThemeScene.sunset,
  ),
  galaxy(
    'Galaxy',
    'Stars, nebulae and shooting stars',
    BrandSpec(
      deep: Color(0xFF0B0A1F),
      base: Color(0xFF312E81),
      bright: Color(0xFF4338CA),
      mid: Color(0xFFA21CAF),
      hot: Color(0xFF0E7490),
      soft: Color(0xFFA5F3FC),
      primaryLight: Color(0xFF4338CA),
      primaryDark: Color(0xFFA5B4FC),
      secondaryLight: Color(0xFFA21CAF),
      secondaryDark: Color(0xFFF0ABFC),
      hue: 245,
      saturation: 0.7,
      blobs: [Color(0xFF6366F1), Color(0xFFD946EF), Color(0xFF22D3EE)],
    ),
    ThemeScene.galaxy,
  ),
  aurora(
    'Aurora',
    'Northern lights over the mountains',
    BrandSpec(
      deep: Color(0xFF022C22),
      base: Color(0xFF065F46),
      bright: Color(0xFF047857),
      mid: Color(0xFF0E7490),
      hot: Color(0xFF6D28D9),
      soft: Color(0xFFA7F3D0),
      primaryLight: Color(0xFF047857),
      primaryDark: Color(0xFF6EE7B7),
      secondaryLight: Color(0xFF7C3AED),
      secondaryDark: Color(0xFFC4B5FD),
      hue: 175,
      saturation: 0.5,
      blobs: [Color(0xFF34D399), Color(0xFF22D3EE), Color(0xFFA78BFA)],
    ),
    ThemeScene.aurora,
  );

  const UserTheme(this.label, this.description, this._spec, this._scene);

  final String label;
  final String description;
  final BrandSpec? _spec;
  final ThemeScene? _scene;

  /// Its colours and scene; `null` for [fetchnet] (FetchNet violet, no
  /// live wallpaper).
  Look? get look => _spec == null ? null : _UserLook(_spec, _scene!);

  /// The saved name back to a theme ([fetchnet] if it's gone).
  static UserTheme fromName(String? name) => values.firstWhere((t) => t.name == name, orElse: () => fetchnet);
}

class _UserLook implements Look {
  const _UserLook(this.spec, this.scene);

  @override
  final BrandSpec spec;

  @override
  final ThemeScene scene;

  @override
  bool operator ==(Object other) => other is _UserLook && other.scene == scene;

  @override
  int get hashCode => scene.hashCode;
}
