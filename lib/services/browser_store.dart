import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// A page in the bookmarks or the browsing history.
@immutable
class BrowserEntry {
  const BrowserEntry({required this.url, required this.title, required this.time, this.icon});

  final String url;
  final String title;
  final DateTime time;

  /// The page's favicon address, once known.
  final String? icon;

  /// The title, or the site's address without one.
  String get label => title.trim().isNotEmpty ? title.trim() : (Uri.tryParse(url)?.host ?? url);

  BrowserEntry copyWith({String? title, DateTime? time, String? icon}) =>
      BrowserEntry(url: url, title: title ?? this.title, time: time ?? this.time, icon: icon ?? this.icon);

  Map<String, dynamic> toJson() => {'u': url, 't': title, 'at': time.millisecondsSinceEpoch, if (icon != null) 'i': icon};

  static BrowserEntry? fromJson(Object? j) {
    if (j is! Map) return null;
    final url = j['u'], title = j['t'], at = j['at'], icon = j['i'];
    if (url is! String || url.isEmpty) return null;
    return BrowserEntry(
      url: url,
      title: title is String ? title : '',
      time: DateTime.fromMillisecondsSinceEpoch(at is int ? at : 0),
      icon: icon is String && icon.isNotEmpty ? icon : null,
    );
  }
}

/// A tab as it's saved: its page (empty for the start page), title and
/// favicon.
@immutable
class SavedTab {
  const SavedTab({required this.url, this.title = '', this.desktop = false, this.icon});

  final String url;
  final String title;
  final bool desktop;
  final String? icon;

  Map<String, dynamic> toJson() => {'u': url, 't': title, if (desktop) 'd': true, if (icon != null) 'i': icon};

  static SavedTab? fromJson(Object? j) {
    if (j is! Map) return null;
    final url = j['u'];
    if (url is! String) return null;
    final title = j['t'], icon = j['i'];
    return SavedTab(
      url: url,
      title: title is String ? title : '',
      desktop: j['d'] == true,
      icon: icon is String && icon.isNotEmpty ? icon : null,
    );
  }
}

/// Browser Mode's bookmarks, browsing history and open tabs, kept as JSON
/// files in the app's support folder. There's no private browsing: every
/// page visited goes in the history, which Settings → Browser clears.
class BrowserStore extends ChangeNotifier {
  BrowserStore({Future<Directory> Function()? folder}) : _folder = folder ?? _defaultFolder;

  final Future<Directory> Function() _folder;

  static Future<Directory> _defaultFolder() async => Directory(p.join((await getApplicationSupportDirectory()).path, 'browser'));

  /// Most visited pages kept.
  static const historyLimit = 1500;

  /// Tabs closed lately that can be opened again.
  static const closedLimit = 15;

  final List<BrowserEntry> _bookmarks = [];
  final List<BrowserEntry> _history = [];
  final List<SavedTab> _tabs = [];
  int _activeTab = 0;

  /// Closed tabs, the latest last (kept while the app runs).
  final List<SavedTab> closed = [];

  List<BrowserEntry> get bookmarks => List.unmodifiable(_bookmarks);

  /// Newest first; one entry per address.
  List<BrowserEntry> get history => List.unmodifiable(_history);

  List<SavedTab> get tabs => List.unmodifiable(_tabs);
  int get activeTab => _activeTab;

  Future<void>? _loading;

  /// Reads the files once (later calls wait for the same read).
  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    try {
      final dir = await _folder();
      List<Object?> read(String name) {
        final f = File(p.join(dir.path, name));
        if (!f.existsSync()) return const [];
        final data = jsonDecode(f.readAsStringSync());
        return data is List ? data : (data is Map && data['tabs'] is List ? [data] : const []);
      }

      _bookmarks.addAll(read('bookmarks.json').map(BrowserEntry.fromJson).whereType<BrowserEntry>());
      _history.addAll(read('history.json').map(BrowserEntry.fromJson).whereType<BrowserEntry>());
      final session = read('tabs.json');
      if (session.isNotEmpty && session.first is Map) {
        final m = session.first as Map;
        _tabs.addAll((m['tabs'] as List).map(SavedTab.fromJson).whereType<SavedTab>());
        final active = m['active'];
        _activeTab = active is int ? active.clamp(0, _tabs.isEmpty ? 0 : _tabs.length - 1) : 0;
      }
    } catch (e) {
      debugPrint('Browser data could not be read: $e');
    }
    notifyListeners();
  }

  // ───── Bookmarks ─────

  bool isBookmarked(String url) => _bookmarks.any((b) => b.url == url);

  /// Adds [url] to the bookmarks, or takes it out; returns whether it's
  /// bookmarked now.
  bool toggleBookmark(String url, String title, {String? icon}) {
    final had = _bookmarks.indexWhere((b) => b.url == url);
    if (had >= 0) {
      _bookmarks.removeAt(had);
    } else {
      _bookmarks.insert(0, BrowserEntry(url: url, title: title, time: DateTime.now(), icon: icon));
    }
    _changed('bookmarks.json', _bookmarks);
    return had < 0;
  }

  void removeBookmark(String url) {
    _bookmarks.removeWhere((b) => b.url == url);
    _changed('bookmarks.json', _bookmarks);
  }

  void renameBookmark(String url, String title) {
    final i = _bookmarks.indexWhere((b) => b.url == url);
    if (i < 0) return;
    _bookmarks[i] = _bookmarks[i].copyWith(title: title);
    _changed('bookmarks.json', _bookmarks);
  }

  // ───── History ─────

  /// Only real pages go in the history (not blank pages or local files).
  static bool remembers(String url) => url.startsWith('http://') || url.startsWith('https://');

  /// A visit to [url]: it moves to the top of the history.
  void addVisit(String url, String title, {String? icon}) {
    if (!remembers(url)) return;
    final i = _history.indexWhere((h) => h.url == url);
    final keep = i >= 0 && title.trim().isEmpty ? _history[i].title : title;
    final keepIcon = icon ?? (i >= 0 ? _history[i].icon : null);
    if (i >= 0) _history.removeAt(i);
    _history.insert(0, BrowserEntry(url: url, title: keep, time: DateTime.now(), icon: keepIcon));
    if (_history.length > historyLimit) _history.removeRange(historyLimit, _history.length);
    _changed('history.json', _history);
  }

  /// The page's title arrived after the visit was noted.
  void updateTitle(String url, String title) {
    if (title.trim().isEmpty) return;
    final i = _history.indexWhere((h) => h.url == url);
    if (i < 0 || _history[i].title == title) return;
    _history[i] = _history[i].copyWith(title: title);
    _changed('history.json', _history);
  }

  /// The page's favicon was found: its history entry and bookmark get it.
  void updateIcon(String url, String icon) {
    var changed = false;
    for (final list in [_history, _bookmarks]) {
      final i = list.indexWhere((e) => e.url == url);
      if (i < 0 || list[i].icon == icon) continue;
      list[i] = list[i].copyWith(icon: icon);
      changed = true;
    }
    if (!changed) return;
    notifyListeners();
    _write('history.json', [for (final e in _history) e.toJson()]);
    _write('bookmarks.json', [for (final e in _bookmarks) e.toJson()]);
  }

  void removeVisit(String url) {
    _history.removeWhere((h) => h.url == url);
    _changed('history.json', _history);
  }

  void clearHistory() {
    _history.clear();
    _changed('history.json', _history);
  }

  /// Bookmarks, then visited pages, whose address or title has [query].
  List<BrowserEntry> matches(String query, {int limit = 6}) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return const [];
    bool hit(BrowserEntry e) => e.url.toLowerCase().contains(q) || e.title.toLowerCase().contains(q);
    final seen = <String>{};
    return [
      for (final e in [..._bookmarks.where(hit), ..._history.where(hit)])
        if (seen.add(e.url)) e,
    ].take(limit).toList();
  }

  // ───── Tabs ─────

  /// The open tabs, saved so they come back next time.
  void saveTabs(List<SavedTab> tabs, int active) {
    _tabs
      ..clear()
      ..addAll(tabs);
    _activeTab = tabs.isEmpty ? 0 : active.clamp(0, tabs.length - 1);
    _write('tabs.json', {'tabs': [for (final t in _tabs) t.toJson()], 'active': _activeTab});
  }

  void noteClosed(SavedTab tab) {
    closed.add(tab);
    if (closed.length > closedLimit) closed.removeAt(0);
  }

  // ───── Files ─────

  void _changed(String file, List<BrowserEntry> list) {
    notifyListeners();
    _write(file, [for (final e in list) e.toJson()]);
  }

  final Map<String, Object> _pending = {};
  Timer? _flush;

  /// Writes [file] a moment later (pages load in bursts).
  void _write(String file, Object data) {
    _pending[file] = data;
    _flush?.cancel();
    _flush = Timer(const Duration(milliseconds: 800), flush);
  }

  /// Writes what's waiting now.
  Future<void> flush() async {
    _flush?.cancel();
    if (_pending.isEmpty) return;
    final pending = Map.of(_pending);
    _pending.clear();
    try {
      final dir = await _folder();
      if (!dir.existsSync()) dir.createSync(recursive: true);
      for (final e in pending.entries) {
        final f = File(p.join(dir.path, e.key));
        final tmp = File('${f.path}.tmp');
        await tmp.writeAsString(jsonEncode(e.value), flush: true);
        await tmp.rename(f.path);
      }
    } catch (e) {
      debugPrint('Browser data could not be saved: $e');
    }
  }
}
