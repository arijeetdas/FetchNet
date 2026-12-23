import 'package:flutter/material.dart';

import '../../widgets/brand.dart';
import 'browser_tab.dart';
import 'start_page.dart' show SiteFavicon;

/// Every open tab as a card with a picture of its page: tap one to show
/// it, swipe it away or press ✕ to close it.
class TabSwitcher extends StatelessWidget {
  const TabSwitcher({
    super.key,
    required this.tabs,
    required this.active,
    required this.canReopen,
    required this.onSelect,
    required this.onClose,
    required this.onNew,
    required this.onCloseAll,
    required this.onReopen,
    required this.onDone,
  });

  final List<BrowserTab> tabs;
  final BrowserTab active;
  final bool canReopen;
  final ValueChanged<BrowserTab> onSelect;
  final ValueChanged<BrowserTab> onClose;
  final VoidCallback onNew;
  final VoidCallback onCloseAll;
  final VoidCallback onReopen;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Material(
      color: scheme.surface,
      child: Column(
        children: [
          Expanded(
            child: LayoutBuilder(
              builder: (context, c) {
                final columns = (c.maxWidth / 220).floor().clamp(2, 6);
                return GridView.builder(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 20),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columns,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childAspectRatio: 0.72,
                  ),
                  itemCount: tabs.length,
                  itemBuilder: (context, i) {
                    final t = tabs[i];
                    return Dismissible(
                      key: ValueKey('tab-${t.id}'),
                      onDismissed: (_) => onClose(t),
                      child: _TabCard(tab: t, active: t == active, onTap: () => onSelect(t), onClose: () => onClose(t)),
                    );
                  },
                );
              },
            ),
          ),
          Container(
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLow,
              border: Border(top: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.4))),
            ),
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                child: Row(
                  children: [
                    TextButton(onPressed: onCloseAll, child: const Text('Close all')),
                    if (canReopen)
                      IconButton(tooltip: 'Reopen closed tab', onPressed: onReopen, icon: const Icon(Icons.restore_page_rounded)),
                    Expanded(
                      child: Center(child: GradientButton(label: 'New tab', icon: Icons.add_rounded, height: 44, onPressed: onNew)),
                    ),
                    TextButton(onPressed: onDone, child: const Text('Done')),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TabCard extends StatelessWidget {
  const _TabCard({required this.tab, required this.active, required this.onTap, required this.onClose});

  final BrowserTab tab;
  final bool active;
  final VoidCallback onTap;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final preview = tab.preview;
    return Semantics(
      button: true,
      selected: active,
      label: tab.label,
      child: Material(
        color: scheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: active ? scheme.primary : scheme.outlineVariant.withValues(alpha: 0.4), width: active ? 2.4 : 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 4, 0, 4),
                child: Row(
                  children: [
                    SiteFavicon(name: tab.host.isEmpty ? tab.label : tab.host, url: tab.icon, bytes: tab.iconBytes, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        tab.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w800),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close tab',
                      visualDensity: VisualDensity.compact,
                      iconSize: 18,
                      onPressed: onClose,
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: tab.onStart || preview == null
                    ? ColoredBox(
                        color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
                        child: Center(
                          child: Icon(
                            tab.onStart ? Icons.travel_explore_rounded : Icons.public_rounded,
                            size: 40,
                            color: scheme.onSurfaceVariant.withValues(alpha: 0.6),
                          ),
                        ),
                      )
                    : Image.memory(preview, fit: BoxFit.cover, alignment: Alignment.topCenter, gaplessPlayback: true),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
