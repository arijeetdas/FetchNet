import 'dart:io';

import 'package:fetchnet/core/app_prefs.dart';
import 'package:fetchnet/core/user_themes/user_theme.dart';
import 'package:fetchnet/features/settings/themes_screen.dart';
import 'package:fetchnet/core/app_services.dart';
import 'package:fetchnet/core/occasions/occasion_wishes.dart';
import 'package:fetchnet/core/occasions/occasions.dart';
import 'package:fetchnet/core/occasions/panchang.dart';
import 'package:fetchnet/core/theme.dart';
import 'package:fetchnet/services/occasion_service.dart';
import 'package:fetchnet/widgets/brand.dart';
import 'package:fetchnet/widgets/scenes/occasion_greeting.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

DateTime d(int y, int m, int day) => DateTime.utc(y, m, day);

void main() {
  group('Panchang', () {
    // Kolkata dates from the panjika (Shashthi, Bijoya Dashami, Mahalaya,
    // Kali Puja, Diwali), years whose festivals are known. null: not
    // checked (sources disagree).
    final known = <int, (DateTime, DateTime?, DateTime, DateTime, DateTime)>{
      2019: (d(2019, 10, 4), d(2019, 10, 8), d(2019, 9, 28), d(2019, 10, 27), d(2019, 10, 27)),
      2020: (d(2020, 10, 22), d(2020, 10, 26), d(2020, 9, 17), d(2020, 11, 14), d(2020, 11, 14)),
      2021: (d(2021, 10, 11), d(2021, 10, 15), d(2021, 10, 6), d(2021, 11, 4), d(2021, 11, 4)),
      2022: (d(2022, 10, 1), d(2022, 10, 5), d(2022, 9, 25), d(2022, 10, 24), d(2022, 10, 24)),
      2023: (d(2023, 10, 20), d(2023, 10, 24), d(2023, 10, 14), d(2023, 11, 12), d(2023, 11, 12)),
      2024: (d(2024, 10, 9), null, d(2024, 10, 2), d(2024, 10, 31), d(2024, 10, 31)),
      2025: (d(2025, 9, 28), d(2025, 10, 2), d(2025, 9, 21), d(2025, 10, 20), d(2025, 10, 20)),
    };
    for (final MapEntry(key: year, value: (shashthi, dashami, mahalaya, kali, diwali)) in known.entries) {
      test('$year matches the panjika', () {
        final a = Panchang.ashwin(year);
        expect(a.shashthi, shashthi);
        if (dashami != null) expect(a.dashami, dashami);
        expect(a.mahalaya, mahalaya);
        expect(a.kaliPuja, kali);
        expect(a.diwali, diwali);
      });
    }

    test('2027: Kali Puja the night before Diwali', () {
      final a = Panchang.ashwin(2027);
      expect(a.kaliPuja, d(2027, 10, 28));
      expect(a.diwali, d(2027, 10, 29));
      expect(a.shashthi, d(2027, 10, 5));
    });

    test('a leap Ashwin puts Mahalaya a month before the Puja (2020, 2039)', () {
      for (final year in [2020, 2039]) {
        final a = Panchang.ashwin(year);
        expect(a.deviPaksha!.difference(a.mahalaya!).inDays, greaterThan(25), reason: '$year');
      }
    });

    test('every year to 2080 gives dates that pass the sanity checks', () {
      final calendar = OccasionCalendar();
      for (var year = 2019; year <= 2080; year++) {
        expect(calendar.ashwinOf(year), isNotNull, reason: '$year');
      }
    });
  });

  group('OccasionCalendar', () {
    final calendar = OccasionCalendar();

    test('fixed days, with the year and the count worked out', () {
      expect(calendar.on(DateTime(2026, 12, 31))!.subtitle, 'Counting down to 2027');
      expect(calendar.on(DateTime(2027, 1, 1))!.title, 'Happy New Year 2027');
      expect(calendar.on(DateTime(2031, 1, 1))!.title, 'Happy New Year 2031');
      expect(calendar.on(DateTime(2026, 1, 26))!.subtitle, "India's 77th Republic Day");
      expect(calendar.on(DateTime(2026, 8, 15))!.subtitle, "India's 80th Independence Day");
      expect(calendar.on(DateTime(2026, 11, 14))!.subtitle, contains('137th birth anniversary'));
      expect(calendar.on(DateTime(2026, 11, 19))!.occasion, Occasion.mensDay);
      expect(calendar.on(DateTime(2027, 3, 8))!.occasion, Occasion.womensDay);
      expect(calendar.on(DateTime(2026, 12, 24))!.title, 'Christmas Eve');
      expect(calendar.on(DateTime(2026, 12, 25))!.title, 'Merry Christmas');
      expect(calendar.on(DateTime(2026, 6, 10)), isNull);
    });

    test('the holidays (26–30 Dec), then the Eve counting down, then New Year', () {
      for (var d = 26; d <= 30; d++) {
        final day = calendar.on(DateTime(2026, 12, d))!;
        expect(day.occasion, Occasion.holidays);
        expect(day.look, OccasionLook.holidays);
        expect(day.title, 'Happy Holidays');
        expect(day.subtitle, contains('2027 in ${32 - d} days'));
      }
      final eve = calendar.on(DateTime(2026, 12, 31))!;
      expect(eve.look, OccasionLook.newYearEve);
      expect(eve.occasion, Occasion.newYear);
      expect(calendar.on(DateTime(2027, 1, 1))!.look, OccasionLook.newYear);
      // The Eve and the day share their colours: at midnight only the
      // scene changes, its fireworks fading in.
      expect(OccasionLook.newYearEve.spec, same(OccasionLook.newYear.spec));
      expect(OccasionLook.newYearEve.scene, isNot(OccasionLook.newYear.scene));
    });

    test("each day of Valentine's Week has its own look", () {
      final looks = [for (var day = 7; day <= 14; day++) calendar.on(DateTime(2027, 2, day))!.look];
      expect(looks.toSet(), hasLength(8));
      expect(calendar.on(DateTime(2027, 2, 7))!.title, 'Happy Rose Day');
      expect(calendar.on(DateTime(2027, 2, 14))!.title, "Happy Valentine's Day");
      expect(calendar.on(DateTime(2027, 2, 6)), isNull);
      expect(calendar.on(DateTime(2027, 2, 15)), isNull);
    });

    test('Durga Puja 2025: Mahalaya to Bijoya Dashami', () {
      expect(calendar.on(DateTime(2025, 9, 20)), isNull);
      expect(calendar.on(DateTime(2025, 9, 21))!.title, 'Shubho Mahalaya');
      expect(calendar.on(DateTime(2025, 9, 25))!.subtitle, 'Maha Shashthi in 3 days');
      expect(calendar.on(DateTime(2025, 9, 27))!.subtitle, 'Maha Shashthi is tomorrow');
      expect(calendar.on(DateTime(2025, 9, 28))!.title, 'Shubho Maha Shashthi');
      expect(calendar.on(DateTime(2025, 9, 30))!.title, 'Shubho Maha Ashtami');
      expect(calendar.on(DateTime(2025, 10, 2))!.title, 'Shubho Bijoya');
      expect(calendar.on(DateTime(2025, 10, 2))!.look, OccasionLook.bijoya);
      expect(calendar.on(DateTime(2025, 10, 3)), isNull);
    });

    test('Kali Puja and Diwali 2027: the eve, then each day', () {
      expect(calendar.on(DateTime(2027, 10, 26)), isNull);
      expect(calendar.on(DateTime(2027, 10, 27))!.look, OccasionLook.lamps);
      expect(calendar.on(DateTime(2027, 10, 28))!.title, 'Shubho Kali Puja');
      expect(calendar.on(DateTime(2027, 10, 29))!.title, 'Happy Diwali');
      expect(calendar.on(DateTime(2027, 10, 30)), isNull);
    });

    test("a festival wins over a fixed day (Diwali on Children's Day 2031)", () {
      expect(calendar.on(DateTime(2031, 11, 14))!.occasion, Occasion.diwali);
    });

    test('the debug preview tour has one day of every look', () {
      final days = OccasionService.previewDays(calendar);
      expect(days.map((d) => d.look).toSet(), OccasionLook.values.toSet());
      expect(days, hasLength(OccasionLook.values.length));
    });

    test('ordinals', () {
      expect([1, 2, 3, 4, 11, 12, 13, 21, 22, 23, 77, 101, 111, 112].map(OccasionCalendar.ordinal), [
        '1st',
        '2nd',
        '3rd',
        '4th',
        '11th',
        '12th',
        '13th',
        '21st',
        '22nd',
        '23rd',
        '77th',
        '101st',
        '111th',
        '112th',
      ]);
    });
  });

  group('Occasion greetings', () {
    final calendar = OccasionCalendar();

    test('every occasion day of the year gets one wish, its words its own', () {
      for (var year = 2025; year <= 2080; year++) {
        final wishes = OccasionWishes.upcoming(calendar, DateTime(year), days: DateTime(year, 12, 31).difference(DateTime(year)).inDays + 1);
        final days = [
          for (var day = DateTime.utc(year); day.year == year; day = day.add(const Duration(days: 1)))
            if (calendar.on(day) != null) day,
        ];
        expect(wishes.map((w) => w.date), days, reason: '$year: one wish for each occasion day');
        final bodies = wishes.map((w) => w.body).toList();
        expect(bodies.toSet(), hasLength(bodies.length), reason: '$year: no two days say the same');
        for (final w in wishes) {
          expect(w.body, contains('FetchNet'), reason: '$w says FetchNet is celebrating');
          expect(w.title, isNotEmpty);
        }
      }
    });

    test('a tithi on two days gets a second wish of its own (Shashthi, 2026)', () {
      final first = OccasionWishes.upcoming(calendar, DateTime(2026, 10, 16), days: 2);
      expect(first.map((w) => w.title), ['🌺 Shubho Maha Shashthi', '🌺 Shubho Maha Shashthi']);
      expect(first[0].body, isNot(first[1].body));
      expect(first[1].body, startsWith('Shashthi carries on today'));
    });

    test('New Year comes as the year turns; the rest in the morning', () {
      final turn = OccasionWishes.upcoming(calendar, DateTime(2026, 12, 31), days: 2);
      expect(turn.map((w) => (w.dayKey, w.hour)), [('2026-12-31', 9), ('2027-01-01', 0)]);
      expect(turn[1].toMap(), {
        'date': '2027-01-01',
        'title': '🎉 Happy New Year 2027!',
        'body': turn[1].body,
        'hour': 0,
        'minute': 0,
      });
    });
  });

  group('OccasionOverrides', () {
    test("the website's dates win over the calculation", () {
      final overrides = OccasionOverrides.parse('''
        {"schema": 1, "ashwin": {"2027": {
          "mahalaya": "2027-09-29", "deviPaksha": "2027-09-30",
          "puja": {"2027-10-05": [6], "2027-10-06": [7], "2027-10-07": [8], "2027-10-08": [9], "2027-10-09": [10]},
          "kaliPuja": "2027-10-29", "diwali": "2027-10-29"}}}
      ''');
      final calendar = OccasionCalendar(overrides: overrides);
      expect(calendar.on(DateTime(2027, 9, 29))!.title, 'Shubho Mahalaya');
      expect(calendar.on(DateTime(2027, 10, 9))!.title, 'Shubho Bijoya');
      expect(calendar.on(DateTime(2027, 10, 10)), isNull);
      expect(calendar.on(DateTime(2027, 10, 28))!.look, OccasionLook.lamps);
      expect(calendar.on(DateTime(2027, 10, 29))!.subtitle, contains('Kali Puja'));
    });

    test('a day can be switched off, and an occasion held back', () {
      final calendar = OccasionCalendar(
        overrides: OccasionOverrides.parse('{"schema": 1, "off": ["2026-12-25"], "disabled": ["newYear"]}'),
      );
      expect(calendar.on(DateTime(2026, 12, 25)), isNull);
      expect(calendar.on(DateTime(2026, 12, 24)), isNotNull);
      expect(calendar.on(DateTime(2027, 1, 1)), isNull);
    });

    test('anything malformed is never half-used', () {
      expect(OccasionOverrides.tryParse('not json'), isNull);
      expect(OccasionOverrides.tryParse('{"schema": 2, "off": ["2026-12-25"]}'), isNull);
      expect(OccasionOverrides.tryParse('{"schema": 1}')!.isEmpty, isTrue);
      // A year with a date from another year, or a bad tithi, is dropped.
      final bad = OccasionOverrides.parse('''
        {"schema": 1, "ashwin": {
          "2027": {"mahalaya": "2028-09-29", "deviPaksha": "2027-09-30", "puja": {"2027-10-05": [6]}, "kaliPuja": "2027-10-29", "diwali": "2027-10-29"},
          "2028": {"mahalaya": "2028-09-18", "deviPaksha": "2028-09-19", "puja": {"2028-09-24": [3]}, "kaliPuja": "2028-10-17", "diwali": "2028-10-17"}},
          "off": ["2027-02-30", "soon"]}
      ''');
      expect(bad.ashwin, isEmpty);
      expect(bad.off, isEmpty);
    });

    test('dates that make no sense fall back to no theme, not a wrong one', () {
      final calendar = OccasionCalendar(
        overrides: OccasionOverrides.parse('''
          {"schema": 1, "ashwin": {"2027": {
            "mahalaya": "2027-01-01", "deviPaksha": "2027-01-02", "puja": {"2027-01-05": [6], "2027-01-09": [10]},
            "kaliPuja": "2027-10-29", "diwali": "2027-10-29"}}}
        '''),
      );
      expect(calendar.ashwinOf(2027), isNull);
      expect(calendar.on(DateTime(2027, 1, 5)), isNull);
    });
  });

  group('Looks', () {
    test('every gradient colour keeps white text readable (3:1)', () {
      double contrast(Color a, Color b) {
        final la = a.computeLuminance(), lb = b.computeLuminance();
        return (([la, lb]..sort()).last + 0.05) / (([la, lb]..sort()).first + 0.05);
      }

      final looks = <Look>[...OccasionLook.values, for (final t in UserTheme.values) ?t.look];
      expect(looks, hasLength(OccasionLook.values.length + UserTheme.values.length - 1));
      for (final look in looks) {
        for (final c in [look.spec.base, look.spec.bright, look.spec.mid, look.spec.hot]) {
          expect(contrast(c, Colors.white), greaterThanOrEqualTo(3), reason: '${look.scene} $c');
        }
      }
    });

    test('docs/THEMES.md lists every occasion and every theme', () {
      final doc = File('docs/THEMES.md').readAsStringSync();
      for (final name in [
        ...Occasion.values.map((o) => o.name),
        ...OccasionLook.values.map((l) => l.name),
        ...UserTheme.values.map((t) => t.name),
      ]) {
        expect(doc, contains('`$name`'), reason: 'docs/THEMES.md needs a row for `$name`');
      }
    });

    test('each user theme has its own scene, and occasion scenes stay apart', () {
      final scenes = [for (final t in UserTheme.values) ?t.look?.scene];
      expect(scenes.toSet(), hasLength(UserTheme.values.length - 1));
      expect(scenes, everyElement(isA<ThemeScene>()));
      expect(OccasionLook.values.map((l) => l.scene), everyElement(isA<OccasionScene>()));
      expect(UserTheme.fetchnet.look, isNull);
      expect(UserTheme.fromName('nope'), UserTheme.fetchnet);
    });

    test('an ordinary day is exactly FetchNet violet', () {
      final brand = AppTheme.light().extension<BrandPalette>()!;
      expect(brand.gradient, AppColors.brandGradient);
      expect(brand.scene, isNull);
      expect(AppTheme.light().colorScheme.surface, const Color(0xFFFCFAFF));
    });

    test("an occasion recolours the scheme and the surfaces", () {
      final theme = AppTheme.dark(OccasionLook.christmas);
      expect(theme.extension<BrandPalette>()!.scene, OccasionScene.snow);
      expect(theme.colorScheme.primary, OccasionLook.christmas.spec.primaryDark);
      expect(theme.colorScheme.surface, isNot(const Color(0xFF120B1F)));
      // The surfaces keep violet's lightness, so text reads as well.
      expect(
        HSLColor.fromColor(theme.colorScheme.surface).lightness,
        closeTo(HSLColor.fromColor(const Color(0xFF120B1F)).lightness, 0.01),
      );
    });
  });

  group('Scenes', () {
    late AppServices services;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      services = AppServices.create(await AppPrefs.load());
    });

    Future<void> paintScene(WidgetTester tester, Look look, Brightness brightness) async {
      tester.view.physicalSize = const Size(400, 860);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        AppScope(
          services: services,
          child: MaterialApp(
            theme: brightness == Brightness.light ? AppTheme.light(look) : AppTheme.dark(look),
            home: const Scaffold(
              body: AuroraBackground(child: Center(child: Text('page'))),
            ),
          ),
        ),
      );
      // Several seconds of the loop: rockets burst, lightning strikes,
      // the avalanche slides, things fall.
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 700));
      }
      expect(tester.takeException(), isNull);
      expect(find.text('page'), findsOneWidget);
    }

    // Occasion themes are dark only.
    for (final look in OccasionLook.values) {
      testWidgets(
        'occasion ${look.name} paints its wallpaper and overlay',
        (tester) => paintScene(tester, look, Brightness.dark),
      );
    }

    // User themes are worn in both.
    for (final theme in UserTheme.values.where((t) => t.look != null)) {
      for (final brightness in Brightness.values) {
        testWidgets(
          'theme ${theme.name} (${brightness.name}) paints its wallpaper and overlay',
          (tester) => paintScene(tester, theme.look!, brightness),
        );
      }
    }

    testWidgets('the greeting shows the occasion, and nothing on an ordinary day', (tester) async {
      await tester.pumpWidget(
        AppScope(
          services: services,
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const Scaffold(body: OccasionGreeting()),
          ),
        ),
      );
      expect(find.byType(Text), findsNothing);
      services.occasion.value = OccasionCalendar().on(DateTime(2027, 1, 1));
      await tester.pumpAndSettle();
      expect(find.text('Happy New Year 2027'), findsOneWidget);
      expect(find.text('Wishing you a wonderful 2027'), findsOneWidget);
    });

    testWidgets("New Year's Eve shows its countdown line", (tester) async {
      await tester.pumpWidget(
        AppScope(
          services: services,
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const Scaffold(body: OccasionGreeting()),
          ),
        ),
      );
      // An Eve years away: more than a day to midnight, so the plain line
      // (the ticking clock starts within the last day).
      services.occasion.value = OccasionCalendar().on(DateTime(2030, 12, 31));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text("New Year's Eve"), findsOneWidget);
      expect(find.text('Counting down to 2031'), findsOneWidget);
    });
  });

  group('Which theme is worn', () {
    late AppServices services;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      services = AppServices.create(await AppPrefs.load());
    });

    test("the user's theme, in the user's light or dark", () async {
      expect(services.activeLook, isNull);
      await services.setThemeMode(ThemeMode.light);
      await services.setUserTheme(UserTheme.rainy);
      expect(services.activeLook!.scene, ThemeScene.rainy);
      expect(services.activeThemeMode, ThemeMode.light);
    });

    test("an occasion wins, in dark, and leaves the user's choices as they were", () async {
      await services.setThemeMode(ThemeMode.light);
      await services.setUserTheme(UserTheme.forest);
      services.occasion.value = OccasionCalendar().on(DateTime(2026, 12, 25));
      expect(services.activeLook, OccasionLook.christmas);
      expect(services.activeThemeMode, ThemeMode.dark);
      expect(services.themeMode.value, ThemeMode.light);
      expect(services.userTheme.value, UserTheme.forest);
      // Christmas is over: back exactly to what it was.
      services.occasion.value = null;
      expect(services.activeLook!.scene, ThemeScene.forest);
      expect(services.activeThemeMode, ThemeMode.light);
    });

    test('the chosen theme is saved', () async {
      await services.setUserTheme(UserTheme.galaxy);
      final reloaded = AppServices.create(await AppPrefs.load());
      expect(reloaded.userTheme.value, UserTheme.galaxy);
    });

    test('an occasion knows its last day', () {
      services.occasion.value = OccasionCalendar().on(DateTime(2026, 12, 24));
      expect(services.occasion.endsOn, DateTime.utc(2026, 12, 25));
      services.occasion.value = OccasionCalendar().on(DateTime(2025, 9, 28));
      expect(services.occasion.endsOn, DateTime.utc(2025, 10, 2));
    });

    Future<void> pumpThemes(WidgetTester tester) async {
      tester.view.physicalSize = const Size(420, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        AppScope(
          services: services,
          child: MaterialApp(theme: AppTheme.light(), home: const ThemesScreen()),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));
    }

    testWidgets('Themes lists every theme and picks one', (tester) async {
      await pumpThemes(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('FetchNet'), findsWidgets);
      await tester.tap(find.text('Summer'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(services.userTheme.value, UserTheme.summer);
      // Every theme is there, further down.
      final grid = find.byType(Scrollable).first;
      for (final t in UserTheme.values) {
        final card = find.byWidgetPredicate((w) => w is ThemeCard && w.theme == t);
        await tester.scrollUntilVisible(card, 150, scrollable: grid);
        expect(card, findsOneWidget, reason: t.name);
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets("during an occasion the themes can't be picked", (tester) async {
      services.occasion.value = OccasionCalendar().on(DateTime(2026, 12, 24));
      await pumpThemes(tester);
      expect(find.textContaining("It's Christmas"), findsOneWidget);
      expect(find.textContaining('come back on 26 Dec'), findsOneWidget);
      await tester.tap(find.text('Summer'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(services.userTheme.value, UserTheme.fetchnet);
    });
  });
}
