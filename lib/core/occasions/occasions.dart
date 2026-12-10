import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'occasion_look.dart';
import 'panchang.dart';

export 'occasion_look.dart';

/// The occasions FetchNet dresses up for (occasion themes: top priority,
/// dark only). Users can't turn them off; each one only lasts its own days.
/// Listed in `docs/THEMES.md` (a test checks it).
enum Occasion {
  // Fixed dates: the same every year.
  newYear('New Year'),
  republicDay('Republic Day'),
  valentinesWeek("Valentine's Week"),
  womensDay("Women's Day"),
  independenceDay('Independence Day'),
  childrensDay("Children's Day"),
  mensDay("Men's Day"),
  christmas('Christmas'),
  holidays('Holidays'),
  // Lunar dates: worked out from the Moon each year (see [Panchang]).
  durgaPuja('Durga Puja'),
  diwali('Kali Puja and Diwali');

  const Occasion(this.label);

  final String label;
}

/// One day of an occasion: how the app looks and what it says.
@immutable
class OccasionDay {
  const OccasionDay({
    required this.occasion,
    required this.look,
    required this.title,
    required this.subtitle,
    required this.date,
  });

  final Occasion occasion;
  final OccasionLook look;

  /// The greeting ("Shubho Maha Ashtami", "Happy New Year 2027").
  final String title;
  final String subtitle;

  /// The calendar day (UTC midnight).
  final DateTime date;

  @override
  bool operator ==(Object other) =>
      other is OccasionDay &&
      other.occasion == occasion &&
      other.look == look &&
      other.title == title &&
      other.subtitle == subtitle &&
      other.date == date;

  @override
  int get hashCode => Object.hash(occasion, look, title, subtitle, date);

  @override
  String toString() => 'OccasionDay(${date.toIso8601String().substring(0, 10)}, $occasion, $look, "$title")';
}

/// Which occasion (if any) a date is. Pure: no clock, no network, so every
/// rule can be tested for any year.
class OccasionCalendar {
  OccasionCalendar({this.overrides = OccasionOverrides.none});

  /// Corrections from fetchnet.arijeet.in (see [OccasionOverrides]).
  final OccasionOverrides overrides;

  final Map<int, AshwinDates?> _ashwin = {};

  /// The occasion of [date] (only its year, month and day count).
  OccasionDay? on(DateTime date) {
    final day = DateTime.utc(date.year, date.month, date.day);
    if (overrides.off.contains(day)) return null;
    // A festival wins over a fixed day it falls on (Diwali on 14 November).
    final found = _durgaPuja(day) ?? _diwali(day) ?? _fixed(day);
    if (found == null || overrides.disabled.contains(found.occasion)) return null;
    return found;
  }

  /// Ashwin's dates for [year]: from the website when it has them, else
  /// worked out here. `null` when they don't pass the sanity checks.
  AshwinDates? ashwinOf(int year) => _ashwin.putIfAbsent(year, () {
    final dates = overrides.ashwin[year] ?? Panchang.ashwin(year);
    return _plausible(dates) ? dates : null;
  });

  /// Durga Puja falls between mid-September and the end of October, and
  /// Diwali between mid-October and late November. Anything else means a
  /// bad calculation or a bad override: better no theme than a wrong one.
  static bool _plausible(AshwinDates a) {
    final y = a.year;
    final shashthi = a.shashthi, dashami = a.dashami;
    if (shashthi == null || dashami == null) return false;
    if (shashthi.isBefore(DateTime.utc(y, 9, 12)) || dashami.isAfter(DateTime.utc(y, 11, 2))) return false;
    if (dashami.difference(shashthi).inDays > 6 || dashami.isBefore(shashthi)) return false;
    final kali = a.kaliPuja, diwali = a.diwali;
    if (kali == null || diwali == null) return false;
    if (kali.isBefore(DateTime.utc(y, 10, 10)) || kali.isAfter(DateTime.utc(y, 11, 20))) return false;
    if (kali.difference(diwali).inDays.abs() > 1) return false;
    return true;
  }

  // ───── Durga Puja: Mahalaya to Bijoya Dashami ─────

  OccasionDay? _durgaPuja(DateTime day) {
    final a = ashwinOf(day.year);
    if (a == null) return null;
    final shashthi = a.shashthi!;
    final dashami = a.dashami!;
    OccasionDay make(OccasionLook look, String title, String subtitle) =>
        OccasionDay(occasion: Occasion.durgaPuja, look: look, title: title, subtitle: subtitle, date: day);
    final toShashthi = shashthi.difference(day).inDays;
    String countdown() => switch (toShashthi) {
      1 => 'Maha Shashthi is tomorrow',
      _ => 'Maha Shashthi in $toShashthi days',
    };

    if (day == a.mahalaya) return make(OccasionLook.mahalaya, 'Shubho Mahalaya', 'Devi Paksha begins · ${countdown()}');
    final devi = a.deviPaksha;
    if (devi != null && !day.isBefore(devi) && day.isBefore(shashthi)) {
      return make(OccasionLook.mahalaya, 'Pujo is almost here', countdown());
    }
    if (day.isBefore(shashthi) || day.isAfter(dashami)) return null;

    final tithis = (a.puja[day] ?? const <int>{}).toList()..sort();
    if (tithis.contains(10)) {
      return make(
        OccasionLook.bijoya,
        'Shubho Bijoya',
        tithis.contains(9) ? 'Maha Navami and Bijoya Dashami · Happy Dussehra' : 'Bijoya Dashami · Happy Dussehra',
      );
    }
    if (tithis.isEmpty) return make(OccasionLook.durgaPuja, 'Shubho Sharodiya', 'Happy Durga Puja');
    final names = tithis.map((t) => _tithiNames[t]!).toList();
    return make(OccasionLook.durgaPuja, 'Shubho Maha ${names.join(' & ')}', 'Shubho Sharodiya · Happy Durga Puja');
  }

  static const _tithiNames = {6: 'Shashthi', 7: 'Saptami', 8: 'Ashtami', 9: 'Navami', 10: 'Dashami'};

  // ───── Kali Puja and Diwali: the night before, and both days ─────

  OccasionDay? _diwali(DateTime day) {
    final a = ashwinOf(day.year);
    if (a == null) return null;
    final kali = a.kaliPuja!;
    final diwali = a.diwali!;
    final first = kali.isBefore(diwali) ? kali : diwali;
    final last = kali.isBefore(diwali) ? diwali : kali;
    final eve = first.subtract(const Duration(days: 1));
    if (day.isBefore(eve) || day.isAfter(last)) return null;
    OccasionDay make(OccasionLook look, String title, String subtitle) =>
        OccasionDay(occasion: Occasion.diwali, look: look, title: title, subtitle: subtitle, date: day);

    if (kali == diwali) {
      if (day == eve) return make(OccasionLook.lamps, 'Bhoot Chaturdashi', 'Choti Diwali · fourteen lamps for tonight');
      return make(OccasionLook.diwali, 'Happy Diwali', 'Shubho Kali Puja · Shubho Deepavali');
    }
    if (kali.isBefore(diwali)) {
      // Kali Puja's night comes first; Diwali's evening is the day after.
      if (day == eve) {
        return make(OccasionLook.lamps, 'Bhoot Chaturdashi', 'Fourteen lamps for tonight · Kali Puja tomorrow');
      }
      if (day == kali) return make(OccasionLook.kaliPuja, 'Shubho Kali Puja', 'Choti Diwali · Diwali is tomorrow');
      return make(OccasionLook.diwali, 'Happy Diwali', 'Shubho Deepavali');
    }
    // Diwali's evening first, Kali Puja's night the day after.
    if (day == eve) return make(OccasionLook.lamps, 'Choti Diwali', 'Light up tonight · Diwali is tomorrow');
    if (day == diwali) return make(OccasionLook.diwali, 'Happy Diwali', 'Bhoot Chaturdashi · Kali Puja is tomorrow');
    return make(OccasionLook.kaliPuja, 'Shubho Kali Puja', 'Shubho Deepavali');
  }

  // ───── The same dates every year ─────

  OccasionDay? _fixed(DateTime day) {
    final y = day.year;
    OccasionDay make(Occasion occasion, OccasionLook look, String title, String subtitle) =>
        OccasionDay(occasion: occasion, look: look, title: title, subtitle: subtitle, date: day);
    switch ((day.month, day.day)) {
      // The holiday week, then the Eve's countdown, then New Year's Day.
      case (12, final d) when d >= 26 && d <= 30:
        final left = 32 - d; // Days to 1 January.
        return make(
          Occasion.holidays,
          OccasionLook.holidays,
          'Happy Holidays',
          switch (d) {
            26 => 'The holiday week is here · ${y + 1} in $left days',
            30 => "New Year's Eve is tomorrow · ${y + 1} in $left days",
            _ => '${y + 1} in $left days',
          },
        );
      case (12, 31):
        return make(Occasion.newYear, OccasionLook.newYearEve, "New Year's Eve", 'Counting down to ${y + 1}');
      case (1, 1):
        return make(Occasion.newYear, OccasionLook.newYear, 'Happy New Year $y', 'Wishing you a wonderful $y');
      case (1, 26):
        return make(
          Occasion.republicDay,
          OccasionLook.republicDay,
          'Happy Republic Day',
          "India's ${ordinal(y - 1949)} Republic Day",
        );
      case (2, final d) when d >= 7 && d <= 14:
        final (look, name) = _valentine[d - 7];
        return make(
          Occasion.valentinesWeek,
          look,
          'Happy $name',
          d == 14 ? 'The last day of Valentine\'s Week · love is in the air' : "Day ${d - 6} of Valentine's Week",
        );
      case (3, 8):
        return make(
          Occasion.womensDay,
          OccasionLook.womensDay,
          "Happy Women's Day",
          'Celebrating the women who shape our world',
        );
      case (8, 15):
        return make(
          Occasion.independenceDay,
          OccasionLook.independenceDay,
          'Happy Independence Day',
          "India's ${ordinal(y - 1946)} Independence Day",
        );
      case (11, 14):
        return make(
          Occasion.childrensDay,
          OccasionLook.childrensDay,
          "Happy Children's Day",
          "Remembering Chacha Nehru on his ${ordinal(y - 1889)} birth anniversary",
        );
      case (11, 19):
        return make(
          Occasion.mensDay,
          OccasionLook.mensDay,
          "Happy International Men's Day",
          'Here\'s to the men who make a difference',
        );
      case (12, 24):
        return make(Occasion.christmas, OccasionLook.christmas, 'Christmas Eve', 'Santa is on his way');
      case (12, 25):
        return make(
          Occasion.christmas,
          OccasionLook.christmas,
          'Merry Christmas',
          'Wishing you joy, peace and plenty of cake',
        );
    }
    return null;
  }

  static const _valentine = [
    (OccasionLook.valentineRose, 'Rose Day'),
    (OccasionLook.valentinePropose, 'Propose Day'),
    (OccasionLook.valentineChocolate, 'Chocolate Day'),
    (OccasionLook.valentineTeddy, 'Teddy Day'),
    (OccasionLook.valentinePromise, 'Promise Day'),
    (OccasionLook.valentineHug, 'Hug Day'),
    (OccasionLook.valentineKiss, 'Kiss Day'),
    (OccasionLook.valentine, "Valentine's Day"),
  ];

  /// 1st, 2nd, 3rd, 4th … 11th, 12th, 13th … 21st, 77th, 80th.
  static String ordinal(int n) {
    final teen = n % 100 >= 11 && n % 100 <= 13;
    final suffix = teen
        ? 'th'
        : switch (n % 10) {
            1 => 'st',
            2 => 'nd',
            3 => 'rd',
            _ => 'th',
          };
    return '$n$suffix';
  }
}

/// Corrections served at `fetchnet.arijeet.in/occasions.json`, so a
/// panjika's date can be followed, or a theme held back (a day of national
/// mourning), without an app update:
///
/// ```json
/// {
///   "schema": 1,
///   "ashwin": {
///     "2027": {
///       "mahalaya": "2027-09-30", "deviPaksha": "2027-10-01",
///       "puja": {"2027-10-05": [6], "2027-10-06": [7], "2027-10-07": [8],
///                "2027-10-08": [8, 9], "2027-10-09": [9], "2027-10-10": [10]},
///       "kaliPuja": "2027-10-28", "diwali": "2027-10-29"
///     }
///   },
///   "off": ["2027-08-15"],
///   "disabled": ["valentinesWeek"]
/// }
/// ```
///
/// Anything malformed is dropped, never half-used: a bad year falls back to
/// the calculation, and an unknown schema is ignored as a whole.
@immutable
class OccasionOverrides {
  const OccasionOverrides({this.ashwin = const {}, this.off = const {}, this.disabled = const {}});

  static const none = OccasionOverrides();

  /// The schema this app reads.
  static const schema = 1;

  final Map<int, AshwinDates> ashwin;

  /// Days with no theme at all.
  final Set<DateTime> off;
  final Set<Occasion> disabled;

  bool get isEmpty => ashwin.isEmpty && off.isEmpty && disabled.isEmpty;

  /// Reads `occasions.json`; [none] if it can't be trusted.
  static OccasionOverrides parse(String body) => tryParse(body) ?? none;

  /// Reads `occasions.json`; `null` if it isn't one this app can read.
  static OccasionOverrides? tryParse(String body) {
    try {
      final json = jsonDecode(body);
      if (json is! Map || json['schema'] != schema) return null;
      final ashwin = <int, AshwinDates>{};
      final years = json['ashwin'];
      if (years is Map) {
        for (final e in years.entries) {
          final year = int.tryParse('${e.key}');
          final dates = year == null ? null : _ashwin(year, e.value);
          if (dates != null) ashwin[year!] = dates;
        }
      }
      final off = <DateTime>{
        if (json['off'] is List)
          for (final d in json['off'] as List) ?_date(d),
      };
      final disabled = <Occasion>{
        if (json['disabled'] is List)
          for (final name in json['disabled'] as List) ...Occasion.values.where((o) => o.name == name),
      };
      return OccasionOverrides(ashwin: ashwin, off: off, disabled: disabled);
    } catch (_) {
      return null;
    }
  }

  static AshwinDates? _ashwin(int year, Object? raw) {
    if (raw is! Map || raw['puja'] is! Map) return null;
    DateTime? inYear(Object? value) {
      final d = _date(value);
      return d != null && d.year == year ? d : null;
    }

    final puja = <DateTime, Set<int>>{};
    for (final e in (raw['puja'] as Map).entries) {
      final day = inYear(e.key);
      final tithis = e.value is List
          ? (e.value as List).whereType<int>().where((t) => t >= 6 && t <= 10).toSet()
          : null;
      if (day == null || tithis == null || tithis.isEmpty) return null;
      puja[day] = tithis;
    }
    final sorted = Map.fromEntries(puja.entries.toList()..sort((a, b) => a.key.compareTo(b.key)));
    final dates = AshwinDates(
      year: year,
      mahalaya: inYear(raw['mahalaya']),
      deviPaksha: inYear(raw['deviPaksha']),
      puja: sorted,
      kaliPuja: inYear(raw['kaliPuja']),
      diwali: inYear(raw['diwali']),
    );
    final complete =
        dates.mahalaya != null && dates.deviPaksha != null && dates.kaliPuja != null && dates.diwali != null;
    return complete ? dates : null;
  }

  /// `YYYY-MM-DD` as a UTC calendar day.
  static DateTime? _date(Object? value) {
    if (value is! String) return null;
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(value);
    if (m == null) return null;
    final d = DateTime.utc(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
    // Rejects 2027-02-30 and the like (DateTime would roll it over).
    return d.month == int.parse(m[2]!) && d.day == int.parse(m[3]!) ? d : null;
  }
}
