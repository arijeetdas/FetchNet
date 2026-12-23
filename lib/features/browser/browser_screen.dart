import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_services.dart';
import '../../core/format.dart';
import '../../core/platform/native_bridge.dart';
import '../../models/media_info.dart';
import '../../services/browser_settings.dart';
import '../../services/storage_service.dart';
import '../../services/web_session.dart';
import '../../widgets/app_dialog.dart';
import '../../widgets/brand.dart';
import '../home/rename_dialog.dart';
import '../home/sites_panel.dart';
import '../settings/browser_settings_screen.dart';
import '../shell/home_shell.dart' show Breakpoints;
import '../youtube/youtube_screen.dart';
import 'ad_blocker.dart';
import 'browser_chrome.dart';
import 'browser_files.dart';
import 'browser_library_screen.dart';
import 'browser_tab.dart';
import 'media_sniffer.dart';
import 'page_hooks.dart';
import 'start_page.dart';
import 'tab_switcher.dart';
import '../../ui_kit/kit.dart';

part 'browser_downloads.dart';
part 'browser_sheets.dart';

/// What Browser Mode hands back to Home.
class BrowserGrab {
  const BrowserGrab({
    required this.pageUrl,
    required this.mediaUrl,
    required this.requestArgs,
    this.pageTitle,
    this.audio = false,
  });

  final String pageUrl;

  /// The URL to give yt-dlp: the page itself or a media stream found on it.
  final String mediaUrl;
  final String? pageTitle;

  /// Cookies / user agent / referer so yt-dlp sees what the browser sees.
  final List<String> requestArgs;

  /// The picked media was detected as audio-only.
  final bool audio;
}

/// FetchNet's browser: tabs, a start page with the search engine's logo,
/// ads blocked per site, and everything on a page (videos, audio,
/// pictures, links) a long-press or the media button away from FetchNet's
/// downloads. There's no private mode: visits go in the history.
class BrowserScreen extends StatefulWidget {
  const BrowserScreen({super.key, this.initialUrl, this.youtubeHandoff = true});

  /// Opens in a tab of its own (or the tab already showing it).
  final String? initialUrl;

  /// Opening a youtube.com page switches to FetchNet's YouTube view.
  /// Without it (the YouTube view's own "open the page") the browser shows
  /// just that page, and its tabs aren't kept.
  final bool youtubeHandoff;

  /// The in-app browser exists on Android, iOS, macOS, Windows and Linux (WPE WebKit).
  static bool get isSupported =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS || Platform.isMacOS || Platform.isWindows || Platform.isLinux);

  @override
  State<BrowserScreen> createState() => _BrowserHostState();
}

class _BrowserHostState extends State<BrowserScreen> {
  /// Whether a native web view is actually on stage (not on the start page,
  /// tab switcher, or replaced by its picture under a glass pop-up).
  final _nativeView = ValueNotifier(false);

  @override
  void dispose() {
    _nativeView.dispose();
    super.dispose();
  }

  // Web pages are native views on Android, iOS and macOS: glass in front of
  // them is frosted almost solid (see NativeBackdrop), menus, sheets and
  // dialogs opened from the browser included; except on Flutter-only views
  // (start page, tab switcher) or while a picture of the page stands in.
  @override
  Widget build(BuildContext context) {
    final view = _BrowserView(initialUrl: widget.initialUrl, youtubeHandoff: widget.youtubeHandoff, nativeView: _nativeView);
    if (!_BrowserScreenState._parks) return view;
    return ValueListenableBuilder<bool>(
      valueListenable: _nativeView,
      builder: (context, native, child) => NativeBackdrop(active: native, child: child!),
      child: view,
    );
  }
}

class _BrowserView extends StatefulWidget {
  const _BrowserView({required this.initialUrl, required this.youtubeHandoff, required this.nativeView});

  final String? initialUrl;
  final bool youtubeHandoff;

  /// See [_BrowserHostState._nativeView].
  final ValueNotifier<bool> nativeView;

  @override
  State<_BrowserView> createState() => _BrowserScreenState();
}

class _BrowserScreenState extends State<_BrowserView> {
  late final AppServices _services;
  BrowserSettings get _prefs => _services.browser;

  /// Each awake tab's web view, built once (rebuilding it on every
  /// progress tick would redo its settings for nothing).
  final Map<String, Widget> _views = {};

  final List<BrowserTab> _tabs = [];
  BrowserTab? _activeTab;
  BrowserTab get _tab => _activeTab!;
  int _nextId = 0;
  bool _ready = false;
  bool _showTabs = false;
  bool _grabbing = false;
  bool _handingOff = false;

  final _address = TextEditingController();
  final _addressFocus = FocusNode();

  /// What's typed in the address bar (suggestions follow it).
  String _typed = '';
  Timer? _scanTimer;

  /// Opened straight on a YouTube link: hand off without loading anything.
  late final bool _redirectOnly = widget.youtubeHandoff && isYouTubeUrl(widget.initialUrl);

  /// Tabs are kept between visits (not for the YouTube view's single page).
  bool get _keepTabs => widget.youtubeHandoff;

  /// Tabs with a live web view at once; the rest sleep (see [BrowserTab]).
  static int get _maxLive => WebSession.isMobile ? 3 : 6;

  static bool get _isAndroid => !kIsWeb && Platform.isAndroid;
  static bool get _isWindows => !kIsWeb && Platform.isWindows;

  /// Web views that are real native views (Android, iOS, macOS) can stay
  /// on screen even when hidden in Flutter, over the start page or another
  /// tab. There only the shown tab's web view is in the tree; the other
  /// awake tabs keep theirs aside (InAppWebViewKeepAlive). Windows and
  /// Linux draw web views as Flutter pictures, so hidden ones stay stacked.
  static bool get _parks => !kIsWeb && (Platform.isAndroid || Platform.isIOS || Platform.isMacOS);

  /// [t]'s web view is in the tree now (its controller answers).
  bool _attached(BrowserTab t) => t.live && (!_parks || (t == _activeTab && !t.onStart && !_showTabs && !_pictureInPlace));

  /// Windows has no content blockers: every request passes through Dart,
  /// which blocks ads and sees the media embedded players load.
  ///
  /// Not Android: there the web view waits on the main thread for Dart's
  /// answer, while the plugin flushes cookies on the main thread at each
  /// page's end, waiting on the web view: the two can wait on each other
  /// for good (an ANR, seen on a phone). Android uses content blockers.
  static bool get _interceptsRequests => _isWindows;

  /// [t]'s requests are asked about (see [_interceptsRequests]).
  bool _intercepts(BrowserTab t) => _interceptsRequests;

  DateTime _lastBlockNotice = DateTime.fromMillisecondsSinceEpoch(0);

  // One click can reach the downloads more than once: the link (stopped
  // and offered as a download) and the page's own download for it, or a
  // download address that redirects to the file's. Only one prompt shows.
  bool _prompting = false;
  String? _lastPromptUrl;
  DateTime _lastPromptAt = DateTime.fromMillisecondsSinceEpoch(0);

  void _setGrabbing(bool v) => setState(() => _grabbing = v);

  @override
  void initState() {
    super.initState();
    _services = AppScope.of(context);
    if (_redirectOnly) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _handOff(widget.initialUrl!, null));
      return;
    }
    _addressFocus.addListener(_onAddressFocus);
    _address.addListener(_onTyped);
    _prefs.addListener(_onSettings);
    _scanTimer = Timer.periodic(const Duration(milliseconds: 2500), (_) {
      final t = _activeTab;
      if (t != null && _attached(t) && !t.onStart) _scan(t);
    });
    _open();
  }

  /// The tabs: last time's (when they're kept), plus one for [initialUrl].
  Future<void> _open() async {
    final data = _services.browserData;
    if (_keepTabs) await data.load();
    if (!mounted) return;
    var active = 0;
    if (_keepTabs && _prefs.restoreTabs) {
      for (final s in data.tabs) {
        _tabs.add(BrowserTab.fromSaved(_nextId++, s));
      }
      active = data.activeTab;
    }
    final url = widget.initialUrl;
    if (url != null) {
      final same = _tabs.indexWhere((t) => t.url == url);
      if (same >= 0) {
        active = same;
      } else {
        _tabs.add(_newTab(url: url));
        active = _tabs.length - 1;
      }
    }
    if (_tabs.isEmpty) _tabs.add(_newTab());
    _ready = true;
    _activate(_tabs[active.clamp(0, _tabs.length - 1)]);
  }

  @override
  void dispose() {
    _scanTimer?.cancel();
    _prefs.removeListener(_onSettings);
    _saveTabs();
    _activeTab?.removeListener(_onTabChanged);
    for (final t in _tabs) {
      t.dispose();
    }
    _address.dispose();
    _addressFocus.dispose();
    _services.browserData.flush();
    WebSession.flush();
    super.dispose();
  }

  // ───── Tabs ─────

  /// A tab for [url], or for the home page (Settings → Browser).
  BrowserTab _newTab({String? url}) {
    final target = url ??
        switch (_prefs.home) {
          BrowserHome.start => '',
          BrowserHome.blank => 'about:blank',
          BrowserHome.custom => _prefs.homeUrl!,
        };
    return BrowserTab(id: _nextId++, url: target, desktop: _prefs.desktopByDefault && WebSession.isMobile, onStart: target.isEmpty);
  }

  void _activate(BrowserTab tab) {
    final old = _activeTab;
    if (old != null && old != tab) {
      _capturePreview(old);
      old.removeListener(_onTabChanged);
    }
    _activeTab = tab..lastShown = DateTime.now();
    tab.addListener(_onTabChanged);
    if (!tab.onStart) _wake(tab);
    _syncAddress();
    _saveTabs();
    setState(() {});
  }

  /// Gives [tab] a web view; the tab shown longest ago sleeps if too many
  /// are awake.
  void _wake(BrowserTab tab) {
    tab.lastShown = DateTime.now();
    if (tab.live || tab.url.isEmpty) return;
    tab.live = true;
    final awake = _tabs.where((t) => t.live && t != tab).toList()..sort((a, b) => a.lastShown.compareTo(b.lastShown));
    while (awake.length > _maxLive - 1) {
      final t = awake.removeAt(0);
      _capturePreview(t);
      t.sleep();
    }
  }

  void _onTabChanged() {
    if (mounted) setState(() {});
  }

  /// Opens [url] in a new tab, after [opener] (shown now, or left in the
  /// background with a note).
  void _openInNewTab(String? url, {BrowserTab? opener, bool background = false}) {
    // The YouTube view's single page has no tabs: it goes there instead.
    if (!_keepTabs) {
      if (url != null) _load(url);
      return;
    }
    final t = _newTab(url: url)..opener = opener?.id;
    final at = opener == null ? _tabs.length : _tabs.indexOf(opener) + 1;
    _tabs.insert(at.clamp(0, _tabs.length), t);
    if (background) {
      _saveTabs();
      setState(() {});
      showSnack(context, 'Opened in a new tab', actionLabel: 'Show', onAction: () => _show(t));
      return;
    }
    _show(t);
  }

  void _show(BrowserTab t) {
    if (!_tabs.contains(t)) return;
    _showTabs = false;
    _activate(t);
  }

  /// Closes [t]; [then] (or a neighbour) is shown if [t] was. The last tab
  /// closed leaves a new one.
  void _closeTab(BrowserTab t, {BrowserTab? then}) {
    final i = _tabs.indexOf(t);
    if (i < 0) return;
    if (t.url.isNotEmpty) _services.browserData.noteClosed(t.toSaved());
    _tabs.removeAt(i);
    if (t == _activeTab) {
      t.removeListener(_onTabChanged);
      _activeTab = null;
      if (_tabs.isEmpty) _tabs.add(_newTab());
      final opener = _tabs.where((o) => o.id == t.opener).firstOrNull;
      final next = then ?? opener ?? _tabs[i.clamp(0, _tabs.length - 1)];
      t.dispose();
      _activate(next);
      return;
    }
    t.dispose();
    _saveTabs();
    setState(() {});
  }

  void _closeAll() {
    for (final t in [..._tabs]) {
      if (t.url.isNotEmpty) _services.browserData.noteClosed(t.toSaved());
      t.removeListener(_onTabChanged);
      t.dispose();
    }
    _tabs.clear();
    _activeTab = null;
    _tabs.add(_newTab());
    _activate(_tabs.first);
  }

  void _reopenClosed() {
    final closed = _services.browserData.closed;
    if (closed.isEmpty) return;
    final saved = closed.removeLast();
    final t = BrowserTab.fromSaved(_nextId++, saved);
    _tabs.add(t);
    _show(t);
  }

  void _saveTabs() {
    if (!_keepTabs || !_ready || _tabs.isEmpty) return;
    final active = _activeTab == null ? 0 : _tabs.indexOf(_activeTab!);
    _services.browserData.saveTabs([for (final t in _tabs) t.toSaved()], active < 0 ? 0 : active);
  }

  /// A picture of [t]'s page for the tab switcher.
  Future<void> _capturePreview(BrowserTab t) async {
    final c = t.controller;
    if (c == null || t.onStart) return;
    try {
      final shot = await c.takeScreenshot(
        screenshotConfiguration: ScreenshotConfiguration(compressFormat: CompressFormat.JPEG, quality: 45, snapshotWidth: 360),
      );
      if (shot != null && !t.disposed) {
        t.preview = shot;
        t.changed();
      }
    } catch (_) {}
  }

  /// A picture of the shown page, standing in for it under a glass pop-up.
  Uint8List? _pagePicture;

  /// The web view is out of the tree, its picture in its place (a glass
  /// pop-up is open). The picture outlives this a moment: the web view
  /// comes back over it, so nothing flashes.
  bool _pictureInPlace = false;

  /// Pop-ups open over the picture, and a generation counter so a delayed
  /// restore from an earlier pop-up never drops a newer pop-up's picture.
  int _picturedPopups = 0;
  int _pictureGen = 0;

  void _syncNativeView() {
    final t = _activeTab;
    final visible = _parks && t != null && t.live && !t.onStart && !_showTabs && !_pictureInPlace;
    if (widget.nativeView.value != visible) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.nativeView.value != visible) widget.nativeView.value = visible;
      });
    }
  }

  /// Shows [popup] (a sheet or dialog) over a picture of [t]'s page, with
  /// Liquid Glass. A web page is a native view: glass can't blur it, and
  /// Android composes Flutter over it in layers glass doesn't cross
  /// cleanly (a pop-up's glass came out in pieces). So while the pop-up is
  /// open the web view leaves the tree (kept alive, as for the start page)
  /// and its picture, which Flutter draws, takes its place: real glass.
  Future<T?> _overPagePicture<T>(BrowserTab t, Future<T?> Function() popup) async {
    // One pop-up opening another (a long-press choice, the name of a
    // download) keeps the picture until the last one closes.
    if (_pictureInPlace) return _onPicture(popup);
    final c = t.controller;
    if (!_parks || !context.liquidGlass || c == null || !_attached(t) || t.onStart) return popup();
    Uint8List? shot;
    try {
      shot = await c
          .takeScreenshot(screenshotConfiguration: ScreenshotConfiguration(compressFormat: CompressFormat.JPEG, quality: 85))
          .timeout(const Duration(milliseconds: 800));
      if (shot != null && mounted) await precacheImage(MemoryImage(shot), context);
    } catch (_) {
      shot = null;
    }
    if (shot == null || !mounted) return popup();
    _pictureGen++;
    setState(() {
      _pagePicture = shot;
      _pictureInPlace = true;
    });
    widget.nativeView.value = false;
    await WidgetsBinding.instance.endOfFrame;
    return _onPicture(popup);
  }

  Future<T?> _onPicture<T>(Future<T?> Function() popup) async {
    _picturedPopups++;
    final gen = _pictureGen;
    try {
      return await popup();
    } finally {
      // Wait for the dialog / sheet's closing animation (300 ms) so the
      // native web view doesn't return while the glass is still animating
      // out, and so a follow-up pop-up can join the same picture.
      Future<void>.delayed(const Duration(milliseconds: 320), () {
        if (--_picturedPopups > 0 || !mounted || gen != _pictureGen) return;
        setState(() => _pictureInPlace = false);
        _syncNativeView();
        // The web view is back over the picture: drop it once it's shown.
        Future<void>.delayed(const Duration(milliseconds: 400), () {
          if (mounted && !_pictureInPlace && gen == _pictureGen) setState(() => _pagePicture = null);
        });
      });
    }
  }

  Future<void> _openSwitcher() async {
    _addressFocus.unfocus();
    await _capturePreview(_tab);
    if (mounted) setState(() => _showTabs = true);
  }

  // ───── Address bar & navigation ─────

  bool get _suggesting => _addressFocus.hasFocus;

  void _onAddressFocus() {
    if (_addressFocus.hasFocus) {
      _typed = _address.text == _tab.url ? '' : _address.text;
      // The whole address, ready to replace. After this frame: the tap that
      // gave it focus places the cursor first, and would undo it.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_addressFocus.hasFocus) return;
        _address.selection = TextSelection(baseOffset: 0, extentOffset: _address.text.length);
      });
    } else {
      _syncAddress();
    }
    setState(() {});
  }

  void _onTyped() {
    if (!_addressFocus.hasFocus || _address.text == _typed) return;
    setState(() => _typed = _address.text == _tab.url ? '' : _address.text);
  }

  void _syncAddress() {
    final t = _activeTab;
    if (t == null || _addressFocus.hasFocus) return;
    final text = t.onStart ? '' : t.url;
    if (_address.text != text) _address.text = text;
  }

  void _focusAddress() {
    _address.clear();
    _typed = '';
    _addressFocus.requestFocus();
  }

  /// Puts [text] in the address bar to keep typing.
  void _fill(String text) {
    _address.value = TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
  }

  /// Opens what was typed: an address, or a search with the chosen engine.
  void _go(String text) {
    final t = text.trim();
    if (t.isEmpty) return;
    _load(extractUrl(t) ?? _prefs.searchUrl(t));
  }

  /// Shows [url] in the current tab.
  void _load(String url) {
    _addressFocus.unfocus();
    final t = _tab;
    if (widget.youtubeHandoff && isYouTubeUrl(url)) {
      _handOff(url, null);
      return;
    }
    if (!t.live && t.url.isEmpty) t.fromStart = true;
    // On the start page its web view is set aside (see _parks): it loads
    // the page once it's back.
    final attached = _attached(t);
    t
      ..homeOverPage = false
      ..onStart = false;
    final c = t.controller;
    if (attached && c != null) {
      c.loadUrl(urlRequest: URLRequest(url: WebUri(url)));
    } else if (t.live && c != null) {
      t.pendingUrl = url;
    } else {
      if (t.live) t.sleep();
      t.url = url;
      _wake(t);
    }
    _syncAddress();
    _saveTabs();
    setState(() {});
  }

  void _reloadOrStop() {
    final t = _tab;
    final c = t.controller;
    if (c == null) {
      if (t.url.isNotEmpty) _load(t.url);
      return;
    }
    t.loading ? c.stopLoading() : c.reload();
  }

  void _goHome() {
    final t = _tab;
    switch (_prefs.home) {
      case BrowserHome.start:
        _addressFocus.unfocus();
        t
          ..homeOverPage = t.live
          ..onStart = true;
        _syncAddress();
        setState(() {});
      case BrowserHome.blank:
        _load('about:blank');
      case BrowserHome.custom:
        _load(_prefs.homeUrl!);
    }
  }

  BrowserTab? _openerOf(BrowserTab t) => _tabs.where((o) => o.id == t.opener && o != t).firstOrNull;

  /// Back has somewhere to go inside the browser.
  bool _canGoBack(BrowserTab t) =>
      (t.onStart ? t.live && t.homeOverPage : t.canGoBack || t.fromStart) || _openerOf(t) != null;

  /// Back: the tab switcher, the address bar, find in page, the page under
  /// the start page (Home), the page's history, the start page the tab
  /// began on, then the tab that opened this one.
  bool _back() {
    final t = _tab;
    // A glass menu open: Back closes it (the menu sees to that).
    if (kitMenuOpen) return true;
    if (_showTabs) {
      setState(() => _showTabs = false);
    } else if (_addressFocus.hasFocus) {
      _addressFocus.unfocus();
    } else if (t.finding) {
      _closeFind();
    } else if (t.onStart && t.live && t.homeOverPage) {
      t
        ..homeOverPage = false
        ..onStart = false;
      _syncAddress();
      setState(() {});
    } else if (!t.onStart && t.canGoBack) {
      t.controller?.goBack();
    } else if (!t.onStart && t.fromStart) {
      t.onStart = true;
      _syncAddress();
      setState(() {});
    } else if (_openerOf(t) case final opener?) {
      _closeTab(t, then: opener);
    } else {
      return false;
    }
    return true;
  }

  Future<void> _refreshNav(BrowserTab t) async {
    final c = t.controller;
    if (c == null) return;
    final bool back, fwd;
    try {
      back = await c.canGoBack();
      fwd = await c.canGoForward();
    } catch (_) {
      // Its web view was set aside meanwhile (a new controller comes when
      // it's shown again, and asks again).
      return;
    }
    if (t.disposed || c != t.controller) return;
    t
      ..canGoBack = back
      ..canGoForward = fwd
      ..changed();
  }

  // ───── Settings and ads ─────

  /// Whether [t] blocks ads on its current site.
  bool _blocks(BrowserTab t) => _prefs.blockAds && !t.adsPaused && !_prefs.adsAllowedOn(t.site);

  /// Android loads most pages without a round trip to Dart (which would
  /// turn form posts into GETs). Only YouTube (handed off), ad pages
  /// (stopped) and links to media files (downloaded) are asked about.
  String _syncNavigationRegex(bool blocks) {
    final hosts = <String>[
      if (widget.youtubeHandoff) r'(?:www\.|m\.)?(?:youtube\.com|youtu\.be)',
      if (blocks) '(?:[^/?#]*\\.)?${AdBlocker.hostAlternation()}',
      // Sites whose links an installed app may open ("Open in app?").
      '(?:[^/?#]*\\.)?$_appHostAlternation',
    ];
    final hostRule = hosts.isEmpty ? '' : '(?!https?://(?:${hosts.join('|')})(?:[/?#:]|\$))';
    const mediaRule =
        r'(?!.*\.(?:mp4|m4v|webm|mov|mkv|flv|3gp|mp3|m4a|aac|oga|ogg|opus|flac|wav|srt|vtt|ass|ssa|m3u8|mpd)(?:[?#]|$))';
    // Links for apps (intent:, whatsapp:, mailto:…) are asked about too.
    const webRule = r'(?=(?:https?|about|data|blob|javascript):)';
    return '(?i)^$webRule$hostRule$mediaRule.*\$';
  }

  /// Sites whose links phones often open in an app (Instagram, Spotify…):
  /// a tapped link to one comes to Dart, which asks Android for the app.
  static const _appHosts = [
    'instagram.com', 'facebook.com', 'fb.com', 'fb.watch', 'm.me', 'messenger.com', 'whatsapp.com', 'wa.me',
    'x.com', 'twitter.com', 'threads.net', 'threads.com', 'tiktok.com', 'reddit.com', 'redd.it', 'pinterest.com',
    'pin.it', 'linkedin.com', 'lnkd.in', 'snapchat.com', 't.me', 'telegram.me', 'discord.com', 'discord.gg',
    'spotify.com', 'spotify.link', 'soundcloud.com', 'twitch.tv', 'zoom.us', 'netflix.com', 'primevideo.com',
    'hotstar.com', 'jiocinema.com', 'amazon.com', 'amazon.in', 'flipkart.com', 'myntra.com', 'tumblr.com',
    'quora.com', 'medium.com', 'play.google.com', 'maps.google.com', 'maps.app.goo.gl',
  ];

  static final String _appHostAlternation = '(?:${_appHosts.map(RegExp.escape).join('|')})';

  static final RegExp _appHostPattern = RegExp('^(?:[^.]+\\.)*$_appHostAlternation\$', caseSensitive: false);

  /// Schemes the web view shows itself; any other link is for an app.
  static const _webSchemes = {'http', 'https', 'about', 'data', 'blob', 'javascript'};

  InAppWebViewSettings _settings(BrowserTab t) {
    final blocks = _blocks(t);
    return WebSession.baseSettings(desktop: t.desktop)
      // Not every resource (a message each): the page hooks report media.
      ..useOnLoadResource = false
      // Pinch to zoom (desktop view above all), without on-screen buttons.
      ..supportZoom = true
      ..builtInZoomControls = true
      ..displayZoomControls = false
      ..useOnDownloadStart = true
      ..mediaPlaybackRequiresUserGesture = true
      // Pop-ups come to onCreateWindow: a site's own open in a new tab,
      // others (ads) are blocked. Scripts can't open windows on their own.
      ..supportMultipleWindows = true
      ..javaScriptCanOpenWindowsAutomatically = false
      ..useShouldOverrideUrlLoading = true
      ..regexToAllowSyncUrlLoading = _isAndroid ? _syncNavigationRegex(blocks) : null
      ..useShouldInterceptRequest = _intercepts(t)
      ..contentBlockers = blocks && !_interceptsRequests ? AdBlocker.contentBlockers() : [];
  }

  static const _adblockGroup = 'fetchnet-adblock';

  UnmodifiableListView<UserScript> _userScripts(bool blocks, {required bool desktop}) => UnmodifiableListView([
        UserScript(
          source: PageHooks.script,
          injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
          forMainFrameOnly: false,
        ),
        if (blocks) _cosmeticScript(),
        if (desktop) _desktopScript(),
      ]);

  static const _desktopGroup = 'fetchnet-desktop';

  /// Desktop view: pages lay out 1024 pixels wide and the web view zooms
  /// out to fit, as Chrome's desktop site does. (A desktop user agent alone
  /// gets the desktop page at phone width: most pages ask for
  /// `width=device-width`.)
  UserScript _desktopScript() => UserScript(
        groupName: _desktopGroup,
        source: '''
(function(){
  if (window.__fnDesktop) return; window.__fnDesktop = 1;
  function fix(){
    var m = document.querySelector('meta[name="viewport"]');
    if (!m) {
      if (!document.head) return;
      m = document.createElement('meta'); m.name = 'viewport'; document.head.appendChild(m);
    }
    if (m.getAttribute('content') !== 'width=1024') m.setAttribute('content', 'width=1024');
  }
  fix();
  document.addEventListener('DOMContentLoaded', fix);
  window.addEventListener('load', fix);
  // Pages that set their viewport from a script get it set back (for the
  // first seconds, while they start).
  try {
    var watch = new MutationObserver(function (list) {
      for (var i = 0; i < list.length; i++) {
        var r = list[i];
        if (r.type === 'attributes' ? r.target.nodeName === 'META' : r.target.nodeName === 'HEAD') { fix(); return; }
      }
    });
    watch.observe(document.documentElement, { subtree: true, childList: true, attributes: true, attributeFilter: ['content'] });
    setTimeout(function () { watch.disconnect(); }, 10000);
  } catch (e) {}
})();
''',
        injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
        forMainFrameOnly: true,
      );

  UserScript _cosmeticScript() => UserScript(
        groupName: _adblockGroup,
        source: AdBlocker.cosmeticScript,
        injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
        forMainFrameOnly: false,
      );

  /// Brings [t]'s web view in line with whether its site blocks ads. A web
  /// view set aside catches up when it's shown again (onWebViewCreated).
  Future<void> _applyAdBlock(BrowserTab t, {bool reload = false}) async {
    final c = t.controller;
    final on = _blocks(t);
    if (c == null || !_attached(t) || on == t.blockingApplied) return;
    t.blockingApplied = on;
    try {
      await c.setSettings(settings: _settings(t));
      await c.removeUserScriptsByGroupName(groupName: _adblockGroup);
      if (on) await c.addUserScript(userScript: _cosmeticScript());
      if (reload) await c.reload();
    } catch (_) {}
  }

  /// Settings → Browser changed (ad blocking, allowed sites…).
  void _onSettings() {
    for (final t in _tabs) {
      if (t.live) _applyAdBlock(t, reload: true);
    }
    if (mounted) setState(() {});
  }

  /// Counts a block; [notice] says so (at most every few seconds: pop-up
  /// scripts fire on every tap).
  void _noteBlocked(BrowserTab t, {String? notice, String? openUrl}) {
    t
      ..blocked += 1
      ..changed();
    if (notice == null || !mounted || t != _activeTab) return;
    final now = DateTime.now();
    if (now.difference(_lastBlockNotice) < const Duration(seconds: 4)) return;
    _lastBlockNotice = now;
    showSnack(
      context,
      notice,
      actionLabel: openUrl == null ? null : 'Open in new tab',
      onAction: openUrl == null ? null : () => _openInNewTab(openUrl, opener: t),
    );
  }

  /// A page asks for a new window (a link with target=_blank, window.open).
  /// A site's own opens in a new tab; with ad blocking on, other sites'
  /// (ads, pop-unders) are blocked.
  Future<bool> _onCreateWindow(BrowserTab t, CreateWindowAction action) async {
    final url = action.request.url?.toString();
    final blocks = _blocks(t);
    if (url == null || url.isEmpty || url == 'about:blank') {
      if (blocks) _noteBlocked(t, notice: 'Blocked a pop-up');
      return true;
    }
    final otherSite = AdBlocker.siteOf(url) != t.site;
    if (blocks && (AdBlocker.isBlocked(url) || otherSite)) {
      _noteBlocked(t, notice: 'Blocked a pop-up', openUrl: AdBlocker.isBlocked(url) ? null : url);
      return true;
    }
    _openInNewTab(url, opener: t);
    return true;
  }

  Future<void> _toggleDesktop(BrowserTab t) async {
    t.desktop = !t.desktop;
    _saveTabs();
    setState(() {});
    final c = t.controller;
    if (c == null) return;
    // Set aside (the start page shows): done when it's back.
    if (!_attached(t)) {
      t.desktopChanged = true;
      return;
    }
    t.blockingApplied = _blocks(t);
    try {
      await c.setSettings(settings: _settings(t));
      await c.removeUserScriptsByGroupName(groupName: _desktopGroup);
      if (t.desktop) await c.addUserScript(userScript: _desktopScript());
      await c.reload();
    } catch (_) {}
  }

  // ───── Page actions ─────

  Future<void> _pinSite(BrowserTab t) async {
    final host = t.host;
    showSnack(context, 'Checking ${host.isEmpty ? 'this site' : host} with yt-dlp…');
    final result = await _services.sites.pin(t.url);
    if (mounted) showPinResult(context, result);
  }

  void _toggleBookmark(BrowserTab t) {
    final on = _services.browserData.toggleBookmark(t.url, t.title ?? '', icon: t.icon);
    showSnack(context, on ? 'Bookmarked' : 'Removed from bookmarks', kind: on ? ToastKind.success : ToastKind.info);
    setState(() {});
  }

  Future<void> _share(String url, {String? title}) async {
    if (await NativeBridge.shareText(url, subject: title)) return;
    await Clipboard.setData(ClipboardData(text: url));
    if (mounted) showSnack(context, 'Link copied');
  }

  void _openFind() {
    final t = _tab;
    if (t.find == null) return;
    t
      ..finding = true
      ..findMatches = 0
      ..findIndex = 0
      ..changed();
  }

  void _closeFind() {
    final t = _tab;
    t.find?.clearMatches();
    t
      ..finding = false
      ..changed();
  }

  Future<void> _openLibrary() async {
    _addressFocus.unfocus();
    final url = await Navigator.of(context).push<String>(MaterialPageRoute(builder: (_) => const BrowserLibraryScreen()));
    if (url != null && mounted) _load(url);
  }

  Future<void> _openSettings() async {
    _addressFocus.unfocus();
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const BrowserSettingsScreen()));
    if (mounted) setState(() {});
  }

  /// Switches to FetchNet's YouTube view for [url]. A grabbed video is
  /// handed back to Home; otherwise the browser returns to where it was.
  Future<void> _handOff(String url, BrowserTab? t) async {
    if (_handingOff) return;
    _handingOff = true;
    final link = parseYouTubeLink(url);
    final grab = await openYouTube(context, query: link.query, videoId: link.videoId);
    _handingOff = false;
    if (!mounted) return;
    if (grab != null || _redirectOnly) {
      _saveTabs();
      Navigator.of(context).pop(grab);
      return;
    }
    final c = t?.controller;
    if (t == null || c == null || t.disposed) return;
    String? current;
    var back = false;
    try {
      current = (await c.getUrl())?.toString();
      back = await c.canGoBack();
    } catch (_) {
      return; // its web view went meanwhile
    }
    if (!mounted || t.disposed || !isYouTubeUrl(current)) return;
    if (back) {
      await c.goBack();
    } else if (_openerOf(t) case final opener?) {
      _closeTab(t, then: opener);
    } else {
      // Nothing before it in this tab: back to the start page.
      t
        ..sleep()
        ..url = ''
        ..title = null
        ..onStart = true;
      _syncAddress();
      _saveTabs();
      setState(() {});
    }
  }

  // ───── The page ─────

  /// What the page has that the last scan didn't send (each scan sends only
  /// what's new, not the whole page again: an idle page costs next to
  /// nothing). The page keeps what it sent in `window.__fnScan`; a new page
  /// starts afresh.
  static const _scanScript = '''
(function(){
  var out=[], S=window.__fnScan;
  if(!S){S=window.__fnScan={r:0,seen:{}};try{performance.setResourceTimingBufferSize(3000);}catch(e){}}
  function add(o){var k=o.u+'|'+o.h+'|'+(o.w||'');if(S.seen[k])return;S.seen[k]=1;out.push(o);}
  try{document.querySelectorAll('video,audio,source').forEach(function(e){
    var s=e.currentSrc||e.src; if(!s||s.indexOf('blob:')===0||s.indexOf('data:')===0) return;
    var t=e.tagName.toLowerCase(); if(t==='source'&&e.parentElement) t=e.parentElement.tagName.toLowerCase();
    var ty=(e.getAttribute('type')||'').toLowerCase();
    if(ty.indexOf('video')===0) t='video'; if(ty.indexOf('audio')===0) t='audio';
    var m=t==='video'?(e.tagName.toLowerCase()==='video'?e:e.parentElement):null;
    if(m&&m.readyState>=1&&m.videoWidth===0) t='audio';
    add({u:s,h:t});
  });}catch(e){}
  try{var list=performance.getEntriesByType('resource');if(list.length<S.r)S.r=0;
    for(var i=S.r;i<list.length;i++)add({u:list[i].name,h:list[i].initiatorType});S.r=list.length;}catch(e){}
  try{document.querySelectorAll('img').forEach(function(e){
    if(!e.complete||!e.naturalWidth) return;
    var s=e.currentSrc||e.src;
    if(e.srcset){var best=0;e.srcset.split(',').forEach(function(p){var a=p.trim().split(/\\s+/);var d=parseFloat(a[1])||0;if(a[0]&&d>best){best=d;try{s=new URL(a[0],location.href).href;}catch(x){}}});}
    if(!s||s.indexOf('data:')===0||s.indexOf('blob:')===0) return;
    add({u:s,h:'image',w:e.naturalWidth,ht:e.naturalHeight});
  });}catch(e){}
  try{document.querySelectorAll('meta[property="og:image"],meta[property="og:image:secure_url"],meta[name="twitter:image"]').forEach(function(m){
    if(m.content){try{add({u:new URL(m.content,location.href).href,h:'image'});}catch(x){}}
  });}catch(e){}
  return out.length?JSON.stringify(out):'';
})()
''';

  Future<void> _scan(BrowserTab t) async {
    final c = t.controller;
    if (c == null || !mounted) return;
    try {
      final result = await c.evaluateJavascript(source: _scanScript);
      if (result is! String || result.isEmpty || t.disposed) return;
      if (t.sniffer.userAgent == null) {
        final ua = await c.evaluateJavascript(source: 'navigator.userAgent');
        if (ua is String) t.sniffer.userAgent = ua;
      }
      for (final e in (jsonDecode(result) as List)) {
        if (e is Map && e['h'] == 'image') {
          t.sniffer.considerImage('${e['u']}', width: (e['w'] as num?)?.toInt(), height: (e['ht'] as num?)?.toInt());
        } else if (e is Map) {
          _consider(t, '${e['u']}', hint: e['h']?.toString());
        } else {
          _consider(t, e.toString());
        }
      }
    } catch (_) {}
  }

  /// A URL the page (or a frame in it, [frame]) loads.
  void _consider(BrowserTab t, String url, {String? hint, String? frame}) {
    if (t.disposed || (_blocks(t) && AdBlocker.isBlocked(url))) return;
    t.sniffer.referer = t.url;
    t.sniffer.consider(url, hint: hint, frame: frame);
  }

  /// Search with the chosen engine for text selected on the page (phones:
  /// the text selection menu).
  ContextMenu _textMenu(BrowserTab t) => ContextMenu(
        menuItems: [
          ContextMenuItem(
            id: 1,
            title: 'Search with ${_prefs.engineName}',
            action: () async {
              final text = (await t.controller?.getSelectedText())?.trim();
              if (text == null || text.isEmpty || !mounted) return;
              _openInNewTab(_prefs.searchUrl(text), opener: t);
            },
          ),
        ],
      );

  /// A web view shown again after being set aside: what was asked of it
  /// meanwhile (its old controller was gone) happens now.
  Future<void> _caughtUp(BrowserTab t, InAppWebViewController c) async {
    final url = t.pendingUrl;
    final desktop = t.desktopChanged;
    t
      ..pendingUrl = null
      ..desktopChanged = false;
    try {
      if (desktop) {
        await c.setSettings(settings: _settings(t));
        await c.removeUserScriptsByGroupName(groupName: _desktopGroup);
        if (t.desktop) await c.addUserScript(userScript: _desktopScript());
      }
      await _applyAdBlock(t, reload: url == null && !desktop);
      if (url != null) {
        await c.loadUrl(urlRequest: URLRequest(url: WebUri(url)));
      } else if (desktop) {
        await c.reload();
      }
    } catch (_) {}
  }

  /// The note of a visit (bookmarks, history): only for kept tabs.
  void _visited(BrowserTab t) {
    if (!_keepTabs) return;
    _services.browserData.addVisit(t.url, t.title ?? '', icon: t.icon);
  }

  /// The page's favicon, from the icons it names (sharpest first, no SVG),
  /// else the site's `/favicon.ico`.
  Future<void> _findIcon(BrowserTab t, InAppWebViewController c) async {
    final page = Uri.tryParse(t.url);
    if (page == null || !(page.scheme == 'http' || page.scheme == 'https')) return;
    String? best;
    var bestScore = -1;
    try {
      for (final f in await c.getFavicons().timeout(const Duration(seconds: 6))) {
        final u = f.url.toString();
        if (!u.startsWith('http') || u.toLowerCase().contains('.svg')) continue;
        final rel = (f.rel ?? '').toLowerCase();
        final w = f.width ?? 0;
        final score = (rel.contains('apple-touch') ? 400 : 0) + (w > 0 ? w.clamp(0, 256) : 24);
        if (score > bestScore) {
          bestScore = score;
          best = u;
        }
      }
    } catch (_) {}
    best ??= '${page.scheme}://${page.host}${page.hasPort ? ':${page.port}' : ''}/favicon.ico';
    if (t.disposed || t.url != page.toString() || t.icon == best) return;
    t
      ..icon = best
      ..changed();
    if (_keepTabs) _services.browserData.updateIcon(t.url, best);
    _saveTabs();
  }

  Widget _webView(BrowserTab t) {
    final blocks = _blocks(t);
    final scheme = Theme.of(context).colorScheme;
    t.find ??= FindInteractionController(
      onFindResultReceived: (c, index, count, done) {
        t
          ..findIndex = index
          ..findMatches = count
          ..changed();
      },
    );
    if (WebSession.isMobile) {
      t.refresh ??= PullToRefreshController(
        settings: PullToRefreshSettings(color: scheme.primary, backgroundColor: scheme.surfaceContainerHigh),
        onRefresh: () => t.controller?.reload(),
      );
    }
    if (_parks) t.keepAlive ??= InAppWebViewKeepAlive();
    return InAppWebView(
      key: ValueKey('web-${t.id}-${t.generation}'),
      keepAlive: t.keepAlive,
      webViewEnvironment: WebSession.environment,
      initialUrlRequest: URLRequest(url: WebUri(t.url)),
      initialSettings: _settings(t),
      initialUserScripts: _userScripts(blocks, desktop: t.desktop),
      findInteractionController: t.find,
      pullToRefreshController: t.refresh,
      contextMenu: WebSession.isMobile ? _textMenu(t) : null,
      onWebViewCreated: (c) {
        // Shown again after being set aside (keepAlive): the same page,
        // with a new controller.
        final again = t.controller != null && t.blockingApplied != null;
        t
          ..controller = c
          ..blockingApplied ??= blocks;
        // Media every frame finds, and long-presses (PageHooks).
        c.addJavaScriptHandler(
          handlerName: 'fnMedia',
          callback: (args) {
            if (args.isNotEmpty && args[0] is String) {
              final hint = args.length > 1 && '${args[1]}'.isNotEmpty ? '${args[1]}' : null;
              final frame = args.length > 2 && '${args[2]}'.startsWith('http') ? '${args[2]}' : null;
              _consider(t, args[0] as String, hint: hint, frame: frame);
            }
            return null;
          },
        );
        c.addJavaScriptHandler(
          handlerName: 'fnPress',
          callback: (args) {
            if (t == _activeTab && args.isNotEmpty && args.first is Map) _onPress(t, (args.first as Map).cast<String, dynamic>());
            return null;
          },
        );
        // What changed while it was aside is applied now: desktop view, ad
        // settings, and a page asked for meanwhile.
        if (again) _caughtUp(t, c);
        _refreshNav(t);
      },
      // The favicon as the web view sees it (Android: the picture; Windows:
      // the picture and its address).
      onFaviconChanged: (c, favicon) {
        if (t.disposed) return;
        final bytes = favicon.icon;
        final url = favicon.url?.toString();
        if (bytes != null && bytes.isNotEmpty) t.iconBytes = bytes;
        if (url != null && url.startsWith('http') && !url.toLowerCase().contains('.svg')) {
          t.icon = url;
          if (_keepTabs) _services.browserData.updateIcon(t.url, url);
        }
        t.changed();
      },
      shouldOverrideUrlLoading: (c, action) async {
        final url = action.request.url?.toString();
        if (url == null) return NavigationActionPolicy.ALLOW;
        // A tap's navigation (or a redirect soon after one: a search
        // result's link goes through the engine first).
        final tapped = action.hasGesture == true || DateTime.now().difference(t.lastTouch) < const Duration(seconds: 5);
        // A link for an app (intent:, whatsapp:, mailto:…): asked about when
        // tapped. One a page opens by itself, or a frame's (ads, often), goes
        // nowhere (as in Chrome).
        final scheme = Uri.tryParse(url)?.scheme.toLowerCase() ?? '';
        if (!_webSchemes.contains(scheme)) {
          if (action.isForMainFrame && tapped) _offerApp(t, url);
          return NavigationActionPolicy.CANCEL;
        }
        if (action.isForMainFrame && widget.youtubeHandoff && isYouTubeUrl(url)) {
          _handOff(url, t);
          return NavigationActionPolicy.CANCEL;
        }
        // A tapped link to another site that an installed app opens: Chrome
        // asks "Open in app?", and so do we (once per site and tab).
        if (_isAndroid && action.isForMainFrame && tapped) {
          final site = AdBlocker.siteOf(url);
          final host = Uri.tryParse(url)?.host ?? '';
          if (site != t.site && !t.stayedOn.contains(site) && _appHostPattern.hasMatch(host)) {
            final app = await NativeBridge.linkApp(url);
            if (app != null && app.found) {
              _offerApp(t, url, app: app);
              return NavigationActionPolicy.CANCEL;
            }
          }
        }
        // An ad page (pop-under scripts send the page there).
        if (_blocks(t) && AdBlocker.isBlocked(url)) {
          _noteBlocked(t, notice: action.isForMainFrame ? 'Blocked an ad page' : null);
          return NavigationActionPolicy.CANCEL;
        }
        // A link to a media file: downloaded, not opened (like a download
        // manager's browser).
        if (action.isForMainFrame) {
          final type = BrowserFileType.fromExtension(BrowserFileType.extensionOf(url));
          if (type != null && type != BrowserFileType.image) {
            _downloadFile(t, url, type);
            return NavigationActionPolicy.CANCEL;
          }
        }
        return NavigationActionPolicy.ALLOW;
      },
      onCreateWindow: (c, action) => _onCreateWindow(t, action),
      onDownloadStarting: (c, request) => _onDownloadStarting(t, request),
      // Requests pass here (see _interceptsRequests): ads are answered with
      // nothing. On Windows the rest is checked for media (embedded players
      // included); Android's page hooks report media, so its answer stays
      // as quick as can be (the page waits for it).
      shouldInterceptRequest: _interceptsRequests
          ? (c, request) async {
              final url = request.url.toString();
              if (_blocks(t) && AdBlocker.isBlocked(url)) {
                t.blocked++;
                return WebResourceResponse(
                  contentType: 'text/plain',
                  contentEncoding: 'utf-8',
                  data: Uint8List(0),
                  statusCode: 204,
                  reasonPhrase: 'No Content',
                );
              }
              if (_isWindows) {
                final from = request.headers?['Referer'] ?? request.headers?['referer'];
                _consider(t, url, frame: from);
              }
              return null;
            }
          : null,
      onLoadStart: (c, url) {
        if (url == null || t.disposed) return;
        final next = url.toString();
        if (widget.youtubeHandoff && isYouTubeUrl(next)) {
          c.stopLoading();
          _handOff(next, t);
          return;
        }
        // A new page: forget media found on the previous one; a new site
        // counts its own blocks and has its own ad setting.
        // Its title comes with it (else the visit would take the last
        // page's).
        if (next != t.url) {
          t.sniffer.reset();
          t.title = null;
        }
        if (AdBlocker.siteOf(next) != t.site) t.blocked = 0;
        // Another site: its own favicon comes with it.
        if (Uri.tryParse(next)?.host != t.host) {
          t
            ..icon = null
            ..iconBytes = null;
        }
        t.url = next;
        _applyAdBlock(t);
        _refreshNav(t);
        if (t == _activeTab) _syncAddress();
        t.changed();
      },
      onLoadStop: (c, url) async {
        t.refresh?.endRefreshing();
        String? title;
        try {
          title = await c.getTitle();
        } catch (_) {
          // Set aside meanwhile (see _refreshNav).
        }
        if (t.disposed) return;
        t.title = (title?.trim().isEmpty ?? true) ? t.title : title!.trim();
        if (t.title != null) _services.browserData.updateTitle(t.url, t.title!);
        _refreshNav(t);
        _findIcon(t, c);
        if (t == _activeTab) _scan(t);
        _saveTabs();
        t.changed();
      },
      onUpdateVisitedHistory: (c, url, _) {
        if (url == null || t.disposed) return;
        t.url = url.toString();
        _visited(t);
        if (t == _activeTab) _syncAddress();
        _refreshNav(t);
        _saveTabs();
      },
      onTitleChanged: (c, title) {
        if (t.disposed || title == null || title.trim().isEmpty) return;
        t.title = title.trim();
        _services.browserData.updateTitle(t.url, t.title!);
        t.changed();
      },
      onProgressChanged: (c, progress) {
        if (t.disposed) return;
        t
          ..progress = progress / 100
          ..changed();
        if (progress >= 100) {
          t.refresh?.endRefreshing();
          _refreshNav(t);
        }
      },
    );
  }

  // ───── Layout ─────

  @override
  Widget build(BuildContext context) {
    final t = _activeTab;
    _syncNativeView();
    if (_redirectOnly || !_ready || t == null) {
      return const Scaffold(body: Center(child: EnergyLoader(size: 56)));
    }
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final wide = Breakpoints.isWide(context);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    final data = _services.browserData;

    String viewKey(BrowserTab tab) => '${tab.id}-${tab.generation}';
    final awake = {for (final tab in _tabs) if (tab.live) viewKey(tab)};
    _views.removeWhere((key, _) => !awake.contains(key));

    final pages = Stack(
      children: [
        // The page's picture, standing in for it under a glass pop-up (see
        // _overPagePicture); the web view, back over it, hides it until
        // it's dropped.
        if (_pagePicture != null && !t.onStart)
          Positioned.fill(
            child: IgnorePointer(child: Image.memory(_pagePicture!, fit: BoxFit.fill, gaplessPlayback: true)),
          ),
        if (_parks) ...[
          // Only the shown tab's web view is in the tree (see _parks), and
          // none under a glass pop-up.
          if (t.live && !t.onStart && !_showTabs && !_pictureInPlace)
            Positioned.fill(
              child: KeyedSubtree(
                key: ValueKey('view-${viewKey(t)}'),
                child: _views.putIfAbsent(viewKey(t), () => _webView(t)),
              ),
            ),
        ] else
          // Every awake tab keeps its web view; only the shown one is on
          // stage.
          for (final tab in _tabs)
            if (tab.live)
              Offstage(
                key: ValueKey('view-${viewKey(tab)}'),
                offstage: tab != t || tab.onStart || _showTabs,
                child: TickerMode(enabled: tab == t, child: _views.putIfAbsent(viewKey(tab), () => _webView(tab))),
              ),
        if (t.onStart)
          Positioned.fill(
            child: AuroraBackground(
              intensity: 0.5,
              child: StartPage(onSearch: _focusAddress, onOpen: _load),
            ),
          ),
        if (_suggesting)
          Positioned.fill(
            child: ListenableBuilder(
              listenable: data,
              builder: (context, _) => SuggestionsPanel(
                query: _typed,
                onOpen: _load,
                onSearch: (q) => _load(_prefs.searchUrl(q)),
                onFill: _fill,
              ),
            ),
          ),
      ],
    );

    final menu = KitMenuButton<String>(
      tooltip: 'More',
      onSelected: (v) {
        switch (v) {
          case 'new':
            _openInNewTab(null);
          case 'bookmark':
            _toggleBookmark(t);
          case 'library':
            _openLibrary();
          case 'find':
            _openFind();
          case 'share':
            _share(t.url, title: t.title);
          case 'copy':
            Clipboard.setData(ClipboardData(text: t.url));
            showSnack(context, 'Link copied');
          case 'desktop':
            _toggleDesktop(t);
          case 'pin':
            _pinSite(t);
          case 'settings':
            _openSettings();
        }
      },
      entries: [
        if (_keepTabs) const KitMenuEntry(value: 'new', label: 'New tab', icon: Icons.add_box_outlined),
        if (!t.onStart)
          KitMenuEntry(
            value: 'bookmark',
            label: 'Bookmark this page',
            icon: data.isBookmarked(t.url) ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
            checked: data.isBookmarked(t.url),
          ),
        const KitMenuEntry(value: 'library', label: 'Bookmarks & history', icon: Icons.bookmarks_outlined),
        if (!t.onStart && t.find != null) const KitMenuEntry(value: 'find', label: 'Find in page', icon: Icons.search_rounded),
        if (!t.onStart && WebSession.isMobile) const KitMenuEntry(value: 'share', label: 'Share page', icon: Icons.share_rounded),
        if (!t.onStart) const KitMenuEntry(value: 'copy', label: 'Copy link', icon: Icons.link_rounded),
        if (WebSession.isMobile) KitMenuEntry(value: 'desktop', label: 'Desktop view', icon: Icons.desktop_windows_outlined, checked: t.desktop),
        if (!t.onStart) const KitMenuEntry(value: 'pin', label: 'Pin this site', icon: Icons.push_pin_outlined),
        const KitMenuEntry(value: 'settings', label: 'Browser settings', icon: Icons.settings_outlined),
      ],
    );

    final top = Material(
      color: scheme.surfaceContainerLow,
      child: SafeArea(
        bottom: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (wide && _keepTabs)
              ListenableBuilder(
                listenable: Listenable.merge(_tabs),
                builder: (context, _) => TabStrip(
                  tabs: _tabs,
                  active: t,
                  onSelect: _show,
                  onClose: _closeTab,
                  onNew: () => _openInNewTab(null),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 6, 6, 6),
              child: Row(
                children: [
                  KitBackButton(close: true, tooltip: 'Close Browser Mode', onPressed: () => Navigator.of(context).pop()),
                  if (wide) ...[
                    IconButton(tooltip: 'Back', onPressed: _canGoBack(t) ? _back : null, icon: const Icon(Icons.arrow_back_rounded)),
                    IconButton(tooltip: 'Forward', onPressed: t.canGoForward ? () => t.controller?.goForward() : null, icon: const Icon(Icons.arrow_forward_rounded)),
                    if (_keepTabs) IconButton(tooltip: 'Home', onPressed: _goHome, icon: const Icon(Icons.home_rounded)),
                  ],
                  const SizedBox(width: 4),
                  Expanded(
                    child: BrowserAddressBar(
                      controller: _address,
                      focusNode: _addressFocus,
                      tab: t,
                      onSubmitted: _go,
                      onReload: _reloadOrStop,
                    ),
                  ),
                  if (_suggesting)
                    TextButton(onPressed: () => _addressFocus.unfocus(), child: const Text('Cancel'))
                  else ...[
                    if (!t.onStart) _ShieldButton(tab: t, on: _blocks(t), onPressed: () => _showShield(t)),
                    if (wide) ...[
                      const SizedBox(width: 4),
                      MediaButton(
                        size: 40,
                        count: t.sniffer.found.length + t.sniffer.images.length,
                        busy: _grabbing,
                        onPressed: t.onStart ? null : () => _showMedia(t),
                      ),
                      const SizedBox(width: 4),
                    ],
                    menu,
                  ],
                ],
              ),
            ),
            SizedBox(
              height: 3,
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 200),
                opacity: t.loading && !t.onStart ? 1 : 0,
                child: GradientProgressBar(value: t.progress, height: 3, wavy: false),
              ),
            ),
          ],
        ),
      ),
    );

    final switcher = Positioned.fill(
      child: Material(
        color: scheme.surface,
        child: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
                child: Text(
                  _tabs.length == 1 ? '1 tab' : '${_tabs.length} tabs',
                  style: theme.textTheme.headlineSmall,
                ),
              ),
              Expanded(
                child: ListenableBuilder(
                  listenable: Listenable.merge(_tabs),
                  builder: (context, _) => TabSwitcher(
                    tabs: _tabs,
                    active: t,
                    canReopen: data.closed.isNotEmpty,
                    onSelect: _show,
                    onClose: _closeTab,
                    onNew: () => _openInNewTab(null),
                    onCloseAll: _closeAll,
                    onReopen: _reopenClosed,
                    onDone: () => setState(() => _showTabs = false),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    return PopScope(
      canPop: !(_showTabs || _suggesting || t.finding || _canGoBack(t)),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        body: Stack(
          children: [
            Column(
              children: [
                top,
                Expanded(
                  // Touches on the page (see BrowserTab.lastTouch); the page
                  // still gets them.
                  child: Listener(
                    behavior: HitTestBehavior.translucent,
                    onPointerDown: (_) {
                      final t = _activeTab;
                      if (t != null && !t.onStart && !_suggesting) t.lastTouch = DateTime.now();
                    },
                    child: pages,
                  ),
                ),
                if (t.finding) FindBar(key: ValueKey('find-${t.id}'), tab: t, onClose: _closeFind),
                // While typing, the keyboard needs the room.
                if (!wide && _keepTabs && !_suggesting && !keyboard)
                  BrowserToolbar(
                    tab: t,
                    tabCount: _tabs.length,
                    grabbing: _grabbing,
                    onBack: _canGoBack(t) ? _back : null,
                    onForward: t.canGoForward ? () => t.controller?.goForward() : null,
                    onMedia: () => _showMedia(t),
                    onTabs: _openSwitcher,
                    onHome: _goHome,
                  ),
                if (!wide && !_keepTabs && !_suggesting && !keyboard)
                  // The YouTube view's single page: back and the media button.
                  _SinglePageBar(
                    tab: t,
                    grabbing: _grabbing,
                    onBack: _canGoBack(t) ? _back : null,
                    onMedia: () => _showMedia(t),
                  ),
              ],
            ),
            if (_showTabs) switcher,
          ],
        ),
      ),
    );
  }
}

/// The shield in the address bar: ads blocked here (and how many).
class _ShieldButton extends StatelessWidget {
  const _ShieldButton({required this.tab, required this.on, required this.onPressed});

  final BrowserTab tab;
  final bool on;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return IconButton(
      tooltip: on ? 'Ads blocked: ${tab.blocked}' : 'Ads allowed here',
      onPressed: onPressed,
      icon: Badge(
        isLabelVisible: on && tab.blocked > 0,
        label: Text(tab.blocked > 99 ? '99+' : '${tab.blocked}'),
        child: Icon(
          on ? Icons.shield_rounded : Icons.remove_moderator_outlined,
          color: on ? scheme.primary : scheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

/// The bottom bar of the single-page browser (the YouTube view's).
class _SinglePageBar extends StatelessWidget {
  const _SinglePageBar({required this.tab, required this.grabbing, required this.onBack, required this.onMedia});

  final BrowserTab tab;
  final bool grabbing;
  final VoidCallback? onBack;
  final VoidCallback onMedia;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        border: Border(top: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.4))),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 64,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              IconButton(tooltip: 'Back', onPressed: onBack, icon: const Icon(Icons.arrow_back_rounded)),
              MediaButton(count: tab.sniffer.found.length + tab.sniffer.images.length, busy: grabbing, onPressed: onMedia),
              IconButton(
                tooltip: 'Forward',
                onPressed: tab.canGoForward ? () => tab.controller?.goForward() : null,
                icon: const Icon(Icons.arrow_forward_rounded),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
