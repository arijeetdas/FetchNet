import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../../core/app_services.dart';
import '../../services/browser_settings.dart';
import '../../services/web_session.dart';
import '../../widgets/app_dialog.dart';
import '../../widgets/site_icon.dart';
import '../../widgets/sub_page.dart';
import '../../ui_kit/kit.dart';
import '../browser/browser_chrome.dart' show confirmBrowserAction;
import '../browser/browser_library_screen.dart';
import '../browser/start_page.dart' show EngineIcon;
import '../shell/home_shell.dart' show Breakpoints;
import 'settings_widgets.dart';

/// Settings → Extras: the way to Browser settings.
class BrowserSettingsCard extends StatelessWidget {
  const BrowserSettingsCard({super.key});

  @override
  Widget build(BuildContext context) {
    final b = AppScope.of(context).browser;
    return ListenableBuilder(
      listenable: b,
      builder: (context, _) => SettingsCard(
        padding: EdgeInsets.zero,
        children: [
          NavTile(
            leading: const GradientGlyph(Icons.travel_explore_rounded, size: 42),
            title: 'Browser',
            subtitle: 'Searches with ${b.engineName} · ads ${b.blockAds ? 'blocked' : 'allowed'} · tabs, bookmarks and history',
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const BrowserSettingsScreen())),
          ),
        ],
      ),
    );
  }
}

/// Settings → Browser: search engine, home page, ad blocking, tabs and
/// browsing data. There's no private mode; clearing data is the way to
/// forget.
class BrowserSettingsScreen extends StatelessWidget {
  const BrowserSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    final b = services.browser;
    final wide = Breakpoints.isWide(context);
    final body = ListenableBuilder(
      listenable: b,
      builder: (context, _) => ListView(
        padding: EdgeInsets.fromLTRB(wide ? 28 : 16, MediaQuery.paddingOf(context).top + 4, wide ? 28 : 16, 32 + MediaQuery.paddingOf(context).bottom),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Hero(b: b),
                  const SectionLabel('Search'),
                  _SearchCard(b: b),
                  const SectionLabel('New tabs'),
                  _HomeCard(b: b),
                  const SectionLabel('Ads and trackers'),
                  _AdsCard(b: b),
                  const SectionLabel('Tabs'),
                  SettingsCard(
                    padding: const EdgeInsets.fromLTRB(18, 6, 18, 6),
                    children: [
                      KitSwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        value: b.restoreTabs,
                        onChanged: b.setRestoreTabs,
                        secondary: const GradientGlyph(Icons.tab_rounded, size: 42),
                        title: const _Title('Keep tabs open'),
                        subtitle: const Text('Your tabs come back when you open Browser Mode again, even after a restart.'),
                      ),
                      if (WebSession.isMobile) ...[
                        const Divider(height: 8),
                        KitSwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          value: b.desktopByDefault,
                          onChanged: b.setDesktopByDefault,
                          secondary: const GradientGlyph(Icons.desktop_windows_rounded, size: 42),
                          title: const _Title('Desktop view for new tabs'),
                          subtitle: const Text('Asks sites for the version they show on computers.'),
                        ),
                      ],
                    ],
                  ),
                  const SectionLabel('Your data'),
                  SettingsCard(
                    padding: EdgeInsets.zero,
                    children: [
                      NavTile(
                        leading: const GradientGlyph(Icons.bookmarks_rounded, size: 42),
                        title: 'Bookmarks & history',
                        subtitle: 'Pages you kept and pages you visited',
                        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const BrowserLibraryScreen())),
                      ),
                      const Divider(height: 1, indent: 72),
                      NavTile(
                        leading: const GradientGlyph(Icons.cleaning_services_rounded, size: 42),
                        title: 'Clear browsing data',
                        subtitle: 'History, cookies and saved files of websites',
                        onTap: () => _clearData(context),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
    return SubPageScaffold(title: 'Browser', background: !wide, body: body);
  }

  static Future<void> _clearData(BuildContext context) async {
    final picked = await showFetchNetDialog<Set<_Data>>(
      context: context,
      barrierDismissible: true,
      lockBack: false,
      builder: (_) => const _ClearDataDialog(),
    );
    if (picked == null || picked.isEmpty || !context.mounted) return;
    final services = AppScope.of(context);
    if (picked.contains(_Data.history)) services.browserData.clearHistory();
    if (picked.contains(_Data.cookies)) {
      // Google sign-in for YouTube goes with the cookies: signed out
      // properly, so YouTube knows.
      if (services.youtube.signedIn) await services.youtube.signOut();
      try {
        await WebSession.cookies.deleteAllCookies();
        if (!kIsWeb && Platform.isAndroid) await WebStorageManager.instance().deleteAllData();
      } catch (_) {}
      await WebSession.flush();
    }
    if (picked.contains(_Data.cache)) {
      try {
        await InAppWebViewController.clearAllCache();
      } catch (_) {}
    }
    if (context.mounted) showSnack(context, 'Browsing data cleared', kind: ToastKind.success);
  }
}

class _Title extends StatelessWidget {
  const _Title(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(text, style: const TextStyle(fontWeight: FontWeight.w800));
}

class _Hero extends StatelessWidget {
  const _Hero({required this.b});

  final BrowserSettings b;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return SettingsCard(
      padding: const EdgeInsets.all(20),
      children: [
        Row(
          children: [
            const EngineIcon(size: 56, shadow: true),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Browser Mode', style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
                  const SizedBox(height: 4),
                  Text(
                    'Browse with tabs, search with ${b.engineName}, and save videos, audio and pictures from any page. '
                    'Long-press anything on a page for what you can do with it.',
                    style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant, height: 1.4),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// A choice in a list: a leading tile, a title, a detail, and a check
/// when it's the one picked.
class _Choice extends StatelessWidget {
  const _Choice({required this.leading, required this.title, required this.detail, required this.selected, required this.onTap, this.trailing});

  final Widget leading;
  final String title;
  final String detail;
  final bool selected;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
      leading: leading,
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
      subtitle: Text(detail, maxLines: 1, overflow: TextOverflow.ellipsis),
      selected: selected,
      trailing: trailing ?? (selected ? Icon(Icons.check_circle_rounded, color: scheme.primary) : null),
      onTap: onTap,
    );
  }
}

class _SearchCard extends StatelessWidget {
  const _SearchCard({required this.b});

  final BrowserSettings b;

  Future<void> _custom(BuildContext context) async {
    final template = await _askText(
      context,
      title: 'Your own search engine',
      message: 'The address of its results page, with %s where the words go.',
      hint: 'https://example.com/search?q=%s',
      initial: b.customSearch ?? '',
      check: (v) => BrowserSettings.isValidTemplate(v) ? null : 'Use an http(s) address with %s in it',
    );
    if (template != null) await b.setCustomSearch(template);
  }

  @override
  Widget build(BuildContext context) {
    final current = b.engine;
    return SettingsCard(
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        for (final e in SearchEngine.values)
          if (e != SearchEngine.custom)
            _Choice(
              leading: EngineIcon(engine: e, size: 36),
              title: e.label,
              detail: Uri.parse(e.home).host,
              selected: current == e,
              onTap: () => b.setEngine(e),
            )
          else
            _Choice(
              leading: b.customSearch == null ? const LetterTile(name: '+', size: 36) : const EngineIcon(engine: SearchEngine.custom, size: 36),
              title: b.customSearch == null ? 'Custom…' : 'Custom: ${b.customName}',
              detail: b.customSearch ?? 'Any site with a search page',
              selected: current == SearchEngine.custom,
              onTap: () => b.customSearch != null && current != SearchEngine.custom ? b.setEngine(SearchEngine.custom) : _custom(context),
              trailing: b.customSearch == null
                  ? null
                  : IconButton(tooltip: 'Edit', onPressed: () => _custom(context), icon: const Icon(Icons.edit_rounded)),
            ),
        const Divider(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: KitSwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: b.suggestions,
            onChanged: current.suggest == null ? null : b.setSuggestions,
            title: const _Title('Search suggestions'),
            subtitle: Text(
              current.suggest == null
                  ? '${b.engineName} doesn\'t offer suggestions. Your bookmarks and history are still suggested.'
                  : 'Suggestions from ${b.engineName} while you type. What you type is sent to it as you type.',
            ),
          ),
        ),
      ],
    );
  }
}

class _HomeCard extends StatelessWidget {
  const _HomeCard({required this.b});

  final BrowserSettings b;

  Future<void> _custom(BuildContext context) async {
    final url = await _askText(
      context,
      title: 'Page for new tabs',
      message: 'New tabs and the Home button open this page.',
      hint: 'https://example.com',
      initial: b.homeUrl ?? '',
      check: (v) {
        final uri = Uri.tryParse(v.trim().contains('://') ? v.trim() : 'https://${v.trim()}');
        return uri != null && uri.host.contains('.') ? null : 'Type a web address';
      },
    );
    if (url == null) return;
    await b.setHomeUrl(url.contains('://') ? url : 'https://$url');
  }

  @override
  Widget build(BuildContext context) {
    final current = b.home;
    final scheme = Theme.of(context).colorScheme;
    Widget icon(IconData i) => Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(color: scheme.primaryContainer, borderRadius: BorderRadius.circular(10)),
          child: Icon(i, size: 20, color: scheme.onPrimaryContainer),
        );
    return SettingsCard(
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        for (final h in BrowserHome.values)
          _Choice(
            leading: icon(switch (h) {
              BrowserHome.start => Icons.travel_explore_rounded,
              BrowserHome.blank => Icons.crop_square_rounded,
              BrowserHome.custom => Icons.link_rounded,
            }),
            title: h.label,
            detail: h == BrowserHome.custom && b.homeUrl != null ? b.homeUrl! : h.detail,
            selected: current == h,
            onTap: () => h == BrowserHome.custom && b.homeUrl == null ? _custom(context) : b.setHome(h),
            trailing: h == BrowserHome.custom && b.homeUrl != null
                ? IconButton(tooltip: 'Edit', onPressed: () => _custom(context), icon: const Icon(Icons.edit_rounded))
                : null,
          ),
      ],
    );
  }
}

class _AdsCard extends StatelessWidget {
  const _AdsCard({required this.b});

  final BrowserSettings b;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final allowed = b.adsAllowedSites;
    return SettingsCard(
      padding: const EdgeInsets.fromLTRB(18, 6, 18, 10),
      children: [
        KitSwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: b.blockAds,
          onChanged: b.setBlockAds,
          secondary: const GradientGlyph(Icons.shield_rounded, size: 42),
          title: const _Title('Block ads and trackers'),
          subtitle: const Text('Ads, trackers and pop-ups of the sites you open are blocked. Pause it for one site with the shield in the address bar.'),
        ),
        const Divider(height: 12),
        Text('Sites allowed to show ads', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        if (allowed.isEmpty)
          Text(
            'None. Use the shield in the address bar → Always allow ads, for a site that needs them.',
            style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          )
        else
          for (final site in allowed)
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: LetterTile(name: site, size: 30),
              title: Text(site, style: const TextStyle(fontWeight: FontWeight.w700)),
              trailing: IconButton(
                tooltip: 'Block ads here again',
                onPressed: () => b.setAdsAllowed(site, false),
                icon: const Icon(Icons.close_rounded),
              ),
            ),
      ],
    );
  }
}

enum _Data { history, cookies, cache }

class _ClearDataDialog extends StatefulWidget {
  const _ClearDataDialog();

  @override
  State<_ClearDataDialog> createState() => _ClearDataDialogState();
}

class _ClearDataDialogState extends State<_ClearDataDialog> {
  /// WebView2 has no cache clearing of its own here.
  static bool get _canClearCache => !kIsWeb && !Platform.isWindows;

  final Set<_Data> _picked = {_Data.history, if (_canClearCache) _Data.cache};

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final youtube = AppScope.of(context).youtube.signedIn;
    Widget option(_Data d, String title, String detail) => CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          value: _picked.contains(d),
          onChanged: (v) => setState(() => v == true ? _picked.add(d) : _picked.remove(d)),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(detail),
        );
    return KitAlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      icon: Icon(Icons.cleaning_services_rounded, color: scheme.primary, size: 32),
      title: const Text('Clear browsing data'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            option(_Data.history, 'Browsing history', 'Pages visited in Browser Mode. Bookmarks stay.'),
            option(
              _Data.cookies,
              'Cookies and site data',
              youtube ? 'Signs you out of websites, and of Google for YouTube.' : 'Signs you out of websites.',
            ),
            if (_canClearCache) option(_Data.cache, 'Cached pictures and files', 'Pages load again from the internet.'),
          ],
        ),
      ),
      actions: [
        DialogButton(label: 'Cancel', icon: Icons.close_rounded, onPressed: () => Navigator.pop(context)),
        DialogButton(
          label: 'Clear',
          icon: Icons.delete_sweep_rounded,
          primary: true,
          destructive: true,
          onPressed: _picked.isEmpty
              ? null
              : () async {
                  final nav = Navigator.of(context);
                  if (_picked.contains(_Data.cookies) &&
                      !await confirmBrowserAction(
                        context,
                        title: 'Sign out of websites?',
                        message: 'Clearing cookies signs you out of every site you use in Browser Mode'
                            '${youtube ? ', and of your Google account for YouTube' : ''}.',
                        confirmLabel: 'Clear',
                        icon: Icons.logout_rounded,
                      )) {
                    return;
                  }
                  nav.pop(Set.of(_picked));
                },
        ),
      ],
    );
  }
}

/// Asks for a line of text; `null` when cancelled.
Future<String?> _askText(
  BuildContext context, {
  required String title,
  required String message,
  required String hint,
  required String initial,
  required String? Function(String) check,
}) =>
    showFetchNetDialog<String>(
      context: context,
      barrierDismissible: true,
      lockBack: false,
      builder: (_) => _TextDialog(title: title, message: message, hint: hint, initial: initial, check: check),
    );

class _TextDialog extends StatefulWidget {
  const _TextDialog({required this.title, required this.message, required this.hint, required this.initial, required this.check});

  final String title;
  final String message;
  final String hint;
  final String initial;
  final String? Function(String) check;

  @override
  State<_TextDialog> createState() => _TextDialogState();
}

class _TextDialogState extends State<_TextDialog> {
  late final _text = TextEditingController(text: widget.initial);
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _done() {
    final v = _text.text.trim();
    final error = widget.check(v);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.pop(context, v);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return KitAlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      title: Text(widget.title),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.message, style: theme.textTheme.bodyMedium),
            const SizedBox(height: 14),
            TextField(
              controller: _text,
              autofocus: true,
              keyboardType: TextInputType.url,
              autocorrect: false,
              onSubmitted: (_) => _done(),
              decoration: InputDecoration(hintText: widget.hint, errorText: _error),
            ),
          ],
        ),
      ),
      actions: [
        DialogButton(label: 'Cancel', icon: Icons.close_rounded, onPressed: () => Navigator.pop(context)),
        DialogButton(label: 'Save', icon: Icons.check_rounded, primary: true, onPressed: _done),
      ],
    );
  }
}
