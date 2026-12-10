import 'package:flutter/material.dart';

import '../../core/app_services.dart';
import '../../core/occasions/occasions.dart';
import '../../core/theme.dart';
import '../../core/user_themes/user_theme.dart';
import '../../widgets/brand.dart';
import '../../widgets/sub_page.dart';
import '../shell/home_shell.dart';
import 'settings_widgets.dart';

/// Settings → Themes: the user themes, each with a live preview. The one
/// picked is worn whenever no occasion is on; during an occasion (whose
/// theme always wins) they can't be changed.
///
/// The previews are in light or dark as Settings → Theme says (System
/// follows the device), the way the theme will actually be worn.
class ThemesScreen extends StatelessWidget {
  const ThemesScreen({super.key});

  /// What theme previews are shown in: the user's own light or dark choice
  /// (System: the device's), even while an occasion keeps the app dark.
  static Brightness previewBrightness(BuildContext context, ThemeMode mode) => switch (mode) {
    ThemeMode.light => Brightness.light,
    ThemeMode.dark => Brightness.dark,
    ThemeMode.system => MediaQuery.platformBrightnessOf(context),
  };

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    final wide = Breakpoints.isWide(context);
    final body = ListenableBuilder(
      listenable: Listenable.merge([services.userTheme, services.occasion, services.themeMode]),
      builder: (context, _) {
        final occasion = services.occasion.value;
        final locked = occasion != null;
        final theme = Theme.of(context);
        final pad = wide ? 28.0 : 16.0;
        final preview = previewBrightness(context, services.themeMode.value);
        return CustomScrollView(
          slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(pad, MediaQuery.paddingOf(context).top + 4, pad, 0),
              sliver: SliverToBoxAdapter(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1100),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Colours, a live wallpaper and a little weather of their own. '
                          'Shown here in light or dark as you picked under Theme.',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            height: 1.45,
                          ),
                        ),
                        if (locked) ...[
                          const SizedBox(height: 14),
                          OccasionThemeNotice(day: occasion, endsOn: services.occasion.endsOn),
                        ],
                        const SizedBox(height: 16),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(pad, 0, pad, 32 + MediaQuery.paddingOf(context).bottom),
              sliver: SliverConstrainedCrossAxis(
                maxExtent: 1100,
                sliver: SliverGrid.builder(
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 230,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childAspectRatio: 0.56,
                  ),
                  itemCount: UserTheme.values.length,
                  itemBuilder: (context, i) {
                    final t = UserTheme.values[i];
                    return ThemeCard(
                      theme: t,
                      brightness: preview,
                      selected: services.userTheme.value == t,
                      onTap: locked ? null : () => services.setUserTheme(t),
                    );
                  },
                ),
              ),
            ),
          ],
        );
      },
    );
    // Wide screens have no aurora of their own: the chosen theme's
    // wallpaper still shows (see SubPageScaffold).
    return SubPageScaffold(title: 'Themes', background: !wide, body: body);
  }
}

/// One theme: a live preview, its name and what it brings.
class ThemeCard extends StatelessWidget {
  const ThemeCard({
    super.key,
    required this.theme,
    required this.brightness,
    required this.selected,
    required this.onTap,
  });

  final UserTheme theme;
  final Brightness brightness;
  final bool selected;

  /// `null`: can't be picked now (an occasion's theme is on).
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final scheme = t.colorScheme;
    final enabled = onTap != null;
    return Semantics(
      button: true,
      selected: selected,
      enabled: enabled,
      label: '${theme.label} theme. ${theme.description}',
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 200),
        opacity: enabled ? 1 : 0.45,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          decoration: BoxDecoration(
            color: selected
                ? scheme.primaryContainer.withValues(alpha: 0.5)
                : scheme.surfaceContainerHigh.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected ? scheme.primary : scheme.outlineVariant.withValues(alpha: 0.5),
              width: selected ? 2 : 1,
            ),
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(20),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          ExcludeSemantics(
                            child: ThemePreview(theme: theme, brightness: brightness),
                          ),
                          if (selected)
                            Positioned(
                              top: 6,
                              right: 6,
                              child: Container(
                                padding: const EdgeInsets.all(3),
                                decoration: BoxDecoration(gradient: context.brand.gradient, shape: BoxShape.circle),
                                child: const Icon(Icons.check_rounded, size: 16, color: Colors.white),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      theme.label,
                      style: t.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w900,
                        color: selected ? scheme.primary : null,
                      ),
                    ),
                    Text(
                      theme.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: t.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A little FetchNet in [theme] and [brightness]: its colours, its live
/// wallpaper and overlay. Laid out at phone size and scaled down, so the
/// scene looks as it will, only smaller.
class ThemePreview extends StatelessWidget {
  const ThemePreview({super.key, required this.theme, required this.brightness});

  final UserTheme theme;
  final Brightness brightness;

  static const _phone = Size(390, 640);

  @override
  Widget build(BuildContext context) {
    final data = brightness == Brightness.dark ? AppTheme.dark(theme.look) : AppTheme.light(theme.look);
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: IgnorePointer(
        child: FittedBox(
          fit: BoxFit.cover,
          alignment: Alignment.topCenter,
          child: SizedBox.fromSize(
            size: _phone,
            child: MediaQuery.removePadding(
              context: context,
              removeTop: true,
              removeBottom: true,
              child: Theme(
                data: data,
                child: Builder(
                  builder: (context) => ColoredBox(
                    color: Theme.of(context).colorScheme.surface,
                    child: const AuroraBackground(intensity: 0.6, child: _MiniHome()),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Home, roughly: the logo, the link box and its button, two cards.
class _MiniHome extends StatelessWidget {
  const _MiniHome();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    Widget line(double w, {double h = 10}) => FractionallySizedBox(
      alignment: Alignment.centerLeft,
      widthFactor: w,
      child: Container(
        height: h,
        decoration: BoxDecoration(
          color: scheme.onSurfaceVariant.withValues(alpha: 0.28),
          borderRadius: BorderRadius.circular(h),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 40, 22, 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const FetchNetLogo(size: 48),
              const SizedBox(width: 12),
              GradientText('FetchNet', style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900)),
            ],
          ),
          const SizedBox(height: 40),
          Text(
            'Paste. Pick. Done.',
            style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900, color: scheme.onSurface),
          ),
          const SizedBox(height: 22),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.4)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  height: 52,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  alignment: Alignment.centerLeft,
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerLowest,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.6)),
                  ),
                  child: line(0.6),
                ),
                const SizedBox(height: 12),
                GradientButton(label: 'Fetch', icon: Icons.bolt_rounded, expand: true, onPressed: () {}),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              for (final (i, icon) in const [Icons.movie_rounded, Icons.music_note_rounded].indexed) ...[
                if (i > 0) const SizedBox(width: 12),
                Expanded(
                  child: Container(
                    height: 120,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            gradient: context.brand.gradient,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(icon, color: Colors.white, size: 22),
                        ),
                        const Spacer(),
                        line(0.7),
                        const SizedBox(height: 8),
                        line(0.45, h: 8),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// Shown while an occasion's theme is on: why the theme settings can't be
/// changed, and when the user's own theme comes back.
class OccasionThemeNotice extends StatelessWidget {
  const OccasionThemeNotice({super.key, required this.day, required this.endsOn});

  final OccasionDay day;
  final DateTime? endsOn;

  static const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

  static String _date(DateTime d) => '${d.day} ${_months[d.month - 1]}';

  @override
  Widget build(BuildContext context) {
    final name = day.occasion.label;
    final end = endsOn;
    final back = end == null
        ? 'Your theme and light or dark choice come back when it ends.'
        : end == day.date
        ? 'Your theme and light or dark choice come back tomorrow.'
        : 'Your theme and light or dark choice come back on ${_date(end.add(const Duration(days: 1)))}.';
    return TipBox(
      icon: Icons.celebration_rounded,
      text: "It's $name, so FetchNet is wearing its $name theme, in dark. $back",
    );
  }
}
