import 'dart:ui' show Color;

/// What both kinds of theme are made of. There are two kinds, kept apart:
///
/// * **Occasion themes** (`lib/core/occasions/`): put on by the calendar
///   (Christmas, Durga Puja…), dark only, and they win over everything.
///   Users can't choose or turn them off.
/// * **User themes** (`lib/core/user_themes/`): chosen in Settings → Themes
///   (Summer, Rainy…), made for light and dark, and worn whenever no
///   occasion is on.
///
/// Both are a [Look]: a [BrandSpec] (the colours) and a scene (the live
/// wallpaper, drawn by `widgets/scenes/`). Every theme is listed in
/// `docs/THEMES.md`: keep it up to date (a test checks it).
abstract interface class Look {
  BrandSpec get spec;

  /// An `OccasionScene` (occasion themes) or a `ThemeScene` (user themes).
  Enum get scene;
}

/// A theme's colours. Everything in the app that was FetchNet violet takes
/// these instead: buttons, gradients, the logo, the page tint.
class BrandSpec {
  const BrandSpec({
    required this.deep,
    required this.base,
    required this.bright,
    required this.mid,
    required this.hot,
    required this.soft,
    required this.primaryLight,
    required this.primaryDark,
    required this.secondaryLight,
    required this.secondaryDark,
    required this.hue,
    this.saturation = 1,
    this.blobs,
  });

  /// Darkest shade (shadows, the logo's inner depth).
  final Color deep;

  /// The gradient's four stops, left to right. White text sits on them, so
  /// each keeps a contrast of 3:1 or more with white.
  final Color base;
  final Color bright;
  final Color mid;
  final Color hot;

  /// A pale tint (highlights on dark backgrounds).
  final Color soft;

  /// The Material colour scheme's primary and secondary.
  final Color primaryLight;
  final Color primaryDark;
  final Color secondaryLight;
  final Color secondaryDark;

  /// Hue of the page and card surfaces (FetchNet's own are 262°, violet),
  /// and how saturated they are compared with FetchNet's.
  final double hue;
  final double saturation;

  /// The wallpaper's three glows (default: [mid], [bright], [hot]).
  final List<Color>? blobs;
}
