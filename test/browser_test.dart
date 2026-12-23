import 'dart:io';

import 'package:fetchnet/features/browser/browser_chrome.dart';
import 'package:fetchnet/features/browser/browser_tab.dart';
import 'package:fetchnet/services/browser_settings.dart';
import 'package:fetchnet/services/browser_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('Browser settings', () {
    late BrowserSettings s;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      s = BrowserSettings(await SharedPreferences.getInstance());
    });

    test('searches with DuckDuckGo unless another engine is picked', () async {
      expect(s.engine, SearchEngine.duckDuckGo);
      expect(s.searchUrl('cat videos & more'), 'https://duckduckgo.com/?q=cat+videos+%26+more');
      await s.setEngine(SearchEngine.google);
      expect(s.searchUrl('x'), 'https://www.google.com/search?q=x');
      expect(s.engineName, 'Google');
    });

    test('a custom engine needs an http(s) address with %s', () async {
      expect(BrowserSettings.isValidTemplate('https://example.com/search?q=%s'), isTrue);
      expect(BrowserSettings.isValidTemplate('https://example.com/search'), isFalse);
      expect(BrowserSettings.isValidTemplate('ftp://example.com/?q=%s'), isFalse);
      expect(BrowserSettings.isValidTemplate('%s'), isFalse);

      // Picked without an address: DuckDuckGo stays.
      await s.setEngine(SearchEngine.custom);
      expect(s.engine, SearchEngine.duckDuckGo);

      await s.setCustomSearch('https://search.example.org/find?words=%s');
      expect(s.engine, SearchEngine.custom);
      expect(s.searchUrl('a b'), 'https://search.example.org/find?words=a+b');
      expect(s.engineHome, 'https://search.example.org/');
      expect(s.engineName, 'Example');
      expect(s.suggestUrl('a'), isNull);
    });

    test('each engine shows its full logo, in a version that reads on light and dark pages', () {
      // Google: its own light-text logo on dark pages.
      expect(SearchEngine.google.mark(dark: false)!.$1, contains('googlelogo_color'));
      expect(SearchEngine.google.mark(dark: true), (SearchEngine.google.wordmarkDark!, false));
      // DuckDuckGo: its name (with the duck beside it), in white on dark pages.
      expect(SearchEngine.duckDuckGo.mark(dark: true), (SearchEngine.duckDuckGo.wordmark!, true));
      expect(SearchEngine.duckDuckGo.iconBesideWordmark, isTrue);
      // Brave: only a white logo, so light pages show the icon and name.
      expect(SearchEngine.brave.mark(dark: false), isNull);
      expect(SearchEngine.brave.mark(dark: true)!.$2, isFalse);
      expect(SearchEngine.custom.mark(dark: false), isNull);
      for (final e in SearchEngine.values) {
        for (final u in [e.icon, e.wordmark, e.wordmarkDark].whereType<String>()) {
          expect(Uri.parse(u).scheme, 'https', reason: '${e.name}: $u');
          expect(u.toLowerCase().endsWith('.svg'), isFalse, reason: 'pictures, not SVG: $u');
        }
      }
    });

    test('a custom engine keeps its site and name even when another is chosen', () async {
      await s.setCustomSearch('https://www.findit.example/s?q=%s');
      await s.setEngine(SearchEngine.bing);
      expect(s.customHome, 'https://www.findit.example/');
      expect(s.customName, 'Findit');
      expect(s.engineName, 'Bing');
    });

    test('suggestions follow the setting and the engine', () async {
      expect(s.suggestUrl('hi'), 'https://duckduckgo.com/ac/?q=hi&type=list');
      await s.setSuggestions(false);
      expect(s.suggestUrl('hi'), isNull);
      await s.setSuggestions(true);
      await s.setEngine(SearchEngine.startpage);
      expect(s.suggestUrl('hi'), isNull);
    });

    test('the home page falls back to the start page without an address', () async {
      expect(s.home, BrowserHome.start);
      await s.setHome(BrowserHome.custom);
      expect(s.home, BrowserHome.start);
      await s.setHomeUrl('https://example.com');
      expect(s.home, BrowserHome.custom);
      expect(s.homeUrl, 'https://example.com');
    });

    test('ad blocking keeps the old Extra Settings choice, and allows sites one by one', () async {
      SharedPreferences.setMockInitialValues({'extra.browser.block_ads': false});
      final old = BrowserSettings(await SharedPreferences.getInstance());
      expect(old.blockAds, isFalse);

      expect(s.blockAds, isTrue);
      await s.setAdsAllowed('example.com', true);
      await s.setAdsAllowed('abc.org', true);
      expect(s.adsAllowedSites, ['abc.org', 'example.com']);
      expect(s.adsAllowedOn('example.com'), isTrue);
      expect(s.adsAllowedOn(''), isFalse);
      await s.setAdsAllowed('example.com', false);
      expect(s.adsAllowedSites, ['abc.org']);
    });
  });

  group('Browser store', () {
    late Directory dir;
    BrowserStore store() => BrowserStore(folder: () async => dir);

    setUp(() => dir = Directory.systemTemp.createTempSync('fetchnet_browser_'));
    tearDown(() => dir.deleteSync(recursive: true));

    test('history keeps one entry per page, newest first, and only web pages', () {
      final s = store();
      s.addVisit('https://a.com/', 'A');
      s.addVisit('https://b.com/', 'B');
      s.addVisit('https://a.com/', '');
      s.addVisit('about:blank', 'Blank');
      expect(s.history.map((e) => e.url), ['https://a.com/', 'https://b.com/']);
      // A visit without a title keeps the one it had.
      expect(s.history.first.title, 'A');
      s.updateTitle('https://b.com/', 'Bee');
      expect(s.history.last.title, 'Bee');
      s.removeVisit('https://a.com/');
      expect(s.history.single.url, 'https://b.com/');
    });

    test('bookmarks toggle, and come first in matches', () {
      final s = store();
      expect(s.toggleBookmark('https://news.example.com/', 'News'), isTrue);
      expect(s.isBookmarked('https://news.example.com/'), isTrue);
      s.addVisit('https://example.com/news', 'More news');
      s.addVisit('https://news.example.com/', 'News');
      final m = s.matches('news');
      expect(m.map((e) => e.url), ['https://news.example.com/', 'https://example.com/news']);
      expect(s.toggleBookmark('https://news.example.com/', 'News'), isFalse);
      expect(s.bookmarks, isEmpty);
      expect(s.matches(''), isEmpty);
    });

    test('bookmarks, history and tabs are saved and read back', () async {
      final s = store();
      s.toggleBookmark('https://a.com/', 'A');
      s.addVisit('https://b.com/', 'B');
      s.saveTabs(const [SavedTab(url: ''), SavedTab(url: 'https://c.com/', title: 'C', desktop: true)], 1);
      await s.flush();

      final again = store();
      await again.load();
      expect(again.bookmarks.single.label, 'A');
      expect(again.history.single.url, 'https://b.com/');
      expect(again.tabs.map((t) => t.url), ['', 'https://c.com/']);
      expect(again.tabs.last.desktop, isTrue);
      expect(again.activeTab, 1);
    });

    test('favicons are kept with history, bookmarks and tabs', () async {
      final s = store();
      s.addVisit('https://a.com/', 'A');
      s.toggleBookmark('https://a.com/', 'A');
      s.updateIcon('https://a.com/', 'https://a.com/icon.png');
      expect(s.history.single.icon, 'https://a.com/icon.png');
      expect(s.bookmarks.single.icon, 'https://a.com/icon.png');
      // A later visit without an icon keeps the one known.
      s.addVisit('https://a.com/', 'A');
      expect(s.history.single.icon, 'https://a.com/icon.png');
      s.saveTabs(const [SavedTab(url: 'https://a.com/', icon: 'https://a.com/icon.png')], 0);
      await s.flush();

      final again = store();
      await again.load();
      expect(again.history.single.icon, 'https://a.com/icon.png');
      expect(again.bookmarks.single.icon, 'https://a.com/icon.png');
      expect(again.tabs.single.icon, 'https://a.com/icon.png');
      expect(BrowserTab.fromSaved(1, again.tabs.single).icon, 'https://a.com/icon.png');
    });

    test('closed tabs are remembered up to a limit', () {
      final s = store();
      for (var i = 0; i < BrowserStore.closedLimit + 3; i++) {
        s.noteClosed(SavedTab(url: 'https://$i.com/'));
      }
      expect(s.closed.length, BrowserStore.closedLimit);
      expect(s.closed.last.url, 'https://${BrowserStore.closedLimit + 2}.com/');
    });
  });

  group('Browser tabs', () {
    test('a new tab is on the start page; ads pause only on their site', () {
      final t = BrowserTab(id: 1);
      expect(t.onStart, isTrue);
      expect(t.label, 'New tab');

      final page = BrowserTab(id: 2, url: 'https://www.example.com/video', onStart: false);
      expect(page.onStart, isFalse);
      expect(page.site, 'example.com');
      page.pausedSite = page.site;
      expect(page.adsPaused, isTrue);
      page.url = 'https://other.org/';
      expect(page.adsPaused, isFalse);
      page.dispose();
      t.dispose();
    });
  });

  test('search suggestions read OpenSearch and DuckDuckGo answers', () {
    expect(parseSearchSuggestions('["cat", ["cat videos", "cat food"]]'), ['cat videos', 'cat food']);
    expect(parseSearchSuggestions('[{"phrase": "dog"}, {"phrase": "dog park"}]'), ['dog', 'dog park']);
    expect(parseSearchSuggestions('{}'), isEmpty);
  });
}
