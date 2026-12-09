import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../core/app_services.dart';
import '../../core/occasions/occasion_look.dart';
import '../../core/user_themes/user_theme.dart';
import '../../core/theme.dart';
import '../motion/motion_core.dart' show MotionClock;

// The drawing kit (shared by both kinds of theme).
part 'scene_layers.dart';
part 'nature_layers.dart';
part 'world_layers.dart';
// Occasion themes' scenes (by date, top priority).
part 'occasion_scenes.dart';
// User themes' scenes (chosen in Settings → Themes).
part 'theme_scenes.dart';

/// A theme's live wallpaper ([front] false: behind the page) or its overlay
/// ([front] true: over the page, never in the way of a tap). The theme is an
/// occasion's ([OccasionScene], `occasion_scenes.dart`) or the one the user
/// chose ([ThemeScene], `theme_scenes.dart`); both are drawn with the kit in
/// `scene_layers.dart`.
///
/// Everything moves with [MotionClock], the app's one clock, and every
/// particle's place is worked out from that time alone. So the scene never
/// starts over: open another screen and it is exactly where it was, still
/// going. It loops for ever with no seam. Settings → Show animations off
/// (or the system's reduce motion) holds it still.
class LiveSceneLayer extends StatefulWidget {
  const LiveSceneLayer({super.key, required this.scene, required this.front, this.intensity = 1});

  final Enum scene;
  final bool front;

  /// How strong the wallpaper's glows are (AuroraBackground's intensity).
  final double intensity;

  @override
  State<LiveSceneLayer> createState() => _LiveSceneLayerState();
}

class _LiveSceneLayerState extends State<LiveSceneLayer> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker((_) => _time.value = MotionClock.seconds);
  final ValueNotifier<double> _time = ValueNotifier(MotionClock.seconds);
  ValueNotifier<bool>? _animations;
  bool _still = false;

  /// The moment a still scene shows: everything already spread out.
  static const _stillTime = 47.0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _animations ??= AppScope.of(context).showAnimations..addListener(_sync);
    _sync();
  }

  void _sync() {
    final still = !_animations!.value || MediaQuery.disableAnimationsOf(context);
    if (!still && !_ticker.isActive) _ticker.start();
    if (still && _ticker.isActive) _ticker.stop();
    if (still != _still && mounted) setState(() => _still = still);
  }

  @override
  void dispose() {
    _animations?.removeListener(_sync);
    _ticker.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final layers = _sceneOf(widget.scene);
    return IgnorePointer(
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: CustomPaint(
            size: Size.infinite,
            isComplex: true,
            willChange: !_still,
            painter: _ScenePainter(
              layers: widget.front ? [...layers.ground, ...layers.front] : [Glows(widget.intensity), ...layers.back],
              time: _time,
              still: _still,
              dark: Theme.of(context).brightness == Brightness.dark,
              brand: context.brand,
              // The page's bottom inset (the floating nav bar on phones):
              // the ground (lamps, grass, snow) stands just above it.
              ground: MediaQuery.paddingOf(context).bottom,
            ),
          ),
        ),
      ),
    );
  }
}

class _ScenePainter extends CustomPainter {
  _ScenePainter({
    required this.layers,
    required this.time,
    required this.still,
    required this.dark,
    required this.brand,
    required this.ground,
  }) : super(repaint: still ? null : time);

  final List<SceneLayer> layers;
  final ValueNotifier<double> time;
  final bool still;
  final bool dark;
  final BrandPalette brand;

  /// The page's bottom inset.
  final double ground;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas.clipRect(Offset.zero & size);
    final frame = SceneFrame(
      t: still ? _LiveSceneLayerState._stillTime : time.value,
      size: size,
      dark: dark,
      brand: brand,
      bottom: math.max(0, size.height - ground),
    );
    for (final layer in layers) {
      layer.paint(canvas, frame);
    }
  }

  @override
  bool shouldRepaint(_ScenePainter old) =>
      old.layers != layers || old.still != still || old.dark != dark || old.brand != brand || old.ground != ground;
}

/// The layers of [key]'s scene: an occasion's or a user theme's.
_Scene _sceneOf(Enum key) => switch (key) {
  OccasionScene() => _occasionScenes[key]!,
  ThemeScene() => _themeScenes[key]!,
  _ => const _Scene(),
};

/// What a layer draws from.
class SceneFrame {
  const SceneFrame({
    required this.t,
    required this.size,
    required this.dark,
    required this.brand,
    required this.bottom,
  });

  /// [MotionClock] seconds.
  final double t;
  final Size size;
  final bool dark;
  final BrandPalette brand;

  /// Where the ground is: the bottom of what the page shows (above a
  /// floating nav bar).
  final double bottom;

  double get w => size.width;
  double get h => size.height;
}

abstract class SceneLayer {
  const SceneLayer();
  void paint(Canvas c, SceneFrame f);
}

class _Scene {
  const _Scene({this.back = const [], this.ground = const [], this.front = const []});

  /// Behind the page.
  final List<SceneLayer> back;

  /// Along the bottom, over the page (behind the page it would be hidden by
  /// the cards and the nav bar): lamps, grass, snow.
  final List<SceneLayer> ground;

  /// Over the page.
  final List<SceneLayer> front;
}
