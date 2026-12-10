import 'package:flutter/foundation.dart';

import 'occasions.dart';

/// The notification FetchNet sends on an occasion day: a wish for the user,
/// and word that FetchNet is celebrating too. One a day, each day's words
/// its own (Android only; see OccasionNotifier.kt).
@immutable
class OccasionWish {
  const OccasionWish({
    required this.date,
    required this.title,
    required this.body,
    this.hour = 9,
    this.minute = 0,
  });

  /// The calendar day (UTC midnight, like [OccasionDay.date]).
  final DateTime date;
  final String title;
  final String body;

  /// When on [date] it's shown, in the phone's own time.
  final int hour;
  final int minute;

  String get dayKey =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  Map<String, Object> toMap() => {'date': dayKey, 'title': title, 'body': body, 'hour': hour, 'minute': minute};

  @override
  String toString() => 'OccasionWish($dayKey $hour:$minute, "$title", "$body")';
}

abstract final class OccasionWishes {
  /// A wish for each occasion day in the [days] days from [from] (today).
  static List<OccasionWish> upcoming(OccasionCalendar calendar, DateTime from, {int days = 400}) {
    final start = DateTime.utc(from.year, from.month, from.day);
    var previous = calendar.on(start.subtract(const Duration(days: 1)));
    final wishes = <OccasionWish>[];
    for (var i = 0; i < days; i++) {
      final day = calendar.on(DateTime.utc(start.year, start.month, start.day + i));
      if (day != null) wishes.add(of(day, previous: previous));
      previous = day;
    }
    return wishes;
  }

  /// The wish for [day]. [previous] is the day before's occasion: a tithi
  /// that lasts two days (Shashthi twice, Bijoya Dashami twice) gets a
  /// second wish of its own.
  static OccasionWish of(OccasionDay day, {OccasionDay? previous}) {
    final y = day.date.year;
    final d = day.date.day;
    OccasionWish wish(String title, String body, {int hour = 9}) =>
        OccasionWish(date: day.date, title: title, body: body, hour: hour);

    switch (day.look) {
      case OccasionLook.newYearEve:
        return wish(
          "🥂 New Year's Eve",
          'The countdown to ${y + 1} is on! FetchNet is celebrating the last night of $y with you. '
              'Open it tonight to watch the clock run down.',
        );
      case OccasionLook.newYear:
        // Just after midnight, as the year turns.
        return wish(
          '🎉 Happy New Year $y!',
          'Wishing you a wonderful $y. FetchNet is ringing in the new year with fireworks, so come and see the sky light up.',
          hour: 0,
        );
      case OccasionLook.holidays:
        return wish('🎁 Happy Holidays', switch (d) {
          26 => 'The holiday week is here! FetchNet is celebrating with baubles and presents, and ${y + 1} is 6 days away.',
          27 => 'Slow mornings and warm drinks: FetchNet is in its holiday best, with ${y + 1} just 5 days away.',
          28 => 'Hope the holidays are treating you well! FetchNet is still celebrating, and ${y + 1} is 4 days away.',
          29 => 'Three days to ${y + 1}! FetchNet is celebrating the holidays with you, one cosy day at a time.',
          _ => "New Year's Eve is tomorrow! FetchNet is wrapping up the holidays with you before the big countdown.",
        });
      case OccasionLook.republicDay:
        return wish(
          '🇮🇳 Happy Republic Day',
          'Wishing you a proud ${OccasionCalendar.ordinal(y - 1949)} Republic Day! '
              'FetchNet is celebrating in the tricolour, with the Ashoka Chakra turning.',
        );
      case OccasionLook.valentineRose:
        return wish('🌹 Happy Rose Day', "Valentine's Week begins! FetchNet is celebrating with roses everywhere, and this one's for you.");
      case OccasionLook.valentinePropose:
        return wish('💍 Happy Propose Day', "Day 2 of Valentine's Week. FetchNet is celebrating with rings and sparkles. Go on, say it today!");
      case OccasionLook.valentineChocolate:
        return wish('🍫 Happy Chocolate Day', "Day 3 of Valentine's Week, and FetchNet is celebrating with chocolate dripping from the top. Treat yourself!");
      case OccasionLook.valentineTeddy:
        return wish('🧸 Happy Teddy Day', "Day 4 of Valentine's Week. FetchNet is celebrating with teddy bears floating by, sending you a big soft hug.");
      case OccasionLook.valentinePromise:
        return wish('🤞 Happy Promise Day', "Day 5 of Valentine's Week. FetchNet is celebrating with heart lanterns rising into the night. Here's to promises kept.");
      case OccasionLook.valentineHug:
        return wish('🤗 Happy Hug Day', "Day 6 of Valentine's Week. FetchNet is celebrating with hearts that hug, so go and hug someone you love.");
      case OccasionLook.valentineKiss:
        return wish('💋 Happy Kiss Day', "Day 7 of Valentine's Week. FetchNet is celebrating with heart bubbles, and love is in the air.");
      case OccasionLook.valentine:
        return wish("❤️ Happy Valentine's Day", 'Wishing you a day full of love. FetchNet is celebrating with a beating heart, from us to you.');
      case OccasionLook.womensDay:
        return wish("🌸 Happy Women's Day", 'Here\'s to the women who shape our world. FetchNet is celebrating with blossoms today.');
      case OccasionLook.independenceDay:
        return wish(
          '🇮🇳 Happy Independence Day',
          'Wishing you a happy ${OccasionCalendar.ordinal(y - 1946)} Independence Day! '
              'FetchNet is celebrating with tricolour kites in the sky.',
        );
      case OccasionLook.childrensDay:
        return wish(
          "🎈 Happy Children's Day",
          'Remembering Chacha Nehru on his ${OccasionCalendar.ordinal(y - 1889)} birth anniversary. '
              'FetchNet is celebrating with balloons and confetti.',
        );
      case OccasionLook.mensDay:
        return wish("💙 Happy International Men's Day", "Here's to the men who make a difference. FetchNet is celebrating with you today.");
      case OccasionLook.christmas:
        return d == 24
            ? wish('🎄 Christmas Eve', 'Santa is on his way! FetchNet is celebrating with fairy lights and snow tonight.')
            : wish('🎅 Merry Christmas', 'Wishing you joy, peace and plenty of cake. FetchNet is celebrating Christmas with you.');
      case OccasionLook.mahalaya:
        if (day.title == 'Shubho Mahalaya') {
          final countdown = day.subtitle.split(' · ').last;
          return wish('🌅 Shubho Mahalaya', 'Devi Paksha begins today. FetchNet is celebrating as Pujo draws near: $countdown.');
        }
        // The days after Mahalaya: each counts down to Shashthi.
        return wish('🪔 Pujo is almost here', '${day.subtitle}! FetchNet is counting down to Pujo with you.');
      case OccasionLook.durgaPuja:
        return _durgaPuja(day, previous, wish);
      case OccasionLook.bijoya:
        return wish(
          '🙏 Shubho Bijoya',
          // Dashami on two days (2036): the second has words of its own.
          previous?.look == OccasionLook.bijoya
              ? 'Bijoya Dashami carries on today. FetchNet is still sending Shubho Bijoya wishes, so share the mishti!'
              : day.subtitle.startsWith('Maha Navami')
              ? 'Navami and Bijoya Dashami fall together today. FetchNet wishes you Shubho Bijoya and a Happy Dussehra.'
              : 'Maa is on her way home. FetchNet wishes you Shubho Bijoya and a Happy Dussehra, celebrating in sindoor red.',
        );
      case OccasionLook.lamps:
        return day.title == 'Choti Diwali'
            ? wish('🪔 Choti Diwali', 'Light up tonight! FetchNet is celebrating Choti Diwali with diyas, and Diwali is tomorrow.')
            : wish(
                '🪔 Bhoot Chaturdashi',
                'Fourteen lamps to keep the spirits away tonight! FetchNet is celebrating Bhoot Chaturdashi with a row of diyas.',
              );
      case OccasionLook.kaliPuja:
        return wish('🌺 Shubho Kali Puja', 'Wishing you a blessed Kali Puja night. FetchNet is celebrating with diyas, joba flowers and fireworks.');
      case OccasionLook.diwali:
        final body = switch (day.subtitle) {
          final s when s.startsWith('Shubho Kali Puja') =>
            'Shubho Kali Puja and Shubho Deepavali! FetchNet is celebrating the festival of lights with lanterns, diyas and fireworks.',
          final s when s.contains('Kali Puja is tomorrow') =>
            'Happy Diwali! FetchNet is celebrating the festival of lights, and Kali Puja is tomorrow.',
          _ => 'Shubho Deepavali! FetchNet is celebrating the festival of lights with you, with lanterns and fireworks.',
        };
        return wish('🎆 Happy Diwali', body);
    }
  }

  static OccasionWish _durgaPuja(
    OccasionDay day,
    OccasionDay? previous,
    OccasionWish Function(String title, String body) wish,
  ) {
    const prefix = 'Shubho Maha ';
    if (!day.title.startsWith(prefix)) {
      return wish('🌺 Shubho Sharodiya', 'Happy Durga Puja! FetchNet is celebrating Pujo with you.');
    }
    final names = day.title.substring(prefix.length);
    final title = '🌺 ${day.title}';
    // The same tithi as yesterday (it lasted two sunrises).
    if (previous?.look == OccasionLook.durgaPuja && previous?.title == day.title) {
      return wish(title, '$names carries on today! FetchNet is still celebrating Pujo with you, so keep the festivities going.');
    }
    return wish(title, switch (names) {
      'Shashthi' => 'Maa Durga is here! FetchNet is celebrating the start of Pujo with you.',
      'Saptami' => 'Pandal-hopping time! FetchNet is celebrating Maha Saptami with dhunuchi smoke and shiuli flowers.',
      'Ashtami' => 'Wishing you a joyful Ashtami, from Pushpanjali to Sandhi Puja. FetchNet is celebrating with you.',
      'Navami' => 'The last night of Pujo is here. FetchNet is celebrating Maha Navami with you, so make it count!',
      _ => 'Two days of Pujo in one! FetchNet is celebrating Maha $names with you.',
    });
  }
}
