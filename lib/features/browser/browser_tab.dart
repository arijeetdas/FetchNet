import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../../services/browser_store.dart';
import 'ad_blocker.dart';
import 'media_sniffer.dart';

/// One tab of Browser Mode: its page, its web view while it has one, the
/// media found on it, and its own settings (desktop view, ads paused).
///
/// Only a few tabs keep a live web view (they're heavy on phones); the
/// others sleep with just their address and load it again when shown.
class BrowserTab extends ChangeNotifier {
  BrowserTab({required this.id, this.url = '', this.title, this.desktop = false, bool onStart = true})
      : _onStart = onStart || url.isEmpty;

  /// A tab saved last time (asleep until it's shown).
  factory BrowserTab.fromSaved(int id, SavedTab saved) =>
      BrowserTab(id: id, url: saved.url, title: saved.title, desktop: saved.desktop, onStart: saved.url.isEmpty)..icon = saved.icon;

  final int id;

  /// The page shown (or that will be, once the tab wakes): empty while the
  /// tab has never left the start page.
  String url;
  String? title;

  /// The start page is showing over the tab (a new tab, or Home pressed;
  /// the page under it is kept, so Back returns to it).
  bool get onStart => _onStart;
  bool _onStart;

  set onStart(bool v) {
    if (v == _onStart) return;
    _onStart = v;
    notifyListeners();
  }

  /// Sites' desktop versions (phones).
  bool desktop;

  /// The tab's first page was opened from the start page: Back from it
  /// shows the start page again (as in Chrome), not nothing.
  bool fromStart = false;

  /// The start page shows because Home was pressed over a page: Back
  /// returns to that page. (Reached by Back, the next Back leaves.)
  bool homeOverPage = false;

  /// The tab a link opened this one from: Back with nowhere left to go
  /// closes this tab and returns there.
  int? opener;

  /// The site ad blocking is paused for in this tab (until the tab leaves
  /// it, or closes).
  String? pausedSite;

  bool get adsPaused => pausedSite != null && pausedSite == site;

  /// Asked for while the web view was set aside (the start page showed):
  /// loaded once it's back.
  String? pendingUrl;

  /// Desktop view switched while the web view was set aside.
  bool desktopChanged = false;

  /// When the page was last touched: a redirect soon after (a search
  /// result's link goes through the engine first) counts as the tap's.
  DateTime lastTouch = DateTime.fromMillisecondsSinceEpoch(0);

  /// Sites whose links stay in this tab ("Stay" to "Open in app?").
  final Set<String> stayedOn = {};

  /// Whether the web view now blocks ads (its settings follow the site).
  bool? blockingApplied;

  /// Ads, trackers and pop-ups blocked on this tab's current site.
  int blocked = 0;

  /// The web view is in the tree (see [BrowserTab]).
  bool live = false;

  /// Goes up each time the tab sleeps: a woken tab gets a new web view
  /// (keyed by it), loading [url].
  int generation = 0;

  /// When the tab was last shown (the oldest live tab sleeps first).
  DateTime lastShown = DateTime.now();

  InAppWebViewController? controller;
  FindInteractionController? find;
  PullToRefreshController? refresh;

  /// Keeps the web view (and its page) while it's out of the widget tree:
  /// on phones only the shown tab's web view is in the tree (see
  /// BrowserScreen).
  InAppWebViewKeepAlive? keepAlive;

  /// The page's favicon: its address, and the picture itself when the web
  /// view hands it over (Android).
  String? icon;
  Uint8List? iconBytes;

  double progress = 1;
  bool canGoBack = false;
  bool canGoForward = false;

  /// A picture of the page for the tab switcher.
  Uint8List? preview;

  late final MediaSniffer sniffer = MediaSniffer(onChanged: notifyListeners);

  /// Find in page: matches and the current one (0-based), once counted.
  int findMatches = 0;
  int findIndex = 0;
  bool finding = false;

  bool get loading => progress < 1;

  String get host => Uri.tryParse(url)?.host ?? '';

  /// `example.com`: what ad blocking is paused or allowed for.
  String get site => url.isEmpty ? '' : AdBlocker.siteOf(url);

  /// The title, the site's address without one, or "New tab".
  String get label {
    if (onStart && url.isEmpty) return 'New tab';
    final t = title?.trim() ?? '';
    if (t.isNotEmpty) return t;
    return host.isNotEmpty ? host : 'New tab';
  }

  SavedTab toSaved() => SavedTab(url: url, title: title ?? '', desktop: desktop, icon: icon);

  /// Lets the tab sleep: its web view goes, its address stays.
  void sleep() {
    final kept = keepAlive;
    keepAlive = null;
    if (kept != null) {
      // Once the web view has left the tree (next frame), never under it.
      SchedulerBinding.instance
        ..addPostFrameCallback((_) => InAppWebViewController.disposeKeepAlive(kept).catchError((_) {}))
        ..scheduleFrame();
    }
    if (live) generation++;
    live = false;
    // A new web view starts from these anyway.
    if (pendingUrl != null) url = pendingUrl!;
    pendingUrl = null;
    desktopChanged = false;
    controller = null;
    find = null;
    refresh = null;
    blockingApplied = null;
    progress = 1;
    finding = false;
    canGoBack = false;
    canGoForward = false;
  }

  /// Something about the tab changed (called by the screen).
  void changed() => notifyListeners();

  bool _disposed = false;
  bool get disposed => _disposed;

  // A closed tab's web view can still report for a moment.
  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    sleep();
    _disposed = true;
    super.dispose();
  }
}
