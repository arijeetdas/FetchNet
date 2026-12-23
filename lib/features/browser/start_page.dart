import 'dart:io';

import 'package:flutter/foundation.dart' show Uint8List;
import 'package:flutter/material.dart';

import '../../core/app_services.dart';
import '../../services/browser_settings.dart';
import '../../services/browser_store.dart';
import '../../services/sites_service.dart';
import '../../widgets/site_icon.dart';
import '../home/home_kit.dart' show EntranceMotion;
import '../../ui_kit/kit.dart';

/// A file fetched once and kept (see [SitesService.logoFor]): [builder]
/// gets its path, or `null` until (or unless) it's there. A new [future]
/// (another engine) is followed at once.
class _Kept extends StatefulWidget {
  const _Kept({required this.id, required this.future, required this.builder});

  /// What [future] is for; a new id asks again.
  final String id;
  final Future<String?> Function() future;
  final Widget Function(BuildContext context, String? path) builder;

  @override
  State<_Kept> createState() => _KeptState();
}

class _KeptState extends State<_Kept> {
  // Set in initState, not lazily: a lazy `late` field would first be read
  // in didUpdateWidget, from the new widget, and never see the change.
  late String _id;
  late Future<String?> _future;

  @override
  void initState() {
    super.initState();
    _id = widget.id;
    _future = widget.future();
  }

  @override
  void didUpdateWidget(_Kept old) {
    super.didUpdateWidget(old);
    if (widget.id != _id) {
      _id = widget.id;
      _future = widget.future();
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<String?>(
        future: _future,
        builder: (context, snap) {
          final path = snap.data;
          return widget.builder(context, path != null && File(path).existsSync() ? path : null);
        },
      );
}

/// A search engine's square icon (the one chosen when [engine] is `null`,
/// following the setting as it changes): its own, fetched once and kept,
/// or its lettered tile until then.
class EngineIcon extends StatelessWidget {
  const EngineIcon({super.key, this.engine, this.size = 40, this.shadow = false});

  final SearchEngine? engine;
  final double size;
  final bool shadow;

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    final b = services.browser;
    return ListenableBuilder(
      listenable: b,
      builder: (context, _) {
        final e = engine ?? b.engine;
        final custom = e == SearchEngine.custom;
        final home = custom ? b.customHome : e.home;
        final name = custom ? b.customName : e.label;
        final letter = LetterTile(name: name, size: size, color: e.color);
        return _Kept(
          id: home,
          future: () => services.sites.logoFor(home, logo: e.icon),
          builder: (context, path) {
            final tile = path == null
                ? letter
                : ClipRRect(
                    borderRadius: BorderRadius.circular(size * 0.26),
                    child: Container(
                      width: size,
                      height: size,
                      color: Colors.white,
                      padding: EdgeInsets.all(size * 0.1),
                      child: Image.file(File(path), fit: BoxFit.contain, filterQuality: FilterQuality.medium, errorBuilder: (_, _, _) => letter),
                    ),
                  );
            return AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              child: DecoratedBox(
                key: ValueKey('$home$path'),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(size * 0.26),
                  boxShadow: [
                    if (shadow) BoxShadow(color: e.color.withValues(alpha: 0.28), blurRadius: size * 0.4, offset: Offset(0, size * 0.08)),
                  ],
                ),
                child: tile,
              ),
            );
          },
        );
      },
    );
  }
}

/// The chosen search engine's full logo for the start page (Google's
/// coloured letters, DuckDuckGo's duck and name…), in its light or dark
/// version; the icon and name until it's there, and for engines without
/// one. Follows the setting as it changes.
class EngineWordmark extends StatelessWidget {
  const EngineWordmark({super.key, this.height = 76});

  final double height;

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    final b = services.browser;
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    return ListenableBuilder(
      listenable: b,
      builder: (context, _) {
        final e = b.engine;
        Widget iconAndName() => Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                EngineIcon(size: height * 0.78, shadow: true),
                SizedBox(width: height * 0.2),
                Flexible(
                  child: Text(
                    b.engineName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w900),
                  ),
                ),
              ],
            );
        final mark = e == SearchEngine.custom ? null : e.mark(dark: dark);
        if (mark == null) return SizedBox(height: height, child: Center(child: iconAndName()));
        final (url, tint) = mark;
        final key = 'mark-${e.name.toLowerCase()}-${url == e.wordmarkDark ? 'dark' : 'light'}';
        return SizedBox(
          height: height,
          child: _Kept(
            id: key,
            future: () => services.sites.imageFor(url, key),
            builder: (context, path) {
              Widget child;
              if (path == null) {
                child = iconAndName();
              } else {
                Widget image = Image.file(
                  File(path),
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.medium,
                  errorBuilder: (_, _, _) => iconAndName(),
                );
                // A dark name on a dark page: drawn in white instead.
                if (tint) image = ColorFiltered(colorFilter: const ColorFilter.mode(Colors.white, BlendMode.srcIn), child: image);
                child = e.iconBesideWordmark
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          EngineIcon(size: height * 0.78, shadow: true),
                          SizedBox(width: height * 0.22),
                          Flexible(child: SizedBox(height: height * 0.4, child: image)),
                        ],
                      )
                    : ConstrainedBox(constraints: const BoxConstraints(maxWidth: 320), child: image);
              }
              return AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                child: Center(key: ValueKey('$key$path'), child: child),
              );
            },
          ),
        );
      },
    );
  }
}

/// A page's favicon ([bytes] from the web view, else [url]), or a lettered
/// tile for [name] without one (or while it loads).
class SiteFavicon extends StatelessWidget {
  const SiteFavicon({super.key, required this.name, this.url, this.bytes, this.size = 32});

  final String name;
  final String? url;
  final Uint8List? bytes;
  final double size;

  @override
  Widget build(BuildContext context) {
    final letter = LetterTile(name: name.replaceFirst('www.', ''), size: size);
    final b = bytes;
    final u = url;
    final Widget? image = b != null && b.isNotEmpty
        ? Image.memory(b, fit: BoxFit.contain, gaplessPlayback: true, errorBuilder: (_, _, _) => letter)
        : u != null && u.startsWith('http')
            ? Image.network(
                u,
                fit: BoxFit.contain,
                gaplessPlayback: true,
                errorBuilder: (_, _, _) => letter,
                frameBuilder: (_, child, frame, sync) => frame == null && !sync ? letter : child,
              )
            : null;
    if (image == null) return letter;
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.22),
      child: SizedBox(width: size, height: size, child: image),
    );
  }
}

/// A new tab: the search engine's logo, big and centred, a search box under
/// it, then shortcuts (the sites pinned on Home and bookmarks) and the
/// pages visited last.
class StartPage extends StatelessWidget {
  const StartPage({super.key, required this.onSearch, required this.onOpen});

  /// The search box was tapped: the address bar takes over (suggestions).
  final VoidCallback onSearch;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ListenableBuilder(
      listenable: Listenable.merge([services.browser, services.browserData, services.sites]),
      builder: (context, _) {
        final b = services.browser;
        final data = services.browserData;
        final bookmarks = data.bookmarks.take(8).toList();
        final recent = data.history.take(5).toList();
        return LayoutBuilder(
          builder: (context, c) => SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 600),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(height: (c.maxHeight * 0.15).clamp(28.0, 160.0)),
                    const EntranceMotion(child: EngineWordmark()),
                    const SizedBox(height: 26),
                    EntranceMotion(index: 1, child: _SearchBox(engine: b.engineName, onTap: onSearch)),
                    const SizedBox(height: 30),
                    _Label('Shortcuts'),
                    _Shortcuts(sites: services.sites.all, bookmarks: bookmarks, onOpen: onOpen),
                    if (recent.isNotEmpty) ...[
                      const SizedBox(height: 22),
                      _Label('Recent'),
                      Material(
                        color: scheme.surfaceContainerLow.withValues(alpha: 0.85),
                        borderRadius: BorderRadius.circular(22),
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          children: [
                            for (final e in recent)
                              ListTile(
                                dense: true,
                                leading: SiteFavicon(name: Uri.tryParse(e.url)?.host ?? e.label, url: e.icon, size: 32),
                                title: Text(e.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                                subtitle: Text(Uri.tryParse(e.url)?.host ?? e.url, maxLines: 1, overflow: TextOverflow.ellipsis),
                                onTap: () => onOpen(e.url),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 0, 6, 10),
      child: Text(
        text.toUpperCase(),
        style: theme.textTheme.labelMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
          fontWeight: FontWeight.w800,
          letterSpacing: 1.1,
        ),
      ),
    );
  }
}

/// The big search box; tapping it hands over to the address bar.
class _SearchBox extends StatelessWidget {
  const _SearchBox({required this.engine, required this.onTap});

  final String engine;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Semantics(
      button: true,
      label: 'Search with $engine or type an address',
      child: Material(
        color: scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(999),
        elevation: 0,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            height: 58,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: scheme.primary.withValues(alpha: 0.35), width: 1.4),
              boxShadow: [BoxShadow(color: scheme.primary.withValues(alpha: 0.10), blurRadius: 24, offset: const Offset(0, 8))],
            ),
            child: Row(
              children: [
                Icon(Icons.search_rounded, color: scheme.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Search with $engine or type an address',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyLarge?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The sites pinned on Home, then bookmarks.
class _Shortcuts extends StatelessWidget {
  const _Shortcuts({required this.sites, required this.bookmarks, required this.onOpen});

  final List<Site> sites;
  final List<BrowserEntry> bookmarks;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    final data = AppScope.of(context).browserData;
    final tiles = <Widget>[
      for (final s in sites) _Tile(label: s.name, icon: SiteIcon(site: s, size: 46), onTap: () => onOpen(s.url)),
      for (final e in bookmarks)
        _Tile(
          label: e.label,
          icon: SiteFavicon(name: Uri.tryParse(e.url)?.host ?? e.label, url: e.icon, size: 46),
          onTap: () => onOpen(e.url),
          onLongPress: () => _bookmarkActions(context, e, data),
        ),
    ];
    return LayoutBuilder(
      builder: (context, c) {
        final columns = c.maxWidth >= 520 ? 6 : (c.maxWidth >= 360 ? 4 : 3);
        const gap = 8.0;
        final width = (c.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final (i, t) in tiles.indexed)
              SizedBox(width: width, child: EntranceMotion(index: 2 + i, step: const Duration(milliseconds: 30), child: t)),
          ],
        );
      },
    );
  }

  static void _bookmarkActions(BuildContext context, BrowserEntry e, BrowserStore data) {
    showKitSheet<void>(
      context: context,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: SiteFavicon(name: Uri.tryParse(e.url)?.host ?? e.label, url: e.icon, size: 36),
              title: Text(e.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text(e.url, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.bookmark_remove_rounded),
              title: const Text('Remove from bookmarks'),
              onTap: () {
                Navigator.pop(sheet);
                data.removeBookmark(e.url);
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.label, required this.icon, required this.onTap, this.onLongPress});

  final String label;
  final Widget icon;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          child: Column(
            children: [
              icon,
              const SizedBox(height: 8),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
