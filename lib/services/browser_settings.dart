import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The search engines Browser Mode offers. [search] and [suggest] are
/// address templates: `%s` is the query.
enum SearchEngine {
  duckDuckGo(
    'DuckDuckGo',
    search: 'https://duckduckgo.com/?q=%s',
    suggest: 'https://duckduckgo.com/ac/?q=%s&type=list',
    home: 'https://duckduckgo.com/',
    icon: 'https://duckduckgo.com/static-assets/favicons/DDG-iOS-icon_152x152.png',
    wordmark: '$_commons/e/e0/DuckDuckGo_wordmark.svg/960px-DuckDuckGo_wordmark.svg.png',
    tintDark: true,
    iconBesideWordmark: true,
    color: Color(0xFFDE5833),
  ),
  google(
    'Google',
    search: 'https://www.google.com/search?q=%s',
    suggest: 'https://suggestqueries.google.com/complete/search?client=firefox&q=%s',
    home: 'https://www.google.com/',
    icon: 'https://www.google.com/images/branding/googleg/1x/googleg_standard_color_128dp.png',
    wordmark: 'https://www.google.com/images/branding/googlelogo/2x/googlelogo_color_272x92dp.png',
    wordmarkDark: 'https://www.google.com/images/branding/googlelogo/2x/googlelogo_light_color_272x92dp.png',
    color: Color(0xFF4285F4),
  ),
  bing(
    'Bing',
    search: 'https://www.bing.com/search?q=%s',
    suggest: 'https://api.bing.com/osjson.aspx?query=%s',
    home: 'https://www.bing.com/',
    icon: 'https://www.bing.com/sa/simg/favicon-trans-bg-blue-mg-png.png',
    wordmark: '$_commons/e/e8/Microsoft_Bing_logo.svg/960px-Microsoft_Bing_logo.svg.png',
    color: Color(0xFF0C8484),
  ),
  brave(
    'Brave Search',
    search: 'https://search.brave.com/search?q=%s',
    suggest: 'https://search.brave.com/api/suggest?q=%s',
    home: 'https://search.brave.com/',
    // Only a white logo (for dark pages); light pages show the icon and name.
    wordmarkDark: '$_commons/f/f7/Brave_Search_white_logo.svg/960px-Brave_Search_white_logo.svg.png',
    color: Color(0xFFFB542B),
  ),
  startpage(
    'Startpage',
    search: 'https://www.startpage.com/sp/search?query=%s',
    home: 'https://www.startpage.com/',
    icon: 'https://www.startpage.com/favicon.ico',
    wordmark: '$_commons/3/36/Startpage_logo_%282021%29.svg/960px-Startpage_logo_%282021%29.svg.png',
    tintDark: true,
    color: Color(0xFF6573FF),
  ),
  ecosia(
    'Ecosia',
    search: 'https://www.ecosia.org/search?q=%s',
    suggest: 'https://ac.ecosia.org/autocomplete?q=%s&type=list',
    home: 'https://www.ecosia.org/',
    icon: 'https://www.ecosia.org/favicon.ico',
    wordmark: '$_commons/6/6b/Logo_Ecosia_2022.svg/960px-Logo_Ecosia_2022.svg.png',
    color: Color(0xFF36A55C),
  ),

  /// An address of the user's own, with `%s` for the query.
  custom('Custom', search: '', home: '', color: Color(0xFF7C3AED));

  const SearchEngine(
    this.label, {
    required this.search,
    required this.home,
    required this.color,
    this.suggest,
    this.icon,
    this.wordmark,
    this.wordmarkDark,
    this.tintDark = false,
    this.iconBesideWordmark = false,
  });

  final String label;
  final String search;
  final String home;

  /// Search suggestions (OpenSearch JSON), where the engine offers them.
  final String? suggest;

  /// The engine's square icon (else the icons its home page names).
  final String? icon;

  /// Its full logo with the name, for the start page; [wordmarkDark] on
  /// dark pages (else [wordmark], in white when [tintDark]). Without one,
  /// the start page shows the icon and the name. Fetched once and kept.
  final String? wordmark;
  final String? wordmarkDark;
  final bool tintDark;

  /// The logo is the name alone: the icon goes beside it.
  final bool iconBesideWordmark;

  /// The lettered tile shown until (or instead of) the icon.
  final Color color;

  /// The full logo for a light or dark page, and whether it's tinted white.
  (String, bool)? mark({required bool dark}) {
    if (!dark) return wordmark == null ? null : (wordmark!, false);
    if (wordmarkDark != null) return (wordmarkDark!, false);
    return wordmark == null ? null : (wordmark!, tintDark);
  }
}

/// Wikimedia Commons' pictures of the logos, drawn at 960 pixels wide.
const _commons = 'https://upload.wikimedia.org/wikipedia/commons/thumb';

/// What a new tab opens.
enum BrowserHome {
  /// FetchNet's start page: the search engine's logo, a search box and
  /// shortcuts.
  start('Start page', 'Search box, your sites and bookmarks'),
  blank('Blank page', 'An empty page'),
  custom('A page of your choice', 'Any address');

  const BrowserHome(this.label, this.detail);

  final String label;
  final String detail;
}

/// Settings → Browser: search engine, home page, ad blocking and how tabs
/// behave. Kept in SharedPreferences; listeners hear about every change.
class BrowserSettings extends ChangeNotifier {
  BrowserSettings(this._prefs);

  final SharedPreferences _prefs;

  static const _kEngine = 'browser.search_engine';
  static const _kCustomSearch = 'browser.search_custom';
  static const _kHome = 'browser.home';
  static const _kHomeUrl = 'browser.home_url';
  static const _kSuggestions = 'browser.suggestions';
  static const _kRestoreTabs = 'browser.restore_tabs';
  static const _kDesktop = 'browser.desktop_default';
  // Kept from when it lived in Extra Settings, so the choice carries over.
  static const _kBlockAds = 'extra.browser.block_ads';
  static const _kAdsAllowed = 'browser.ads_allowed_sites';

  // ───── Search ─────

  SearchEngine get engine {
    final e = SearchEngine.values.asNameMap()[_prefs.getString(_kEngine)] ?? SearchEngine.duckDuckGo;
    // A custom engine without an address isn't usable.
    return e == SearchEngine.custom && customSearch == null ? SearchEngine.duckDuckGo : e;
  }

  Future<void> setEngine(SearchEngine e) => _set(() => _prefs.setString(_kEngine, e.name));

  /// The custom engine's address (with `%s`), if one was set.
  String? get customSearch {
    final v = _prefs.getString(_kCustomSearch);
    return v == null || !isValidTemplate(v) ? null : v;
  }

  Future<void> setCustomSearch(String template) => _set(() async {
        await _prefs.setString(_kCustomSearch, template.trim());
        return _prefs.setString(_kEngine, SearchEngine.custom.name);
      });

  /// An http(s) address with `%s` where the query goes.
  static bool isValidTemplate(String v) {
    final t = v.trim();
    final uri = Uri.tryParse(t.replaceAll('%s', 'q'));
    return t.contains('%s') && uri != null && (uri.scheme == 'https' || uri.scheme == 'http') && uri.host.contains('.');
  }

  /// The engine's results page for [query].
  String searchUrl(String query) {
    final template = engine == SearchEngine.custom ? customSearch! : engine.search;
    return template.replaceAll('%s', Uri.encodeQueryComponent(query.trim()));
  }

  /// The engine's suggestions address for [query], or `null` when it has
  /// none or suggestions are off.
  String? suggestUrl(String query) {
    final template = engine.suggest;
    if (!suggestions || template == null) return null;
    return template.replaceAll('%s', Uri.encodeQueryComponent(query.trim()));
  }

  /// The engine's own site (its icon comes from there).
  String get engineHome => engine == SearchEngine.custom ? customHome : engine.home;

  /// The engine's name; a custom one is named after its site.
  String get engineName => engine == SearchEngine.custom ? customName : engine.label;

  /// The custom engine's site (whether or not it's the one chosen).
  String get customHome {
    final template = customSearch;
    final uri = template == null ? null : Uri.tryParse(template.replaceAll('%s', ''));
    return uri == null || uri.host.isEmpty ? '' : Uri(scheme: uri.scheme, host: uri.host, path: '/').toString();
  }

  /// The custom engine's name, after its site ("Search" without one).
  String get customName {
    final host = Uri.tryParse(customHome)?.host ?? '';
    final parts = host.split('.')..removeWhere((p) => p == 'www' || p == 'search');
    final name = parts.isEmpty ? 'Search' : parts.first;
    return name.isEmpty ? 'Search' : name[0].toUpperCase() + name.substring(1);
  }

  /// Suggestions from the search engine while typing in the address bar
  /// (what is typed is sent to it as it's typed).
  bool get suggestions => _prefs.getBool(_kSuggestions) ?? true;
  Future<void> setSuggestions(bool v) => _set(() => _prefs.setBool(_kSuggestions, v));

  // ───── Home page ─────

  BrowserHome get home {
    final h = BrowserHome.values.asNameMap()[_prefs.getString(_kHome)] ?? BrowserHome.start;
    return h == BrowserHome.custom && homeUrl == null ? BrowserHome.start : h;
  }

  Future<void> setHome(BrowserHome h) => _set(() => _prefs.setString(_kHome, h.name));

  String? get homeUrl {
    final v = _prefs.getString(_kHomeUrl);
    return v == null || v.isEmpty ? null : v;
  }

  Future<void> setHomeUrl(String url) => _set(() async {
        await _prefs.setString(_kHomeUrl, url.trim());
        return _prefs.setString(_kHome, BrowserHome.custom.name);
      });

  // ───── Tabs ─────

  /// Tabs come back when Browser Mode opens again (also after a restart).
  bool get restoreTabs => _prefs.getBool(_kRestoreTabs) ?? true;
  Future<void> setRestoreTabs(bool v) => _set(() => _prefs.setBool(_kRestoreTabs, v));

  /// New tabs ask for sites' desktop versions (phones and tablets).
  bool get desktopByDefault => _prefs.getBool(_kDesktop) ?? false;
  Future<void> setDesktopByDefault(bool v) => _set(() => _prefs.setBool(_kDesktop, v));

  // ───── Ads ─────

  /// Ads, trackers and pop-ups of the sites Browser Mode opens are blocked.
  bool get blockAds => _prefs.getBool(_kBlockAds) ?? true;
  Future<void> setBlockAds(bool v) => _set(() => _prefs.setBool(_kBlockAds, v));

  /// Sites (`example.com`) always allowed to show ads.
  List<String> get adsAllowedSites => _prefs.getStringList(_kAdsAllowed) ?? const [];

  bool adsAllowedOn(String site) => site.isNotEmpty && adsAllowedSites.contains(site);

  Future<void> setAdsAllowed(String site, bool allowed) => _set(() {
        final list = [...adsAllowedSites]..remove(site);
        if (allowed && site.isNotEmpty) list.add(site);
        list.sort();
        return _prefs.setStringList(_kAdsAllowed, list);
      });

  Future<void> _set(Future<bool> Function() write) async {
    await write();
    notifyListeners();
  }
}
