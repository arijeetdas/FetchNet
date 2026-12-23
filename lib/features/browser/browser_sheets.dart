part of 'browser_screen.dart';

// The sheets Browser Mode opens: what to do with something long-pressed,
// the ad shield, and the media found on the page.

/// Searching the web for a picture, by its address.
const _pictureSearch = [
  ('Google Lens', 'https://lens.google.com/uploadbyurl?url='),
  ('Bing', 'https://www.bing.com/images/search?view=detailv2&iss=sbi&q=imgurl:'),
  ('Yandex', 'https://yandex.com/images/search?rpt=imageview&url='),
];

extension _Sheets on _BrowserScreenState {
  String _shortUrl(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.host.isEmpty) return url;
    final path = uri.path.length > 60 ? '…${uri.path.substring(uri.path.length - 60)}' : uri.path;
    return '${uri.host}$path';
  }

  void _copy(String text, String note) {
    Clipboard.setData(ClipboardData(text: text));
    showSnack(context, note);
  }

  // ───── Long-press / right-click ─────

  /// Long-press (or right-click) on a picture, video, audio, link or
  /// selected text: what FetchNet can do with it.
  void _onPress(BrowserTab t, Map<String, dynamic> e) {
    if (!mounted) return;
    final kind = '${e['kind'] ?? 'link'}';
    final src = '${e['src'] ?? ''}';
    final href = '${e['href'] ?? ''}';
    final page = '${e['page'] ?? t.url}';
    final title = '${e['title'] ?? ''}'.trim();
    final text = '${e['text'] ?? ''}'.trim();
    if (kind == 'text') {
      _onTextPress(t, text);
      return;
    }
    final streamed = src.isEmpty || src.startsWith('blob:') || src.startsWith('data:');
    final media = kind == 'img' || kind == 'video' || kind == 'audio';
    final picture = kind == 'img' && !streamed;
    final scheme = Theme.of(context).colorScheme;
    final (icon, noun, type) = switch (kind) {
      'img' => (Icons.photo_rounded, 'picture', BrowserFileType.image),
      'video' => (Icons.movie_rounded, 'video', BrowserFileType.video),
      'audio' => (Icons.music_note_rounded, 'audio', BrowserFileType.audio),
      _ => (Icons.link_rounded, 'link', null),
    };
    _overPagePicture(t, () => showKitSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (sheet) {
        void act(VoidCallback f) {
          Navigator.pop(sheet);
          f();
        }

        Widget tile(IconData icon, String label, VoidCallback onTap, {String? subtitle}) => ListTile(
              leading: Icon(icon),
              title: Text(label),
              subtitle: subtitle == null ? null : Text(subtitle),
              onTap: () => act(onTap),
            );

        Widget section(String label) => Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 2),
              child: Text(
                label.toUpperCase(),
                style: Theme.of(sheet).textTheme.labelMedium?.copyWith(color: scheme.primary, fontWeight: FontWeight.w800, letterSpacing: 1.1),
              ),
            );

        return SafeArea(
          top: false,
          bottom: !sheet.liquidGlass,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(sheet).height * 0.85),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (picture)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: ColoredBox(
                          // SVG artwork is mostly drawn for white pages.
                          color: BrowserFileType.extensionOf(src) == 'svg'
                              ? Colors.white
                              : scheme.surfaceContainerHighest.withValues(alpha: 0.5),
                          child: BrowserFileType.extensionOf(src) == 'svg'
                              ? SvgPicture.network(
                                  src,
                                  headers: {'Referer': page},
                                  height: 150,
                                  fit: BoxFit.contain,
                                  placeholderBuilder: (_) => const SizedBox(height: 150),
                                )
                              : Image.network(
                                  src,
                                  headers: {'Referer': page},
                                  height: 150,
                                  fit: BoxFit.contain,
                                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                                ),
                        ),
                      ),
                    ),
                  ListTile(
                    leading: Icon(icon, color: scheme.primary),
                    title: Text(
                      title.isEmpty ? 'This $noun' : title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    subtitle: Text(_shortUrl(media && !streamed ? src : (href.isEmpty ? src : href)), maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                  const Divider(height: 1),
                  // The picture, video or audio itself.
                  if (media && !streamed) ...[
                    tile(
                      Icons.download_rounded,
                      'Download this $noun',
                      // A picture's type is checked when its address doesn't
                      // say (it may be an SVG, or a JPEG without ".jpg").
                      () => _downloadUrl(
                        t,
                        src,
                        referer: page,
                        title: title.isEmpty ? null : title,
                        type: BrowserFileType.detect(url: src) ?? (picture ? null : type),
                        picture: picture,
                      ),
                    ),
                    tile(Icons.open_in_new_rounded, 'Open $noun in new tab', () => _openInNewTab(src, opener: t)),
                  ],
                  if (media && streamed && kind != 'img')
                    tile(
                      Icons.video_library_rounded,
                      'Media found on this page',
                      () => _showMedia(t),
                      subtitle: 'This one plays in pieces: pick it from the list, or send the page to FetchNet',
                    ),
                  if (picture)
                    ListTile(
                      leading: const Icon(Icons.image_search_rounded),
                      title: const Text('Search for this picture'),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            for (final (name, base) in _pictureSearch)
                              ActionChip(
                                label: Text(name),
                                visualDensity: VisualDensity.compact,
                                onPressed: () => act(() => _openInNewTab('$base${Uri.encodeComponent(src)}', opener: t)),
                              ),
                          ],
                        ),
                      ),
                    ),
                  if (media && !streamed) ...[
                    tile(Icons.copy_rounded, 'Copy $noun address', () => _copy(src, 'Address copied')),
                    if (WebSession.isMobile) tile(Icons.share_rounded, 'Share $noun address', () => _share(src, title: title)),
                  ],
                  // The link around it.
                  if (href.isNotEmpty) ...[
                    if (media) section('Link'),
                    tile(Icons.tab_rounded, 'Open in new tab', () => _openInNewTab(href, opener: t)),
                    tile(Icons.tab_unselected_rounded, 'Open in background tab', () => _openInNewTab(href, opener: t, background: true)),
                    tile(
                      Icons.file_download_outlined,
                      'Download link',
                      () => _downloadUrl(t, href, referer: page, title: title.isEmpty ? null : title),
                      subtitle: 'Videos, audio, pictures and subtitles',
                    ),
                    tile(
                      Icons.download_for_offline_rounded,
                      'Send to FetchNet',
                      () => _grab(t, href, pageUrl: href),
                      subtitle: 'Look the page up with yt-dlp, like a pasted link',
                    ),
                    tile(Icons.link_rounded, 'Copy link', () => _copy(href, 'Link copied')),
                    if (text.isNotEmpty && text != href) tile(Icons.short_text_rounded, 'Copy link text', () => _copy(text, 'Text copied')),
                    if (WebSession.isMobile) tile(Icons.share_rounded, 'Share link', () => _share(href, title: title)),
                  ] else if (!media || streamed)
                    tile(Icons.copy_rounded, 'Copy link', () => _copy(src.isEmpty ? page : src, 'Link copied')),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          ),
        );
      },
    ));
  }

  /// Right-click on selected text (desktop): search it, or copy it.
  void _onTextPress(BrowserTab t, String text) {
    if (text.isEmpty) return;
    final engine = _prefs.engineName;
    _overPagePicture(t, () => showKitSheet<void>(
      context: context,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (sheet) => SafeArea(
        top: false,
        bottom: !sheet.liquidGlass,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListTile(
              leading: const Icon(Icons.text_fields_rounded),
              title: Text('“$text”', maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.search_rounded),
              title: Text('Search with $engine'),
              onTap: () {
                Navigator.pop(sheet);
                _openInNewTab(_prefs.searchUrl(text), opener: t);
              },
            ),
            ListTile(
              leading: const Icon(Icons.copy_rounded),
              title: const Text('Copy'),
              onTap: () {
                Navigator.pop(sheet);
                _copy(text, 'Text copied');
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    ));
  }

  // ───── Open in app ─────

  /// A link an installed app opens, or a link for an app (intent:,
  /// whatsapp:, mailto:…): "Open in Instagram?", Stay or Open, as Chrome
  /// asks. Stay shows a web link here (and this tab stops asking for that
  /// site).
  Future<void> _offerApp(BrowserTab t, String url, {LinkApp? app}) async {
    final web = url.startsWith('http://') || url.startsWith('https://');
    app ??= await NativeBridge.linkApp(url);
    if (!mounted || t.disposed) return;
    final name = app?.label;
    final icon = app?.icon;
    final open = await _overPagePicture(t, () => showFetchNetDialog<bool>(
      context: context,
      barrierDismissible: true,
      lockBack: false,
      builder: (context) {
        final theme = Theme.of(context);
        final scheme = theme.colorScheme;
        return KitAlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
          icon: icon != null
              ? ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.memory(icon, width: 48, height: 48))
              : Icon(Icons.open_in_new_rounded, color: scheme.primary, size: 32),
          title: Text(name == null ? 'Open in another app?' : 'Open in $name?'),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Text(
              name == null
                  ? 'This page wants to open a link in another app.'
                  : 'This ${web ? _shortUrl(url) : 'link'} can open in the $name app.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium,
            ),
          ),
          actions: [
            DialogButton(label: 'Stay', icon: Icons.close_rounded, onPressed: () => Navigator.pop(context, false)),
            DialogButton(label: 'Open', icon: Icons.open_in_new_rounded, primary: true, onPressed: () => Navigator.pop(context, true)),
          ],
        );
      },
    ));
    if (!mounted || t.disposed) return;
    void stay() {
      if (!web) return;
      t.stayedOn.add(AdBlocker.siteOf(url));
      t.controller?.loadUrl(urlRequest: URLRequest(url: WebUri(url)));
    }

    if (open != true) {
      stay();
      return;
    }
    final opened = _BrowserScreenState._isAndroid
        ? await NativeBridge.openLinkInApp(url, package: app?.package)
        : await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication).catchError((_) => false);
    if (opened || !mounted || t.disposed) return;
    // No app took it: the link's own page for that case, else stay.
    final fallback = app?.fallback;
    if (fallback != null && (fallback.startsWith('https://') || fallback.startsWith('http://'))) {
      t.controller?.loadUrl(urlRequest: URLRequest(url: WebUri(fallback)));
      return;
    }
    showSnack(context, 'No app on this device opens this link', kind: ToastKind.error);
    stay();
  }

  // ───── The ad shield ─────

  /// Ads on this site: how many were blocked, pause blocking here (this
  /// tab), or always allow the site.
  void _showShield(BrowserTab t) {
    final site = t.site;
    _overPagePicture(t, () => showKitSheet<void>(
      context: context,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (sheet) => StatefulBuilder(
        builder: (sheet, refresh) {
          final theme = Theme.of(sheet);
          final scheme = theme.colorScheme;
          final global = _prefs.blockAds;
          final allowed = _prefs.adsAllowedOn(site);
          final on = _blocks(t);
          final (title, detail) = !global
              ? ('Ad blocking is off', 'Ads, trackers and pop-ups show on every site.')
              : allowed
                  ? ('Ads allowed on $site', 'This site is on your list of sites allowed to show ads.')
                  : t.adsPaused
                      ? ('Paused on $site', 'Ads show in this tab until it leaves $site.')
                      : (
                          'Ads blocked on $site',
                          t.blocked == 0
                              ? 'Ads, trackers and pop-ups are blocked here.'
                              : '${t.blocked} ${t.blocked == 1 ? 'ad, tracker or pop-up' : 'ads, trackers and pop-ups'} blocked so far.',
                        );
          return SafeArea(
            top: false,
            bottom: !sheet.liquidGlass,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          gradient: on ? context.brand.gradient : null,
                          color: on ? null : scheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Icon(
                          on ? Icons.shield_rounded : Icons.remove_moderator_outlined,
                          color: on ? Colors.white : scheme.onSurfaceVariant,
                          size: 28,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(title, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                            const SizedBox(height: 2),
                            Text(detail, style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (!global)
                    KitSwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: false,
                      title: const Text('Block ads and trackers'),
                      subtitle: const Text('On every site'),
                      onChanged: (v) async {
                        await _prefs.setBlockAds(v);
                        refresh(() {});
                      },
                    )
                  else ...[
                    KitSwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: t.adsPaused || allowed,
                      title: const Text('Pause on this site'),
                      subtitle: Text('In this tab, until it leaves $site'),
                      onChanged: allowed
                          ? null
                          : (v) {
                              t.pausedSite = v ? site : null;
                              _applyAdBlock(t, reload: true);
                              refresh(() {});
                              t.changed();
                            },
                    ),
                    KitSwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: allowed,
                      title: Text('Always allow ads on $site'),
                      subtitle: const Text('Change the list in Settings → Browser'),
                      onChanged: (v) async {
                        if (!v) t.pausedSite = null;
                        await _prefs.setAdsAllowed(site, v);
                        refresh(() {});
                      },
                    ),
                  ],
                  const Divider(height: 16),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.settings_outlined),
                    title: const Text('Browser settings'),
                    onTap: () {
                      Navigator.pop(sheet);
                      _openSettings();
                    },
                  ),
                ],
              ),
            ),
          );
        },
      ),
    ));
  }

  // ───── Media found ─────

  /// Everything found on the page, and sending the page itself to FetchNet.
  void _showMedia(BrowserTab t) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final sniffer = t.sniffer;
    _overPagePicture(t, () => showKitSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 640),
      builder: (context) => SafeArea(
        top: false,
        bottom: !context.liquidGlass,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.75),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
                child: Text('Download from this page', style: theme.textTheme.titleLarge),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: Text(
                  sniffer.found.isEmpty && sniffer.images.isEmpty
                      ? 'Nothing found yet: videos usually appear after you press play. Or send the page to FetchNet.'
                      : 'Tap one to get its download options. Videos usually appear after you press play.',
                  style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: GradientButton(
                  label: 'Send this page to FetchNet',
                  icon: Icons.download_for_offline_rounded,
                  expand: true,
                  height: 50,
                  onPressed: () {
                    Navigator.pop(context);
                    _grab(t, t.url);
                  },
                ),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final (title, items) in [
                      ('Videos', sniffer.found.values.where((m) => !m.isAudio && !m.isSubtitle).toList().reversed.toList()),
                      ('Audio', sniffer.found.values.where((m) => m.isAudio).toList().reversed.toList()),
                      ('Subtitles', sniffer.found.values.where((m) => m.isSubtitle).toList().reversed.toList()),
                    ])
                      if (items.isNotEmpty) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
                          child: Text(
                            '$title · ${items.length}',
                            style: theme.textTheme.labelLarge?.copyWith(color: scheme.primary, fontWeight: FontWeight.w800),
                          ),
                        ),
                        for (final m in items)
                          ListTile(
                            leading: Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                gradient: m.isAudio ? null : context.brand.gradient,
                                color: m.isAudio ? scheme.secondaryContainer : null,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Icon(
                                switch (m.kind) {
                                  SniffedKind.audio => Icons.music_note_rounded,
                                  SniffedKind.video => Icons.movie_rounded,
                                  SniffedKind.subtitle => Icons.closed_caption_rounded,
                                  _ => Icons.stream_rounded,
                                },
                                color: m.isAudio ? scheme.onSecondaryContainer : Colors.white,
                              ),
                            ),
                            title: Text(
                              [m.label, m.format, if (m.sizeBytes != null) formatBytes(m.sizeBytes)].join(' · '),
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            subtitle: Text(_shortUrl(m.url), maxLines: 2, overflow: TextOverflow.ellipsis),
                            trailing: const Icon(Icons.chevron_right_rounded),
                            onTap: () {
                              Navigator.pop(context);
                              if (m.isSubtitle) {
                                _downloadFile(t, m.url, BrowserFileType.subtitle, referer: m.referer);
                              } else {
                                // Its player's address: embed hosts often
                                // only serve media to it.
                                _grab(t, m.url, audio: m.isAudio, referer: m.referer);
                              }
                            },
                          ),
                      ],
                    if (sniffer.images.isNotEmpty)
                      _ImagePicker(
                        images: sniffer.images.values.toList(),
                        referer: t.url,
                        onDownload: (picked) {
                          Navigator.pop(context);
                          _downloadImages(t, picked);
                        },
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    ));
  }
}

/// The Images section of "Media found": previews to pick, then download.
class _ImagePicker extends StatefulWidget {
  const _ImagePicker({required this.images, required this.referer, required this.onDownload});

  final List<SniffedImage> images;
  final String referer;
  final void Function(List<SniffedImage> picked) onDownload;

  @override
  State<_ImagePicker> createState() => _ImagePickerState();
}

class _ImagePickerState extends State<_ImagePicker> {
  final Set<String> _picked = {};

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final images = widget.images;
    final all = _picked.length == images.length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Images · ${images.length}',
                  style: theme.textTheme.labelLarge?.copyWith(color: scheme.primary, fontWeight: FontWeight.w800),
                ),
              ),
              TextButton(
                onPressed: () => setState(() {
                  if (all) {
                    _picked.clear();
                  } else {
                    _picked.addAll(images.map((i) => i.url));
                  }
                }),
                child: Text(all ? 'Select none' : 'Select all'),
              ),
            ],
          ),
          LayoutBuilder(builder: (context, c) {
            final columns = (c.maxWidth / 120).floor().clamp(3, 6);
            return GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: images.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                mainAxisSpacing: 6,
                crossAxisSpacing: 6,
              ),
              itemBuilder: (context, i) {
                final image = images[i];
                final picked = _picked.contains(image.url);
                return Semantics(
                  button: true,
                  selected: picked,
                  label: 'Image ${i + 1}',
                  child: Material(
                    color: scheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(12),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => setState(() {
                        if (!_picked.remove(image.url)) _picked.add(image.url);
                      }),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Image.network(
                            image.url,
                            headers: {'Referer': widget.referer},
                            fit: BoxFit.cover,
                            cacheWidth: 300,
                            errorBuilder: (_, _, _) => Icon(Icons.photo_rounded, color: scheme.onSurfaceVariant),
                          ),
                          if (image.width != null && image.height != null)
                            Positioned(
                              left: 0,
                              right: 0,
                              bottom: 0,
                              child: Container(
                                color: Colors.black54,
                                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                                child: Text(
                                  '${image.width}×${image.height}',
                                  textAlign: TextAlign.center,
                                  maxLines: 1,
                                  style: theme.textTheme.labelSmall?.copyWith(color: Colors.white),
                                ),
                              ),
                            ),
                          Positioned(
                            right: 4,
                            top: 4,
                            child: Container(
                              width: 22,
                              height: 22,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: picked ? scheme.primary : Colors.black26,
                                border: Border.all(color: Colors.white, width: 2),
                              ),
                              child: picked ? Icon(Icons.check_rounded, size: 14, color: scheme.onPrimary) : null,
                            ),
                          ),
                          if (picked)
                            DecoratedBox(
                              decoration: BoxDecoration(
                                border: Border.all(color: scheme.primary, width: 3),
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            );
          }),
          const SizedBox(height: 12),
          GradientButton(
            label: _picked.isEmpty
                ? 'Pick images to download'
                : _picked.length == 1
                    ? 'Download 1 image'
                    : 'Download ${_picked.length} images',
            icon: Icons.download_rounded,
            expand: true,
            height: 48,
            onPressed: _picked.isEmpty ? null : () => widget.onDownload(images.where((i) => _picked.contains(i.url)).toList()),
          ),
        ],
      ),
    );
  }
}
