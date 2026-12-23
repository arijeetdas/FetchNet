import 'package:flutter/material.dart';

import '../../core/app_services.dart';
import '../../services/browser_store.dart';
import '../../widgets/sub_page.dart';
import '../../ui_kit/kit.dart';
import '../shell/home_shell.dart' show Breakpoints;
import 'browser_chrome.dart' show confirmBrowserAction;
import 'start_page.dart' show SiteFavicon;

enum _Shelf { bookmarks, history }

/// Browser Mode's bookmarks and browsing history: searchable, history by
/// day, each page in a card row with its favicon. Picking a page closes
/// this screen with its address.
class BrowserLibraryScreen extends StatefulWidget {
  const BrowserLibraryScreen({super.key});

  @override
  State<BrowserLibraryScreen> createState() => _BrowserLibraryScreenState();
}

class _BrowserLibraryScreenState extends State<BrowserLibraryScreen> {
  _Shelf _shelf = _Shelf.bookmarks;
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  static const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

  static String _day(DateTime d) {
    final now = DateTime.now();
    final diff = DateTime(now.year, now.month, now.day).difference(DateTime(d.year, d.month, d.day)).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    return '${d.day} ${_months[d.month - 1]}${d.year == now.year ? '' : ' ${d.year}'}';
  }

  static String _time(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  static String _host(String url) => (Uri.tryParse(url)?.host ?? url).replaceFirst('www.', '');

  Future<void> _clearHistory(BrowserStore data) async {
    final ok = await confirmBrowserAction(
      context,
      title: 'Clear browsing history?',
      message: 'Every page visited in Browser Mode is forgotten. Bookmarks stay.',
      confirmLabel: 'Clear',
    );
    if (ok) data.clearHistory();
  }

  @override
  Widget build(BuildContext context) {
    final data = AppScope.of(context).browserData;
    final wide = Breakpoints.isWide(context);
    return ListenableBuilder(
      listenable: data,
      builder: (context, _) {
        final bookmarks = _shelf == _Shelf.bookmarks;
        final q = _search.text.trim().toLowerCase();
        bool hit(BrowserEntry e) => q.isEmpty || e.url.toLowerCase().contains(q) || e.title.toLowerCase().contains(q);
        final entries = (bookmarks ? data.bookmarks : data.history).where(hit).toList();
        void remove(BrowserEntry e) => bookmarks ? data.removeBookmark(e.url) : data.removeVisit(e.url);

        // History in days; bookmarks in one group.
        final groups = <(String?, List<BrowserEntry>)>[];
        for (final e in entries) {
          final label = bookmarks ? null : _day(e.time);
          if (groups.isEmpty || groups.last.$1 != label) groups.add((label, []));
          groups.last.$2.add(e);
        }

        // Built under SubPageScaffold, whose top padding includes its header.
        final body = Builder(
          builder: (context) => ListView(
            padding: EdgeInsets.fromLTRB(wide ? 28 : 16, MediaQuery.paddingOf(context).top + 4, wide ? 28 : 16, 32 + MediaQuery.paddingOf(context).bottom),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      KitSegmented<_Shelf>(
                        segments: [
                          ButtonSegment(
                            value: _Shelf.bookmarks,
                            label: Text(data.bookmarks.isEmpty ? 'Bookmarks' : 'Bookmarks · ${data.bookmarks.length}'),
                            icon: const Icon(Icons.bookmarks_rounded),
                          ),
                          ButtonSegment(
                            value: _Shelf.history,
                            label: Text(data.history.isEmpty ? 'History' : 'History · ${data.history.length}'),
                            icon: const Icon(Icons.history_rounded),
                          ),
                        ],
                        selected: {_shelf},
                        showSelectedIcon: false,
                        onSelectionChanged: (v) => setState(() => _shelf = v.first),
                      ),
                      const SizedBox(height: 12),
                      _SearchField(
                        controller: _search,
                        hint: bookmarks ? 'Search bookmarks' : 'Search history',
                        onChanged: () => setState(() {}),
                      ),
                      if (entries.isEmpty)
                        _Empty(
                          icon: bookmarks ? Icons.bookmark_border_rounded : Icons.history_rounded,
                          title: q.isNotEmpty ? 'Nothing found' : (bookmarks ? 'No bookmarks yet' : 'No history yet'),
                          text: q.isNotEmpty
                              ? 'Nothing matches “${_search.text.trim()}”.'
                              : bookmarks
                                  ? 'Open ⋮ → Bookmark this page in Browser Mode to keep a page here.'
                                  : 'Pages you visit in Browser Mode show up here, newest first.',
                        )
                      else
                        for (final (label, items) in groups) ...[
                          _GroupLabel(label ?? (q.isEmpty ? 'Your bookmarks' : 'Matching bookmarks')),
                          Card(
                            clipBehavior: Clip.antiAlias,
                            child: Column(
                              children: [
                                for (final (i, e) in items.indexed) ...[
                                  if (i > 0) const Divider(height: 1, indent: 68),
                                  _EntryRow(
                                    key: ValueKey('${_shelf.name}-${e.url}'),
                                    entry: e,
                                    detail: bookmarks ? _host(e.url) : '${_time(e.time)} · ${_host(e.url)}',
                                    removeLabel: bookmarks ? 'Remove bookmark' : 'Remove from history',
                                    onOpen: () => Navigator.of(context).pop(e.url),
                                    onRemove: () => remove(e),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
        return SubPageScaffold(
          title: 'Bookmarks & history',
          background: !wide,
          actions: [
            if (!bookmarks && data.history.isNotEmpty)
              KitHeaderButton(icon: Icons.delete_sweep_rounded, tooltip: 'Clear history', onPressed: () => _clearHistory(data)),
          ],
          body: body,
        );
      },
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({required this.controller, required this.hint, required this.onChanged});

  final TextEditingController controller;
  final String hint;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final pill = OutlineInputBorder(borderRadius: BorderRadius.circular(999), borderSide: BorderSide.none);
    return TextField(
      controller: controller,
      onChanged: (_) => onChanged(),
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: hint,
        filled: true,
        fillColor: scheme.surfaceContainerHigh.withValues(alpha: 0.8),
        prefixIcon: const Icon(Icons.search_rounded),
        suffixIcon: controller.text.isEmpty
            ? null
            : IconButton(
                tooltip: 'Clear',
                onPressed: () {
                  controller.clear();
                  onChanged();
                },
                icon: const Icon(Icons.close_rounded),
              ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        border: pill,
        enabledBorder: pill,
        focusedBorder: pill.copyWith(borderSide: BorderSide(color: scheme.primary, width: 1.4)),
      ),
    );
  }
}

class _GroupLabel extends StatelessWidget {
  const _GroupLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 22, 6, 10),
      child: Text(
        text.toUpperCase(),
        style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.primary, fontWeight: FontWeight.w900, letterSpacing: 1.2),
      ),
    );
  }
}

/// A page in a card: favicon, title, where it's from; swipe or ✕ to
/// remove it.
class _EntryRow extends StatelessWidget {
  const _EntryRow({
    super.key,
    required this.entry,
    required this.detail,
    required this.removeLabel,
    required this.onOpen,
    required this.onRemove,
  });

  final BrowserEntry entry;
  final String detail;
  final String removeLabel;
  final VoidCallback onOpen;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Dismissible(
      key: ValueKey('swipe-${entry.url}'),
      direction: DismissDirection.endToStart,
      onDismissed: (_) => onRemove(),
      background: Container(
        color: scheme.errorContainer,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        child: Icon(Icons.delete_outline_rounded, color: scheme.onErrorContainer),
      ),
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 6, 12),
          child: Row(
            children: [
              SiteFavicon(name: Uri.tryParse(entry.url)?.host ?? entry.label, url: entry.icon, size: 36),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(entry.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text(detail, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                  ],
                ),
              ),
              IconButton(
                tooltip: removeLabel,
                onPressed: onRemove,
                icon: Icon(Icons.close_rounded, size: 20, color: scheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.icon, required this.title, required this.text});

  final IconData icon;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 56, 24, 0),
      child: Column(
        children: [
          Container(
            width: 84,
            height: 84,
            decoration: BoxDecoration(color: scheme.primaryContainer, shape: BoxShape.circle),
            child: Icon(icon, size: 40, color: scheme.onPrimaryContainer),
          ),
          const SizedBox(height: 18),
          Text(title, style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
          const SizedBox(height: 6),
          Text(text, textAlign: TextAlign.center, style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant, height: 1.4)),
        ],
      ),
    );
  }
}
