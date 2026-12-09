import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

import 'looks/look.dart';

/// FetchNet's violet identity: the colours of an ordinary day. Screens take
/// their colours from [BrandPalette] (`context.brand`), which is this
/// violet, or a theme's colours (an occasion's, or the one the user chose).
class AppColors {
  AppColors._();

  static const violetDeep = Color(0xFF4C1D95);
  static const violet = Color(0xFF6D28D9);
  static const violetBright = Color(0xFF7C3AED);
  static const purple = Color(0xFF9333EA);
  static const orchid = Color(0xFFC026D3);
  static const lilac = Color(0xFFC4B5FD);

  /// The signature gradient used on buttons, the logo and highlights.
  static const brandGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [violet, violetBright, purple, orchid],
    stops: [0, 0.35, 0.7, 1],
  );

  static LinearGradient softGradient(Brightness brightness) => brightness == Brightness.dark
      ? const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF241046), Color(0xFF1A0F33), Color(0xFF2A0F3D)],
        )
      : const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFF3EDFF), Color(0xFFF8F4FF), Color(0xFFFBEFFF)],
        );
}

/// The brand colours of the moment: FetchNet violet, or a theme's (see
/// [Look]). Part of the theme, so a change of theme fades across the whole app.
@immutable
class BrandPalette extends ThemeExtension<BrandPalette> {
  const BrandPalette({
    required this.deep,
    required this.base,
    required this.bright,
    required this.mid,
    required this.hot,
    required this.soft,
    required this.gradient,
    required this.wordmark,
    required this.wash,
    required this.blobs,
    required this.tile,
    required this.glyph,
    required this.motion,
    required this.motion2,
    this.scene,
  });

  /// FetchNet's own violet, exactly as it has always looked.
  factory BrandPalette.violet(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    return BrandPalette(
      deep: AppColors.violetDeep,
      base: AppColors.violet,
      bright: AppColors.violetBright,
      mid: AppColors.purple,
      hot: AppColors.orchid,
      soft: AppColors.lilac,
      gradient: AppColors.brandGradient,
      wordmark: AppColors.brandGradient,
      wash: AppColors.softGradient(brightness),
      blobs: const [AppColors.purple, AppColors.violetBright, AppColors.orchid],
      tile: const LinearGradient(
        begin: Alignment(-0.64, -0.77),
        end: Alignment(0.64, 0.77),
        colors: [Color(0xFFA78BFA), Color(0xFF7C3AED), Color(0xFF9333EA), Color(0xFFC026D3)],
        stops: [0, 0.42, 0.7, 1],
      ),
      glyph: const [Color(0xFF6A1BFF), Color(0xFF4E01FA), Color(0xFF7A1FE8)],
      motion: dark ? const Color(0xFF8B5CF6) : const Color(0xFF7C3AED),
      motion2: dark ? const Color(0xFFD946EF) : const Color(0xFFC026D3),
    );
  }

  /// A theme's palette: an occasion's or a user theme's.
  factory BrandPalette.look(Look look, Brightness brightness) {
    final s = look.spec;
    final dark = brightness == Brightness.dark;
    final violet = AppColors.softGradient(brightness);
    final gradient = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [s.base, s.bright, s.mid, s.hot],
      stops: const [0, 0.35, 0.7, 1],
    );
    return BrandPalette(
      deep: s.deep,
      base: s.base,
      bright: s.bright,
      mid: s.mid,
      hot: s.hot,
      soft: s.soft,
      gradient: gradient,
      // Themes' gradients are often darker than violet (chocolate, navy, the
      // night of Kali Puja): on a dark page the word is lifted towards the
      // pale tint so it still reads.
      wordmark: dark
          ? LinearGradient(
              begin: gradient.begin,
              end: gradient.end,
              colors: [for (final c in gradient.colors) Color.lerp(c, s.soft, 0.5)!],
              stops: gradient.stops,
            )
          : gradient,
      wash: LinearGradient(
        begin: violet.begin,
        end: violet.end,
        colors: [for (final c in violet.colors) AppTheme.retint(c, s.hue, s.saturation)],
      ),
      blobs: s.blobs ?? [s.mid, s.bright, s.hot],
      tile: LinearGradient(
        begin: const Alignment(-0.64, -0.77),
        end: const Alignment(0.64, 0.77),
        colors: [Color.lerp(s.bright, Colors.white, 0.35)!, s.bright, s.mid, s.hot],
        stops: const [0, 0.42, 0.7, 1],
      ),
      glyph: [s.bright, s.base, s.mid],
      motion: dark ? Color.lerp(s.bright, Colors.white, 0.18)! : s.bright,
      motion2: dark ? Color.lerp(s.hot, Colors.white, 0.18)! : s.hot,
      scene: look.scene,
    );
  }

  /// Darkest shade, then the gradient's four stops, then a pale tint.
  final Color deep;
  final Color base;
  final Color bright;
  final Color mid;
  final Color hot;
  final Color soft;

  /// Buttons and highlights (white text sits on it).
  final LinearGradient gradient;

  /// Gradient text on the page, such as the word "FetchNet".
  final LinearGradient wordmark;

  /// The page wash behind everything (see AuroraBackground).
  final LinearGradient wash;

  /// The wallpaper's three glows.
  final List<Color> blobs;

  /// The app-icon tile of the animated page icons.
  final LinearGradient tile;

  /// The logo glyph's gradient.
  final List<Color> glyph;

  /// The animated icons' two colours.
  final Color motion;
  final Color motion2;

  /// The occasion's live wallpaper and overlay; `null` on ordinary days.
  final Enum? scene;

  /// The palette of [context]'s theme (FetchNet violet if it has none).
  static BrandPalette from(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<BrandPalette>() ?? BrandPalette.violet(theme.brightness);
  }

  @override
  BrandPalette copyWith() => this;

  @override
  BrandPalette lerp(BrandPalette? other, double t) {
    if (other == null) return this;
    Color c(Color a, Color b) => Color.lerp(a, b, t)!;
    List<Color> list(List<Color> a, List<Color> b) =>
        a.length == b.length ? [for (var i = 0; i < a.length; i++) c(a[i], b[i])] : (t < 0.5 ? a : b);
    return BrandPalette(
      deep: c(deep, other.deep),
      base: c(base, other.base),
      bright: c(bright, other.bright),
      mid: c(mid, other.mid),
      hot: c(hot, other.hot),
      soft: c(soft, other.soft),
      gradient: LinearGradient.lerp(gradient, other.gradient, t)!,
      wordmark: LinearGradient.lerp(wordmark, other.wordmark, t)!,
      wash: LinearGradient.lerp(wash, other.wash, t)!,
      blobs: list(blobs, other.blobs),
      tile: LinearGradient.lerp(tile, other.tile, t)!,
      glyph: list(glyph, other.glyph),
      motion: c(motion, other.motion),
      motion2: c(motion2, other.motion2),
      scene: t < 0.5 ? scene : other.scene,
    );
  }
}

/// `context.brand`: the colours of the moment (see [BrandPalette]).
extension BrandOf on BuildContext {
  BrandPalette get brand => BrandPalette.from(this);
}

class AppTheme {
  AppTheme._();

  /// [look]: an occasion's colours; FetchNet violet without one.
  static ThemeData light([Look? look]) => _build(Brightness.light, look);
  static ThemeData dark([Look? look]) => _build(Brightness.dark, look);

  /// FetchNet's violet surfaces turned to [hue] (keeping each one's small
  /// difference from violet), with [saturation] times the colour. The
  /// lightness stays, so text reads exactly as well as on violet.
  static Color retint(Color violet, double hue, double saturation) {
    final hsl = HSLColor.fromColor(violet);
    return hsl
        .withHue((hsl.hue + hue - 262 + 360) % 360)
        .withSaturation((hsl.saturation * saturation).clamp(0.0, 1.0))
        .toColor();
  }

  static ThemeData _build(Brightness brightness, Look? look) {
    final isDark = brightness == Brightness.dark;
    final spec = look?.spec;
    Color surface(Color violet) => spec == null ? violet : retint(violet, spec.hue, spec.saturation);
    var scheme = ColorScheme.fromSeed(seedColor: spec?.bright ?? AppColors.violetBright, brightness: brightness);
    scheme = scheme.copyWith(
      primary: spec == null
          ? (isDark ? const Color(0xFFB79BFF) : AppColors.violet)
          : (isDark ? spec.primaryDark : spec.primaryLight),
      secondary: spec == null
          ? (isDark ? const Color(0xFFE29BFF) : AppColors.purple)
          : (isDark ? spec.secondaryDark : spec.secondaryLight),
      surface: surface(isDark ? const Color(0xFF120B1F) : const Color(0xFFFCFAFF)),
      surfaceContainerLowest: isDark ? surface(const Color(0xFF0D0817)) : Colors.white,
      surfaceContainerLow: surface(isDark ? const Color(0xFF1A1229) : const Color(0xFFF6F1FF)),
      surfaceContainer: surface(isDark ? const Color(0xFF1F1630) : const Color(0xFFF1EAFE)),
      surfaceContainerHigh: surface(isDark ? const Color(0xFF261B3A) : const Color(0xFFEBE2FC)),
      surfaceContainerHighest: surface(isDark ? const Color(0xFF2E2245) : const Color(0xFFE4D9FA)),
    );

    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      brightness: brightness,
      scaffoldBackgroundColor: scheme.surface,
      visualDensity: VisualDensity.standard,
      extensions: [look == null ? BrandPalette.violet(brightness) : BrandPalette.look(look, brightness)],
    );

    final text = base.textTheme.apply(bodyColor: scheme.onSurface, displayColor: scheme.onSurface);

    return base.copyWith(
      textTheme: text.copyWith(
        headlineLarge: text.headlineLarge?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -1),
        headlineMedium: text.headlineMedium?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.8),
        headlineSmall: text.headlineSmall?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.5),
        titleLarge: text.titleLarge?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.3),
        titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: text.titleLarge?.copyWith(fontWeight: FontWeight.w800),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
        color: scheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: scheme.outlineVariant.withValues(alpha: isDark ? 0.25 : 0.45)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerLowest,
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.6)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: scheme.primary, width: 1.6),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          selectedBackgroundColor: scheme.primaryContainer,
          selectedForegroundColor: scheme.onPrimaryContainer,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scheme.surfaceContainerLow,
        indicatorColor: scheme.primaryContainer,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        height: 72,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            fontSize: 12,
            fontWeight: states.contains(WidgetState.selected) ? FontWeight.w800 : FontWeight.w600,
          ),
        ),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: Colors.transparent,
        indicatorColor: scheme.primaryContainer,
        selectedLabelTextStyle: TextStyle(fontWeight: FontWeight.w800, color: scheme.onSurface),
        unselectedLabelTextStyle: TextStyle(fontWeight: FontWeight.w600, color: scheme.onSurfaceVariant),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      dividerTheme: DividerThemeData(color: scheme.outlineVariant.withValues(alpha: 0.4), space: 1),
      checkboxTheme: CheckboxThemeData(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6))),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        },
      ),
    );
  }
}
