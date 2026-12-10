import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/occasions/occasions.dart';
import 'update_service.dart';

/// Today's occasion, kept current: it changes at local midnight (and when
/// the app comes back after a while), and the website's corrections are
/// applied as soon as they arrive. Never blocks start-up: the last
/// corrections are cached, so the first frame already has the right look.
class OccasionService extends ValueNotifier<OccasionDay?> {
  OccasionService(this._prefs, {DateTime Function()? clock}) : _clock = clock ?? _defaultClock, super(null) {
    _calendar = OccasionCalendar(overrides: OccasionOverrides.parse(_prefs.getString(_kCache) ?? ''));
    value = _calendar.on(_clock());
  }

  static const _kCache = 'occasions.overrides';
  static const _kFetchedAt = 'occasions.fetched_at';

  /// The website's corrections (see [OccasionOverrides]).
  static const url = '${UpdateService.site}/occasions.json';

  /// `flutter run --dart-define=FETCHNET_DATE=2026-12-25` shows that day's
  /// look (debug builds only), to preview any occasion.
  static const _previewDate = String.fromEnvironment('FETCHNET_DATE');

  static DateTime _defaultClock() {
    if (kDebugMode && _previewDate.isNotEmpty) {
      final preview = DateTime.tryParse(_previewDate);
      if (preview != null) return preview;
    }
    // Widget tests see an ordinary day, whatever day they run on (a test
    // that wants an occasion passes its own clock).
    if (!kIsWeb && Platform.environment['FLUTTER_TEST'] == 'true') return DateTime(2026, 6, 10);
    return now();
  }

  /// `flutter run --dart-define=FETCHNET_DEMO=newyear` plays the year's end
  /// on a debug clock: Christmas Eve and Day, the holidays, then New Year's
  /// Eve at 23:59:30, counting down to a real midnight (debug builds only).
  static const _demo = String.fromEnvironment('FETCHNET_DEMO');

  /// How far the demo has moved the clock.
  static Duration _demoOffset = Duration.zero;

  /// The time the occasions go by: the real time (or the demo's, in debug).
  static DateTime now() => DateTime.now().add(_demoOffset);

  /// `flutter run --dart-define=FETCHNET_TOUR=10` shows one day of every
  /// look in turn, 10 seconds each (debug builds only).
  static const _tourSeconds = int.fromEnvironment('FETCHNET_TOUR');

  final SharedPreferences _prefs;
  final DateTime Function() _clock;
  late OccasionCalendar _calendar;
  Timer? _midnight;
  Timer? _tour;
  AppLifecycleListener? _lifecycle;
  bool _started = false;

  /// Where the debug preview is in [previewDays]; -1: showing today.
  int _preview = -1;

  /// Called once started and whenever the website's corrections change the
  /// dates: the occasion notifications are planned again from [calendar].
  VoidCallback? onCalendarChanged;

  /// The calendar in use (with the website's corrections).
  OccasionCalendar get calendar => _calendar;

  /// Today, as the occasions see it (a debug preview date, if one is set).
  DateTime get today => _clock();

  /// Debug builds run with `FETCHNET_DATE` or `FETCHNET_TOUR`: the dates
  /// shown aren't the real ones, so nothing real is planned from them.
  static bool get previewing => kDebugMode && (_previewDate.isNotEmpty || _tourSeconds > 0 || _demo.isNotEmpty);

  /// Starts the midnight timer and fetches the corrections (once a day).
  void start() {
    if (_started) return;
    _started = true;
    _scheduleMidnight();
    _lifecycle = AppLifecycleListener(onResume: refresh);
    onCalendarChanged?.call();
    unawaited(_fetch());
    if (kDebugMode) {
      // Ctrl+Alt+→ / ← step through the looks, Ctrl+Alt+0 goes back to today.
      HardwareKeyboard.instance.addHandler(_onKey);
      if (_tourSeconds > 0) {
        previewStep(1);
        _tour = Timer.periodic(Duration(seconds: _tourSeconds), (_) => previewStep(1));
      }
      if (_demo == 'newyear') unawaited(_newYearDemo());
    }
  }

  /// The last day of the occasion on now ([value]), or `null` if none.
  /// The user's own theme comes back the day after.
  DateTime? get endsOn {
    final today = value;
    if (today == null) return null;
    var last = today.date;
    for (var i = 1; i <= 40; i++) {
      final next = DateTime.utc(today.date.year, today.date.month, today.date.day + i);
      if (_calendar.on(next)?.occasion != today.occasion) break;
      last = next;
    }
    return last;
  }

  /// Looks at the date again (a phone that slept through midnight).
  void refresh() {
    if (_preview < 0) value = _calendar.on(_clock());
    _scheduleMidnight();
  }

  // ───── Debug preview ─────

  /// One day of each look, in calendar order: the first of each in [year].
  static List<OccasionDay> previewDays(OccasionCalendar calendar, {int year = 2027}) {
    final seen = <OccasionLook>{};
    return [
      for (var day = DateTime.utc(year); day.year == year; day = day.add(const Duration(days: 1)))
        if (calendar.on(day) case final occasion? when seen.add(occasion.look)) occasion,
    ];
  }

  List<OccasionDay>? _previewDays;

  /// Debug builds: shows the next (or previous) look of [previewDays].
  void previewStep(int delta) {
    if (!kDebugMode) return;
    final days = _previewDays ??= previewDays(_calendar);
    _preview = ((_preview < 0 && delta < 0 ? 0 : _preview) + delta) % days.length;
    value = days[_preview];
    debugPrint('Occasion preview ${_preview + 1}/${days.length}: ${value!.look.name} · ${value!.title} · ${value!.subtitle}');
  }

  /// Debug builds: the year's end on a moving clock (see [_demo]). Each
  /// step sets the clock and looks at the date again; the last leaves it at
  /// 23:59:30 on New Year's Eve, so midnight (and the New Year) comes by
  /// itself, the way it will for real.
  Future<void> _newYearDemo() async {
    final y = DateTime.now().year;
    final steps = [
      (DateTime(y, 12, 24, 10), 12),
      (DateTime(y, 12, 25, 10), 12),
      for (var d = 26; d <= 30; d++) (DateTime(y, 12, d, 10), d == 26 ? 10 : 5),
      (DateTime(y, 12, 31, 23, 59, 30), 0),
    ];
    for (final (at, seconds) in steps) {
      _demoOffset = at.difference(DateTime.now());
      refresh();
      debugPrint('Occasion demo: ${at.toString().substring(0, 19)} · ${value?.title} · ${value?.subtitle}');
      if (seconds > 0) await Future<void>.delayed(Duration(seconds: seconds));
    }
  }

  /// Debug builds: back to today's occasion.
  void previewStop() {
    _tour?.cancel();
    _preview = -1;
    refresh();
    debugPrint('Occasion preview off: ${value?.title ?? 'an ordinary day'}');
  }

  bool _onKey(KeyEvent event) {
    if (event is! KeyDownEvent) return false;
    final keys = HardwareKeyboard.instance;
    if (!keys.isControlPressed || !keys.isAltPressed) return false;
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowRight:
        _tour?.cancel();
        previewStep(1);
      case LogicalKeyboardKey.arrowLeft:
        _tour?.cancel();
        previewStep(-1);
      case LogicalKeyboardKey.digit0:
        previewStop();
      default:
        return false;
    }
    return true;
  }

  void _scheduleMidnight() {
    _midnight?.cancel();
    final now = _clock();
    final next = DateTime(now.year, now.month, now.day + 1);
    // A second past midnight, so the new day is surely the new day.
    _midnight = Timer(next.difference(now) + const Duration(seconds: 1), refresh);
  }

  Future<void> _fetch() async {
    final last = _prefs.getInt(_kFetchedAt);
    if (last != null && DateTime.now().millisecondsSinceEpoch - last < const Duration(hours: 20).inMilliseconds) return;
    final http = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final req = await http.getUrl(Uri.parse('$url?t=${DateTime.now().millisecondsSinceEpoch}'));
      req.headers
        ..set(HttpHeaders.acceptHeader, 'application/json')
        ..set(HttpHeaders.cacheControlHeader, 'no-cache');
      final res = await req.close().timeout(const Duration(seconds: 15));
      final body = await res.transform(utf8.decoder).join().timeout(const Duration(seconds: 15));
      await _prefs.setInt(_kFetchedAt, DateTime.now().millisecondsSinceEpoch);
      // No file on the website (404) means no corrections.
      if (res.statusCode == 404) {
        await _apply('');
      } else if (res.statusCode == 200) {
        await _apply(body);
      }
    } catch (_) {
      // Offline: the cached corrections stay.
    } finally {
      http.close(force: true);
    }
  }

  Future<void> _apply(String body) async {
    // A file that's there but can't be read keeps the last good one.
    final overrides = body.isEmpty ? OccasionOverrides.none : OccasionOverrides.tryParse(body);
    if (overrides == null) return;
    await _prefs.setString(_kCache, body);
    _calendar = OccasionCalendar(overrides: overrides);
    refresh();
    onCalendarChanged?.call();
  }

  @override
  void dispose() {
    _midnight?.cancel();
    _tour?.cancel();
    if (kDebugMode && _started) HardwareKeyboard.instance.removeHandler(_onKey);
    _lifecycle?.dispose();
    super.dispose();
  }
}
