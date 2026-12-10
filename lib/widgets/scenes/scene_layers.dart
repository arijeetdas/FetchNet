part of 'live_scene.dart';

// The drawing kit both kinds of theme are built from: layers and glyphs.

const _white = Color(0xFFFFFFFF);
const _gold = Color(0xFFFBBF24);
const _saffron = Color(0xFFFF9933);
const _indiaGreen = Color(0xFF138808);
const _chakraBlue = Color(0xFF000080);

// ───────────────────────── Layers ─────────────────────────

/// 0..1, the same for the same (i, k) on every frame and every screen.
double _r(int i, int k) {
  var h = (i * 0x27d4eb2d) ^ ((k + 1) * 0x165667b1);
  h = ((h ^ (h >> 15)) * 0x2c1b3c6d) & 0xffffffff;
  h = ((h ^ (h >> 12)) * 0x297a2d39) & 0xffffffff;
  h ^= h >> 15;
  return (h & 0xffffff) / 0x1000000;
}

double _lerp(double a, double b, double t) => a + (b - a) * t;
const _tau = 2 * math.pi;

Color _alpha(Color c, double a) => c.withValues(alpha: (c.a * a).clamp(0.0, 1.0));

/// The palette's three glows, wandering slowly (the "aurora", alive).
class Glows extends SceneLayer {
  const Glows(this.intensity);

  final double intensity;

  @override
  void paint(Canvas c, SceneFrame f) {
    final blobs = f.brand.blobs;
    final a = f.t / 14 * _tau;
    void blob(Offset center, double radius, Color color, double alpha) {
      final paint = Paint()
        ..shader = RadialGradient(colors: [_alpha(color, alpha), _alpha(color, 0)])
            .createShader(Rect.fromCircle(center: center, radius: radius));
      c.drawCircle(center, radius, paint);
    }

    // Where AuroraBackground's three glows sit, now wandering.
    final i = intensity;
    blob(Offset(f.w - 100 + math.cos(a) * 40, 70 + math.sin(a) * 30), 210, blobs[0], (f.dark ? 0.42 : 0.26) * i);
    blob(Offset(100 + math.sin(a) * 44, f.h - 60 + math.cos(a) * 36), 230, blobs[1], (f.dark ? 0.38 : 0.22) * i);
    blob(
      Offset(90 + math.cos(a + 0.8) * 70, 330 + math.sin(a + 1.4) * 60),
      150,
      blobs[2 % blobs.length],
      (f.dark ? 0.22 : 0.13) * i,
    );
  }
}

/// Particles that fall (or rise) through the screen and come round again.
class Drift extends SceneLayer {
  const Drift(
    this.glyph, {
    required this.colors,
    this.lightColors,
    this.density = 3,
    this.max = 40,
    this.up = false,
    this.speed = (20, 50),
    this.size = (5, 10),
    this.sway = 18,
    this.spin = 0.5,
    this.tumble = false,
    this.opacity = (0.5, 0.9),
    this.seed = 0,
    this.wind = 0,
  });

  final Glyph glyph;
  final List<Color> colors;

  /// Used instead of [colors] in light mode (white is lost on a pale page).
  final List<Color>? lightColors;

  /// Sideways drift, points a second (+: to the right), in proportion to
  /// each particle's own speed. Wind-blown snow, sand, slanting rain.
  final double wind;

  /// Particles per 100,000 square points of screen, up to [max].
  final double density;
  final int max;
  final bool up;

  /// Points a second; [size] in points. Bigger ones are nearer, so faster.
  final (double, double) speed;
  final (double, double) size;
  final double sway;
  final double spin;

  /// Turns over as it falls (petals, confetti).
  final bool tumble;
  final (double, double) opacity;
  final int seed;

  @override
  void paint(Canvas c, SceneFrame f) {
    final n = math.min(max, (density * f.w * f.h / 1e5).round());
    final palette = !f.dark && lightColors != null ? lightColors! : colors;
    for (var i = 0; i < n; i++) {
      final k = i + seed * 1000;
      final depth = _r(k, 1);
      final s = _lerp(size.$1, size.$2, depth);
      final v = _lerp(speed.$1, speed.$2, depth * 0.7 + _r(k, 2) * 0.3);
      final margin = s * 3 + sway;
      final span = f.h + margin * 2;
      final travel = (f.t * v + _r(k, 3) * span) % span;
      final y = up ? f.h + margin - travel : travel - margin;
      var x = _r(k, 4) * f.w + math.sin(f.t * (0.3 + _r(k, 5) * 0.7) + _r(k, 6) * _tau) * sway;
      if (wind != 0) {
        // Carried sideways as it falls, wrapping round the edges.
        final across = f.w + margin * 2;
        x = ((x + margin + travel * wind / speed.$2) % across + across) % across - margin;
      }
      final color = _alpha(palette[i % palette.length], _lerp(opacity.$1, opacity.$2, _r(k, 7)));
      c.save();
      c.translate(x, y);
      c.rotate(_r(k, 8) * _tau * (spin > 0.1 ? 1 : 0.05) + f.t * spin * (_r(k, 9) - 0.5) * 2);
      if (tumble) c.scale(0.25 + 0.75 * math.cos(f.t * (0.8 + _r(k, 10) * 1.6) + _r(k, 11) * _tau).abs(), 1);
      glyph(c, s, color, f.t + _r(k, 12) * 10);
      c.restore();
    }
  }
}

/// A few big shapes floating gently round their own places.
class Floaters extends SceneLayer {
  const Floaters(
    this.glyph, {
    required this.colors,
    this.count = 5,
    this.size = (40, 80),
    this.opacity = (0.15, 0.3),
    this.wander = 30,
    this.spin = 0.15,
    this.seed = 0,
  });

  final Glyph glyph;
  final List<Color> colors;
  final int count;
  final (double, double) size;
  final (double, double) opacity;
  final double wander;
  final double spin;
  final int seed;

  @override
  void paint(Canvas c, SceneFrame f) {
    final scale = (math.min(f.w, f.h) / 420).clamp(0.8, 1.6);
    for (var i = 0; i < count; i++) {
      final k = i + seed * 1000 + 500;
      // Spread over the screen: one per column, at a random height.
      final ax = (i + 0.2 + _r(k, 1) * 0.6) / count * f.w;
      final ay = (0.08 + _r(k, 2) * 0.84) * f.h;
      final speed = 0.15 + _r(k, 3) * 0.2;
      final x = ax + math.sin(f.t * speed + _r(k, 4) * _tau) * wander;
      final y = ay + math.cos(f.t * speed * 0.8 + _r(k, 5) * _tau) * wander * 0.8;
      final s = _lerp(size.$1, size.$2, _r(k, 6)) * scale;
      final color = _alpha(colors[i % colors.length], _lerp(opacity.$1, opacity.$2, _r(k, 7)) * (f.dark ? 1 : 0.85));
      c.save();
      c.translate(x, y);
      c.rotate((_r(k, 8) - 0.5) * 0.6 + math.sin(f.t * spin + _r(k, 9) * _tau) * 0.25);
      glyph(c, s, color, f.t + _r(k, 10) * 10);
      c.restore();
    }
  }
}

/// Stars that twinkle in the upper part of the sky.
class Twinkle extends SceneLayer {
  const Twinkle({required this.colors, this.density = 3, this.top = 0.6});

  final List<Color> colors;
  final double density;

  /// How far down the stars go (fraction of the height).
  final double top;

  @override
  void paint(Canvas c, SceneFrame f) {
    final n = math.min(60, (density * f.w * f.h * top / 1e5).round());
    final paint = Paint();
    for (var i = 0; i < n; i++) {
      final k = i + 7000;
      final glow = 0.5 + 0.5 * math.sin(f.t * (0.8 + _r(k, 1) * 1.6) + _r(k, 2) * _tau);
      final base = colors[i % colors.length];
      paint.color = f.dark
          ? _alpha(base, 0.25 + 0.6 * glow)
          : _alpha(Color.lerp(base, f.brand.base, 0.6)!, 0.15 + 0.35 * glow);
      final p = Offset(_r(k, 3) * f.w, _r(k, 4) * f.h * top);
      final s = 0.8 + _r(k, 5) * 1.4;
      c.drawCircle(p, s, paint);
      if (s > 1.8 && glow > 0.8) {
        c.save();
        c.translate(p.dx, p.dy);
        Glyphs.sparkle(c, s * 2.6, paint.color, 0);
        c.restore();
      }
    }
  }
}

/// Rockets that rise and burst, each in its own place every time.
class Fireworks extends SceneLayer {
  const Fireworks({required this.colors, this.count = 3, this.sparks = 28});

  final List<Color> colors;
  final int count;
  final int sparks;

  @override
  void paint(Canvas c, SceneFrame f) {
    final line = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2;
    final dot = Paint();
    final scale = (f.w / 500).clamp(0.75, 1.5);
    for (var b = 0; b < count; b++) {
      final period = 3.6 + _r(b, 1) * 2.4;
      final local = f.t + _r(b, 2) * period;
      final cycle = (local / period).floor();
      final p = (local % period) / period;
      final key = b * 7919 + cycle;
      final bx = (0.12 + 0.76 * _r(key, 3)) * f.w;
      final by = (0.1 + 0.32 * _r(key, 4)) * f.h;
      final color = colors[(key % colors.length).abs()];
      final radius = _lerp(70, 130, _r(key, 5)) * scale;
      if (p < 0.24) {
        // The rocket climbing, with its trail.
        final q = Curves.easeOutCubic.transform(p / 0.24);
        final y = f.h + 10 - (f.h + 10 - by) * q;
        line
          ..color = _alpha(color, 0.7)
          ..strokeWidth = 2;
        c.drawLine(Offset(bx, y), Offset(bx, y + 22 * (1 - q * 0.6)), line);
        dot.color = _alpha(_white, 0.9);
        c.drawCircle(Offset(bx, y), 1.8, dot);
        continue;
      }
      final q = (p - 0.24) / 0.76;
      final reach = 1 - math.pow(1 - q, 3).toDouble();
      final fade = math.pow(1 - q, 1.3).toDouble();
      final droop = q * q * 34;
      if (q < 0.1) {
        dot.color = _alpha(_white, (1 - q / 0.1) * 0.6);
        c.drawCircle(Offset(bx, by), 10 + q * 120, dot);
      }
      for (var s = 0; s < sparks; s++) {
        final angle = s / sparks * _tau + _r(key, 10 + s) * 0.18;
        final rr = radius * reach * (0.82 + 0.3 * _r(key, 60 + s));
        final dx = math.cos(angle), dy = math.sin(angle);
        final end = Offset(bx + dx * rr, by + dy * rr + droop);
        final start = Offset(bx + dx * rr * 0.8, by + dy * rr * 0.8 + droop * 0.75);
        final sparkColor = s.isEven ? color : Color.lerp(color, _white, 0.45)!;
        line
          ..color = _alpha(sparkColor, fade * (f.dark ? 0.95 : 0.75))
          ..strokeWidth = 1.8;
        c.drawLine(start, end, line);
        dot.color = _alpha(sparkColor, fade);
        c.drawCircle(end, 1.7, dot);
      }
    }
  }
}

/// Christmas lights strung along the top, twinkling.
class StringLights extends SceneLayer {
  const StringLights();

  static const _bulbs = [Color(0xFFEF4444), Color(0xFF22C55E), Color(0xFFFBBF24), Color(0xFF3B82F6), Color(0xFFEC4899)];

  @override
  void paint(Canvas c, SceneFrame f) {
    final wire = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..color = f.dark ? const Color(0x66FFFFFF) : const Color(0x55334155);
    final spans = math.max(2, (f.w / 170).round());
    final spanW = f.w / spans;
    // Kept to a strip along the very top, clear of the page's heading.
    const top = 1.0;
    const sag = 13.0;
    final path = Path()..moveTo(0, top);
    for (var s = 0; s < spans; s++) {
      path.quadraticBezierTo(spanW * (s + 0.5), top + sag * 2, spanW * (s + 1), top);
    }
    c.drawPath(path, wire);
    final perSpan = math.max(4, (spanW / 30).round());
    final glow = Paint();
    final bulb = Paint();
    var n = 0;
    for (var s = 0; s < spans; s++) {
      for (var j = 1; j < perSpan; j++) {
        final u = j / perSpan;
        // On the curve: x is linear, y the quadratic's sag.
        final x = spanW * (s + u);
        final y = top + sag * 2 * 2 * u * (1 - u);
        final color = _bulbs[n % _bulbs.length];
        final on = 0.55 + 0.45 * math.sin(f.t * 2.2 + n * 1.3);
        glow.color = _alpha(color, 0.28 * on * (f.dark ? 1 : 0.7));
        c.drawCircle(Offset(x, y + 5), 8, glow);
        bulb.color = _alpha(color, 0.55 + 0.45 * on);
        c.drawOval(Rect.fromCenter(center: Offset(x, y + 5), width: 5, height: 8), bulb);
        n++;
      }
    }
  }
}

/// Soft snow banks along the bottom.
class SnowDrifts extends SceneLayer {
  const SnowDrifts();

  @override
  void paint(Canvas c, SceneFrame f) {
    for (var layer = 0; layer < 2; layer++) {
      final base = f.bottom - 24 + layer * 10;
      final path = Path()..moveTo(0, f.bottom);
      for (var x = 0.0; x <= f.w + 8; x += 8) {
        final y = base - (math.sin(x / (90 + layer * 40) + layer * 2) * 7 + math.sin(x / 37 + layer) * 3);
        path.lineTo(x, y);
      }
      path
        ..lineTo(f.w, f.bottom)
        ..close();
      // Over the page, so soft enough to read through.
      final paint = Paint()
        ..color = f.dark
            ? _alpha(_white, layer == 0 ? 0.1 : 0.16)
            : _alpha(const Color(0xFFDBEAFE), layer == 0 ? 0.55 : 0.75);
      c.drawPath(path, paint);
    }
  }
}

/// Three bands of saffron, white and green, waving.
class TricolourRibbons extends SceneLayer {
  const TricolourRibbons();

  @override
  void paint(Canvas c, SceneFrame f) {
    void ribbon(double y0, double amp, double thick, double phase, double alpha) {
      const bands = [_saffron, _white, _indiaGreen];
      for (var j = 0; j < 3; j++) {
        final path = Path();
        double edge(double x, int e) =>
            y0 + (j + e) * thick + amp * math.sin(x / f.w * _tau * 1.1 + f.t * 0.9 + phase - (j + e) * 0.25);
        path.moveTo(0, edge(0, 0));
        for (var x = 0.0; x <= f.w; x += 10) {
          path.lineTo(x, edge(x, 0));
        }
        for (var x = f.w; x >= 0; x -= 10) {
          path.lineTo(x, edge(x, 1));
        }
        path.close();
        final white = j == 1;
        final color = white && !f.dark ? const Color(0xFFFFFFFF) : bands[j];
        c.drawPath(path, Paint()..color = _alpha(color, white ? (f.dark ? alpha * 0.7 : 0.85) : alpha));
        if (white && !f.dark) {
          c.drawPath(
            path,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 0.6
              ..color = const Color(0x22000000),
          );
        }
      }
    }

    ribbon(f.h * 0.12, 14, 12, 0, f.dark ? 0.34 : 0.45);
    ribbon(f.h * 0.78, 10, 8, 2.2, f.dark ? 0.2 : 0.3);
  }
}

/// The Ashoka Chakra, turning slowly.
class Chakra extends SceneLayer {
  const Chakra({this.faint = false});

  final bool faint;

  @override
  void paint(Canvas c, SceneFrame f) {
    final r = math.min(f.w, f.h) * 0.2;
    final center = Offset(f.w * 0.82, f.h * 0.34);
    final color = f.dark ? const Color(0xFF93C5FD) : _chakraBlue;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.05
      ..color = _alpha(color, faint ? 0.06 : 0.1);
    c.drawCircle(center, r, paint);
    c.drawCircle(center, r * 0.12, paint..style = PaintingStyle.fill);
    paint
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.025;
    final turn = f.t * 0.12;
    for (var i = 0; i < 24; i++) {
      final a = turn + i / 24 * _tau;
      c.drawLine(center, center + Offset(math.cos(a), math.sin(a)) * r, paint);
    }
  }
}

/// Patang kites in the Indian flag's colours, bobbing on their strings.
class Kites extends SceneLayer {
  const Kites();

  @override
  void paint(Canvas c, SceneFrame f) {
    final n = (f.w / 210).round().clamp(3, 7);
    final scale = (f.w / 500).clamp(0.8, 1.3);
    for (var i = 0; i < n; i++) {
      final k = i + 3100;
      final ax = (i + 0.25 + _r(k, 1) * 0.5) / n * f.w;
      final ay = (0.1 + 0.3 * _r(k, 2)) * f.h;
      final x = ax + math.sin(f.t * (0.4 + _r(k, 3) * 0.3) + _r(k, 4) * _tau) * 26;
      final y = ay + math.cos(f.t * (0.55 + _r(k, 5) * 0.3) + _r(k, 6) * _tau) * 18;
      final s = (26 + _r(k, 7) * 14) * scale;
      final tilt = math.sin(f.t * 0.9 + _r(k, 8) * _tau) * 0.18;
      final alpha = f.dark ? 0.75 : 0.85;

      // The string, down to someone on a rooftop.
      final anchor = Offset(ax + (_r(k, 9) - 0.5) * f.w * 0.6, f.h + 20);
      c.drawLine(
        Offset(x, y + s * 0.2),
        anchor,
        Paint()
          ..strokeWidth = 0.8
          ..color = f.dark ? const Color(0x40FFFFFF) : const Color(0x40334155),
      );

      c.save();
      c.translate(x, y);
      c.rotate(tilt);
      final body = Path()
        ..moveTo(0, -s)
        ..lineTo(s * 0.85, 0)
        ..lineTo(0, s)
        ..lineTo(-s * 0.85, 0)
        ..close();
      // Every kite is the Indian flag: saffron, white and green, with the
      // Ashoka Chakra (24 spokes) in the middle.
      c.save();
      c.clipPath(body);
      c.drawRect(Rect.fromLTRB(-s, -s, s, -s / 3), Paint()..color = _alpha(_saffron, alpha));
      c.drawRect(Rect.fromLTRB(-s, -s / 3, s, s / 3), Paint()..color = _alpha(_white, alpha));
      c.drawRect(Rect.fromLTRB(-s, s / 3, s, s), Paint()..color = _alpha(_indiaGreen, alpha));
      final r = s * 0.2;
      final wheel = Paint()
        ..style = PaintingStyle.stroke
        ..color = _alpha(_chakraBlue, alpha);
      c.drawCircle(Offset.zero, r, wheel..strokeWidth = math.max(0.8, r * 0.14));
      wheel.strokeWidth = math.max(0.4, r * 0.05);
      for (var j = 0; j < 24; j++) {
        final a = j / 24 * _tau;
        c.drawLine(Offset.zero, Offset(math.cos(a), math.sin(a)) * r, wheel);
      }
      c.drawCircle(Offset.zero, r * 0.18, Paint()..color = _alpha(_chakraBlue, alpha));
      c.restore();
      final spar = Paint()
        ..strokeWidth = 1
        ..style = PaintingStyle.stroke
        ..color = _alpha(const Color(0xFF7C2D12), alpha * 0.7);
      c.drawPath(body, spar);
      c.drawLine(Offset(0, -s), Offset(0, s), spar);
      c.drawArc(
        Rect.fromCenter(center: Offset(0, s * 0.1), width: s * 1.7, height: s * 0.9),
        math.pi,
        math.pi,
        false,
        spar,
      );

      // The tail, rippling.
      final tail = Path()..moveTo(0, s);
      for (var j = 1; j <= 8; j++) {
        tail.lineTo(math.sin(f.t * 3 + j * 0.9 + k) * 5, s + j * s * 0.18);
      }
      c.drawPath(
        tail,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = _alpha(k.isEven ? _saffron : _indiaGreen, alpha),
      );
      c.restore();
    }
  }
}

/// Kash flowers along the bottom, swaying in the breeze.
class KashGrass extends SceneLayer {
  const KashGrass();

  @override
  void paint(Canvas c, SceneFrame f) {
    final n = (f.w / 15).round().clamp(18, 120);
    final stem = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = f.dark ? const Color(0x5584A98C) : const Color(0x7765A30D);
    // Soft, see-through strands: the page shows through them.
    final strand = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1.6
      ..color = f.dark ? const Color(0x66FFFFFF) : const Color(0xCCFFFFFF);
    final shade = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2.6
      ..color = const Color(0x14000000);
    for (var i = 0; i < n; i++) {
      final k = i + 4100;
      final x = (i + _r(k, 1)) / n * f.w;
      // Low, so the page above stays clear.
      final height = math.min(90.0, f.h * (0.045 + 0.05 * _r(k, 2)));
      final bend = math.sin(f.t * 0.9 + x * 0.012) * (6 + 6 * _r(k, 3)) + (_r(k, 4) - 0.5) * 14;
      final ground = f.bottom;
      final tip = Offset(x + bend, ground - height);
      final path = Path()
        ..moveTo(x, ground + 4)
        ..quadraticBezierTo(x + bend * 0.2, ground - height * 0.5, tip.dx, tip.dy);
      c.drawPath(path, stem);
      // The feathery plume: fine strands fanning out from the top of the
      // stem, each one curling with the breeze.
      final angle = math.atan2(bend, height) * 0.8;
      final plume = height * 0.42;
      c.save();
      c.translate(tip.dx, tip.dy + plume * 0.55);
      c.rotate(angle);
      for (var j = 0; j < 7; j++) {
        final spread = (j - 3) / 3;
        final length = plume * (0.75 + 0.25 * (1 - spread.abs()));
        final sway = math.sin(f.t * 1.3 + j + i) * 1.5;
        final strandPath = Path()
          ..moveTo(spread * 1.5, 0)
          ..quadraticBezierTo(spread * 4 + sway, -length * 0.5, spread * 5.5 + sway, -length);
        if (!f.dark) c.drawPath(strandPath, shade);
        c.drawPath(strandPath, strand);
      }
      c.restore();
    }
  }
}

/// The glow of dawn rising from the horizon.
class DawnHorizon extends SceneLayer {
  const DawnHorizon();

  @override
  void paint(Canvas c, SceneFrame f) {
    final pulse = 0.85 + 0.15 * math.sin(f.t * 0.35);
    final rect = Rect.fromLTRB(0, f.h * 0.5, f.w, f.h);
    c.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [
            _alpha(const Color(0xFFF97316), (f.dark ? 0.32 : 0.2) * pulse),
            _alpha(const Color(0xFFEC4899), (f.dark ? 0.14 : 0.08) * pulse),
            const Color(0x00EC4899),
          ],
          stops: const [0, 0.45, 1],
        ).createShader(rect),
    );
    // The sun just below the horizon.
    final sun = Offset(f.w * 0.5, f.h + 40);
    c.drawCircle(
      sun,
      f.w * 0.45,
      Paint()
        ..shader = RadialGradient(colors: [_alpha(const Color(0xFFFBBF24), 0.3 * pulse), const Color(0x00FBBF24)])
            .createShader(Rect.fromCircle(center: sun, radius: f.w * 0.45)),
    );
  }
}

/// Dhunuchi smoke, curling up from the bottom corners.
class DhunuchiSmoke extends SceneLayer {
  const DhunuchiSmoke();

  @override
  void paint(Canvas c, SceneFrame f) {
    final paint = Paint();
    final color = f.dark ? _white : const Color(0xFF78716C);
    for (final (si, sx) in [(0, 0.1), (1, 0.9)]) {
      for (var i = 0; i < 16; i++) {
        final progress = (f.t * 0.07 + i / 16 + si * 0.03) % 1;
        final y = f.h - progress * f.h * 0.65;
        final x = f.w * sx + math.sin(progress * 6 + f.t * 0.5 + i) * 34 * progress * (si == 0 ? 1 : -1);
        final r = 12 + 64 * progress;
        final alpha = 0.09 * (1 - progress) * math.min(1, progress * 6) * (f.dark ? 1 : 0.8);
        paint.shader = RadialGradient(colors: [_alpha(color, alpha), _alpha(color, 0)])
            .createShader(Rect.fromCircle(center: Offset(x, y), radius: r));
        c.drawCircle(Offset(x, y), r, paint);
      }
    }
  }
}

/// Clouds of sindoor and abir, drifting.
class SindoorClouds extends SceneLayer {
  const SindoorClouds();

  @override
  void paint(Canvas c, SceneFrame f) {
    const colors = [Color(0xFFDC2626), Color(0xFFE11D48), Color(0xFFF43F5E), Color(0xFFB91C1C)];
    for (var i = 0; i < 6; i++) {
      final k = i + 5100;
      final x = (0.1 + 0.8 * _r(k, 1)) * f.w + math.sin(f.t * 0.12 + _r(k, 2) * _tau) * 60;
      final y = (0.1 + 0.75 * _r(k, 3)) * f.h + math.cos(f.t * 0.1 + _r(k, 4) * _tau) * 40;
      final r = (120 + 120 * _r(k, 5)) * (f.w / 500).clamp(0.8, 1.5);
      final color = colors[i % colors.length];
      final center = Offset(x, y);
      c.drawCircle(
        center,
        r,
        Paint()
          ..shader = RadialGradient(colors: [_alpha(color, f.dark ? 0.2 : 0.14), _alpha(color, 0)])
              .createShader(Rect.fromCircle(center: center, radius: r)),
      );
    }
  }
}

/// A row of lit diyas along the bottom, their flames flickering.
class DiyaRow extends SceneLayer {
  const DiyaRow();

  @override
  void paint(Canvas c, SceneFrame f) {
    final n = (f.w / 62).floor().clamp(5, 26);
    final gap = f.w / n;
    final y = f.bottom - 10;
    final glow = Paint();
    final clay = Paint();
    final rim = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..color = const Color(0xFFFCD34D);
    for (var i = 0; i < n; i++) {
      final x = (i + 0.5) * gap;
      final flicker = 0.82 + 0.18 * math.sin(f.t * 9 + i * 1.7) * math.sin(f.t * 5.3 + i * 0.6);
      // Glow.
      final center = Offset(x, y - 16);
      glow.shader = RadialGradient(
        colors: [_alpha(const Color(0xFFFBBF24), (f.dark ? 0.42 : 0.3) * flicker), const Color(0x00FBBF24)],
      ).createShader(Rect.fromCircle(center: center, radius: 30));
      c.drawCircle(center, 30, glow);
      // The clay lamp.
      final bowl = Path()
        ..moveTo(x - 16, y - 6)
        ..quadraticBezierTo(x, y + 14, x + 16, y - 6)
        ..quadraticBezierTo(x + 20, y - 9, x + 22, y - 12)
        ..quadraticBezierTo(x + 12, y - 4, x - 16, y - 6)
        ..close();
      clay.shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFC2410C), Color(0xFF7C2D12)],
      ).createShader(Rect.fromLTRB(x - 16, y - 12, x + 22, y + 8));
      c.drawPath(bowl, clay);
      c.drawLine(Offset(x - 13, y - 5), Offset(x + 13, y - 5), rim);
      // The flame.
      final fh = 15 * flicker;
      const fw = 4.6;
      final tip = Offset(x + 14 + math.sin(f.t * 6 + i) * 1.4, y - 12 - fh);
      final base = Offset(x + 14, y - 11);
      final flame = Path()
        ..moveTo(tip.dx, tip.dy)
        ..cubicTo(base.dx + fw, base.dy - fh * 0.45, base.dx + fw * 0.8, base.dy, base.dx, base.dy)
        ..cubicTo(base.dx - fw * 0.8, base.dy, base.dx - fw, base.dy - fh * 0.45, tip.dx, tip.dy)
        ..close();
      c.drawPath(
        flame,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.bottomCenter,
            end: Alignment.topCenter,
            colors: [Color(0xFFFFF7AE), Color(0xFFFBBF24), Color(0xFFF97316)],
          ).createShader(Rect.fromLTRB(base.dx - fw, tip.dy, base.dx + fw, base.dy)),
      );
    }
  }
}

/// Akash kandils hanging from the top, swinging.
class HangingLanterns extends SceneLayer {
  const HangingLanterns();

  static const _colors = [Color(0xFFF59E0B), Color(0xFFDC2626), Color(0xFFEC4899), Color(0xFFEA580C)];

  @override
  void paint(Canvas c, SceneFrame f) {
    final n = (f.w / 170).round().clamp(3, 8);
    final string = Paint()
      ..strokeWidth = 1
      ..color = f.dark ? const Color(0x55FFFFFF) : const Color(0x55334155);
    for (var i = 0; i < n; i++) {
      final k = i + 6100;
      final x = (i + 0.5) / n * f.w;
      final length = f.h * (0.05 + 0.09 * _r(k, 1));
      final swing = math.sin(f.t * 1.1 + _r(k, 2) * _tau) * 0.09;
      final color = _colors[i % _colors.length];
      c.save();
      c.translate(x, 0);
      c.rotate(swing);
      c.drawLine(Offset.zero, Offset(0, length), string);
      c.translate(0, length);
      // Glow.
      c.drawCircle(
        const Offset(0, 26),
        46,
        Paint()
          ..shader = RadialGradient(
            colors: [_alpha(const Color(0xFFFBBF24), f.dark ? 0.35 : 0.22), const Color(0x00FBBF24)],
          ).createShader(Rect.fromCircle(center: const Offset(0, 26), radius: 46)),
      );
      // The lantern: a cap, a six-sided body with stripes, a base.
      final body = Path()
        ..moveTo(-9, 2)
        ..lineTo(9, 2)
        ..lineTo(17, 20)
        ..lineTo(13, 44)
        ..lineTo(-13, 44)
        ..lineTo(-17, 20)
        ..close();
      c.drawPath(body, Paint()..color = _alpha(color, 0.92));
      c.save();
      c.clipPath(body);
      final stripe = Paint()..color = const Color(0x55FFF7AE);
      for (var j = -2; j <= 2; j++) {
        c.drawRect(Rect.fromLTWH(j * 7.0 - 1.5, 0, 3, 46), stripe);
      }
      c.drawRect(const Rect.fromLTWH(-20, 18, 40, 4), Paint()..color = const Color(0x99FFFFFF));
      c.restore();
      c.drawRect(const Rect.fromLTWH(-7, -2, 14, 5), Paint()..color = const Color(0xFFB45309));
      // Tassels.
      final tassel = Paint()
        ..strokeWidth = 1.4
        ..color = _alpha(color, 0.9);
      for (var j = -1; j <= 1; j++) {
        final sway = math.sin(f.t * 2 + j + i) * 2;
        c.drawLine(Offset(j * 6.0, 44), Offset(j * 6.0 + sway, 58 + j.abs() * -3.0), tassel);
      }
      c.restore();
    }
  }
}

/// Shiny baubles hanging from the top on ribbons, swaying, a glint going
/// round each.
class Baubles extends SceneLayer {
  const Baubles();

  static const _colors = [
    Color(0xFF10B981),
    Color(0xFFE11D48),
    Color(0xFFF59E0B),
    Color(0xFFCBD5E1),
    Color(0xFF3B82F6),
  ];

  @override
  void paint(Canvas c, SceneFrame f) {
    final n = (f.w / 120).round().clamp(4, 10);
    final ribbon = Paint()
      ..strokeWidth = 1.2
      ..color = f.dark ? const Color(0x66E2E8F0) : const Color(0x66475569);
    for (var i = 0; i < n; i++) {
      final k = i + 8100;
      final x = (i + 0.3 + _r(k, 1) * 0.4) / n * f.w;
      final length = f.h * (0.03 + 0.11 * _r(k, 2));
      final r = 11 + 7 * _r(k, 3);
      final swing = math.sin(f.t * (0.8 + _r(k, 4) * 0.5) + _r(k, 5) * _tau) * 0.08;
      final color = _colors[i % _colors.length];
      c.save();
      c.translate(x, 0);
      c.rotate(swing);
      c.drawLine(Offset.zero, Offset(0, length), ribbon);
      c.translate(0, length + r + 4);
      // A soft glow, the ball with a highlight, a band and the cap.
      c.drawCircle(
        Offset.zero,
        r * 2.2,
        Paint()
          ..shader = RadialGradient(
            colors: [_alpha(color, f.dark ? 0.3 : 0.18), _alpha(color, 0)],
          ).createShader(Rect.fromCircle(center: Offset.zero, radius: r * 2.2)),
      );
      c.drawCircle(
        Offset.zero,
        r,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(-0.35, -0.4),
            colors: [Color.lerp(color, _white, 0.55)!, color, Color.lerp(color, const Color(0xFF000000), 0.35)!],
            stops: const [0, 0.55, 1],
          ).createShader(Rect.fromCircle(center: Offset.zero, radius: r)),
      );
      c.save();
      c.clipPath(Path()..addOval(Rect.fromCircle(center: Offset.zero, radius: r)));
      c.drawRect(Rect.fromLTRB(-r, -r * 0.12, r, r * 0.12), Paint()..color = _alpha(_white, 0.45));
      c.restore();
      c.drawRect(Rect.fromLTWH(-r * 0.28, -r - 4, r * 0.56, 5), Paint()..color = const Color(0xFFCBD5E1));
      // The glint, sliding round the ball.
      final a = f.t * 0.7 + _r(k, 6) * _tau;
      final glint = Offset(math.cos(a), math.sin(a) * 0.6) * r * 0.55;
      c.save();
      c.translate(glint.dx, glint.dy);
      Glyphs.sparkle(c, r * 0.35 * (0.6 + 0.4 * math.sin(f.t * 2.3 + k).abs()), _alpha(_white, 0.85), 0);
      c.restore();
      c.restore();
    }
  }
}

/// Wrapped presents along the bottom, each tied with a ribbon and a bow.
class GiftRow extends SceneLayer {
  const GiftRow();

  static const _papers = [
    Color(0xFF047857),
    Color(0xFFBE123C),
    Color(0xFF1D4ED8),
    Color(0xFF7C3AED),
    Color(0xFFB45309),
  ];

  @override
  void paint(Canvas c, SceneFrame f) {
    final n = (f.w / 64).round().clamp(5, 18);
    final alpha = f.dark ? 0.85 : 0.9;
    for (var i = 0; i < n; i++) {
      final k = i + 8300;
      final w = 26 + 22 * _r(k, 1);
      final h = 20 + 20 * _r(k, 2);
      final x = (i + 0.5) / n * f.w + (_r(k, 3) - 0.5) * 18;
      final box = Rect.fromLTWH(x - w / 2, f.bottom - h, w, h);
      final paper = _papers[i % _papers.length];
      final ribbon = i.isEven ? _gold : const Color(0xFFF1F5F9);
      c.drawRRect(RRect.fromRectAndRadius(box, const Radius.circular(3)), Paint()..color = _alpha(paper, alpha));
      // A lid, a touch lighter.
      c.drawRect(Rect.fromLTWH(box.left - 2, box.top, w + 4, 6), Paint()..color = _alpha(Color.lerp(paper, _white, 0.15)!, alpha));
      final band = Paint()..color = _alpha(ribbon, alpha);
      c.drawRect(Rect.fromLTWH(x - 3, box.top, 6, h), band);
      c.drawRect(Rect.fromLTWH(box.left, box.top + h * 0.45, w, 5), band);
      // The bow: two loops, nodding gently.
      final nod = math.sin(f.t * 1.4 + k) * 0.12;
      for (final side in const [-1.0, 1.0]) {
        c.save();
        c.translate(x, box.top);
        c.rotate(side * (0.55 + nod));
        c.drawOval(Rect.fromCenter(center: Offset(0, -6), width: 7, height: 12), band);
        c.restore();
      }
      c.drawCircle(Offset(x, box.top), 3, band);
    }
  }
}

/// Points drifting slowly, joined when they come close.
class Constellation extends SceneLayer {
  const Constellation();

  @override
  void paint(Canvas c, SceneFrame f) {
    final n = (f.w * f.h / 26000).round().clamp(10, 26);
    final points = <Offset>[];
    for (var i = 0; i < n; i++) {
      final k = i + 8100;
      points.add(
        Offset(
          (0.05 + 0.9 * _r(k, 1)) * f.w + math.sin(f.t * (0.08 + _r(k, 2) * 0.1) + _r(k, 3) * _tau) * 50,
          (0.05 + 0.7 * _r(k, 4)) * f.h + math.cos(f.t * (0.07 + _r(k, 5) * 0.1) + _r(k, 6) * _tau) * 40,
        ),
      );
    }
    final color = f.dark ? const Color(0xFF99F6E4) : const Color(0xFF0F766E);
    final reach = math.min(f.w, f.h) * 0.34;
    final line = Paint()..strokeWidth = 0.8;
    for (var i = 0; i < n; i++) {
      for (var j = i + 1; j < n; j++) {
        final d = (points[i] - points[j]).distance;
        if (d > reach) continue;
        line.color = _alpha(color, (1 - d / reach) * (f.dark ? 0.3 : 0.22));
        c.drawLine(points[i], points[j], line);
      }
    }
    final dot = Paint()..color = _alpha(color, f.dark ? 0.7 : 0.5);
    for (final p in points) {
      c.drawCircle(p, 2, dot);
    }
  }
}

/// A big heart with a heartbeat.
class BeatingHeart extends SceneLayer {
  const BeatingHeart();

  @override
  void paint(Canvas c, SceneFrame f) {
    // lub-dub every 1.2 s.
    final p = f.t % 1.2;
    final beat = math.exp(-math.pow((p - 0.1) * 14, 2)) + 0.6 * math.exp(-math.pow((p - 0.32) * 14, 2));
    final s = math.min(f.w, f.h) * 0.22 * (1 + 0.06 * beat);
    c.save();
    c.translate(f.w * 0.5, f.h * 0.3);
    final glow = Offset.zero;
    c.drawCircle(
      glow,
      s * 2.2,
      Paint()
        ..shader = RadialGradient(
          colors: [
            _alpha(const Color(0xFFF43F5E), (f.dark ? 0.22 : 0.14) * (0.7 + 0.3 * beat)),
            const Color(0x00F43F5E),
          ],
        ).createShader(Rect.fromCircle(center: glow, radius: s * 2.2)),
    );
    Glyphs.heart(c, s, _alpha(const Color(0xFFE11D48), f.dark ? 0.2 : 0.14), 0);
    c.restore();
  }
}

/// Melted chocolate dripping from the top edge.
class ChocolateDrip extends SceneLayer {
  const ChocolateDrip();

  @override
  void paint(Canvas c, SceneFrame f) {
    final path = Path()..moveTo(0, 0);
    final drips = (f.w / 46).round().clamp(6, 40);
    final gap = f.w / drips;
    path.lineTo(0, 16);
    for (var i = 0; i < drips; i++) {
      final k = i + 9100;
      final x = i * gap;
      final length = 14 + 40 * _r(k, 1) * (0.75 + 0.25 * math.sin(f.t * 0.6 + _r(k, 2) * _tau));
      final mid = x + gap * (0.3 + 0.4 * _r(k, 3));
      final width = 5 + 5 * _r(k, 4);
      path
        ..quadraticBezierTo(x + gap * 0.15, 22, mid - width, 18)
        ..lineTo(mid - width * 0.8, 16 + length)
        ..arcToPoint(Offset(mid + width * 0.8, 16 + length), radius: Radius.circular(width * 0.8), clockwise: false)
        ..lineTo(mid + width, 18)
        ..quadraticBezierTo(x + gap * 0.85, 22, x + gap, 16);
    }
    path
      ..lineTo(f.w, 0)
      ..close();
    c.drawPath(path, Paint()..color = f.dark ? const Color(0xCC3B1F12) : const Color(0xE65C2E14));
    // A shine along the top.
    c.drawLine(
      const Offset(0, 6),
      Offset(f.w, 6),
      Paint()
        ..strokeWidth = 2
        ..color = const Color(0x33FFFFFF),
    );
  }
}

// ───────────────────────── Glyphs ─────────────────────────

/// Draws one shape centred on the origin: [s] is its half-size in points,
/// [phase] a time of its own (for twinkling and the like).
typedef Glyph = void Function(Canvas c, double s, Color color, double phase);

class Glyphs {
  Glyphs._();

  static final Path _heart = Path()
    ..moveTo(0, 0.8)
    ..cubicTo(-1.25, -0.05, -0.62, -1.1, 0, -0.42)
    ..cubicTo(0.62, -1.1, 1.25, -0.05, 0, 0.8)
    ..close();

  static final Path _petal = Path()
    ..moveTo(0, -1)
    ..quadraticBezierTo(0.8, -0.3, 0, 1)
    ..quadraticBezierTo(-0.8, -0.3, 0, -1)
    ..close();

  static final Path _sparkle = Path()
    ..moveTo(0, -1)
    ..quadraticBezierTo(0.12, -0.12, 1, 0)
    ..quadraticBezierTo(0.12, 0.12, 0, 1)
    ..quadraticBezierTo(-0.12, 0.12, -1, 0)
    ..quadraticBezierTo(-0.12, -0.12, 0, -1)
    ..close();

  static void _scaled(Canvas c, double s, void Function() draw) {
    c.save();
    c.scale(s);
    draw();
    c.restore();
  }

  static void dot(Canvas c, double s, Color color, double phase) =>
      c.drawCircle(Offset.zero, s / 2, Paint()..color = color);

  static void heart(Canvas c, double s, Color color, double phase) =>
      _scaled(c, s, () => c.drawPath(_heart, Paint()..color = color));

  static void petal(Canvas c, double s, Color color, double phase) =>
      _scaled(c, s, () => c.drawPath(_petal, Paint()..color = color));

  static void rosePetal(Canvas c, double s, Color color, double phase) => _scaled(c, s, () {
    c.drawPath(_petal, Paint()..color = color);
    c.drawLine(
      const Offset(0, -0.7),
      const Offset(0, 0.7),
      Paint()
        ..strokeWidth = 0.08
        ..color = _alpha(const Color(0xFF4C0519), color.a * 0.5),
    );
  });

  static void sparkle(Canvas c, double s, Color color, double phase) {
    final twinkle = 0.6 + 0.4 * math.sin(phase * 3);
    _scaled(c, s * twinkle, () => c.drawPath(_sparkle, Paint()..color = color));
  }

  static void snowflake(Canvas c, double s, Color color, double phase) {
    final p = Paint()
      ..color = color
      ..strokeWidth = math.max(1, s * 0.12)
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 6; i++) {
      c.drawLine(Offset.zero, Offset(0, -s), p);
      c.drawLine(Offset(0, -s * 0.55), Offset(s * 0.24, -s * 0.78), p);
      c.drawLine(Offset(0, -s * 0.55), Offset(-s * 0.24, -s * 0.78), p);
      c.rotate(math.pi / 3);
    }
  }

  static void confetti(Canvas c, double s, Color color, double phase) =>
      c.drawRect(Rect.fromCenter(center: Offset.zero, width: s * 1.1, height: s * 0.5), Paint()..color = color);

  static void ember(Canvas c, double s, Color color, double phase) {
    final flicker = 0.7 + 0.3 * math.sin(phase * 7);
    c.drawCircle(Offset.zero, s * 2.2, Paint()..color = _alpha(color, 0.22 * flicker));
    c.drawCircle(Offset.zero, s * 0.8, Paint()..color = _alpha(color, flicker));
    c.drawCircle(Offset.zero, s * 0.35, Paint()..color = _alpha(_white, 0.8 * flicker * color.a));
  }

  static void ring(Canvas c, double s, Color color, double phase) {
    c.drawCircle(
      Offset.zero,
      s,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.2
        ..color = color,
    );
    // The diamond on top.
    final d = s * 0.42;
    final top = Offset(0, -s * 1.12);
    final gem = Path()
      ..moveTo(top.dx, top.dy - d)
      ..lineTo(top.dx + d * 0.8, top.dy)
      ..lineTo(top.dx, top.dy + d * 0.9)
      ..lineTo(top.dx - d * 0.8, top.dy)
      ..close();
    c.drawPath(gem, Paint()..color = _alpha(const Color(0xFFE0F2FE), color.a * 1.6));
    c.save();
    c.translate(top.dx + d * 0.6, top.dy - d * 0.7);
    sparkle(c, d * 0.7, _alpha(_white, color.a * 1.8), phase);
    c.restore();
  }

  static void chocolate(Canvas c, double s, Color color, double phase) {
    final rect = Rect.fromCenter(center: Offset.zero, width: s * 2, height: s * 1.5);
    c.drawRRect(RRect.fromRectAndRadius(rect, Radius.circular(s * 0.2)), Paint()..color = color);
    final line = Paint()
      ..strokeWidth = math.max(0.8, s * 0.1)
      ..color = _alpha(const Color(0xFF1C0A03), color.a * 0.6);
    c.drawLine(Offset(0, -s * 0.75), Offset(0, s * 0.75), line);
    c.drawLine(Offset(-s, 0), Offset(s, 0), line);
    c.drawLine(
      Offset(-s * 0.8, -s * 0.6),
      Offset(-s * 0.2, -s * 0.6),
      Paint()
        ..strokeWidth = math.max(0.8, s * 0.1)
        ..color = _alpha(_white, color.a * 0.3),
    );
  }

  static void teddy(Canvas c, double s, Color color, double phase) {
    final light = Color.lerp(color, _white, 0.45)!;
    final dark = _alpha(const Color(0xFF1C0A03), color.a * 1.4);
    final fill = Paint()..color = color;
    for (final side in [-1.0, 1.0]) {
      c.drawCircle(Offset(side * s * 0.72, -s * 0.72), s * 0.38, fill);
      c.drawCircle(Offset(side * s * 0.72, -s * 0.72), s * 0.2, Paint()..color = light);
    }
    c.drawCircle(Offset.zero, s, fill);
    c.drawOval(Rect.fromCenter(center: Offset(0, s * 0.32), width: s * 0.95, height: s * 0.7), Paint()..color = light);
    final eyes = Paint()..color = dark;
    c.drawCircle(Offset(-s * 0.36, -s * 0.16), s * 0.1, eyes);
    c.drawCircle(Offset(s * 0.36, -s * 0.16), s * 0.1, eyes);
    c.drawOval(Rect.fromCenter(center: Offset(0, s * 0.16), width: s * 0.3, height: s * 0.2), eyes);
    c.save();
    c.translate(s * 0.65, s * 0.7);
    heart(c, s * 0.32, _alpha(const Color(0xFFE11D48), color.a * 1.6), phase);
    c.restore();
  }

  static void lantern(Canvas c, double s, Color color, double phase) {
    final flicker = 0.8 + 0.2 * math.sin(phase * 5);
    c.drawCircle(
      Offset.zero,
      s * 2.4,
      Paint()
        ..shader = RadialGradient(colors: [_alpha(color, 0.35 * flicker), _alpha(color, 0)])
            .createShader(Rect.fromCircle(center: Offset.zero, radius: s * 2.4)),
    );
    heart(c, s, _alpha(color, flicker), phase);
    heart(c, s * 0.55, _alpha(const Color(0xFFFFF7AE), color.a * 0.6 * flicker), phase);
  }

  static void heartPair(Canvas c, double s, Color color, double phase) {
    // Two hearts coming together for a hug, and drifting apart again.
    final apart = s * 0.5 * (0.25 + 0.75 * math.sin(phase * 0.9).abs());
    c.save();
    c.translate(-apart, 0);
    c.rotate(-0.25);
    heart(c, s * 0.62, color, phase);
    c.restore();
    c.save();
    c.translate(apart, 0);
    c.rotate(0.25);
    heart(c, s * 0.62, Color.lerp(color, _white, 0.3)!, phase);
    c.restore();
  }

  static void bubble(Canvas c, double s, Color color, double phase) {
    c.drawCircle(Offset.zero, s, Paint()..color = _alpha(color, 0.12));
    c.drawCircle(
      Offset.zero,
      s,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = _alpha(_white, color.a * 0.7),
    );
    c.drawArc(
      Rect.fromCircle(center: Offset.zero, radius: s * 0.72),
      math.pi * 1.1,
      math.pi * 0.4,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round
        ..color = _alpha(_white, color.a * 0.8),
    );
    heart(c, s * 0.45, color, phase);
  }

  /// Night jasmine: five white petals round an orange tube.
  static void shiuli(Canvas c, double s, Color color, double phase) {
    final petal = Paint()..color = color;
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.5
      ..color = _alpha(const Color(0xFF000000), color.a * 0.18);
    for (var i = 0; i < 5; i++) {
      final rect = Rect.fromCenter(center: Offset(0, -s * 0.55), width: s * 0.62, height: s * 1.05);
      c.drawOval(rect, petal);
      c.drawOval(rect, edge);
      c.rotate(_tau / 5);
    }
    c.drawCircle(Offset.zero, s * 0.24, Paint()..color = _alpha(const Color(0xFFF97316), color.a));
  }

  /// Hibiscus (joba), Kali's flower.
  static void joba(Canvas c, double s, Color color, double phase) {
    final petal = Paint()..color = color;
    for (var i = 0; i < 5; i++) {
      c.drawCircle(Offset(0, -s * 0.5), s * 0.52, petal);
      c.rotate(_tau / 5);
    }
    c.drawCircle(Offset.zero, s * 0.3, Paint()..color = _alpha(const Color(0xFF7F1D1D), color.a));
    final stamen = Paint()
      ..strokeWidth = math.max(1, s * 0.08)
      ..color = _alpha(const Color(0xFFFDE047), color.a);
    c.drawLine(Offset.zero, Offset(s * 0.7, -s * 0.7), stamen);
    c.drawCircle(Offset(s * 0.72, -s * 0.72), s * 0.1, stamen);
  }

  static void blossom(Canvas c, double s, Color color, double phase) {
    final petal = Paint()..color = color;
    for (var i = 0; i < 5; i++) {
      c.drawCircle(Offset(0, -s * 0.5), s * 0.42, petal);
      c.rotate(_tau / 5);
    }
    c.drawCircle(Offset.zero, s * 0.2, Paint()..color = _alpha(const Color(0xFFFDE047), color.a * 1.5));
  }

  static void rose(Canvas c, double s, Color color, double phase) {
    // Leaves, the bloom, and the swirl of its petals.
    final leaf = Paint()..color = _alpha(const Color(0xFF15803D), color.a);
    for (final side in [-1.0, 1.0]) {
      c.save();
      c.translate(side * s * 0.75, s * 0.75);
      c.rotate(side * 0.9);
      c.drawOval(Rect.fromCenter(center: Offset.zero, width: s * 0.5, height: s * 1.0), leaf);
      c.restore();
    }
    c.drawCircle(Offset.zero, s, Paint()..color = color);
    final swirl = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.08
      ..strokeCap = StrokeCap.round
      ..color = _alpha(const Color(0xFF4C0519), color.a * 1.3);
    for (var i = 0; i < 3; i++) {
      final r = s * (0.3 + i * 0.22);
      c.drawArc(Rect.fromCircle(center: Offset(s * 0.05 * i, 0), radius: r), i * 1.9, math.pi * 1.2, false, swirl);
    }
  }

  static void balloon(Canvas c, double s, Color color, double phase) {
    // The string first, swaying under the balloon.
    final string = Path()..moveTo(0, s * 1.1);
    for (var j = 1; j <= 6; j++) {
      string.lineTo(math.sin(phase * 1.5 + j * 0.8) * s * 0.12, s * 1.1 + j * s * 0.4);
    }
    c.drawPath(
      string,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9
        ..color = _alpha(const Color(0xFF64748B), color.a * 0.8),
    );
    c.drawOval(Rect.fromCenter(center: Offset.zero, width: s * 1.6, height: s * 2), Paint()..color = color);
    c.drawPath(
      Path()
        ..moveTo(-s * 0.12, s * 1.12)
        ..lineTo(s * 0.12, s * 1.12)
        ..lineTo(0, s * 0.96)
        ..close(),
      Paint()..color = color,
    );
    c.drawOval(
      Rect.fromCenter(center: Offset(-s * 0.32, -s * 0.48), width: s * 0.36, height: s * 0.6),
      Paint()..color = _alpha(_white, color.a * 0.4),
    );
  }

  static void orb(Canvas c, double s, Color color, double phase) {
    c.drawCircle(
      Offset.zero,
      s,
      Paint()
        ..shader = RadialGradient(
          colors: [_alpha(color, 0.9), _alpha(color, 0.35), _alpha(color, 0)],
          stops: const [0, 0.6, 1],
        ).createShader(Rect.fromCircle(center: Offset.zero, radius: s)),
    );
    c.drawCircle(
      Offset.zero,
      s * 0.72,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = _alpha(color, 0.5),
    );
  }
}
