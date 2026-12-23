part of 'browser_screen.dart';

// Browser Mode's downloads: what a page starts itself, links and media
// picked by long-press or from "Media found", and grabbing a page or
// stream for Home (yt-dlp). FetchNet's downloads do the work; the web
// view never downloads anything itself.

extension _Downloads on _BrowserScreenState {
  /// Cookies, user agent and referer, so a download sees what the browser
  /// sees.
  Future<List<String>> _requestArgs(BrowserTab t, String mediaUrl, {String? referer}) async {
    String? ua;
    try {
      ua = (await t.controller?.evaluateJavascript(source: 'navigator.userAgent'))?.toString();
    } catch (_) {}
    // The page itself when its web view is set aside (a pop-up over it).
    ua ??= t.sniffer.userAgent;
    final cookies = await WebSession.exportCookies(
      {t.url, mediaUrl, ?referer}.toList(),
      await _services.storage.workDir('cookies'),
    );
    final from = referer ?? t.url;
    return [
      if (cookies != null) ...['--cookies', cookies],
      if (ua != null && ua.isNotEmpty) ...['--user-agent', ua],
      if (mediaUrl != from) ...['--referer', from],
    ];
  }

  /// Like a download manager: videos, audio, pictures and subtitles go to
  /// FetchNet's downloads; anything else is refused (with a way to open it
  /// in the browser).
  Future<DownloadStartResponse?> _onDownloadStarting(BrowserTab t, DownloadStartRequest request) async {
    final url = request.url.toString();
    final suggested = request.suggestedFilename;
    final name = BrowserFileType.fileNameFromDisposition(request.contentDisposition) ??
        (suggested != null && suggested.contains('filename') ? BrowserFileType.fileNameFromDisposition(suggested) : suggested);
    final type = BrowserFileType.detect(url: url, mime: request.mimeType, fileName: name);
    // After the WebView has dropped its own download.
    Future<void>.delayed(Duration.zero, () {
      if (!mounted) return;
      if (type == null) {
        _unsupported(url, fileName: name);
      } else {
        _downloadFile(t, url, type, fileName: name, size: request.contentLength > 0 ? request.contentLength : null);
      }
    });
    return DownloadStartResponse(handled: true, action: DownloadStartResponseAction.CANCEL);
  }

  /// Downloads [url] if it's a video, audio, picture or subtitles; it looks
  /// at what the server sends when the URL doesn't say. Anything else gets
  /// "File not supported".
  /// [picture]: a picture long-pressed on the page (an SVG one is saved too).
  Future<void> _downloadUrl(BrowserTab t, String url, {String? referer, String? title, BrowserFileType? type, bool picture = false}) =>
      _promptOnce(url, () => _downloadUrlNow(t, url, referer: referer, title: title, type: type, picture: picture));

  Future<void> _downloadUrlNow(BrowserTab t, String url, {String? referer, String? title, BrowserFileType? type, bool picture = false}) async {
    var kind = type ?? BrowserFileType.detect(url: url);
    String? fileName;
    String? extension;
    int? size;
    // A long-pressed SVG picture is saved as what it is (FetchNet doesn't
    // count SVGs as pictures anywhere else).
    if (kind == null && picture && BrowserFileType.extensionOf(url) == 'svg') {
      kind = BrowserFileType.image;
      extension = 'svg';
    }
    if (kind == null) {
      showSnack(context, 'Checking what this link is…');
      String? cookie;
      try {
        cookie = await WebSession.cookieHeader([url]);
      } catch (_) {}
      final head = await t.sniffer.probe(url, headers: {
        'Referer': referer ?? t.url,
        if (cookie != null && cookie.isNotEmpty) 'Cookie': cookie,
      });
      fileName = BrowserFileType.fileNameFromDisposition(head?.disposition);
      size = head?.length;
      kind = BrowserFileType.detect(url: url, mime: head?.contentType, fileName: fileName);
      if (kind == null && picture && (head?.contentType ?? '').contains('svg')) {
        kind = BrowserFileType.image;
        extension = 'svg';
      }
    }
    if (!mounted) return;
    // Already inside _promptOnce: the prompts themselves, not their guards.
    if (kind == null) {
      await _overPagePicture(t, () => showUnsupportedFileDialog(context, url: url, fileName: fileName));
      return;
    }
    await _downloadFileNow(t, url, kind, fileName: fileName ?? title, size: size, referer: referer, extension: extension);
  }

  static String _promptKey(String url) => url.split('#').first;

  /// Runs [prompt] unless a download prompt is already open, or [url] was
  /// just offered.
  Future<void> _promptOnce(String url, Future<void> Function() prompt) async {
    final key = _promptKey(url);
    final now = DateTime.now();
    if (_prompting) return;
    if (key == _lastPromptUrl && now.difference(_lastPromptAt) < const Duration(seconds: 4)) return;
    _prompting = true;
    _lastPromptUrl = key;
    _lastPromptAt = now;
    try {
      await prompt();
    } finally {
      _prompting = false;
      _lastPromptAt = DateTime.now();
    }
  }

  /// [_downloadFileNow], one prompt at a time.
  Future<void> _downloadFile(BrowserTab t, String url, BrowserFileType type, {String? fileName, int? size, String? referer}) =>
      _promptOnce(url, () => _downloadFileNow(t, url, type, fileName: fileName, size: size, referer: referer));

  /// "File not supported", one prompt at a time.
  Future<void> _unsupported(String url, {String? fileName}) =>
      _promptOnce(url, () => _overPagePicture(_tab, () => showUnsupportedFileDialog(context, url: url, fileName: fileName)));

  /// The download folder, asked for when it isn't there yet.
  Future<bool> _ensureDownloadDir() async {
    final services = _services;
    if (services.storage.downloadDir != null) return true;
    await services.storage.ensureDownloadDir(requestPermission: true);
    if (!mounted) return false;
    if (services.storage.downloadDir == null) {
      showSnack(context, services.storage.error ?? 'The download folder isn\'t available.', kind: ToastKind.error);
      return false;
    }
    return true;
  }

  void _downloadingNote(String text) {
    final services = _services;
    final navigator = Navigator.of(context, rootNavigator: true);
    showSnack(
      context,
      text,
      kind: ToastKind.success,
      actionLabel: 'View',
      onAction: () {
        navigator.popUntil((r) => r.isFirst);
        services.tabRequest.value = 1;
      },
    );
  }

  /// Hands one file to FetchNet's downloads: streams to yt-dlp (via Home),
  /// video and audio to yt-dlp with the browser's cookies (resumable),
  /// pictures and subtitles straight from their URL.
  Future<void> _downloadFileNow(
    BrowserTab t,
    String url,
    BrowserFileType type, {
    String? fileName,
    int? size,
    String? referer,
    String? extension,
  }) async {
    if (type == BrowserFileType.stream) {
      await _grab(t, url, referer: referer);
      return;
    }
    if (!await _ensureDownloadDir()) return;
    final from = referer ?? t.url;
    final urlExt = BrowserFileType.extensionOf(fileName) ?? BrowserFileType.extensionOf(url);
    final ext = extension ??
        (BrowserFileType.fromExtension(urlExt) == type
            ? (urlExt == 'jpeg' ? 'jpg' : urlExt!)
            : switch (type) {
                BrowserFileType.video || BrowserFileType.stream => 'mp4',
                BrowserFileType.audio => 'm4a',
                BrowserFileType.image => 'jpg',
                BrowserFileType.subtitle => 'srt',
              });
    var title = fileName ?? '';
    final dot = title.lastIndexOf('.');
    if (dot > 0 && BrowserFileType.extensionOf(title) != null) title = title.substring(0, dot);
    if (title.trim().isEmpty) title = t.title ?? (t.host.isEmpty ? 'Download' : t.host);
    final host = t.host;
    final label = switch (type) {
      BrowserFileType.video || BrowserFileType.stream => 'Video',
      BrowserFileType.audio => 'Audio',
      BrowserFileType.image => 'Image',
      BrowserFileType.subtitle => 'Subtitles',
    };
    final detail = [ext.toUpperCase(), if (size != null) formatBytes(size)].join(' · ');

    final MediaInfo info;
    final DownloadOption option;
    if (type == BrowserFileType.video || type == BrowserFileType.audio) {
      final args = await _requestArgs(t, url, referer: from);
      info = MediaInfo(url: url, title: title, raw: const {}, extractor: host, requestArgs: args);
      option = DownloadOption(
        kind: type.kind,
        label: label,
        detail: detail,
        sizeBytes: size,
        extension: ext,
        // The file as the site serves it.
        formatArgs: const [],
      );
    } else {
      String? ua;
      try {
        ua = (await t.controller?.evaluateJavascript(source: 'navigator.userAgent'))?.toString();
      } catch (_) {}
      // The page itself when its web view is set aside (a pop-up over it).
      ua ??= t.sniffer.userAgent;
      final cookie = await WebSession.cookieHeader([url]);
      info = MediaInfo(url: url, title: title, raw: const {}, thumbnail: type == BrowserFileType.image ? url : null, extractor: host);
      option = DownloadOption(
        kind: type.kind,
        label: label,
        detail: detail,
        sizeBytes: size,
        extension: ext,
        formatArgs: const [],
        directUrl: url,
        directHeaders: {
          'Referer': from,
          if (ua != null && ua.isNotEmpty) 'User-Agent': ua,
          if (cookie.isNotEmpty) 'Cookie': cookie,
        },
      );
    }
    if (!mounted) return;
    final name = await _overPagePicture(t, () => showRenameDialog(context, info: info, option: option));
    if (name == null || !mounted) return;
    await _services.downloads.enqueue(info: info, option: option, fileBaseName: name);
    if (mounted) _downloadingNote('Downloading $name.$ext');
  }

  /// Hands [mediaUrl] (a page, or a stream on it) back to Home. [referer]:
  /// the embedded player it was found in, when not the page itself.
  /// [pageUrl]: the page it belongs to (the tab's by default).
  Future<void> _grab(BrowserTab t, String mediaUrl, {bool audio = false, String? referer, String? pageUrl}) async {
    if (_grabbing) return;
    _setGrabbing(true);
    try {
      final args = await _requestArgs(t, mediaUrl, referer: referer);
      if (!mounted) return;
      _saveTabs();
      Navigator.of(context).pop(BrowserGrab(
        pageUrl: pageUrl ?? t.url,
        mediaUrl: mediaUrl,
        pageTitle: pageUrl == null ? t.title : null,
        requestArgs: args,
        audio: audio,
      ));
    } finally {
      if (mounted) _setGrabbing(false);
    }
  }

  /// Saves pictures found on the page straight from their URLs, each with
  /// the cookies the browser would send to that image's host, the page as
  /// referer and the browser's user agent. One image asks for a name;
  /// several are named after the page.
  Future<void> _downloadImages(BrowserTab t, List<SniffedImage> picked) async {
    if (picked.isEmpty || !await _ensureDownloadDir()) return;
    final services = _services;
    String? ua;
    try {
      ua = (await t.controller?.evaluateJavascript(source: 'navigator.userAgent'))?.toString();
    } catch (_) {}
    // The page itself when its web view is set aside (a pop-up over it).
    ua ??= t.sniffer.userAgent;
    final host = t.host;
    final title = (t.title?.trim().isNotEmpty ?? false) ? t.title!.trim() : (host.isEmpty ? 'Image' : host);
    final cookiesByHost = <String, String>{};
    final tasks = <(MediaInfo, DownloadOption)>[];
    for (final image in picked) {
      final imageHost = Uri.tryParse(image.url)?.host ?? '';
      final cookie = cookiesByHost[imageHost] ??= await WebSession.cookieHeader([image.url]);
      final info = MediaInfo(url: image.url, title: title, raw: const {}, thumbnail: image.url, extractor: host);
      final option = DownloadOption(
        kind: MediaKind.image,
        label: 'Image',
        detail: [
          image.extension.toUpperCase(),
          if (image.width != null && image.height != null) '${image.width}×${image.height}',
        ].join(' · '),
        extension: image.extension,
        formatArgs: const [],
        directUrl: image.url,
        directHeaders: {
          'Referer': t.url,
          if (ua != null && ua.isNotEmpty) 'User-Agent': ua,
          if (cookie.isNotEmpty) 'Cookie': cookie,
        },
      );
      tasks.add((info, option));
    }
    if (!mounted) return;
    final names = <String>[];
    if (tasks.length == 1) {
      final name = await _overPagePicture(t, () => showRenameDialog(context, info: tasks.first.$1, option: tasks.first.$2));
      if (name == null || !mounted) return;
      names.add(name);
    } else {
      var base = StorageService.sanitizeFileName(title, maxLength: 100);
      if (base.isEmpty) base = StorageService.randomFileName(audio: false, label: 'Image');
      final taken = {...services.downloads.reservedNames};
      for (var i = 0; i < tasks.length; i++) {
        final name = services.storage.uniqueBaseName('$base ${i + 1}', alsoTaken: taken, kind: MediaKind.image);
        taken.add(name.toLowerCase());
        names.add(name);
      }
    }
    for (var i = 0; i < tasks.length; i++) {
      await services.downloads.enqueue(info: tasks[i].$1, option: tasks[i].$2, fileBaseName: names[i]);
    }
    if (!mounted) return;
    _downloadingNote(tasks.length == 1 ? 'Downloading ${names.first}.${tasks.first.$2.extension}' : 'Downloading ${tasks.length} images');
  }
}
