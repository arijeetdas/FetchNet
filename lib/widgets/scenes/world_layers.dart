part of 'live_scene.dart';

// More layers for the user themes, each the signature of one theme, so no
// two themes look alike: frost (Winter), snowy pines (Snowfall), the
// avalanche, window droplets (Rainy), branches (Autumn, Spring), the sea
// (Ocean), a ringed planet (Galaxy), camels (Desert). Light on purpose:
// a few dozen shapes a frame, and frost is drawn once and reused.

/// Frost ferns growing in from the corners, as on a cold window, with a
/// glint running over them. The ferns are drawn once per size and colour.
class Frost extends SceneLayer {
  const Frost();

  static final Map<(Size, bool), ui.Picture> _cache = {};

  @override
  void paint(Canvas c, SceneFrame f) {
    final picture = _cache.putIfAbsent((f.size, f.dark), () {
      if (_cache.length > 8) _cache.clear();
      return _draw(f.size, f.dark);
    });
    c.drawPicture(picture);
    // A glint travels along each corner's ferns.
    final glint = f.dark ? const Color(0xCCFFFFFF) : const Color(0xCC0EA5E9);
    final reach = math.min(f.w, f.h) * 0.24;
    for (var i = 0; i < 4; i++) {
      final p = ((f.t * 0.12 + i * 0.25) % 1);
      final corner = _corners(f.size)[i];
      final a = corner.$2 + 0.25;
      final at = corner.$1 + Offset(math.cos(a), math.sin(a)) * reach * p;
      c.save();
      c.translate(at.dx, at.dy);
      Glyphs.sparkle(c, 4 + 3 * math.sin(p * math.pi), glint, f.t + i);
      c.restore();
    }
  }

  /// Each corner and the direction its ferns grow in (radians).
  static List<(Offset, double)> _corners(Size s) => [
    (Offset.zero, math.pi * 0.12),
    (Offset(s.width, 0), math.pi * 0.62),
    (Offset(0, s.height), -math.pi * 0.38),
    (Offset(s.width, s.height), -math.pi * 0.88),
  ];

  static ui.Picture _draw(Size size, bool dark) {
    final recorder = ui.PictureRecorder();
    final c = Canvas(recorder);
    final line = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1.1
      ..color = dark ? const Color(0x59E0F2FE) : const Color(0x8038BDF8);
    final reach = math.min(size.width, size.height) * 0.24;
    void fern(Offset p, double angle, double length, int depth, int k) {
      final end = p + Offset(math.cos(angle), math.sin(angle)) * length;
      c.drawLine(p, end, line);
      if (depth == 0) return;
      for (final t in const [0.3, 0.55, 0.8]) {
        final q = Offset.lerp(p, end, t)!;
        final sub = length * (0.42 - t * 0.18) * (0.8 + 0.4 * _r(k, (t * 10).round()));
        fern(q, angle + 0.95, sub, depth - 1, k * 3 + 1);
        fern(q, angle - 0.95, sub, depth - 1, k * 3 + 2);
      }
    }

    final corners = _corners(size);
    for (var i = 0; i < corners.length; i++) {
      final (at, dir) = corners[i];
      for (var j = 0; j < 4; j++) {
        final k = i * 10 + j + 21100;
        final angle = dir + (j / 3) * 0.5 + (_r(k, 1) - 0.5) * 0.12;
        fern(at, angle, reach * (0.55 + 0.45 * _r(k, 2)), 2, k);
      }
    }
    return recorder.endRecording();
  }
}

/// Banks of mist drifting slowly across.
class Mist extends SceneLayer {
  const Mist();

  @override
  void paint(Canvas c, SceneFrame f) {
    final color = f.dark ? const Color(0xFFE2E8F0) : const Color(0xFF7DD3FC);
    for (var i = 0; i < 4; i++) {
      final k = i + 22100;
      final y = f.h * (0.3 + 0.18 * i);
      final across = f.w * 1.6;
      final x = ((_r(k, 1) * across + f.t * (6 + 5 * _r(k, 2))) % across) - f.w * 0.3;
      final r = f.w * 0.3;
      c.save();
      c.translate(x, y);
      c.scale(2.6, 1);
      c.drawCircle(
        Offset.zero,
        r,
        Paint()
          ..shader = RadialGradient(colors: [_alpha(color, f.dark ? 0.08 : 0.16), _alpha(color, 0)])
              .createShader(Rect.fromCircle(center: Offset.zero, radius: r)),
      );
      c.restore();
    }
  }
}

/// Pine trees heavy with snow, along the bottom.
class SnowyPines extends SceneLayer {
  const SnowyPines();

  @override
  void paint(Canvas c, SceneFrame f) {
    final n = (f.w / 90).round().clamp(4, 18);
    final tree = Paint()..color = f.dark ? const Color(0xE6123A2C) : const Color(0x99417A63);
    final snow = Paint()..color = f.dark ? const Color(0xE6E2E8F0) : const Color(0xFFFFFFFF);
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8
      ..color = const Color(0x2294A3B8);
    for (var i = 0; i < n; i++) {
      final k = i + 23100;
      final x = (i + 0.2 + 0.6 * _r(k, 1)) / n * f.w;
      final height = f.h * (0.13 + 0.09 * _r(k, 2));
      final width = height * 0.5;
      final ground = f.h + 4;
      for (var t = 0; t < 3; t++) {
        final top = ground - height + height * t * 0.24;
        final bottom = ground - height + height * (0.42 + t * 0.26);
        final w = width * (0.5 + t * 0.25);
        final tier = Path()
          ..moveTo(x, top)
          ..lineTo(x + w / 2, bottom)
          ..lineTo(x - w / 2, bottom)
          ..close();
        c.drawPath(tier, tree);
        // Snow on the tier: its top half, with a scalloped edge.
        final mid = top + (bottom - top) * 0.55;
        final cap = Path()
          ..moveTo(x, top)
          ..lineTo(x + w * 0.28, mid)
          ..quadraticBezierTo(x + w * 0.14, mid + 4, x, mid - 1)
          ..quadraticBezierTo(x - w * 0.14, mid + 4, x - w * 0.28, mid)
          ..close();
        c.drawPath(cap, snow);
        if (!f.dark) c.drawPath(cap, edge);
      }
    }
  }
}

/// An avalanche: a big snowy mountain, and every few seconds a powder
/// cloud breaks from its peak and races down the slope, billowing as it
/// goes, then settles and clears.
class Avalanche extends SceneLayer {
  const Avalanche();

  @override
  void paint(Canvas c, SceneFrame f) {
    // High up on the screen, where the page leaves the background open
    // (behind the heading), so the slide shows even on a phone.
    final peak = Offset(f.w * 0.56, f.h * 0.07);
    final shoulder = Offset(f.w * 0.8, f.h * 0.16);
    final foot = Offset(f.w * 1.06, f.h * 0.44);
    // The slope the snow runs down: peak → shoulder → foot.
    Offset slope(double u) {
      final a = Offset.lerp(peak, shoulder, u)!;
      final b = Offset.lerp(shoulder, foot, u)!;
      return Offset.lerp(a, b, u)!;
    }

    // A distant range, hazy, behind.
    final far = Path()..moveTo(-10, f.h * 0.5);
    for (var i = 0; i <= 8; i++) {
      final x = i / 8 * (f.w + 20) - 10;
      final y = f.h * (i.isOdd ? 0.2 + 0.05 * _r(i + 24000, 1) : 0.3 + 0.04 * _r(i + 24000, 2));
      far.lineTo(x, y);
    }
    far
      ..lineTo(f.w + 10, f.h * 0.5)
      ..close();
    c.drawPath(far, Paint()..color = f.dark ? const Color(0x99334155) : const Color(0xB3CBD5E1));

    // The mountain: rock below, deep snow above.
    final rock = f.dark ? const Color(0xFF1E293B) : const Color(0xFF64748B);
    // A peak: a steep left flank (with a ledge), the long right slope.
    final leftFoot = Offset(-f.w * 0.1, f.h * 0.56);
    final ledge = Offset(f.w * 0.36, f.h * 0.2);
    final mountain = Path()
      ..moveTo(leftFoot.dx, leftFoot.dy)
      ..lineTo(ledge.dx, ledge.dy)
      ..lineTo(f.w * 0.42, f.h * 0.17)
      ..lineTo(peak.dx, peak.dy)
      ..quadraticBezierTo(shoulder.dx, shoulder.dy, foot.dx, foot.dy)
      ..lineTo(f.w + 20, f.h)
      ..lineTo(-20, f.h)
      ..close();
    c.drawPath(mountain, Paint()..color = rock);
    // The snow cap: the top of the peak, down to a ragged snowline that
    // runs further down the long slope (where the avalanche starts).
    final capLeft = Offset.lerp(ledge, leftFoot, 0.12)!;
    final capRight = slope(0.62);
    final snow = Path()
      ..moveTo(capLeft.dx, capLeft.dy)
      ..lineTo(ledge.dx, ledge.dy)
      ..lineTo(f.w * 0.42, f.h * 0.17)
      ..lineTo(peak.dx, peak.dy);
    for (var j = 1; j <= 12; j++) {
      final p = slope(j / 12 * 0.62);
      snow.lineTo(p.dx, p.dy);
    }
    for (var j = 0; j <= 12; j++) {
      final q = j / 12;
      final p = Offset.lerp(capRight, capLeft, q)!;
      snow.lineTo(p.dx, p.dy + 8 + 10 * math.sin(q * math.pi) + (j.isEven ? 7 : -3));
    }
    snow.close();
    c.drawPath(snow, Paint()..color = f.dark ? const Color(0xF2E2E8F0) : const Color(0xFFF8FAFC));
    if (!f.dark) {
      c.drawPath(
        snow,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = const Color(0x6694A3B8),
      );
    }
    // The left face, turned from the light, in shade.
    c.drawPath(
      Path()
        ..moveTo(peak.dx, peak.dy)
        ..lineTo(f.w * 0.42, f.h * 0.17)
        ..lineTo(ledge.dx, ledge.dy)
        ..lineTo(capLeft.dx, capLeft.dy)
        ..lineTo(peak.dx - f.w * 0.05, f.h * 0.22)
        ..close(),
      Paint()..color = f.dark ? const Color(0x4D475569) : const Color(0x40A5B4C8),
    );

    // The slide: runs for 60% of the cycle, then the cloud settles.
    const period = 10.0;
    final p = (f.t % period) / period;
    final run = Curves.easeIn.transform((p / 0.6).clamp(0.0, 1.0));
    final fade = p < 0.6 ? 1.0 : 1 - (p - 0.6) / 0.4;
    if (fade <= 0) return;
    final front = 0.04 + 0.96 * run;
    final puff = Paint();
    final rim = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = _alpha(const Color(0xFF94A3B8), 0.4 * fade);
    final scale = (f.w / 500).clamp(0.8, 1.5);
    for (var i = 0; i < 30; i++) {
      final k = i + 24100;
      // Spread out behind the front; those further back are older:
      // bigger, higher and fainter.
      final behind = _r(k, 1) * math.min(front, 0.55);
      final u = (front - behind).clamp(0.0, 1.0);
      final age = behind / 0.55 + (p > 0.6 ? (p - 0.6) * 1.5 : 0);
      final surface = slope(u);
      final r = (8 + 22 * age + 8 * _r(k, 2)) * scale;
      final lift = r * (0.5 + age * 1.2) + _r(k, 3) * 10;
      final at = surface + Offset((_r(k, 4) - 0.5) * r * 1.2, -lift);
      final alpha = (0.9 - age * 0.55).clamp(0.2, 0.9) * fade;
      // Lit on top, shadowed beneath, so the cloud stands out against
      // the snowfield.
      puff.shader = RadialGradient(
        center: const Alignment(-0.3, -0.45),
        colors: [
          _alpha(_white, alpha),
          _alpha(const Color(0xFFE2E8F0), alpha),
          _alpha(f.dark ? const Color(0xFF94A3B8) : const Color(0xFFA5B4C8), alpha),
        ],
        stops: const [0, 0.55, 1],
      ).createShader(Rect.fromCircle(center: at, radius: r));
      c.drawCircle(at, r, puff);
      if (!f.dark) c.drawCircle(at, r, rim);
    }
    // Spray thrown ahead of the front.
    final spray = Paint()..color = _alpha(f.dark ? _white : const Color(0xFF94A3B8), 0.8 * fade);
    final head = slope(front);
    for (var i = 0; i < 14; i++) {
      final k = i + 25100;
      final o = Offset(_r(k, 1) * 46 * scale, -_r(k, 2) * 30 * scale - math.sin(f.t * 8 + i) * 3);
      c.drawCircle(head + o, 1.2 + _r(k, 3) * 2, spray);
    }
  }
}

/// Raindrops on the glass: they cling, then now and then one runs down,
/// leaving a trail.
class Droplets extends SceneLayer {
  const Droplets();

  @override
  void paint(Canvas c, SceneFrame f) {
    final n = (f.w * f.h / 22000).round().clamp(8, 40);
    final tint = f.dark ? const Color(0xFFE0F2FE) : const Color(0xFF64748B);
    final fill = Paint()..color = _alpha(tint, f.dark ? 0.1 : 0.12);
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = _alpha(tint, f.dark ? 0.45 : 0.55);
    final shine = Paint()..color = _alpha(_white, f.dark ? 0.7 : 0.95);
    final trail = Paint()
      ..strokeCap = StrokeCap.round
      ..color = _alpha(tint, f.dark ? 0.18 : 0.25);
    for (var i = 0; i < n; i++) {
      final k = i + 26100;
      final period = 7 + 7 * _r(k, 1);
      final local = f.t + _r(k, 2) * period;
      final cycle = (local / period).floor();
      final p = (local % period) / period;
      final x = _r(k * 31 + cycle, 3) * f.w;
      final y0 = _r(k * 17 + cycle, 4) * f.h * 0.85;
      final s = 2.5 + 4 * _r(k, 5);
      var y = y0;
      var appear = math.min(1.0, p / 0.05);
      if (p > 0.72) {
        // Running down.
        final q = (p - 0.72) / 0.28;
        y = y0 + q * q * f.h * 0.4;
        trail.strokeWidth = s * 0.6;
        c.drawLine(Offset(x, y0), Offset(x, y - s), trail);
        appear = 1 - q * 0.3;
      }
      final center = Offset(x, y);
      fill.color = _alpha(tint, (f.dark ? 0.1 : 0.12) * appear);
      c.drawOval(Rect.fromCenter(center: center, width: s * 1.8, height: s * 2.1), fill);
      c.drawOval(Rect.fromCenter(center: center, width: s * 1.8, height: s * 2.1), ring);
      c.drawCircle(center + Offset(-s * 0.35, -s * 0.45), s * 0.28, shine);
    }
  }
}

/// A branch reaching in from a top corner, its leaves or blossoms
/// stirring in the breeze.
class Branch extends SceneLayer {
  const Branch({required this.left, required this.glyph, required this.colors, this.count = 11, this.size = 9});

  final bool left;
  final Glyph glyph;
  final List<Color> colors;
  final int count;
  final double size;

  @override
  void paint(Canvas c, SceneFrame f) {
    final side = left ? 1.0 : -1.0;
    final origin = Offset(left ? -12 : f.w + 12, f.h * 0.03);
    final length = math.min(f.w * 0.58, 380.0);
    final end = origin + Offset(side * length, f.h * 0.1);
    final control = origin + Offset(side * length * 0.5, -f.h * 0.02);
    Offset along(double t) {
      final a = Offset.lerp(origin, control, t)!;
      final b = Offset.lerp(control, end, t)!;
      return Offset.lerp(a, b, t)!;
    }

    c.save();
    // The whole branch sways a little.
    c.translate(origin.dx, origin.dy);
    c.rotate(side * math.sin(f.t * 0.5) * 0.02);
    c.translate(-origin.dx, -origin.dy);
    final wood = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..color = f.dark ? const Color(0xE64A3426) : const Color(0xB36B4423);
    // The bough, thinning towards its tip.
    for (var j = 0; j < 8; j++) {
      wood.strokeWidth = 8 - j * 0.8;
      c.drawLine(along(j / 8), along((j + 1) / 8), wood);
    }
    // Two twigs.
    final twigs = <(Offset, Offset)>[];
    for (final (t, drop) in const [(0.35, 0.09), (0.62, 0.07)]) {
      final from = along(t);
      final to = from + Offset(side * length * 0.16, f.h * drop);
      wood.strokeWidth = 3;
      c.drawLine(from, to, wood);
      twigs.add((from, to));
    }
    // Leaves or blossoms along the bough and the twigs.
    for (var j = 0; j < count; j++) {
      final k = j + 27100;
      final Offset at;
      if (j % 3 == 2 && twigs.isNotEmpty) {
        final (from, to) = twigs[j % twigs.length];
        at = Offset.lerp(from, to, 0.5 + 0.5 * _r(k, 1))!;
      } else {
        at = along(0.15 + 0.85 * _r(k, 2)) + Offset(0, 4 + 6 * _r(k, 3));
      }
      c.save();
      c.translate(at.dx, at.dy);
      c.rotate((_r(k, 4) - 0.5) * 1.2 + math.sin(f.t * 1.3 + j) * 0.15);
      glyph(c, size * (0.8 + 0.5 * _r(k, 5)), colors[j % colors.length], f.t + j);
      c.restore();
    }
    c.restore();
  }
}

/// Fallen leaves heaped along the bottom, rustling now and then.
class LeafPile extends SceneLayer {
  const LeafPile({required this.colors});

  final List<Color> colors;

  @override
  void paint(Canvas c, SceneFrame f) {
    final n = (f.w / 9).round().clamp(30, 160);
    for (var i = 0; i < n; i++) {
      final k = i + 30100;
      final x = _r(k, 1) * f.w;
      // Heaped: most near the ground, a few on top.
      final y = f.bottom - math.pow(_r(k, 2), 2) * 22 + 4;
      final rustle = math.sin(f.t * 1.6 + x * 0.05) * 0.12;
      c.save();
      c.translate(x, y);
      c.rotate(_r(k, 3) * _tau + rustle);
      NatureGlyphs.leaf(c, 6 + 4 * _r(k, 4), _alpha(colors[i % colors.length], f.dark ? 0.85 : 0.9), 0);
      c.restore();
    }
  }
}

/// Under the sea: the surface shimmering at the top, seaweed swaying on
/// the floor, fish swimming by.
class Underwater extends SceneLayer {
  const Underwater();

  @override
  void paint(Canvas c, SceneFrame f) {
    // The surface, seen from below.
    final surface = Path()..moveTo(0, 0);
    for (var x = 0.0; x <= f.w + 8; x += 8) {
      surface.lineTo(x, 18 + math.sin(x / 60 + f.t * 0.9) * 5 + math.sin(x / 23 - f.t * 1.3) * 2);
    }
    surface
      ..lineTo(f.w, 0)
      ..close();
    c.drawPath(surface, Paint()..color = f.dark ? const Color(0x3367E8F9) : const Color(0x99FFFFFF));

    // Seaweed.
    final weed = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final n = (f.w / 40).round().clamp(6, 40);
    for (var i = 0; i < n; i++) {
      final k = i + 28100;
      final x = (i + _r(k, 1)) / n * f.w;
      final height = f.h * (0.1 + 0.14 * _r(k, 2));
      final path = Path()..moveTo(x, f.h + 4);
      for (var j = 1; j <= 8; j++) {
        final u = j / 8;
        path.lineTo(x + math.sin(f.t * 1.1 + u * 3 + i) * 10 * u, f.h + 4 - height * u);
      }
      weed
        ..strokeWidth = 3 + 2 * _r(k, 3)
        ..color = f.dark
            ? _alpha(i.isEven ? const Color(0xFF059669) : const Color(0xFF0D9488), 0.55)
            : _alpha(i.isEven ? const Color(0xFF10B981) : const Color(0xFF14B8A6), 0.5);
      c.drawPath(path, weed);
    }

    // Fish.
    final colors = f.dark
        ? const [Color(0x8067E8F9), Color(0x80FDBA74), Color(0x705EEAD4)]
        : const [Color(0x990E7490), Color(0x99EA580C), Color(0x800F766E)];
    for (var i = 0; i < 6; i++) {
      final k = i + 29100;
      final s = 9 + 9 * _r(k, 1);
      final dir = i.isEven ? 1.0 : -1.0;
      final speed = 14 + 16 * _r(k, 2);
      final across = f.w + 80;
      final travel = (_r(k, 3) * across + f.t * speed) % across - 40;
      final x = dir > 0 ? travel : f.w - travel;
      final y = f.h * (0.3 + 0.45 * _r(k, 4)) + math.sin(f.t * 0.8 + i) * 8;
      final wag = math.sin(f.t * 7 + i) * 0.3;
      final body = Paint()..color = colors[i % colors.length];
      c.save();
      c.translate(x, y);
      c.scale(dir, 1);
      c.drawOval(Rect.fromCenter(center: Offset.zero, width: s * 2, height: s * 0.95), body);
      c.save();
      c.translate(-s * 0.9, 0);
      c.rotate(wag);
      c.drawPath(
        Path()
          ..moveTo(0, 0)
          ..lineTo(-s * 0.7, -s * 0.5)
          ..lineTo(-s * 0.7, s * 0.5)
          ..close(),
        body,
      );
      c.restore();
      c.drawCircle(Offset(s * 0.55, -s * 0.1), s * 0.1, Paint()..color = const Color(0xCC0F172A));
      c.restore();
    }
  }
}

/// A ringed planet hanging in the sky.
class Planet extends SceneLayer {
  const Planet();

  @override
  void paint(Canvas c, SceneFrame f) {
    final r = (math.min(f.w, f.h) * 0.1).clamp(28.0, 80.0);
    final center = Offset(f.w * 0.8, f.h * 0.2 + math.sin(f.t * 0.3) * 4);
    final ringColor = f.dark ? const Color(0xB3F0ABFC) : const Color(0x99A21CAF);
    final ringRect = Rect.fromCenter(center: Offset.zero, width: r * 3.4, height: r * 0.9);
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.12
      ..color = ringColor;
    c.save();
    c.translate(center.dx, center.dy);
    c.rotate(-0.35);
    // The ring's far half, behind the planet.
    c.drawArc(ringRect, math.pi, math.pi, false, ring);
    final body = Rect.fromCircle(center: Offset.zero, radius: r);
    c.drawCircle(
      Offset.zero,
      r,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.4, -0.4),
          colors: f.dark
              ? const [Color(0xFFC4B5FD), Color(0xFF7C3AED), Color(0xFF2E1065)]
              : const [Color(0xFFE9D5FF), Color(0xFFA78BFA), Color(0xFF6D28D9)],
        ).createShader(body),
    );
    // Bands across it.
    c.save();
    c.clipPath(Path()..addOval(body));
    final band = Paint()..color = const Color(0x26FFFFFF);
    c.drawRect(Rect.fromLTWH(-r, -r * 0.25, r * 2, r * 0.14), band);
    c.drawRect(Rect.fromLTWH(-r, r * 0.15, r * 2, r * 0.09), band);
    c.restore();
    // The near half, in front.
    c.drawArc(ringRect, 0, math.pi, false, ring);
    c.restore();
  }
}

/// Camels walking across the far dune (part of [Dunes]).
void _caravan(Canvas c, SceneFrame f, double base) {
  final paint = Paint()..color = f.dark ? const Color(0xBF1C1917) : const Color(0xA678350F);
  final leg = Paint()
    ..strokeWidth = 2.2
    ..strokeCap = StrokeCap.round
    ..color = paint.color;
  const speed = 9.0;
  final across = f.w + 220;
  // Already partway across when the scene starts.
  final lead = across - (f.t * speed + across * 0.45) % across - 60;
  for (var i = 0; i < 3; i++) {
    final x = lead + i * 46;
    if (x < -40 || x > f.w + 40) continue;
    final ground = base - math.sin(x / 160) * 26 - math.sin(x / 70) * 6;
    c.save();
    c.translate(x, ground);
    c.drawOval(Rect.fromCenter(center: const Offset(0, -16), width: 30, height: 13), paint);
    c.drawCircle(const Offset(2, -23), 7, paint);
    final neck = Paint()
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..color = paint.color;
    c.drawLine(const Offset(-12, -18), const Offset(-19, -30), neck);
    c.drawOval(Rect.fromCenter(center: const Offset(-22, -31), width: 9, height: 5), paint);
    // Legs, stepping.
    for (var j = 0; j < 4; j++) {
      final hip = Offset(-9 + j * 6.0, -11);
      final swing = math.sin(f.t * 3.5 + j * math.pi / 2 + i) * 4;
      c.drawLine(hip, Offset(hip.dx + swing, 0), leg);
    }
    c.restore();
  }
}
