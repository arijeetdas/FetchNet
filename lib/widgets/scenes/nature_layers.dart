part of 'live_scene.dart';

// Layers for the weather and nature scenes (mostly user themes): sky,
// weather, landscape. Every one picks its colours for light and for dark
// pages, since user themes are worn in both.

/// The sun: a glowing disc, with slowly turning rays.
class Sun extends SceneLayer {
  const Sun({
    this.at = const Offset(0.84, 0.12),
    this.radius = 44,
    this.rays = true,
    this.color = const Color(0xFFFBBF24),
  });

  /// Where, as fractions of the width and height.
  final Offset at;
  final double radius;
  final bool rays;
  final Color color;

  @override
  void paint(Canvas c, SceneFrame f) {
    final center = Offset(f.w * at.dx, f.h * at.dy);
    final pulse = 1 + 0.04 * math.sin(f.t * 0.8);
    final r = radius * pulse;
    final glow = r * 3.2;
    c.drawCircle(
      center,
      glow,
      Paint()
        ..shader = RadialGradient(colors: [_alpha(color, f.dark ? 0.35 : 0.45), _alpha(color, 0)])
            .createShader(Rect.fromCircle(center: center, radius: glow)),
    );
    if (rays) {
      final ray = Paint()..color = _alpha(color, f.dark ? 0.16 : 0.24);
      for (var i = 0; i < 12; i++) {
        final a = f.t * 0.06 + i / 12 * _tau;
        final path = Path()
          ..moveTo(center.dx + math.cos(a - 0.07) * r * 1.25, center.dy + math.sin(a - 0.07) * r * 1.25)
          ..lineTo(center.dx + math.cos(a) * r * 2.6, center.dy + math.sin(a) * r * 2.6)
          ..lineTo(center.dx + math.cos(a + 0.07) * r * 1.25, center.dy + math.sin(a + 0.07) * r * 1.25)
          ..close();
        c.drawPath(path, ray);
      }
    }
    c.drawCircle(
      center,
      r,
      Paint()
        ..shader = RadialGradient(
          colors: [const Color(0xFFFFFBEB), color],
          stops: const [0.15, 1],
        ).createShader(Rect.fromCircle(center: center, radius: r)),
    );
  }
}

/// Puffy clouds drifting across the top of the sky.
class Clouds extends SceneLayer {
  const Clouds({
    this.dark = const Color(0x5594A3B8),
    this.light = const Color(0xF2FFFFFF),
    this.count = 4,
    this.top = 0.04,
    this.bottom = 0.3,
    this.speed = 8,
    this.size = (50, 90),
    this.seed = 0,
  });

  /// Their colour on dark pages, and on light ones.
  final Color dark;
  final Color light;
  final int count;

  /// The band of sky they keep to (fractions of the height).
  final double top;
  final double bottom;

  /// Points a second.
  final double speed;
  final (double, double) size;
  final int seed;

  @override
  void paint(Canvas c, SceneFrame f) {
    final color = f.dark ? dark : light;
    final fill = Paint()..color = color;
    final shade = Paint()..color = f.dark ? const Color(0x22000000) : const Color(0x1A64748B);
    final scale = (f.w / 500).clamp(0.8, 1.5);
    for (var i = 0; i < count; i++) {
      final k = i + 10100 + seed * 100;
      final s = _lerp(size.$1, size.$2, _r(k, 1)) * scale;
      final across = f.w + s * 4;
      final x = ((_r(k, 2) * across + f.t * speed * (0.6 + 0.8 * _r(k, 3))) % across) - s * 2;
      final y = _lerp(top, bottom, _r(k, 4)) * f.h;
      void puff(Paint p, Offset o) {
        c.drawCircle(Offset(x - s * 0.55, y + s * 0.1) + o, s * 0.42, p);
        c.drawCircle(Offset(x, y - s * 0.12) + o, s * 0.55, p);
        c.drawCircle(Offset(x + s * 0.55, y + s * 0.08) + o, s * 0.45, p);
        c.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTRB(x - s * 0.95, y, x + s * 0.98, y + s * 0.42),
            Radius.circular(s * 0.21),
          ).shift(o),
          p,
        );
      }

      puff(shade, const Offset(0, 4));
      puff(fill, Offset.zero);
    }
  }
}

/// Icicles hanging from the top edge, now and then letting a drop fall.
class Icicles extends SceneLayer {
  const Icicles();

  @override
  void paint(Canvas c, SceneFrame f) {
    final n = (f.w / 18).round().clamp(14, 110);
    final ice = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: f.dark ? const [Color(0xCCE0F2FE), Color(0x3393C5FD)] : const [Color(0xFFE0F2FE), Color(0x997DD3FC)],
      ).createShader(Rect.fromLTWH(0, 0, f.w, 40));
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.6
      ..color = f.dark ? const Color(0x55FFFFFF) : const Color(0x6638BDF8);
    final drop = Paint()..color = f.dark ? const Color(0xAAE0F2FE) : const Color(0xCC38BDF8);
    // The frosted ledge they hang from.
    c.drawRect(
      Rect.fromLTWH(0, 0, f.w, 4),
      Paint()..color = f.dark ? const Color(0x99E0F2FE) : const Color(0xFFE0F2FE),
    );
    for (var i = 0; i < n; i++) {
      final k = i + 11100;
      final x = (i + 0.5) / n * f.w + (_r(k, 1) - 0.5) * 6;
      final w = 5 + 5 * _r(k, 2);
      final length = 8 + 30 * _r(k, 3) * _r(k, 4);
      final path = Path()
        ..moveTo(x - w / 2, 2)
        ..quadraticBezierTo(x - w * 0.2, length * 0.6, x, length)
        ..quadraticBezierTo(x + w * 0.2, length * 0.6, x + w / 2, 2)
        ..close();
      c.drawPath(path, ice);
      c.drawPath(path, edge);
      // A drop: forms at the tip, falls, comes back after a while.
      if (length > 22) {
        final period = 4 + 4 * _r(k, 5);
        final p = ((f.t + _r(k, 6) * period) % period) / period;
        if (p < 0.6) {
          c.drawCircle(Offset(x, length + 1.5), 1.6 * (p / 0.6), drop);
        } else {
          final fall = (p - 0.6) / 0.4;
          c.drawCircle(Offset(x, length + fall * fall * f.h * 0.6), 1.6, drop);
        }
      }
    }
  }
}

/// Rain streaks, slanting with the wind.
class Rain extends SceneLayer {
  const Rain({this.density = 6, this.max = 90, this.slant = 0.18, this.speed = (520, 760), this.length = (14, 26)});

  final double density;
  final int max;

  /// Sideways lean, points across per point down.
  final double slant;
  final (double, double) speed;
  final (double, double) length;

  @override
  void paint(Canvas c, SceneFrame f) {
    final n = math.min(max, (density * f.w * f.h / 1e5).round());
    final line = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1.2;
    for (var i = 0; i < n; i++) {
      final k = i + 12100;
      final depth = _r(k, 1);
      final v = _lerp(speed.$1, speed.$2, depth);
      final len = _lerp(length.$1, length.$2, depth);
      final span = f.h + len * 2;
      final travel = (f.t * v + _r(k, 2) * span) % span;
      final y = travel - len;
      final across = f.w + f.h * slant + 40;
      final x = ((_r(k, 3) * across + travel * slant) % across) - f.h * slant * 0.5 - 20;
      final alpha = _lerp(0.3, 0.65, depth);
      line.color = f.dark ? _alpha(const Color(0xFF93C5FD), alpha) : _alpha(const Color(0xFF475569), alpha * 0.85);
      c.drawLine(Offset(x, y), Offset(x - slant * len, y - len), line);
    }
  }
}

/// Raindrops landing: rings spreading along the ground.
class Splashes extends SceneLayer {
  const Splashes();

  @override
  void paint(Canvas c, SceneFrame f) {
    final n = (f.w / 45).round().clamp(6, 40);
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (var i = 0; i < n; i++) {
      final k = i + 13100;
      final period = 0.9 + _r(k, 1) * 0.8;
      final cycle = ((f.t + _r(k, 2) * period) / period).floor();
      final p = ((f.t + _r(k, 2) * period) % period) / period;
      final x = _r(k * 31 + cycle, 3) * f.w;
      final y = f.bottom - 4 - _r(k * 17 + cycle, 4) * 14;
      ring.color = f.dark ? _alpha(_white, 0.4 * (1 - p)) : _alpha(const Color(0xFF475569), 0.45 * (1 - p));
      c.drawOval(Rect.fromCenter(center: Offset(x, y), width: 4 + p * 26, height: 1.5 + p * 6), ring);
    }
  }
}

/// Lightning: a jagged bolt and a flash, every few seconds somewhere new.
class Lightning extends SceneLayer {
  const Lightning();

  @override
  void paint(Canvas c, SceneFrame f) {
    const period = 7.0;
    final cycle = (f.t / period).floor();
    final p = (f.t % period) / period * period; // seconds into the cycle
    // Two quick strikes in a row, then darkness till the next one.
    final strike = p < 0.12 ? 1 - p / 0.12 : (p > 0.22 && p < 0.42 ? 1 - (p - 0.22) / 0.2 : 0.0);
    if (strike <= 0) return;
    final flash = f.dark ? 0.22 : 0.12;
    c.drawRect(
      Offset.zero & f.size,
      Paint()..color = _alpha(f.dark ? _white : const Color(0xFF312E81), flash * strike),
    );
    // The bolt.
    final bolt = Path();
    var x = (0.15 + 0.7 * _r(cycle, 1)) * f.w;
    var y = 0.0;
    bolt.moveTo(x, y);
    final end = f.h * (0.4 + 0.2 * _r(cycle, 2));
    var step = 0;
    while (y < end) {
      y += 18 + 22 * _r(cycle * 97 + step, 3);
      x += (_r(cycle * 89 + step, 4) - 0.5) * 46;
      bolt.lineTo(x, y);
      step++;
    }
    final color = f.dark ? const Color(0xFFFEF9C3) : const Color(0xFFCA8A04);
    c.drawPath(
      bolt,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7
        ..strokeJoin = StrokeJoin.round
        ..color = _alpha(color, 0.25 * strike),
    );
    c.drawPath(
      bolt,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round
        ..color = _alpha(color, strike),
    );
  }
}

/// Ridges of mountains along the bottom, snow on the peaks.
class Mountains extends SceneLayer {
  const Mountains({this.snow = true, this.height = 0.42});

  final bool snow;

  /// How far up the tallest peaks reach (fraction of the height).
  final double height;

  @override
  void paint(Canvas c, SceneFrame f) {
    final ranges = f.dark
        ? const [Color(0xFF334155), Color(0xFF1E293B), Color(0xFF0F172A)]
        : const [Color(0xFFCBD5E1), Color(0xFF94A3B8), Color(0xFF64748B)];
    for (var layer = 0; layer < 3; layer++) {
      final peaks = 3 + layer;
      final base = f.h;
      final top = f.h * (1 - height * (1 - layer * 0.22));
      final points = <Offset>[Offset(0, base)];
      for (var i = 0; i <= peaks * 2; i++) {
        final x = i / (peaks * 2) * f.w;
        final isPeak = i.isOdd;
        final k = layer * 100 + i + 14100;
        final y = isPeak
            ? _lerp(top, top + (base - top) * 0.35, _r(k, 1))
            : _lerp(top + (base - top) * 0.45, top + (base - top) * 0.7, _r(k, 2));
        points.add(Offset(x, y));
      }
      points.add(Offset(f.w, base));
      final path = Path()..addPolygon(points, true);
      c.drawPath(path, Paint()..color = _alpha(ranges[layer], f.dark ? 0.85 : 0.75));
      if (snow) {
        final cap = Paint()..color = f.dark ? const Color(0xCCE2E8F0) : const Color(0xFFFFFFFF);
        for (var i = 1; i < points.length - 1; i++) {
          final p = points[i];
          final isPeak = p.dy < points[i - 1].dy && p.dy < points[i + 1].dy;
          if (!isPeak) continue;
          // The top fifth of the slope on either side.
          final l = Offset.lerp(p, points[i - 1], 0.22)!;
          final r = Offset.lerp(p, points[i + 1], 0.22)!;
          final mid = Offset((l.dx + r.dx) / 2, math.max(l.dy, r.dy) - 3);
          c.drawPath(
            Path()
              ..moveTo(l.dx, l.dy)
              ..lineTo(p.dx, p.dy)
              ..lineTo(r.dx, r.dy)
              ..lineTo(mid.dx + 6, mid.dy + 4)
              ..lineTo(mid.dx - 4, mid.dy - 2)
              ..close(),
            cap,
          );
        }
      }
    }
  }
}

/// A volcano: the cone, a glowing crater and lava runs, a plume of smoke.
class VolcanoMountain extends SceneLayer {
  const VolcanoMountain();

  @override
  void paint(Canvas c, SceneFrame f) {
    final cx = f.w * 0.62;
    final top = f.h * 0.58;
    final half = math.max(f.w * 0.42, 220.0);
    final crater = math.min(46.0, f.w * 0.07);
    final cone = Path()
      ..moveTo(cx - half, f.h)
      ..quadraticBezierTo(cx - crater * 2.2, top + 30, cx - crater, top)
      ..lineTo(cx + crater, top)
      ..quadraticBezierTo(cx + crater * 2.2, top + 30, cx + half, f.h)
      ..close();
    c.drawPath(cone, Paint()..color = f.dark ? const Color(0xFF1C1917) : const Color(0xFF78716C));
    final glow = 0.75 + 0.25 * math.sin(f.t * 1.6) * math.sin(f.t * 0.7);
    // The crater's glow.
    final center = Offset(cx, top);
    c.drawCircle(
      center,
      crater * 3.4,
      Paint()
        ..shader = RadialGradient(colors: [_alpha(const Color(0xFFF97316), 0.65 * glow), const Color(0x00F97316)])
            .createShader(Rect.fromCircle(center: center, radius: crater * 3.4)),
    );
    c.drawOval(Rect.fromCenter(center: center, width: crater * 2, height: 8), Paint()..color = const Color(0xFFFDBA74));
    // Lava running down.
    final lava = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 4; i++) {
      final k = i + 16100;
      final side = i.isEven ? -1 : 1;
      final start = center + Offset(side * crater * (0.3 + 0.5 * _r(k, 1)), 2);
      final length = (f.h - top) * (0.35 + 0.4 * _r(k, 2));
      final path = Path()..moveTo(start.dx, start.dy);
      for (var j = 1; j <= 10; j++) {
        final u = j / 10;
        path.lineTo(start.dx + side * u * length * 0.55 + math.sin(u * 7 + k) * 6, start.dy + u * length);
      }
      lava
        ..strokeWidth = 5
        ..color = _alpha(const Color(0xFFEA580C), 0.35 * glow);
      c.drawPath(path, lava);
      lava
        ..strokeWidth = 2
        ..color = _alpha(const Color(0xFFFDBA74), 0.8 * glow);
      c.drawPath(path, lava);
    }
    // The plume.
    final smoke = Paint();
    final color = f.dark ? const Color(0xFF78716C) : const Color(0xFF57534E);
    for (var i = 0; i < 18; i++) {
      final progress = (f.t * 0.05 + i / 18) % 1;
      final y = top - progress * top * 0.95;
      final x = cx + math.sin(progress * 5 + f.t * 0.3) * 30 * progress + progress * f.w * 0.12;
      final r = 18 + 80 * progress;
      smoke.shader = RadialGradient(colors: [_alpha(color, 0.32 * (1 - progress)), _alpha(color, 0)])
          .createShader(Rect.fromCircle(center: Offset(x, y), radius: r));
      c.drawCircle(Offset(x, y), r, smoke);
    }
  }
}

/// Sand dunes along the bottom, a cactus, and camels crossing the far dune.
class Dunes extends SceneLayer {
  const Dunes();

  @override
  void paint(Canvas c, SceneFrame f) {
    final sand = f.dark
        ? const [Color(0xFF78350F), Color(0xFF92400E), Color(0xFFB45309)]
        : const [Color(0xFFFDE68A), Color(0xFFFCD34D), Color(0xFFF59E0B)];
    for (var layer = 0; layer < 3; layer++) {
      final base = f.h * (0.7 + layer * 0.09);
      final path = Path()..moveTo(0, f.h);
      for (var x = 0.0; x <= f.w + 10; x += 10) {
        final y = base - math.sin(x / (160 + layer * 60) + layer * 1.7) * 26 - math.sin(x / 70 + layer) * 6;
        path.lineTo(x, y);
      }
      path
        ..lineTo(f.w, f.h)
        ..close();
      c.drawPath(path, Paint()..color = _alpha(sand[layer], f.dark ? 0.6 + layer * 0.12 : 0.55 + layer * 0.15));
      // A caravan crossing the far dune.
      if (layer == 0) _caravan(c, f, base);
      if (layer == 1) {
        // A saguaro on the middle dune.
        final x = f.w * 0.22;
        final ground = base - math.sin(x / 220 + 1.7) * 26 - math.sin(x / 70 + 1) * 6;
        final cactus = Paint()
          ..color = f.dark ? const Color(0xFF14532D) : const Color(0xFF15803D)
          ..strokeCap = StrokeCap.round
          ..style = PaintingStyle.stroke;
        c.drawLine(Offset(x, ground + 4), Offset(x, ground - 64), cactus..strokeWidth = 12);
        cactus.strokeWidth = 8;
        c.drawPath(
          Path()
            ..moveTo(x, ground - 26)
            ..lineTo(x - 18, ground - 26)
            ..lineTo(x - 18, ground - 48),
          cactus,
        );
        c.drawPath(
          Path()
            ..moveTo(x, ground - 36)
            ..lineTo(x + 16, ground - 36)
            ..lineTo(x + 16, ground - 56),
          cactus,
        );
      }
    }
  }
}

/// Rows of pine trees along the bottom, the far ones hazy.
class PineTrees extends SceneLayer {
  const PineTrees();

  @override
  void paint(Canvas c, SceneFrame f) {
    final rows = f.dark
        ? const [Color(0xFF14532D), Color(0xFF0B3B21), Color(0xFF052E16)]
        : const [Color(0xFFBBF7D0), Color(0xFF86EFAC), Color(0xFF22C55E)];
    for (var row = 0; row < 3; row++) {
      final n = (f.w / (70 - row * 12)).round().clamp(5, 40);
      final paint = Paint()..color = _alpha(rows[row], f.dark ? 0.7 + row * 0.12 : 0.6 + row * 0.15);
      for (var i = 0; i < n; i++) {
        final k = row * 1000 + i + 17100;
        final x = (i + _r(k, 1)) / n * f.w;
        final height = f.h * (0.16 + 0.1 * _r(k, 2)) * (1 - row * 0.12) + row * 20;
        final width = height * 0.42;
        final ground = f.h + 6 - row * 0.0;
        final topY = ground - height - (2 - row) * f.h * 0.04;
        final sway = math.sin(f.t * 0.6 + x * 0.01) * 2;
        final tree = Path();
        // Three tiers of branches.
        for (var t = 0; t < 3; t++) {
          final tierTop = topY + height * t * 0.24;
          final tierBottom = topY + height * (0.42 + t * 0.26);
          final tierWidth = width * (0.55 + t * 0.25);
          tree
            ..moveTo(x + sway * (1 - t * 0.3), tierTop)
            ..lineTo(x + tierWidth / 2, tierBottom)
            ..lineTo(x - tierWidth / 2, tierBottom)
            ..close();
        }
        tree.addRect(Rect.fromLTWH(x - width * 0.06, topY + height * 0.9, width * 0.12, ground - topY - height * 0.9));
        c.drawPath(tree, paint);
      }
    }
  }
}

/// Soft beams of light slanting down from the top.
class LightRays extends SceneLayer {
  const LightRays({
    this.from = 0.2,
    this.darkColor = const Color(0xFFFDE68A),
    this.lightColor = const Color(0xFFFFFFFF),
  });

  /// Where along the top they come from (fraction of the width).
  final double from;
  final Color darkColor;
  final Color lightColor;

  @override
  void paint(Canvas c, SceneFrame f) {
    final color = f.dark ? darkColor : lightColor;
    for (var i = 0; i < 5; i++) {
      final k = i + 18100;
      final x = f.w * (from + i * 0.16 + _r(k, 1) * 0.05);
      final w = 30 + 50 * _r(k, 2);
      final lean = f.h * 0.35;
      final shimmer = 0.5 + 0.5 * math.sin(f.t * (0.3 + _r(k, 3) * 0.3) + _r(k, 4) * _tau);
      final rect = Rect.fromLTWH(0, 0, f.w, f.h * 0.9);
      final path = Path()
        ..moveTo(x, -10)
        ..lineTo(x + w, -10)
        ..lineTo(x + w * 2.2 + lean, f.h * 0.9)
        ..lineTo(x + lean, f.h * 0.9)
        ..close();
      c.drawPath(
        path,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [_alpha(color, (f.dark ? 0.12 : 0.4) * shimmer), _alpha(color, 0)],
          ).createShader(rect),
      );
    }
  }
}

/// Birds flying across, flapping.
class Birds extends SceneLayer {
  const Birds({this.count = 5});

  final int count;

  @override
  void paint(Canvas c, SceneFrame f) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..color = f.dark ? const Color(0xB3000000) : const Color(0x994C0519);
    for (var i = 0; i < count; i++) {
      final k = i + 19100;
      final speed = 22 + 18 * _r(k, 1);
      final across = f.w + 120;
      final x = ((_r(k, 2) * across + f.t * speed) % across) - 60;
      final y = f.h * (0.12 + 0.3 * _r(k, 3)) + math.sin(f.t * 0.7 + i) * 8;
      final s = 7 + 6 * _r(k, 4);
      final flap = math.sin(f.t * (5 + _r(k, 5) * 2) + i) * 0.6;
      c.drawPath(
        Path()
          ..moveTo(x - s, y - s * (0.3 + flap * 0.5))
          ..quadraticBezierTo(x - s * 0.4, y - s * 0.5 * (1 + flap), x, y)
          ..quadraticBezierTo(x + s * 0.4, y - s * 0.5 * (1 + flap), x + s, y - s * (0.3 + flap * 0.5)),
        paint,
      );
    }
  }
}

/// Big soft clouds of colour, drifting (nebulae).
class GlowClouds extends SceneLayer {
  const GlowClouds({required this.colors, this.count = 6, this.darkAlpha = 0.2, this.lightAlpha = 0.16});

  final List<Color> colors;
  final int count;
  final double darkAlpha;
  final double lightAlpha;

  @override
  void paint(Canvas c, SceneFrame f) {
    for (var i = 0; i < count; i++) {
      final k = i + 20100;
      final x = (0.1 + 0.8 * _r(k, 1)) * f.w + math.sin(f.t * 0.08 + _r(k, 2) * _tau) * 50;
      final y = (0.08 + 0.7 * _r(k, 3)) * f.h + math.cos(f.t * 0.07 + _r(k, 4) * _tau) * 40;
      final r = (110 + 130 * _r(k, 5)) * (f.w / 500).clamp(0.8, 1.5);
      final color = colors[i % colors.length];
      final center = Offset(x, y);
      c.drawCircle(
        center,
        r,
        Paint()
          ..shader = RadialGradient(colors: [_alpha(color, f.dark ? darkAlpha : lightAlpha), _alpha(color, 0)])
              .createShader(Rect.fromCircle(center: center, radius: r)),
      );
    }
  }
}

/// A shooting star now and then.
class ShootingStars extends SceneLayer {
  const ShootingStars();

  @override
  void paint(Canvas c, SceneFrame f) {
    for (var lane = 0; lane < 2; lane++) {
      final period = 5.0 + lane * 2.6;
      final local = f.t + lane * 2.1;
      final cycle = (local / period).floor();
      final p = (local % period) / period;
      if (p > 0.16) continue;
      final q = p / 0.16;
      final start = Offset((0.2 + 0.7 * _r(cycle * 7 + lane, 1)) * f.w, (0.04 + 0.3 * _r(cycle * 7 + lane, 2)) * f.h);
      final dir = const Offset(-0.85, 0.5);
      final travel = math.min(f.w, 600) * 0.55;
      final head = start + dir * travel * q;
      final tail = head - dir * 90 * (1 - q * 0.4);
      final color = f.dark ? _white : const Color(0xFF4338CA);
      c.drawLine(
        tail,
        head,
        Paint()
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 2
          ..shader = LinearGradient(colors: [_alpha(color, 0), _alpha(color, 0.9 * (1 - q * 0.5))])
              .createShader(Rect.fromPoints(tail, head)),
      );
      c.drawCircle(head, 2, Paint()..color = _alpha(color, 1 - q * 0.5));
    }
  }
}

/// The northern lights: curtains of colour rippling across the sky.
class AuroraCurtains extends SceneLayer {
  const AuroraCurtains();

  static const _colors = [Color(0xFF34D399), Color(0xFF22D3EE), Color(0xFFA78BFA)];

  @override
  void paint(Canvas c, SceneFrame f) {
    for (var band = 0; band < 3; band++) {
      final color = _colors[band];
      final mid = f.h * (0.16 + band * 0.09);
      final tall = f.h * (0.16 + band * 0.03);
      final top = <Offset>[];
      for (var x = -10.0; x <= f.w + 10; x += 10) {
        final y =
            mid +
            math.sin(x / (140 + band * 40) + f.t * (0.35 + band * 0.1) + band) * 26 +
            math.sin(x / 53 - f.t * 0.6) * 8;
        top.add(Offset(x, y));
      }
      final path = Path()..moveTo(top.first.dx, top.first.dy);
      for (final p in top.skip(1)) {
        path.lineTo(p.dx, p.dy);
      }
      for (final p in top.reversed) {
        path.lineTo(p.dx, p.dy + tall);
      }
      path.close();
      final shimmer = 0.75 + 0.25 * math.sin(f.t * 0.8 + band * 2);
      final alpha = (f.dark ? 0.38 : 0.32) * shimmer;
      c.drawPath(
        path,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [_alpha(color, 0), _alpha(color, alpha), _alpha(color, alpha * 0.4), _alpha(color, 0)],
            stops: const [0, 0.25, 0.6, 1],
          ).createShader(Rect.fromLTWH(0, mid - 40, f.w, tall + 80)),
      );
    }
  }
}

/// More glyphs for the nature scenes.
class NatureGlyphs {
  NatureGlyphs._();

  /// A maple leaf, with its stem.
  static void leaf(Canvas c, double s, Color color, double phase) {
    final path = Path();
    const lobes = [1.0, 0.42, 0.78, 0.4, 0.62, 0.45, 0.62, 0.4, 0.78, 0.42];
    for (var i = 0; i < lobes.length; i++) {
      final a = -math.pi / 2 + i / lobes.length * _tau;
      final p = Offset(math.cos(a), math.sin(a)) * s * lobes[i];
      if (i == 0) {
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
    path.close();
    c.drawPath(path, Paint()..color = color);
    final vein = Paint()
      ..strokeWidth = math.max(0.6, s * 0.06)
      ..color = _alpha(const Color(0xFF431407), color.a * 0.5);
    c.drawLine(Offset(0, s * 0.55), Offset(0, -s * 0.8), vein);
    c.drawLine(Offset.zero, Offset(-s * 0.6, -s * 0.3), vein);
    c.drawLine(Offset.zero, Offset(s * 0.6, -s * 0.3), vein);
  }

  /// An air bubble: a ring with a highlight.
  static void bubble(Canvas c, double s, Color color, double phase) {
    c.drawCircle(Offset.zero, s, Paint()..color = _alpha(color, 0.1));
    c.drawCircle(
      Offset.zero,
      s,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1, s * 0.12)
        ..color = color,
    );
    c.drawCircle(Offset(-s * 0.35, -s * 0.35), s * 0.22, Paint()..color = _alpha(_white, color.a * 0.9));
  }

  /// A butterfly, its wings beating.
  static void butterfly(Canvas c, double s, Color color, double phase) {
    final beat = 0.25 + 0.75 * math.sin(phase * 9).abs();
    final wing = Paint()..color = color;
    final inner = Paint()..color = _alpha(_white, color.a * 0.45);
    for (final side in [-1.0, 1.0]) {
      c.save();
      c.scale(side * beat, 1);
      c.drawOval(Rect.fromCenter(center: Offset(s * 0.5, -s * 0.3), width: s * 0.95, height: s * 0.8), wing);
      c.drawOval(Rect.fromCenter(center: Offset(s * 0.42, s * 0.3), width: s * 0.7, height: s * 0.6), wing);
      c.drawCircle(Offset(s * 0.5, -s * 0.32), s * 0.14, inner);
      c.restore();
    }
    c.drawLine(
      Offset(0, -s * 0.55),
      Offset(0, s * 0.55),
      Paint()
        ..strokeWidth = math.max(1, s * 0.12)
        ..strokeCap = StrokeCap.round
        ..color = _alpha(const Color(0xFF1C1917), color.a),
    );
  }

  /// A big, soft snowflake close to the eye (out of focus).
  static void softFlake(Canvas c, double s, Color color, double phase) {
    c.drawCircle(
      Offset.zero,
      s,
      Paint()
        ..shader = RadialGradient(
          colors: [color, _alpha(color, 0.5), _alpha(color, 0)],
          stops: const [0, 0.45, 1],
        ).createShader(Rect.fromCircle(center: Offset.zero, radius: s)),
    );
  }

  /// A firefly: a soft glow that comes and goes.
  static void firefly(Canvas c, double s, Color color, double phase) {
    final on = math.max(0.0, math.sin(phase * 1.7));
    c.drawCircle(Offset.zero, s * 4, Paint()..color = _alpha(color, 0.18 * on));
    c.drawCircle(Offset.zero, s, Paint()..color = _alpha(color, 0.25 + 0.75 * on));
  }
}
