import 'dart:async';

import 'package:flutter/material.dart';

import '../engine/engine.dart';
import '../engine/gallery_engine.dart';
import '../services/cover_art.dart';
import '../services/gallery_service.dart';
import '../services/download_manager.dart';
import '../services/browser_settings.dart';
import '../services/browser_store.dart';
import '../services/extra_settings.dart';
import '../services/fetch_service.dart';
import '../services/history_store.dart';
import '../services/creator_settings.dart';
import '../services/lyrics_service.dart';
import '../services/occasion_service.dart';
import 'occasions/occasion_wishes.dart';
import '../services/sites_service.dart';
import '../services/storage_service.dart';
import '../services/app_updater.dart';
import '../services/update_service.dart';
import '../services/web_session.dart';
import '../services/youtube_client.dart';
import '../services/youtube_service.dart';
import '../services/youtube_streams.dart';
import 'app_prefs.dart';
import 'user_themes/user_theme.dart';
import 'platform/device_environment.dart';
import 'platform/native_bridge.dart';
import '../ui_kit/glass_kit.dart';
import '../ui_kit/glass_tuning.dart';

/// Everything the UI needs, created once in `main`.
class AppServices {
  AppServices._({
    required this.prefs,
    required this.engine,
    required this.storage,
    required this.history,
    required this.downloads,
    required this.fetcher,
    required this.youtube,
    required this.sites,
    required this.youtubeStreams,
    required this.gallery,
    required this.extras,
    required this.creator,
    required this.browser,
    required this.cookieArgs,
  })  : themeMode = ValueNotifier(prefs.themeMode),
        userTheme = ValueNotifier(prefs.userTheme),
        showAnimations = ValueNotifier(prefs.showAnimations),
        occasionGreetings = ValueNotifier(prefs.occasionGreetings),
        liquidGlass = ValueNotifier(prefs.liquidGlass),
        glassTuning = ValueNotifier(prefs.glassTuning);

  /// [youtubeClient] lets tests feed YouTube data without the network.
  factory AppServices.create(AppPrefs prefs, {YouTubeClient? youtubeClient}) {
    final engine = YtDlpEngine.create(prefs);
    final storage = StorageService(prefs.store);
    final history = HistoryStore(prefs);
    final youtube = YouTubeService(prefs, youtubeClient ?? YouTubeClient());

    // The browser's cookies for a link, offered to yt-dlp and gallery-dl when
    // an anonymous lookup or download is refused. YouTube (and YouTube Music)
    // only when the user signed in with Google.
    Future<List<String>> cookieArgs(String url) async {
      if (!WebSession.isSupported) return const [];
      if (isYouTubeLink(url) && !youtube.signedIn) return const [];
      return WebSession.cookieArgs(url, await storage.workDir('cookies'));
    }

    final galleryEngine = GalleryDlEngine.create(prefs, engine);
    final extras = ExtraSettings(prefs.store);

    return AppServices._(
      prefs: prefs,
      engine: engine,
      storage: storage,
      history: history,
      extras: extras,
      creator: CreatorSettings(prefs.store),
      browser: BrowserSettings(prefs.store),
      cookieArgs: cookieArgs,
      gallery: GalleryService(galleryEngine, prefs, cookieArgs: cookieArgs),
      downloads: DownloadManager(
        gallery: galleryEngine,
        engine: engine,
        storage: storage,
        history: history,
        settings: extras,
        queueStore: QueueStore(load: () => prefs.downloadQueue, save: prefs.setDownloadQueue),
        // Only phones and tablets know mobile data from Wi-Fi.
        onWifi: DeviceEnvironment.isAndroid ? NativeBridge.isOnWifi : null,
        lyricsService: LyricsService(),
        // YouTube Settings → cover art for audio downloads.
        extraArgs: (info, option) => coverArtArgs(
          info,
          option,
          ffmpeg: engine.status.value.ffmpegAvailable,
          music: youtube.musicCoverArt,
          video: youtube.videoCoverArt,
        ),
        cookieArgs: cookieArgs,
      ),
      fetcher: FetchService(engine, cookieArgs: cookieArgs),
      youtube: youtube,
      sites: SitesService(prefs, engine),
      // Its own fetcher, so playback never cancels a fetch on the Home tab.
      youtubeStreams: YtStreamResolver(() => FetchService(engine, cookieArgs: cookieArgs), engine),
    );
  }

  final AppPrefs prefs;
  final YtDlpEngine engine;
  final StorageService storage;
  final HistoryStore history;
  final DownloadManager downloads;
  final FetchService fetcher;
  final YouTubeService youtube;
  final SitesService sites;

  /// Playable YouTube streams from yt-dlp (watch page, downloads).
  final YtStreamResolver youtubeStreams;

  /// gallery-dl: posts, galleries and images.
  final GalleryService gallery;

  /// Settings → Extra Settings.
  final ExtraSettings extras;

  /// Settings → Creator Settings: clips, Shorts / Reels and snapshots.
  final CreatorSettings creator;

  /// Settings → Browser: search engine, home page, ad blocking, tabs.
  final BrowserSettings browser;

  /// Browser Mode's bookmarks, history and open tabs (read when it opens).
  final BrowserStore browserData = BrowserStore();

  /// The browser's cookies for a link (see [FetchService.cookieArgs]).
  final CookieArgsProvider cookieArgs;

  /// A lookup of its own (a popup's), so cancelling it never stops the
  /// Home tab's lookup and the other way round.
  FetchService newFetcher() => FetchService(engine, cookieArgs: cookieArgs);
  final UpdateService updates = UpdateService();

  /// Downloads and installs FetchNet updates in the app.
  late final AppUpdater updater = AppUpdater(updates);

  /// Today's occasion (Christmas, Durga Puja…): its colours, live wallpaper
  /// and greeting. Not a setting: it comes and goes with its days.
  late final OccasionService occasion = OccasionService(prefs.store)..onCalendarChanged = _planOccasionGreetings;

  /// Settings → Occasion greetings (Android): a notification on each
  /// occasion day.
  final ValueNotifier<bool> occasionGreetings;

  Future<void> setOccasionGreetings(bool value) async {
    occasionGreetings.value = value;
    await prefs.setOccasionGreetings(value);
    if (value) await NativeBridge.requestPermission('notifications');
    _planOccasionGreetings();
  }

  /// Hands Android the year's occasion wishes, which it shows on their
  /// days even when FetchNet isn't open (or none, when they're off).
  void _planOccasionGreetings() {
    if (!NativeBridge.isAndroid) return;
    if (OccasionService.previewing) {
      // Debug date preview: show that day's wish now instead, and leave
      // the real plan as it is.
      final day = occasion.calendar.on(occasion.today);
      if (day != null && occasionGreetings.value) {
        unawaited(NativeBridge.showOccasionWish(OccasionWishes.of(day).toMap()));
      }
      return;
    }
    final wishes = occasionGreetings.value ? OccasionWishes.upcoming(occasion.calendar, occasion.today) : const <OccasionWish>[];
    unawaited(NativeBridge.planOccasionWishes([for (final w in wishes) w.toMap()]));
  }

  /// Settings → Themes: the theme the user chose (FetchNet violet by
  /// default). Worn whenever no occasion is on.
  final ValueNotifier<UserTheme> userTheme;

  /// The theme being worn, in priority order: today's occasion (dark only),
  /// else the user's theme; `null` is FetchNet violet.
  Look? get activeLook => occasion.value?.look ?? userTheme.value.look;

  /// Light, dark or system: an occasion's theme is always dark; otherwise
  /// the user's choice. Neither choice is changed by an occasion, so both
  /// come back exactly as they were when it ends.
  ThemeMode get activeThemeMode => occasion.value != null ? ThemeMode.dark : themeMode.value;
  final ValueNotifier<ThemeMode> themeMode;

  /// Settings → Show animations: the animated page icons play, or stay still.
  final ValueNotifier<bool> showAnimations;

  /// Settings → Liquid Glass (see [UiLook]).
  final ValueNotifier<bool> liquidGlass;

  /// Settings → Liquid Glass's opacity, reflection and refraction.
  final ValueNotifier<GlassTuning> glassTuning;

  /// Links shared into the app (Android share sheet). The home screen
  /// consumes them.
  final ValueNotifier<String?> incomingLink = ValueNotifier(null);

  /// Lets any screen switch the main tab (0 = Home, 1 = Downloads, ...).
  final ValueNotifier<int> tabRequest = ValueNotifier(0);

  /// The app's navigator, to close pushed screens when a notification or an
  /// app shortcut opens a tab.
  final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

  /// `open_downloads` / `open_history` / `open_settings` (notifications,
  /// Android app shortcuts).
  void _openTab(String? action) {
    final index = switch (action) {
      'open_downloads' => 1,
      'open_history' => 2,
      'open_settings' => 3,
      _ => null,
    };
    if (index == null) return;
    navigatorKey.currentState?.popUntil((r) => r.isFirst);
    tabRequest.value = index;
  }

  bool _started = false;

  /// Starts background work once the user is past onboarding.
  Future<void> start() async {
    if (_started) return;
    _started = true;
    unawaited(storage.ensureDownloadDir(requestPermission: true));
    unawaited(engine.initialize());
    // gallery-dl sets itself up in the background (after yt-dlp on Android,
    // whose Python it uses). yt-dlp works the same whether this succeeds.
    if (prefs.galleryEnabled) unawaited(gallery.engine.initialize());
    unawaited(youtube.refresh());
    unawaited(updates.check());
    // Downloads left in the queue last time carry on.
    unawaited(downloads.restore());

    final initial = await NativeBridge.consumeSharedText();
    if (initial != null) incomingLink.value = initial;
    NativeBridge.sharedTextStream().listen((text) {
      incomingLink.value = text;
      tabRequest.value = 0;
    });

    // Download notifications (Cancel, tap → Downloads) and app shortcuts.
    _openTab(await NativeBridge.consumeLaunchAction());
    NativeBridge.notificationActions().listen((event) {
      switch (event['action']) {
        case 'cancel':
          final id = event['id'];
          if (id != null) downloads.cancelById(id);
        case final String action:
          _openTab(action);
      }
    });
  }

  Future<void> setShowAnimations(bool value) async {
    showAnimations.value = value;
    await prefs.setShowAnimations(value);
  }

  /// Turns Liquid Glass on or off; its shaders are made ready first, so the
  /// first glass frame doesn't flash.
  Future<void> setLiquidGlass(bool value) async {
    if (value) await GlassKit.prepare();
    liquidGlass.value = value;
    await prefs.setLiquidGlass(value);
  }

  /// Changes how the glass looks; [save] once a slider is let go.
  Future<void> setGlassTuning(GlassTuning tuning, {bool save = true}) async {
    glassTuning.value = tuning;
    if (save) await prefs.setGlassTuning(tuning);
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    themeMode.value = mode;
    await prefs.setThemeMode(mode);
  }

  Future<void> setUserTheme(UserTheme theme) async {
    userTheme.value = theme;
    await prefs.setUserTheme(theme);
  }
}

class AppScope extends InheritedWidget {
  const AppScope({super.key, required this.services, required super.child});

  final AppServices services;

  static AppServices of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppScope>()!.services;

  @override
  bool updateShouldNotify(AppScope oldWidget) => services != oldWidget.services;
}
