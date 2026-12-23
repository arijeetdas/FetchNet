import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import '../../core/app_services.dart';
import '../../core/format.dart';
import '../../services/browser_store.dart';
import '../../widgets/app_dialog.dart';
import '../../widgets/brand.dart';
import '../../ui_kit/kit.dart';
import 'browser_tab.dart';
import 'start_page.dart' show SiteFavicon;

// The parts of Browser Mode around the page: address bar and its
// suggestions, the bottom toolbar, the tab strip (wide screens) and the
// find-in-page bar.

/// The address bar: what's open (or what's being typed), a lock for secure
/// pages, and reload / stop at its end.
class BrowserAddressBar extends StatelessWidget {
  const BrowserAddressBar({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.tab,
    required this.onSubmitted,
    required this.onReload,
    this.onTap,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final BrowserTab tab;
  final ValueChanged<String> onSubmitted;
  final VoidCallback onReload;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final start = tab.onStart;
    final secure = tab.url.startsWith('https://');
    return SizedBox(
      height: 46,
      child: TextField(
        controller: controller,
        focusNode: focusNode,
        keyboardType: TextInputType.url,
        textInputAction: TextInputAction.go,
        autocorrect: false,
        enableSuggestions: false,
        onSubmitted: onSubmitted,
        onTap: onTap,
        style: theme.textTheme.bodyMedium,
        decoration: InputDecoration(
          filled: true,
          fillColor: scheme.surfaceContainerHighest.withValues(alpha: 0.7),
          contentPadding: const EdgeInsets.symmetric(horizontal: 14),
          prefixIcon: Icon(
            start ? Icons.search_rounded : (secure ? Icons.lock_rounded : Icons.public_rounded),
            size: 18,
            color: !start && !secure ? scheme.error : null,
          ),
          suffixIcon: start
              ? null
              : IconButton(
                  tooltip: tab.loading ? 'Stop' : 'Reload',
                  onPressed: onReload,
                  icon: Icon(tab.loading ? Icons.close_rounded : Icons.refresh_rounded, size: 20),
                ),
          hintText: 'Search or type an address',
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(999), borderSide: BorderSide.none),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(999), borderSide: BorderSide.none),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(999),
            borderSide: BorderSide(color: scheme.primary, width: 1.4),
          ),
        ),
      ),
    );
  }
}

/// A search engine's suggestions: OpenSearch JSON (`["q", ["a", "b"]]`) or
/// DuckDuckGo's `[{"phrase": "a"}]`. Throws on anything that isn't JSON.
List<String> parseSearchSuggestions(String body) {
  final data = jsonDecode(body);
  if (data is List && data.length > 1 && data[1] is List) return (data[1] as List).whereType<String>().toList();
  if (data is List) return [for (final e in data) if (e is Map && e['phrase'] is String) e['phrase'] as String];
  return const [];
}

/// What the address bar offers while typing: open the address, search for
/// the words, pages from the bookmarks and history, and the search
/// engine's suggestions (when that's on).
class SuggestionsPanel extends StatefulWidget {
  const SuggestionsPanel({
    super.key,
    required this.query,
    required this.onOpen,
    required this.onSearch,
    required this.onFill,
  });

  final String query;
  final ValueChanged<String> onOpen;
  final ValueChanged<String> onSearch;

  /// Puts a suggestion in the address bar to keep typing.
  final ValueChanged<String> onFill;

  @override
  State<SuggestionsPanel> createState() => _SuggestionsPanelState();
}

class _SuggestionsPanelState extends State<SuggestionsPanel> {
  Timer? _debounce;
  List<String> _remote = const [];
  String _asked = '';

  @override
  void initState() {
    super.initState();
    _ask();
  }

  @override
  void didUpdateWidget(SuggestionsPanel old) {
    super.didUpdateWidget(old);
    if (old.query != widget.query) _ask();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _ask() {
    _debounce?.cancel();
    final q = widget.query.trim();
    if (q.isEmpty || extractUrl(q) == q || q.startsWith('http')) {
      if (_remote.isNotEmpty) setState(() => _remote = const []);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 200), () async {
      final url = AppScope.of(context).browser.suggestUrl(q);
      if (url == null) return;
      _asked = q;
      final list = await fetchSuggestions(url);
      if (!mounted || _asked != widget.query.trim()) return;
      setState(() => _remote = list.where((s) => s.toLowerCase() != q.toLowerCase()).take(6).toList());
    });
  }

  /// The search engine's suggestions (OpenSearch JSON, or DuckDuckGo's
  /// `[{phrase}]`); none on any failure.
  static Future<List<String>> fetchSuggestions(String url) async {
    final http = HttpClient()..connectionTimeout = const Duration(seconds: 4);
    try {
      final req = await http.getUrl(Uri.parse(url));
      final res = await req.close().timeout(const Duration(seconds: 4));
      if (res.statusCode != 200) return const [];
      final body = await res.transform(const Utf8Decoder(allowMalformed: true)).join().timeout(const Duration(seconds: 4));
      return parseSearchSuggestions(body);
    } catch (_) {
      return const [];
    } finally {
      http.close(force: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final q = widget.query.trim();
    final url = q.isEmpty ? null : extractUrl(q);
    final data = services.browserData;
    final local = q.isEmpty ? data.history.take(6).toList() : data.matches(q);
    final engine = services.browser.engineName;

    Widget row({required IconData icon, required String title, String? subtitle, required VoidCallback onTap, String? fill}) => ListTile(
          leading: Icon(icon, color: scheme.onSurfaceVariant),
          title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: subtitle == null ? null : Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
          trailing: fill == null
              ? null
              : IconButton(
                  tooltip: 'Edit',
                  onPressed: () => widget.onFill(fill),
                  icon: const Icon(Icons.north_west_rounded, size: 20),
                ),
          onTap: onTap,
        );

    return Material(
      color: scheme.surface,
      child: ListView(
        padding: const EdgeInsets.symmetric(vertical: 6),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: [
          if (url != null) row(icon: Icons.public_rounded, title: url.replaceFirst(RegExp(r'^https?://'), ''), subtitle: 'Open', onTap: () => widget.onOpen(url)),
          if (q.isNotEmpty) row(icon: Icons.search_rounded, title: q, subtitle: 'Search with $engine', onTap: () => widget.onSearch(q)),
          if (local.isNotEmpty) ...[
            if (q.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 10, 18, 4),
                child: Text('RECENT', style: theme.textTheme.labelMedium?.copyWith(color: scheme.onSurfaceVariant, fontWeight: FontWeight.w800, letterSpacing: 1.1)),
              ),
            for (final e in local)
              row(
                icon: data.isBookmarked(e.url) ? Icons.bookmark_rounded : Icons.history_rounded,
                title: e.label,
                subtitle: e.url,
                onTap: () => widget.onOpen(e.url),
                fill: e.url,
              ),
          ],
          for (final s in _remote) row(icon: Icons.search_rounded, title: s, onTap: () => widget.onSearch(s), fill: s),
        ],
      ),
    );
  }
}

/// The phone toolbar: back, forward, the media button in the middle, tabs
/// and home.
class BrowserToolbar extends StatelessWidget {
  const BrowserToolbar({
    super.key,
    required this.tab,
    required this.tabCount,
    required this.grabbing,
    required this.onBack,
    required this.onForward,
    required this.onMedia,
    required this.onTabs,
    required this.onHome,
  });

  final BrowserTab tab;
  final int tabCount;
  final bool grabbing;
  final VoidCallback? onBack;
  final VoidCallback? onForward;
  final VoidCallback onMedia;
  final VoidCallback onTabs;
  final VoidCallback onHome;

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
              IconButton(tooltip: 'Forward', onPressed: onForward, icon: const Icon(Icons.arrow_forward_rounded)),
              MediaButton(count: tab.sniffer.found.length + tab.sniffer.images.length, busy: grabbing, onPressed: tab.onStart ? null : onMedia),
              TabsButton(count: tabCount, onPressed: onTabs),
              IconButton(tooltip: 'Home', onPressed: onHome, icon: const Icon(Icons.home_rounded)),
            ],
          ),
        ),
      ),
    );
  }
}

/// The round media button: what was found on the page, and grabbing it.
class MediaButton extends StatelessWidget {
  const MediaButton({super.key, required this.count, required this.busy, required this.onPressed, this.size = 52});

  final int count;
  final bool busy;
  final VoidCallback? onPressed;
  final double size;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return Tooltip(
      message: count > 0 ? '$count found on this page' : 'Download from this page',
      child: Badge(
        isLabelVisible: count > 0,
        label: Text('$count'),
        offset: const Offset(-2, 2),
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 200),
          opacity: enabled ? 1 : 0.45,
          child: Material(
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: Ink(
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: context.brand.gradient,
                boxShadow: [if (count > 0 && enabled) BoxShadow(color: context.brand.bright.withValues(alpha: 0.45), blurRadius: 16)],
              ),
              child: InkWell(
                onTap: busy ? null : onPressed,
                child: Center(
                  child: busy
                      ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                      : const Icon(Icons.download_rounded, color: Colors.white, size: 26),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The open-tabs count, in a rounded square.
class TabsButton extends StatelessWidget {
  const TabsButton({super.key, required this.count, required this.onPressed});

  final int count;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return IconButton(
      tooltip: count == 1 ? '1 tab' : '$count tabs',
      onPressed: onPressed,
      icon: Container(
        width: 24,
        height: 24,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: scheme.onSurface, width: 2),
        ),
        child: Text(
          count > 99 ? '99+' : '$count',
          style: TextStyle(fontSize: count > 99 ? 7.5 : (count > 9 ? 10 : 12), fontWeight: FontWeight.w900, color: scheme.onSurface),
        ),
      ),
    );
  }
}

/// Wide screens: the tabs side by side above the address bar.
class TabStrip extends StatefulWidget {
  const TabStrip({super.key, required this.tabs, required this.active, required this.onSelect, required this.onClose, required this.onNew});

  final List<BrowserTab> tabs;
  final BrowserTab active;
  final ValueChanged<BrowserTab> onSelect;
  final ValueChanged<BrowserTab> onClose;
  final VoidCallback onNew;

  @override
  State<TabStrip> createState() => _TabStripState();
}

class _TabStripState extends State<TabStrip> {
  final _activeKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _reveal();
  }

  @override
  void didUpdateWidget(TabStrip old) {
    super.didUpdateWidget(old);
    if (old.active != widget.active || old.tabs.length != widget.tabs.length) _reveal();
  }

  /// Scrolls the tab shown into view (a new or chosen tab can be off the
  /// strip's edge); only when it changes, so the strip can be scrolled.
  void _reveal() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = _activeKey.currentContext;
      if (c != null && mounted) Scrollable.ensureVisible(c, alignment: 0.5, duration: const Duration(milliseconds: 250));
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tabs = widget.tabs;
    final active = widget.active;
    final onSelect = widget.onSelect;
    final onClose = widget.onClose;
    final onNew = widget.onNew;
    return SizedBox(
      height: 42,
      child: Row(
        children: [
          Expanded(
            // Every tab is built (people keep a handful open): the one shown
            // can be scrolled to.
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(8, 6, 4, 0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, t) in tabs.indexed) ...[
                    if (i > 0) const SizedBox(width: 4),
                    _chip(t, on: t == active, theme: theme, scheme: scheme, onSelect: onSelect, onClose: onClose),
                  ],
                ],
              ),
            ),
          ),
          IconButton(tooltip: 'New tab', onPressed: onNew, icon: const Icon(Icons.add_rounded)),
          const SizedBox(width: 6),
        ],
      ),
    );
  }

  Widget _chip(
    BrowserTab t, {
    required bool on,
    required ThemeData theme,
    required ColorScheme scheme,
    required ValueChanged<BrowserTab> onSelect,
    required ValueChanged<BrowserTab> onClose,
  }) {
    return ConstrainedBox(
      key: on ? _activeKey : null,
      constraints: const BoxConstraints(minWidth: 120, maxWidth: 220),
      child: Material(
        color: on ? scheme.surface : scheme.surfaceContainerHigh.withValues(alpha: 0.6),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => onSelect(t),
          child: Padding(
            padding: const EdgeInsets.only(left: 10),
            child: Row(
              children: [
                t.loading
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : SiteFavicon(name: t.host.isEmpty ? t.label : t.host, url: t.icon, bytes: t.iconBytes, size: 16),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    t.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelLarge?.copyWith(fontWeight: on ? FontWeight.w800 : FontWeight.w600),
                  ),
                ),
                IconButton(
                  tooltip: 'Close tab',
                  visualDensity: VisualDensity.compact,
                  iconSize: 16,
                  onPressed: () => onClose(t),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Find in page: the words, how many matches, previous / next.
class FindBar extends StatefulWidget {
  const FindBar({super.key, required this.tab, required this.onClose});

  final BrowserTab tab;
  final VoidCallback onClose;

  @override
  State<FindBar> createState() => _FindBarState();
}

class _FindBarState extends State<FindBar> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _find(String words) {
    final find = widget.tab.find;
    if (find == null) return;
    if (words.isEmpty) {
      find.clearMatches();
      widget.tab
        ..findMatches = 0
        ..findIndex = 0
        ..changed();
    } else {
      find.findAll(find: words);
    }
  }

  /// Previous / next match. Before any count has come (some web views send
  /// none until asked again), it searches again.
  void _step({required bool forward}) {
    final t = widget.tab;
    final find = t.find;
    final words = _text.text;
    if (find == null || words.isEmpty) return;
    if (t.findMatches == 0) {
      find.findAll(find: words);
    } else {
      find.findNext(forward: forward);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final t = widget.tab;
    final has = _text.text.isNotEmpty;
    return Container(
      color: scheme.surfaceContainerLow,
      padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _text,
              autofocus: true,
              textInputAction: TextInputAction.search,
              onChanged: (v) {
                setState(() {});
                _find(v);
              },
              onSubmitted: (_) => _step(forward: true),
              decoration: InputDecoration(
                isDense: true,
                hintText: 'Find in page',
                prefixIcon: const Icon(Icons.search_rounded, size: 20),
                suffixText: _text.text.isEmpty ? null : (t.findMatches == 0 ? 'No matches' : '${t.findIndex + 1} of ${t.findMatches}'),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(999), borderSide: BorderSide.none),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(999), borderSide: BorderSide.none),
                fillColor: scheme.surfaceContainerHighest.withValues(alpha: 0.7),
              ),
            ),
          ),
          IconButton(tooltip: 'Previous match', onPressed: has ? () => _step(forward: false) : null, icon: const Icon(Icons.keyboard_arrow_up_rounded)),
          IconButton(tooltip: 'Next match', onPressed: has ? () => _step(forward: true) : null, icon: const Icon(Icons.keyboard_arrow_down_rounded)),
          IconButton(tooltip: 'Close', onPressed: widget.onClose, icon: const Icon(Icons.close_rounded)),
        ],
      ),
    );
  }
}

/// Asks before something that can't be undone (clearing history or data).
Future<bool> confirmBrowserAction(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  IconData icon = Icons.delete_sweep_rounded,
}) async {
  final ok = await showFetchNetDialog<bool>(
    context: context,
    barrierDismissible: true,
    lockBack: false,
    builder: (context) {
      final theme = Theme.of(context);
      final scheme = theme.colorScheme;
      return KitAlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        icon: Icon(icon, color: scheme.error, size: 32),
        title: Text(title),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Text(message, textAlign: TextAlign.center, style: theme.textTheme.bodyMedium),
        ),
        actions: [
          DialogButton(label: 'Cancel', icon: Icons.close_rounded, onPressed: () => Navigator.pop(context, false)),
          DialogButton(label: confirmLabel, icon: icon, primary: true, destructive: true, onPressed: () => Navigator.pop(context, true)),
        ],
      );
    },
  );
  return ok ?? false;
}

/// A bookmark or history page as a list row.
class BrowserEntryTile extends StatelessWidget {
  const BrowserEntryTile({super.key, required this.entry, required this.onTap, this.trailing, this.subtitle});

  final BrowserEntry entry;
  final VoidCallback onTap;
  final Widget? trailing;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final host = Uri.tryParse(entry.url)?.host ?? '';
    return ListTile(
      leading: SiteFavicon(name: host.isEmpty ? entry.label : host, url: entry.icon, size: 36),
      title: Text(entry.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text(subtitle ?? entry.url, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: trailing,
      onTap: onTap,
    );
  }
}
