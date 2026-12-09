import 'dart:math' as math;

/// Just enough of a Bengali panjika to place Durga Puja, Kali Puja and Diwali
/// in any year, with no table to keep up to date.
///
/// Tithis come from the true longitudes of the Sun and the Moon (Meeus,
/// *Astronomical Algorithms*: the Sun to ~0.01°, the Moon from the 60-term
/// series of chapter 47), so a tithi starts within a minute or two of what a
/// modern (Bisuddha Siddhanta) panjika prints. Days are counted in Kolkata,
/// from sunrise to sunrise, as the panjika does.
///
/// The month is the amanta Ashwin: the lunar month (new moon to new moon)
/// in which the Sun enters sidereal Libra (Tula sankranti, Lahiri
/// ayanamsa). That rule also handles a leap month (adhik maas) by itself,
/// as in 2020, when Durga Puja moved into late October.
class Panchang {
  Panchang._();

  // Kolkata.
  static const _lat = 22.5726;
  static const _lon = 88.3639;
  static const _ist = Duration(hours: 5, minutes: 30);

  /// Mean synodic month, in days.
  static const _synodic = 29.530588853;

  /// Ashwin's festival days of [year] (Kolkata dates).
  static AshwinDates ashwin(int year) {
    final sankranti = _solve((jd) => _siderealSun(jd), 180, _jd(DateTime.utc(year, 10, 17)), rate: 0.9856);
    var newMoon = _solve(_elongation, 0, sankranti, rate: 12.19);
    if (newMoon > sankranti) newMoon = _solve(_elongation, 0, newMoon - _synodic, rate: 12.19);
    final nextNewMoon = _solve(_elongation, 0, newMoon + _synodic, rate: 12.19);

    // ── Durga Puja: Devi Paksha (Ashwin's bright half) to Bijoya Dashami ──
    final tithis = _tithisAround(newMoon, before: 2, count: 16);
    final amavasya = _amavasyaDay(tithis, newMoon);
    final puja = <DateTime, Set<int>>{};
    for (final e in tithis.entries) {
      if (amavasya != null && !e.key.isAfter(amavasya)) continue;
      final days = e.value.where((t) => t >= 6 && t <= 10).toSet();
      if (days.isNotEmpty) puja[e.key] = days;
    }

    // Mahalaya ends Bhadrapada: the month in which the Sun enters sidereal
    // Virgo. Normally that is the new moon that starts Ashwin; in a year
    // with a leap Ashwin (2020, 2039) it is a whole month earlier.
    final kanya = _solve((jd) => _siderealSun(jd), 150, _jd(DateTime.utc(year, 9, 17)), rate: 0.9856);
    var mahalayaMoon = _solve(_elongation, 0, kanya, rate: 12.19);
    if (mahalayaMoon < kanya) mahalayaMoon = _solve(_elongation, 0, mahalayaMoon + _synodic, rate: 12.19);
    final mahalaya = (mahalayaMoon - newMoon).abs() < 2
        ? amavasya
        : _amavasyaDay(_tithisAround(mahalayaMoon, before: 2, count: 4), mahalayaMoon);

    // ── Kali Puja and Diwali: the new moon that ends Ashwin ──
    final amavasyaStart = _solve(_elongation, 348, nextNewMoon - 1, rate: 12.19);
    final nights = [for (var i = -1; i <= 1; i++) _addDays(_istDate(nextNewMoon), i)];

    // Kali Puja: the night whose midnight (nishita) falls in the amavasya.
    DateTime? kali;
    var bestNight = 0.0;
    for (final day in nights) {
      final dusk = _sunset(day);
      final dawn = _sunrise(_addDays(day, 1));
      final midnight = (dusk + dawn) / 2;
      if (midnight >= amavasyaStart && midnight < nextNewMoon) {
        kali = day;
        break;
      }
      final overlap = _overlap(dusk, dawn, amavasyaStart, nextNewMoon);
      if (overlap > bestNight) {
        bestNight = overlap;
        kali = day;
      }
    }

    // Diwali (Lakshmi Puja): the evening (pradosh, 2 h 24 min after sunset)
    // the amavasya covers most.
    DateTime? diwali;
    var bestEvening = 0.0;
    for (final day in nights) {
      final dusk = _sunset(day);
      final overlap = _overlap(dusk, dusk + 0.1, amavasyaStart, nextNewMoon);
      if (overlap > bestEvening + 1e-6) {
        bestEvening = overlap;
        diwali = day;
      }
    }
    // A short amavasya can miss every evening (2046, 2055): the lamps are
    // lit on its night, Kali Puja's.
    diwali ??= kali;

    return AshwinDates(
      year: year,
      mahalaya: mahalaya,
      deviPaksha: amavasya == null ? null : _addDays(amavasya, 1),
      puja: puja,
      kaliPuja: kali,
      diwali: diwali,
    );
  }

  /// Each day's tithis, from [before] days before [jd]'s date.
  static Map<DateTime, Set<int>> _tithisAround(double jd, {required int before, required int count}) {
    final first = _addDays(_istDate(jd), -before);
    return {for (var i = 0; i < count; i++) _addDays(first, i): _tithisOf(_addDays(first, i))};
  }

  /// The day of the amavasya that ends at [newMoon]: the first day around
  /// it whose tithis hold the 30th.
  static DateTime? _amavasyaDay(Map<DateTime, Set<int>> tithis, double newMoon) {
    final last = _addDays(_istDate(newMoon), 1);
    for (final e in tithis.entries) {
      if (e.key.isAfter(last)) break;
      if (e.value.contains(30)) return e.key;
    }
    return null;
  }

  /// The tithi at sunrise of [day], plus one that starts and ends before the
  /// next sunrise (a kshaya tithi, which the panjika gives to this day).
  /// 1–15: Shukla Pratipada … Purnima; 16–30: Krishna Pratipada … Amavasya.
  static Set<int> _tithisOf(DateTime day) {
    final now = _tithi(_sunrise(day));
    final next = _tithi(_sunrise(_addDays(day, 1)));
    return {now, if ((next - now + 30) % 30 == 2) now % 30 + 1};
  }

  static int _tithi(double jd) => (_elongation(jd) / 12).floor() + 1;

  // ───── Sun and Moon ─────

  /// Moon − Sun, in degrees (0..360).
  static double _elongation(double jd) {
    final t = _centuries(jd);
    return _norm(_moonLongitude(t) - _sunLongitude(t));
  }

  /// The Sun's longitude from sidereal Aries (Lahiri).
  static double _siderealSun(double jd) {
    final years = (jd - 2451545.0) / 365.25;
    return _norm(_sunLongitude(_centuries(jd)) - (23.8531 + 0.0139694 * years));
  }

  /// Julian centuries of Terrestrial Time from J2000.
  static double _centuries(double jd) => (jd + _deltaT(jd) / 86400 - 2451545.0) / 36525;

  /// TT − UT in seconds: ~69 s in the 2020s; a few seconds either way is a
  /// few seconds of tithi.
  static double _deltaT(double jd) {
    final year = 2000 + (jd - 2451545.0) / 365.25;
    return year < 2025 ? 63.8 + (year - 2000) * 0.22 : 69.3 + (year - 2025) * 0.25;
  }

  /// The Sun's apparent longitude (true, with aberration), mean equinox of date.
  static double _sunLongitude(double t) {
    final l0 = 280.46646 + 36000.76983 * t + 0.0003032 * t * t;
    final m = _rad(357.52911 + 35999.05029 * t - 0.0001537 * t * t);
    final c =
        (1.914602 - 0.004817 * t - 0.000014 * t * t) * math.sin(m) +
        (0.019993 - 0.000101 * t) * math.sin(2 * m) +
        0.000289 * math.sin(3 * m);
    return _norm(l0 + c - 0.00569);
  }

  /// The Moon's longitude, mean equinox of date (Meeus, chapter 47).
  static double _moonLongitude(double t) {
    final t2 = t * t, t3 = t2 * t, t4 = t3 * t;
    final lp = 218.3164477 + 481267.88123421 * t - 0.0015786 * t2 + t3 / 538841 - t4 / 65194000;
    final d = _rad(297.8501921 + 445267.1114034 * t - 0.0018819 * t2 + t3 / 545868 - t4 / 113065000);
    final m = _rad(357.5291092 + 35999.0502909 * t - 0.0001536 * t2 + t3 / 24490000);
    final mp = _rad(134.9633964 + 477198.8675055 * t + 0.0087414 * t2 + t3 / 69699 - t4 / 14712000);
    final f = _rad(93.2720950 + 483202.0175233 * t - 0.0036539 * t2 - t3 / 3526000 + t4 / 863310000);
    final a1 = _rad(119.75 + 131.849 * t);
    final a2 = _rad(53.09 + 479264.290 * t);
    final e = 1 - 0.002516 * t - 0.0000074 * t2;
    var sum = 0.0;
    for (var i = 0; i < _moonTerms.length; i += 5) {
      final cd = _moonTerms[i], cm = _moonTerms[i + 1], cmp = _moonTerms[i + 2], cf = _moonTerms[i + 3];
      var coefficient = _moonTerms[i + 4].toDouble();
      if (cm.abs() == 1) coefficient *= e;
      if (cm.abs() == 2) coefficient *= e * e;
      sum += coefficient * math.sin(cd * d + cm * m + cmp * mp + cf * f);
    }
    sum += 3958 * math.sin(a1) + 1962 * math.sin(_rad(lp) - f) + 318 * math.sin(a2);
    return _norm(lp + sum / 1e6);
  }

  /// D, M, M′, F, Σl (10⁻⁶ degrees): Meeus table 47.A.
  static const _moonTerms = <int>[
    0, 0, 1, 0, 6288774, 2, 0, -1, 0, 1274027, 2, 0, 0, 0, 658314, 0, 0, 2, 0, 213618, //
    0, 1, 0, 0, -185116, 0, 0, 0, 2, -114332, 2, 0, -2, 0, 58793, 2, -1, -1, 0, 57066, //
    2, 0, 1, 0, 53322, 2, -1, 0, 0, 45758, 0, 1, -1, 0, -40923, 1, 0, 0, 0, -34720, //
    0, 1, 1, 0, -30383, 2, 0, 0, -2, 15327, 0, 0, 1, 2, -12528, 0, 0, 1, -2, 10980, //
    4, 0, -1, 0, 10675, 0, 0, 3, 0, 10034, 4, 0, -2, 0, 8548, 2, 1, -1, 0, -7888, //
    2, 1, 0, 0, -6766, 1, 0, -1, 0, -5163, 1, 1, 0, 0, 4987, 2, -1, 1, 0, 4036, //
    2, 0, 2, 0, 3994, 4, 0, 0, 0, 3861, 2, 0, -3, 0, 3665, 0, 1, -2, 0, -2689, //
    2, 0, -1, 2, -2602, 2, -1, -2, 0, 2390, 1, 0, 1, 0, -2348, 2, -2, 0, 0, 2236, //
    0, 1, 2, 0, -2120, 0, 2, 0, 0, -2069, 2, -2, -1, 0, 2048, 2, 0, 1, -2, -1773, //
    2, 0, 0, 2, -1595, 4, -1, -1, 0, 1215, 0, 0, 2, 2, -1110, 3, 0, -1, 0, -892, //
    2, 1, 1, 0, -810, 4, -1, -2, 0, 759, 0, 2, -1, 0, -713, 2, 2, -1, 0, -700, //
    2, 1, -2, 0, 691, 2, -1, 0, -2, 596, 4, 0, 1, 0, 549, 0, 0, 4, 0, 537, //
    4, -1, 0, 0, 520, 1, 0, -2, 0, -487, 2, 1, 0, -2, -399, 0, 0, 2, -2, -381, //
    1, 1, 1, 0, 351, 3, 0, -2, 0, -340, 4, 0, -3, 0, 330, 2, -1, 2, 0, 327, //
    0, 2, 1, 0, -323, 1, 1, -1, 0, 299, 2, 0, 3, 0, 294, //
  ];

  // ───── Sunrise and sunset in Kolkata ─────

  static double _sunrise(DateTime day) => _horizon(day, rising: true);
  static double _sunset(DateTime day) => _horizon(day, rising: false);

  /// When the Sun's upper limb crosses the horizon (refraction included).
  static double _horizon(DateTime day, {required bool rising}) {
    final h0 = _rad(-0.833);
    final phi = _rad(_lat);
    // Start near 05:30 or 17:30 IST and let Newton's method settle it.
    var jd = _jd(day) - _ist.inMinutes / 1440 + (rising ? 5.5 : 17.5) / 24;
    for (var i = 0; i < 6; i++) {
      final t = _centuries(jd);
      final lambda = _rad(_sunLongitude(t));
      final eps = _rad(23.439291 - 0.0130042 * t);
      final ra = math.atan2(math.cos(eps) * math.sin(lambda), math.cos(lambda));
      final dec = math.asin(math.sin(eps) * math.sin(lambda));
      final gmst = _rad(_norm(280.46061837 + 360.98564736629 * (jd - 2451545.0)));
      final ha = _wrapPi(gmst + _rad(_lon) - ra);
      final h = math.asin(math.sin(phi) * math.sin(dec) + math.cos(phi) * math.cos(dec) * math.cos(ha));
      final rate = -math.cos(phi) * math.cos(dec) * math.sin(ha) * 2 * math.pi * 1.00273790935;
      if (rate.abs() < 1e-9) break;
      final step = (h - h0) / rate;
      jd -= step;
      if (step.abs() < 1e-6) break;
    }
    return jd;
  }

  // ───── Helpers ─────

  /// Solves `f(jd) == target` (degrees, wrapping) near [guess], for an
  /// angle that grows by about [rate] degrees a day.
  static double _solve(double Function(double) f, double target, double guess, {required double rate}) {
    var jd = guess;
    for (var i = 0; i < 50; i++) {
      final diff = _wrap180(target - f(jd));
      if (diff.abs() < 1e-7) break;
      final slope = _wrap180(f(jd + 0.01) - f(jd - 0.01)) / 0.02;
      jd += diff / (slope > rate * 0.3 ? slope : rate);
    }
    return jd;
  }

  static double _overlap(double a0, double a1, double b0, double b1) =>
      math.max(0, math.min(a1, b1) - math.max(a0, b0));

  static double _jd(DateTime utc) => utc.millisecondsSinceEpoch / 86400000.0 + 2440587.5;

  /// The Kolkata calendar date of [jd].
  static DateTime _istDate(double jd) {
    final ist = DateTime.fromMillisecondsSinceEpoch(((jd - 2440587.5) * 86400000).round(), isUtc: true).add(_ist);
    return DateTime.utc(ist.year, ist.month, ist.day);
  }

  static DateTime _addDays(DateTime day, int days) => DateTime.utc(day.year, day.month, day.day + days);

  static double _rad(double deg) => deg * math.pi / 180;
  static double _norm(double deg) => (deg % 360 + 360) % 360;
  static double _wrap180(double deg) => (deg + 540) % 360 - 180;
  static double _wrapPi(double rad) => (rad + 3 * math.pi) % (2 * math.pi) - math.pi;
}

/// Durga Puja, Kali Puja and Diwali of one year. Dates are calendar days
/// (UTC midnight, no time); any of them may be null if the sky gave an
/// unusual answer, and then that day simply isn't marked.
class AshwinDates {
  const AshwinDates({
    required this.year,
    required this.mahalaya,
    required this.deviPaksha,
    required this.puja,
    required this.kaliPuja,
    required this.diwali,
  });

  final int year;

  /// Mahalaya Amavasya. The day before [deviPaksha], except in a year with
  /// a leap Ashwin, when it comes a month before.
  final DateTime? mahalaya;

  /// Pratipada of Ashwin's bright half: the first day of Devi Paksha.
  final DateTime? deviPaksha;

  /// Shashthi (6) to Dashami (10): each day and its tithis. A day can hold
  /// two (Ashtami and Navami when a tithi is skipped), and a tithi two days.
  final Map<DateTime, Set<int>> puja;
  final DateTime? kaliPuja;
  final DateTime? diwali;

  DateTime? get shashthi => _firstWith(6);
  DateTime? get dashami => _lastWith(10);

  DateTime? _firstWith(int tithi) {
    for (final e in puja.entries) {
      if (e.value.contains(tithi)) return e.key;
    }
    return null;
  }

  DateTime? _lastWith(int tithi) {
    DateTime? last;
    for (final e in puja.entries) {
      if (e.value.contains(tithi)) last = e.key;
    }
    return last;
  }
}
