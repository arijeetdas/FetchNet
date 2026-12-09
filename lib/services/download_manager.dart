import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../core/format.dart';
import '../core/platform/native_bridge.dart';
import '../engine/engine.dart';
import '../engine/gallery_engine.dart';
import '../models/download_models.dart';
import '../models/media_info.dart';
import 'extra_settings.dart';
import 'fetch_service.dart';
import 'history_store.dart';
import '../models/creator_job.dart';
import 'audio_tags.dart';
import 'lyrics_service.dart';
import 'lyrics_store.dart';
import 'mp3_lyrics.dart';
import 'storage_service.dart';
import 'stream_relay.dart';

/// Extra yt-dlp arguments a download gets from the user's settings.
typedef DownloadArgsProvider = List<String> Function(MediaInfo info, DownloadOption option);

/// Where the queue is kept between runs (one JSON string per task).
class QueueStore {
  const QueueStore({required this.load, required this.save});

  final List<String> Function() load;
  final Future<void> Function(List<String> tasks) save;
}

/// Queues and runs downloads, tracks their progress and records history.
///
/// The queue survives closing the app ([queueStore]): downloads that were
/// running carry on from their partial files, paused ones stay paused.
/// How many run at once, a speed limit and "Wi-Fi only" come from
/// [settings].
class DownloadManager extends ChangeNotifier {
  DownloadManager({
    required this.engine,
    required this.storage,
    required this.history,
    this.extraArgs,
    this.cookieArgs,
    this.gallery,
    this.settings,
    this.queueStore,
    this.onWifi,
    this.lyricsService,
  }) {
    settings?.addListener(_onSettings);
    engine.status.addListener(_pump);
    gallery?.status.addListener(_pump);
  }

  final YtDlpEngine engine;

  /// Downloads the files of posts (options with [DownloadOption.gallery]).
  final GalleryDlEngine? gallery;
  final StorageService storage;
  final HistoryStore history;
  final DownloadArgsProvider? extraArgs;

  /// The browser's sign-in for a link, tried when a download is refused.
  final CookieArgsProvider? cookieArgs;

  /// Settings → Extra Settings (downloads at once, speed limit, Wi-Fi only).
  final ExtraSettings? settings;
  final QueueStore? queueStore;

  /// Whether the device is on Wi-Fi (or another unmetered network); `null`
  /// on platforms where it doesn't matter.
  final Future<bool> Function()? onWifi;

  /// Synced lyrics for songs (Settings → Extra Settings → Lyrics).
  final LyricsService? lyricsService;

  int get _maxConcurrent => settings?.maxConcurrent ?? 3;

  /// Tasks being paused (their engine is stopping), and whether each goes
  /// back to the queue (Wi-Fi lost) instead of staying paused.
  final Map<String, bool> _pausing = {};

  /// Last known network state, for "Wi-Fi only".
  bool _wifiOk = true;
  Timer? _networkTimer;

  /// yt-dlp extracts the page again for every download, and YouTube now and
  /// then refuses one run (403, bot check, a format briefly missing) that
  /// works seconds later. Such failures are retried before giving up.
  static const _autoRetries = 2;

  final List<DownloadTask> _tasks = [];
  final Map<String, EngineRun> _runs = {};

  /// Plain HTTP downloads (thumbnails), closed to cancel.
  final Map<String, HttpClient> _direct = {};
  bool _askedNotificationPermission = false;
  DateTime _lastNotify = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _notifyTimer;

  /// Active and failed tasks (completed / cancelled ones leave the list).
  List<DownloadTask> get tasks => List.unmodifiable(_tasks);

  int get activeCount => _tasks.where((t) => t.isActive).length;

  /// Base names reserved by queued / running downloads.
  Set<String> get reservedNames =>
      _tasks.where((t) => t.isActive).map((t) => t.fileBaseName.toLowerCase()).toSet();

  /// Whether downloads of kinds [a] and [b] land in the same folder (a
  /// post's files go to all of them).
  static bool _sameFolder(MediaKind a, MediaKind b) =>
      a == MediaKind.post || b == MediaKind.post || MediaFolder.forKind(a) == MediaFolder.forKind(b);

  /// The History download that already used [name] for the folder [kind]
  /// saves to, even if its file was deleted since (from a gallery or file
  /// manager): reusing the name would mix the two up.
  HistoryEntry? historyEntryNamed(String name, MediaKind kind) {
    final wanted = name.toLowerCase();
    for (final e in history.entries) {
      if (e.status != DownloadStatus.completed) continue;
      if (e.fileName.toLowerCase() == wanted && _sameFolder(e.kind, kind)) return e;
    }
    return null;
  }

  /// Names (lower-case) a new download of [kind] shouldn't take: queued or
  /// running downloads, and History's downloads to the same folder.
  Set<String> takenNames(MediaKind kind) => {
        ...reservedNames,
        for (final e in history.entries)
          if (e.status == DownloadStatus.completed && _sameFolder(e.kind, kind)) e.fileName.toLowerCase(),
      };

  /// Finished downloads of [url] whose files are still on disk (the same
  /// video saved before, maybe under another name).
  List<HistoryEntry> savedCopiesOf(String url) => [
        for (final e in history.entries)
          if (e.status == DownloadStatus.completed && e.url == url && e.allFiles.any((f) => File(f).existsSync())) e,
      ];

  /// History entries whose file still exists in the download folder under the
  /// name it was saved with.
  List<HistoryEntry> get completedFiles {
    final seen = <String>{};
    return history.entries
        .where((e) => e.status == DownloadStatus.completed && e.filePath != null && storage.isInDownloadDir(e.filePath!))
        .where((e) => seen.add(HistoryStore.fileKey(e)!))
        .toList();
  }

  int _idSeq = 0;
  String _newId() => 'dl-${DateTime.now().microsecondsSinceEpoch}-${_idSeq++}';

  /// [subtitleArgs]: yt-dlp arguments for subtitles (see `subtitleArgs`).
  /// [lyricsText]: lyrics the user picked or imported for a song (instead of
  /// looking them up); [noLyrics]: the user chose none.
  Future<void> enqueue({
    required MediaInfo info,
    required DownloadOption option,
    required String fileBaseName,
    List<String> subtitleArgs = const [],
    String? lyricsText,
    bool noLyrics = false,
    CreatorJob? creator,
  }) async {
    await _askNotificationPermissionOnce();
    // A song saved as audio gets its synced lyrics, when they're turned on
    // (not a clip of it: the lyrics' times wouldn't match).
    final song = option.kind == MediaKind.audio && option.directUrl == null && option.gallery == null && creator == null;
    final picked = song && !noLyrics && lyricsText != null && lyricsText.trim().isNotEmpty ? lyricsText : null;
    final lyrics = song && !noLyrics && picked == null && settings?.lyrics == true ? LyricsQuery.fromInfo(info) : null;
    final task = DownloadTask(
      id: _newId(),
      url: info.url,
      title: info.title,
      fileBaseName: fileBaseName,
      option: option,
      requestArgs: info.requestArgs,
      extraArgs: option.directUrl != null || option.gallery != null
          ? const []
          : (extraArgs?.call(info, option) ?? const []),
      subtitleArgs: subtitleArgs,
      thumbnail: info.thumbnail,
      extractor: info.extractor,
      lyrics: lyrics,
      lyricsText: picked,
      creator: creator,
      lyricsMode: lyrics == null && picked == null ? null : (settings?.lyricsMode ?? SubtitleMode.embed).name,
    );
    await _keepLookup(task, info);
    _tasks.insert(0, task);
    notifyListeners();
    _pump();
  }

  /// Saves the lookup's answer for [task] (see [DownloadTask.infoJsonPath]):
  /// one video with its formats, not a playlist, a live stream or a file
  /// FetchNet downloads itself.
  Future<void> _keepLookup(DownloadTask task, MediaInfo info) async {
    if (info.isPlaylist || info.listedAsPlaylist || info.isLive) return;
    if (task.option.directUrl != null || task.option.gallery != null) return;
    if (info.raw['formats'] is! List && info.raw['url'] == null) return;
    try {
      final dir = await storage.workDir('parts/${task.id}');
      final file = File(p.join(dir.path, 'lookup.info.json'));
      await file.writeAsString(jsonEncode(info.raw));
      task
        ..infoJsonPath = file.path
        ..infoFetchedAt = info.fetchedAt;
    } catch (_) {
      // Then the download reads the page, as it always did.
    }
  }

  /// What yt-dlp starts from: the lookup's saved answer while its stream
  /// links are still good (YouTube's last about six hours, other sites'
  /// often much less), else the page itself.
  List<String> _source(DownloadTask task) {
    final path = task.infoJsonPath;
    final at = task.infoFetchedAt;
    if (path != null && at != null) {
      final life = isYouTubeLink(task.url) ? const Duration(hours: 3) : const Duration(minutes: 20);
      if (DateTime.now().difference(at) < life && File(path).existsSync()) return ['--load-info-json', path];
    }
    task.infoJsonPath = null;
    return ['--', task.url];
  }

  /// After a failed attempt that started from the saved answer, the next
  /// one reads the page (its links may have gone stale, or need a sign-in).
  void _forgetLookupAfter(DownloadTask task, List<String> source, EngineResult result) {
    if (source.first == '--load-info-json' && !result.ok && !result.cancelled) task.infoJsonPath = null;
  }

  // ───── Pause & resume ─────

  /// Stops [task] and keeps what it downloaded so far; [resume] carries on
  /// from there.
  Future<void> pause(DownloadTask task) => _pause(task, requeue: false);

  Future<void> _pause(DownloadTask task, {required bool requeue}) async {
    if (task.status == DownloadStatus.queued) {
      if (requeue) return;
      task
        ..status = DownloadStatus.paused
        ..stage = null;
      notifyListeners();
      _syncNotifications();
      return;
    }
    if (!task.isRunning || _pausing.containsKey(task.id)) return;
    _pausing[task.id] = requeue;
    task.stage = 'Pausing…';
    notifyListeners();
    _direct[task.id]?.close(force: true);
    await _runs[task.id]?.cancel();
  }

  /// Puts a paused download back in the queue.
  void resume(DownloadTask task) {
    if (task.status != DownloadStatus.paused) return;
    task
      ..status = DownloadStatus.queued
      ..stage = null
      ..speed = null
      ..eta = null;
    notifyListeners();
    _pump();
  }

  bool get hasPausable => _tasks.any((t) => t.status == DownloadStatus.queued || t.isRunning);
  bool get hasPaused => _tasks.any((t) => t.status == DownloadStatus.paused);

  Future<void> pauseAll() async {
    // Waiting ones first, so a freed slot doesn't start them.
    for (final t in _tasks.where((t) => t.status == DownloadStatus.queued).toList()) {
      await pause(t);
    }
    await Future.wait([for (final t in _tasks.where((t) => t.isRunning).toList()) pause(t)]);
  }

  void resumeAll() {
    for (final t in _tasks.reversed.where((t) => t.status == DownloadStatus.paused).toList()) {
      t
        ..status = DownloadStatus.queued
        ..stage = null;
    }
    notifyListeners();
    _pump();
  }

  /// A paused task whose engine has stopped: kept with its partial files.
  void _settlePause(DownloadTask task) {
    final requeue = _pausing.remove(task.id) ?? false;
    task
      ..status = requeue ? DownloadStatus.queued : DownloadStatus.paused
      ..stage = null
      ..speed = null
      ..eta = null;
    _syncNotifications();
  }

  // ───── The saved queue ─────

  /// Loads the queue saved by the last run. Running downloads restart from
  /// their partial files (yt-dlp continues `.part` files); work folders of
  /// downloads no longer in the queue are deleted.
  Future<void> restore() async {
    final store = queueStore;
    if (store == null) return;
    final restored = <DownloadTask>[];
    for (final s in store.load()) {
      try {
        final t = DownloadTask.fromJson((jsonDecode(s) as Map).cast<String, dynamic>());
        if (t != null && !_tasks.any((x) => x.id == t.id)) restored.add(t);
      } catch (_) {}
    }
    _tasks.addAll(restored);
    try {
      final parts = await storage.workDir('parts');
      final keep = {for (final t in _tasks) t.id};
      for (final d in parts.listSync().whereType<Directory>()) {
        if (!keep.contains(p.basename(d.path))) unawaited(_cleanup(d));
      }
    } catch (_) {}
    if (settings?.wifiOnly == true) await _checkNetwork();
    notifyListeners();
    _pump();
  }

  String _savedSignature = '';

  /// Saves the queue when a task was added, removed or changed state
  /// (progress alone doesn't count).
  void _saveQueue() {
    final store = queueStore;
    if (store == null) return;
    final unfinished = _tasks.where((t) => t.isActive || t.status == DownloadStatus.failed).toList();
    final signature = [
      for (final t in unfinished) '${t.id}:${t.isRunning ? 'run' : t.status.name}:${t.subtitleArgs.length}',
    ].join(',');
    if (signature == _savedSignature) return;
    _savedSignature = signature;
    unawaited(store.save([for (final t in unfinished) jsonEncode(t.toJson())]));
  }

  @override
  void notifyListeners() {
    super.notifyListeners();
    _saveQueue();
  }

  // ───── Settings & network ─────

  void _onSettings() {
    if (settings?.wifiOnly == true) unawaited(_checkNetwork());
    _pump();
    notifyListeners();
  }

  Future<void> _checkNetwork() async {
    final check = onWifi;
    final ok = check == null ? true : await check().catchError((_) => true);
    if (ok == _wifiOk) return;
    _wifiOk = ok;
    _pump();
    notifyListeners();
  }

  bool get _waitingForWifi => settings?.wifiOnly == true && !_wifiOk;

  /// Keeps an eye on the network while downloads wait for Wi-Fi, or run
  /// with "Wi-Fi only" on (to pause them when Wi-Fi is lost).
  void _watchNetwork() {
    final watch = settings?.wifiOnly == true && onWifi != null && _tasks.any((t) => t.status == DownloadStatus.queued || t.isRunning);
    if (watch) {
      _networkTimer ??= Timer.periodic(const Duration(seconds: 8), (_) => _checkNetwork());
    } else {
      _networkTimer?.cancel();
      _networkTimer = null;
    }
  }

  Future<void> retry(DownloadTask failed) async {
    _tasks.remove(failed);
    final task = DownloadTask(
      id: _newId(),
      url: failed.url,
      title: failed.title,
      fileBaseName: storage.uniqueBaseName(
        failed.fileBaseName,
        alsoTaken: takenNames(failed.option.kind),
        kind: failed.option.kind,
        folders: failed.option.kind == MediaKind.post,
      ),
      option: failed.option,
      requestArgs: failed.requestArgs,
      extraArgs: failed.extraArgs,
      subtitleArgs: failed.subtitleArgs,
      thumbnail: failed.thumbnail,
      extractor: failed.extractor,
      lyrics: failed.lyrics,
      lyricsMode: failed.lyricsMode,
      lyricsText: failed.lyricsText,
      creator: failed.creator,
    );
    _tasks.insert(0, task);
    notifyListeners();
    _pump();
  }

  void dismiss(DownloadTask task) {
    _tasks.remove(task);
    notifyListeners();
  }

  Future<void> cancel(DownloadTask task) async {
    if (task.status == DownloadStatus.queued || task.status == DownloadStatus.paused) {
      task.status = DownloadStatus.cancelled;
      _tasks.remove(task);
      await _record(task);
      _finishNotification(task);
      unawaited(storage.workDir('parts/${task.id}').then(_cleanup));
      notifyListeners();
      return;
    }
    if (_pausing.containsKey(task.id)) {
      // Pausing and now cancelled: it ends as cancelled.
      _pausing.remove(task.id);
    }
    task.stage = 'Cancelling…';
    notifyListeners();
    _direct[task.id]?.close(force: true);
    await _runs[task.id]?.cancel();
  }

  /// Deletes a downloaded file from disk (history keeps the record). A post
  /// loses all its files, and its folder once empty.
  Future<void> deleteFile(HistoryEntry entry) async {
    final paths = entry.allFiles;
    if (paths.isEmpty) return;
    for (final path in paths) {
      try {
        final f = File(path);
        if (f.existsSync()) f.deleteSync();
      } catch (_) {}
      await NativeBridge.scanFile(path);
      // A song's lyrics go with it: its .lrc and FetchNet's own copy.
      if (entry.kind == MediaKind.audio) {
        final lrc = File(p.setExtension(path, '.lrc'));
        try {
          if (lrc.existsSync() && !p.equals(lrc.path, path)) {
            lrc.deleteSync();
            await NativeBridge.scanFile(lrc.path);
          }
        } catch (_) {}
        await LyricsStore.remove(path);
      }
    }
    // Posts saved by v1.2.0 had a folder of their own: it goes once empty.
    // The FetchNet folder and its type folders always stay.
    final root = storage.downloadDir;
    if (entry.files.length > 1 && root != null) {
      final keep = {root, for (final f in MediaFolder.values) p.join(root, f.folderName)};
      for (final folder in {for (final path in paths) p.dirname(path)}) {
        try {
          final d = Directory(folder);
          if (!keep.any((k) => p.equals(k, folder)) && p.isWithin(root, folder) && d.listSync().isEmpty) d.deleteSync();
        } catch (_) {}
      }
    }
    notifyListeners();
  }

  Future<void> _askNotificationPermissionOnce() async {
    if (_askedNotificationPermission || kIsWeb || !Platform.isAndroid) return;
    _askedNotificationPermission = true;
    await NativeBridge.requestPermission('notifications');
  }

  /// Why a queued task isn't starting yet, or `null` when it can.
  String? _holdReason(DownloadTask task) {
    if (_waitingForWifi) return 'Waiting for Wi-Fi';
    if (task.option.directUrl != null) return null;
    if (task.option.gallery != null) {
      final g = gallery;
      if (g != null && g.isSupported && !g.status.value.isReady) return 'Waiting for gallery-dl…';
      return null;
    }
    if (engine.isSupported && !engine.status.value.isReady) return 'Waiting for yt-dlp…';
    return null;
  }

  void _pump() {
    // "Wi-Fi only" and Wi-Fi was lost: running downloads go back to the
    // queue (keeping their partial files) until it's back.
    if (_waitingForWifi) {
      for (final t in _tasks.where((t) => t.isRunning).toList()) {
        unawaited(_pause(t, requeue: true));
      }
    }
    final running = _tasks.where((t) => t.isRunning).length;
    var slots = _maxConcurrent - running;
    var changed = false;
    // Oldest first.
    for (final task in _tasks.reversed.toList()) {
      if (task.status != DownloadStatus.queued) continue;
      final hold = _holdReason(task);
      if (task.stage != hold) {
        task.stage = hold;
        changed = true;
      }
      if (hold != null || slots <= 0) continue;
      slots--;
      unawaited(_run(task));
    }
    _watchNetwork();
    if (changed) notifyListeners();
    _syncNotifications();
  }

  Future<void> _run(DownloadTask task) async {
    task.status = DownloadStatus.starting;
    task.stage = 'Starting…';
    notifyListeners();

    // "Wi-Fi only": check the network now rather than trusting the last look.
    if (settings?.wifiOnly == true && onWifi != null) {
      await _checkNetwork();
      if (_waitingForWifi) {
        task
          ..status = DownloadStatus.queued
          ..stage = 'Waiting for Wi-Fi';
        notifyListeners();
        _watchNetwork();
        return;
      }
    }

    final root = storage.downloadDir ?? await storage.ensureDownloadDir(requestPermission: true);
    if (root == null) {
      _fail(task, storage.error ?? 'The download folder isn\'t available.');
      return;
    }
    if (task.option.gallery != null) {
      // A post's files are sorted into the type folders one by one.
      await _runGallery(task, root);
      notifyListeners();
      _pump();
      return;
    }
    // Everything else goes into its type folder: FetchNet/Images, Audio or Video.
    final dir = storage.dirForKind(task.option.kind) ?? root;
    if (task.option.directUrl != null) {
      await _runDirect(task, dir);
      notifyListeners();
      _pump();
      return;
    }
    final temp = await storage.workDir('parts/${task.id}');
    // A snapshot's short piece of video, or a whole download to cut a part
    // from, goes to a work folder; only the result reaches the download folder.
    final creatorWork = task.creator == null ? null : (await storage.workDir('creator/${task.id}')).path;
    String ytHome() => creatorWork != null && (task.cutLocally || task.creator!.isSnapshot) ? creatorWork : dir;
    var extra = task.extraArgs;
    var retriesLeft = _autoRetries;

    // A song: its synced lyrics, looked up before downloading so FFmpeg can
    // write them into the file while it adds the other tags.
    // Lyrics picked on Home are used as they are.
    String? lrc = task.lyricsText;
    var lyricsArgs = const <String>[];
    final lyrics = task.lyrics;
    if (lrc == null && lyrics != null && lyricsService != null) {
      task.stage = 'Looking up lyrics…';
      notifyListeners();
      try {
        // Up to five LRCLIB searches (by name, then each part of the title).
        lrc = await lyricsService!.synced(lyrics).timeout(const Duration(seconds: 45));
      } catch (_) {}
      if (_pausing.containsKey(task.id)) {
        _settlePause(task);
        notifyListeners();
        _pump();
        return;
      }
      if (task.stage == 'Cancelling…') {
        task.status = DownloadStatus.cancelled;
        _tasks.remove(task);
        await _record(task);
        _finishNotification(task);
        notifyListeners();
        _pump();
        return;
      }
      task.stage = 'Starting…';
    }
    if (lrc != null && task.lyricsMode != SubtitleMode.file.name && engine.status.value.ffmpegAvailable) {
      lyricsArgs = lyricsEmbedArgs(lrc, formatArgs: task.option.formatArgs);
    }

    void resetProgress(String stage) {
      task
        ..resetProgress()
        ..status = DownloadStatus.starting
        ..stage = stage;
      notifyListeners();
      _syncNotifications();
    }

    // A clip or snapshot: cut straight from the streams first (fast); the
    // part downloads below are its fallbacks.
    if (task.creator != null && !task.cutLocally && !task.directTried && engine.status.value.ffmpegAvailable) {
      task.directTried = true;
      final cut = await _directCut(task, dir);
      if (cut == _Cut.stopped) {
        task.directTried = false; // resumed: tried again
        await _settleStop(task);
        notifyListeners();
        _pump();
        return;
      }
      if (cut == _Cut.done) {
        await _complete(task, dir);
        notifyListeners();
        _pump();
        return;
      }
      resetProgress('Trying another way…');
    }

    while (true) {
      // Just a part: FFmpeg downloads it and reports its own progress. A part
      // that makes no progress for a minute is given up on (below).
      final sections = task.creator != null && !task.cutLocally;
      Timer? watchdog;
      if (sections) {
        task
          ..filePath = null
          ..sectionPart = 0
          ..sectionStalled = false
          ..sectionActivity = DateTime.now().add(const Duration(seconds: 30)); // yt-dlp reads the page first
        watchdog = Timer.periodic(const Duration(seconds: 5), (_) {
          final last = task.sectionActivity;
          if (last == null || task.status == DownloadStatus.processing) return;
          if (DateTime.now().difference(last) > const Duration(seconds: 60)) {
            task.sectionStalled = true;
            unawaited(_runs[task.id]?.cancel());
          }
        });
      }
      final result = await _runYtDlp(task, ytHome(), temp, [...extra, ...lyricsArgs]);
      watchdog?.cancel();
      // Paused: the partial files stay in the work folder for later.
      if (_pausing.containsKey(task.id)) {
        _settlePause(task);
        notifyListeners();
        _pump();
        return;
      }
      // FFmpeg couldn't download just the part (or stalled): download the
      // whole video with yt-dlp's own downloader, and cut it on the device.
      final partMissing = result.ok && (task.filePath == null || !File(task.filePath!).existsSync() || File(task.filePath!).lengthSync() == 0);
      if (sections && task.stage != 'Cancelling…' && (task.sectionStalled || (!result.ok && !result.cancelled) || partMissing)) {
        task
          ..cutLocally = true
          ..sectionStalled = false;
        resetProgress(task.option.kind == MediaKind.audio ? 'Downloading the whole audio to cut it…' : 'Downloading the whole video to cut it…');
        continue;
      }
      if (!result.ok && !result.cancelled && task.stage != 'Cancelling…') {
        final raw = result.stderr.isEmpty ? result.stdout : result.stderr;
        final lower = raw.toLowerCase();
        // Subtitles are extra: when the site refuses them (often a 429 on
        // automatic captions), the video downloads without them.
        if (task.subtitleArgs.isNotEmpty && lower.contains('subtitle')) {
          task.subtitleArgs = const [];
          resetProgress('Retrying without subtitles…');
          continue;
        }
        // Lyrics inside the song are extra too: when writing the tags fails,
        // they're saved as a .lrc file next to it instead.
        if (lyricsArgs.isNotEmpty && (lower.contains('metadata') || lower.contains('postprocess'))) {
          lyricsArgs = const [];
          resetProgress('Retrying without lyrics inside…');
          continue;
        }
        // Cover art is a nice-to-have: when embedding it fails (a format or
        // platform without support), the download runs once more without it.
        if (extra.isNotEmpty && lower.contains('thumbnail')) {
          extra = const [];
          resetProgress('Retrying without cover art…');
          continue;
        }
        final message = extractEngineError(raw);
        if (retriesLeft > 0 && !isPermanentEngineError(message)) {
          retriesLeft--;
          resetProgress('Retrying…');
          await _addCookiesIfRefused(task, message);
          await Future<void>.delayed(Duration(seconds: 2 * (_autoRetries - retriesLeft)));
          if (_pausing.containsKey(task.id)) {
            _settlePause(task);
            notifyListeners();
            _pump();
            return;
          }
          if (task.stage != 'Cancelling…') continue;
        }
      }
      unawaited(_cleanup(temp));
      if (result.cancelled || task.stage == 'Cancelling…') {
        task.status = DownloadStatus.cancelled;
        _tasks.remove(task);
        await _record(task);
        _finishNotification(task);
      } else if (result.ok) {
        // The .lrc file goes next to the song before it's reported done.
        final keepFile = task.lyricsMode != SubtitleMode.embed.name || lyricsArgs.isEmpty;
        if (lrc != null && keepFile) task.lyricsFile = lrc;
        task.lyricsInside = lyricsArgs.isEmpty ? null : lrc;
        if (task.creator != null && !await _finishCreator(task, dir)) {
          // Stopped while FFmpeg worked: paused, cancelled, or failed (said).
          if (_pausing.containsKey(task.id)) {
            _settlePause(task);
          } else if (task.stage == 'Cancelling…') {
            task.status = DownloadStatus.cancelled;
            _tasks.remove(task);
            await _record(task);
            _finishNotification(task);
          }
          break;
        }
        await _complete(task, dir);
      } else {
        final message = extractEngineError(result.stderr.isEmpty ? result.stdout : result.stderr);
        _fail(task, message);
      }
      break;
    }
    notifyListeners();
    _pump();
  }

  /// Saves synced lyrics next to [audioPath] (`Song.mp3` → `Song.lrc`), where
  /// music players look for them.
  Future<bool> _writeLyricsFile(String audioPath, String lrc) async {
    try {
      final path = p.setExtension(audioPath, '.lrc');
      await File(path).writeAsString(lrc, flush: true);
      await NativeBridge.scanFile(path);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// A creator's download, once yt-dlp is done: a snapshot's picture from
  /// the downloaded piece, or a landscape clip made 9:16 for Shorts / Reels
  /// (a clip that's already portrait is left as it is). `false` when it
  /// stopped: paused, cancelled, or a snapshot that couldn't be made
  /// (reported). A clip FFmpeg can't convert is kept as downloaded.
  Future<bool> _finishCreator(DownloadTask task, String dir, {bool cut = false}) async {
    final job = task.creator!;
    final source = task.filePath;
    if (cut) task.cutLocally = false; // the part is cut: on to Shorts / Reels
    if (source == null || !File(source).existsSync()) {
      if (job.isSnapshot) {
        _fail(task, 'The video couldn\'t be read at that moment.');
        return false;
      }
      return true;
    }
    if (job.isSnapshot) {
      task
        ..status = DownloadStatus.processing
        ..stage = 'Saving the snapshot…'
        ..progress = null;
      _throttledNotify(force: true);
      final out = p.join(dir, '${task.fileBaseName}.${job.snapshotFormat.extension}');
      // A whole download: the frame at the moment; else the piece's first.
      final result = await _ffmpeg(
        task,
        snapshotArgs(input: source, output: out, format: job.snapshotFormat, seek: task.cutLocally ? job.snapshotAt : null),
      );
      unawaited(_cleanup(Directory(p.dirname(source))));
      if (result.ok && File(out).existsSync()) {
        task.filePath = out;
        return true;
      }
      try {
        if (File(out).existsSync()) File(out).deleteSync();
      } catch (_) {}
      if (!result.cancelled && !_pausing.containsKey(task.id) && task.stage != 'Cancelling…') {
        _fail(task, 'FFmpeg couldn\'t save the snapshot.', hint: extractEngineError(result.stderr));
      }
      return false;
    }
    if (task.cutLocally && job.isClip) {
      // The part, out of the whole download.
      final video = task.option.kind == MediaKind.video;
      final ext = video && job.exactCuts ? 'mp4' : p.extension(source).replaceFirst('.', '');
      final out = p.join(dir, '${task.fileBaseName}.$ext');
      task
        ..status = DownloadStatus.processing
        ..stage = 'Cutting the clip…'
        ..progress = 0;
      _throttledNotify(force: true);
      final total = job.length.inMicroseconds;
      final result = await _ffmpeg(
        task,
        cutArgs(input: source, output: out, job: job, video: video, preset: _x264Preset),
        onLine: (line) {
          if (total <= 0 || !line.startsWith('out_time_us=')) return;
          final us = int.tryParse(line.substring('out_time_us='.length));
          if (us == null || us < 0) return;
          task.progress = (us / total).clamp(0.0, 0.99).toDouble();
          _throttledNotify();
        },
      );
      unawaited(_cleanup(Directory(p.dirname(source))));
      if (!result.ok || !File(out).existsSync() || File(out).lengthSync() == 0) {
        try {
          if (File(out).existsSync()) File(out).deleteSync();
        } catch (_) {}
        if (!result.cancelled && !_pausing.containsKey(task.id) && task.stage != 'Cancelling…') {
          _fail(task, 'FFmpeg couldn\'t cut the clip.', hint: extractEngineError(result.stderr));
        }
        return false;
      }
      task.filePath = out;
      return _finishCreator(task, dir, cut: true);
    }
    if (!job.shorts || task.option.kind != MediaKind.video) return true;

    // Is it landscape? (The picture as shown: a turned phone video counts.)
    final probe = await _ffmpeg(task, probeArgs(source), probe: true);
    if (probe.cancelled || _pausing.containsKey(task.id) || task.stage == 'Cancelling…') return false;
    VideoShape? shape;
    try {
      shape = VideoShape.fromProbe((jsonDecode(probe.stdout) as Map).cast<String, dynamic>());
    } catch (_) {}
    if (shape == null || !shape.landscape) return true;

    task
      ..status = DownloadStatus.processing
      ..stage = 'Making it 9:16 for Shorts & Reels…'
      ..progress = 0;
    _throttledNotify(force: true);
    final base = p.join(p.dirname(source), p.basenameWithoutExtension(source));
    final part = '$base.shorts.part.mp4';
    final total = job.length.inMicroseconds;
    final result = await _ffmpeg(
      task,
      shortsArgs(input: source, output: part, shape: shape, background: job.background, preset: _x264Preset),
      onLine: (line) {
        // FFmpeg's -progress: out_time_us=12345678
        if (total <= 0 || !line.startsWith('out_time_us=')) return;
        final us = int.tryParse(line.substring('out_time_us='.length));
        if (us == null || us < 0) return;
        task.progress = (us / total).clamp(0.0, 0.99).toDouble();
        _throttledNotify();
      },
    );
    if (result.ok && File(part).existsSync() && File(part).lengthSync() > 0) {
      // The Short replaces the clip (always an MP4).
      final out = '$base.mp4';
      try {
        if (File(source).existsSync()) File(source).deleteSync();
        if (out != source && File(out).existsSync()) File(out).deleteSync();
        File(part).renameSync(out);
        task.filePath = out;
      } catch (_) {
        task.filePath = File(part).existsSync() ? part : source;
      }
      task.progress = 1;
      return true;
    }
    try {
      if (File(part).existsSync()) File(part).deleteSync();
    } catch (_) {}
    // Stopped by the user; otherwise the clip stays as it was downloaded.
    return !(result.cancelled || _pausing.containsKey(task.id) || task.stage == 'Cancelling…');
  }

  String _sectionStage(DownloadTask task) {
    final job = task.creator!;
    if (job.isSnapshot) return 'Finding the moment…';
    if (task.expectedParts > 1) return task.sectionPart <= 1 ? 'Cutting the video…' : 'Cutting the audio…';
    return 'Cutting the clip…';
  }

  /// The H.264 encoder's speed for exact cuts and Shorts: phones favour
  /// speed, computers a smaller file.
  String get _x264Preset => !kIsWeb && Platform.isAndroid ? 'superfast' : 'veryfast';

  /// A clip or snapshot cut straight from the streams, the fast way: yt-dlp
  /// only lists where the streams are, and FFmpeg reads just the part it
  /// needs from them through a [StreamRelay] (which fetches in closed byte
  /// ranges at full speed). An exact or 9:16 clip is copied out first and
  /// encoded from that local copy.
  Future<_Cut> _directCut(DownloadTask task, String dir) async {
    final job = task.creator!;
    bool stopped() => _pausing.containsKey(task.id) || task.stage == 'Cancelling…';
    task
      ..status = DownloadStatus.starting
      ..stage = job.isSnapshot ? 'Finding the moment…' : 'Finding the clip…'
      ..progress = null;
    _throttledNotify(force: true);

    // ───── Where the streams are ─────
    final formatArgs = job.isSnapshot ? videoOnlyFormatArgs(task.option.formatArgs) : task.option.formatArgs;
    final source = _source(task);
    final run = engine.start(task.id, [...formatArgs, ...task.requestArgs, '--no-playlist', '--no-warnings', '-j', ...source]);
    _runs[task.id] = run;
    String? json;
    final sub = run.lines.listen((l) {
      if (l.trimLeft().startsWith('{')) json = l;
    });
    final listed = await run.done;
    await sub.cancel();
    _runs.remove(task.id);
    _forgetLookupAfter(task, source, listed);
    if (stopped()) return _Cut.stopped;
    if (!listed.ok) {
      await _addCookiesIfRefused(task, extractEngineError(listed.stderr.isEmpty ? listed.stdout : listed.stderr));
      return _Cut.fallback;
    }
    json ??= listed.stdout.split('\n').where((l) => l.trimLeft().startsWith('{')).lastOrNull;
    ResolvedStreams? streams;
    try {
      streams = ResolvedStreams.fromInfo((jsonDecode(json!) as Map).cast<String, dynamic>());
    } catch (_) {}
    final wantsVideo = job.isSnapshot || task.option.kind == MediaKind.video;
    final video = streams?.video, audio = streams?.audio;
    if (streams == null || (wantsVideo ? video == null || !video.usable : audio == null || !audio.usable)) return _Cut.fallback;

    // ───── FFmpeg reads them through the relay ─────
    var lastActivity = DateTime.now();
    var stalled = false;
    task.downloadedBytes = 0;
    final relay = StreamRelay(
      onBytes: (n) {
        lastActivity = DateTime.now();
        task.downloadedBytes = (task.downloadedBytes ?? 0) + n;
        _throttledNotify();
      },
    );
    // Nothing read and no progress for 45 s: given up on (the fallbacks
    // take over).
    final watchdog = Timer.periodic(const Duration(seconds: 5), (_) {
      if (DateTime.now().difference(lastActivity) > const Duration(seconds: 45)) {
        stalled = true;
        unawaited(_runs[task.id]?.cancel());
      }
    });
    final work = await storage.workDir('creator/${task.id}');
    final made = <String>[];

    Future<FfInput> input(StreamSource s) async {
      const timeout = ['-rw_timeout', '30000000'];
      if (s.progressive) {
        final local = await relay.add(s.url, headers: s.headers);
        if (local != null) return FfInput('$local', timeout);
      }
      return FfInput('${s.url}', [...timeout, ...s.ffmpegHeaders]);
    }

    /// Runs FFmpeg; its progress (from [from] to [to] of the bar) also
    /// counts as activity.
    Future<EngineResult> step(List<String> args, {double from = 0, double to = 1}) {
      final total = job.length.inMicroseconds;
      return _ffmpeg(task, args, onLine: (line) {
        if (!line.startsWith('out_time_us=')) return;
        lastActivity = DateTime.now();
        final us = int.tryParse(line.substring('out_time_us='.length));
        if (total <= 0 || us == null || us < 0) return;
        task.progress = (from + (to - from) * (us / total)).clamp(0.0, 0.99).toDouble();
        _throttledNotify();
      });
    }

    /// The file FFmpeg wrote, when it's there and not empty.
    bool wrote(EngineResult r, String path) {
      made.add(path);
      return r.ok && File(path).existsSync() && File(path).lengthSync() > 0;
    }

    /// [part] becomes [path] (FFmpeg writes under a temporary name).
    String keep(String part, String path) {
      if (File(path).existsSync()) File(path).deleteSync();
      try {
        File(part).renameSync(path);
      } on FileSystemException {
        // Another drive (the work folder): copied over instead.
        File(part).copySync(path);
        File(part).deleteSync();
      }
      made.remove(part);
      return path;
    }

    String temp(String ext) => p.join(dir, '${task.fileBaseName}.fetchnet-part.$ext');

    try {
      task.status = DownloadStatus.downloading;
      if (job.isSnapshot) {
        task.stage = 'Saving the snapshot…';
        _throttledNotify(force: true);
        final v = await input(video!);
        if (stopped()) return _Cut.stopped;
        final part = temp(job.snapshotFormat.extension);
        final r = await _ffmpeg(
          task,
          snapshotArgs(input: v.url, inputOptions: v.options, output: part, format: job.snapshotFormat, seek: job.snapshotAt),
        );
        if (stopped()) return _Cut.stopped;
        if (stalled || !wrote(r, part)) return _Cut.fallback;
        task.filePath = keep(part, p.join(dir, '${task.fileBaseName}.${job.snapshotFormat.extension}'));
        return _Cut.done;
      }

      if (!wantsVideo) {
        // A song's part, saved as its format asks.
        final (ext, codec) = AudioTarget.fromArgs(task.option.formatArgs).encode(codec: audio!.acodec, sourceExt: audio.ext);
        task.stage = 'Downloading the clip…';
        _throttledNotify(force: true);
        final a = await input(audio);
        if (stopped()) return _Cut.stopped;
        final part = temp(ext);
        final r = await step(streamAudioClipArgs(audio: a, job: job, output: part, audioCodec: codec, metadata: streams.metadata));
        if (stopped()) return _Cut.stopped;
        if (stalled || !wrote(r, part)) return _Cut.fallback;
        task.filePath = keep(part, p.join(dir, '${task.fileBaseName}.$ext'));
        return _Cut.done;
      }

      // A video's part: copied out of the streams (the clip itself when
      // cuts needn't be exact), then encoded for exact cuts or 9:16.
      var shape = video!.width != null && video.height != null ? VideoShape(video.width!, video.height!) : null;
      final encode = job.exactCuts || (job.shorts && (shape == null || shape.landscape));
      task.stage = 'Downloading the clip…';
      _throttledNotify(force: true);
      final v = await input(video);
      final a = audio != null && !identical(audio, video) ? await input(audio) : null;
      if (stopped()) return _Cut.stopped;
      final copied = encode ? p.join(work.path, 'part.mp4') : temp('mp4');
      final r = await step(streamCopyArgs(video: v, audio: a, job: job, output: copied), to: encode ? 0.3 : 1);
      await relay.close(); // all that's needed is here
      if (stopped()) return _Cut.stopped;
      if (stalled || !wrote(r, copied)) return _Cut.fallback;
      final out = p.join(dir, '${task.fileBaseName}.mp4');
      if (!encode) {
        task.filePath = keep(copied, out);
        return _Cut.done;
      }
      if (shape == null && job.shorts) {
        final probe = await _ffmpeg(task, probeArgs(copied), probe: true);
        if (stopped()) return _Cut.stopped;
        try {
          shape = VideoShape.fromProbe((jsonDecode(probe.stdout) as Map).cast<String, dynamic>());
        } catch (_) {}
      }
      final shorts = job.shorts && shape != null && shape.landscape;
      if (!job.exactCuts && !shorts) {
        // Already portrait, and cuts needn't be exact: the copy is the clip.
        task.filePath = keep(copied, out);
        return _Cut.done;
      }
      task
        ..status = DownloadStatus.processing
        ..stage = shorts ? 'Making it 9:16 for Shorts & Reels…' : 'Cutting it exactly…';
      _throttledNotify(force: true);
      final part = temp('mp4');
      final e = await step(clipEncodeArgs(input: copied, job: job, output: part, shape: shape, preset: _x264Preset), from: 0.3);
      if (stopped()) return _Cut.stopped;
      if (stalled || !wrote(e, part)) return _Cut.fallback;
      task.filePath = keep(part, out);
      return _Cut.done;
    } catch (_) {
      return stopped() ? _Cut.stopped : _Cut.fallback;
    } finally {
      watchdog.cancel();
      await relay.close();
      for (final f in made) {
        try {
          if (File(f).existsSync()) File(f).deleteSync();
        } catch (_) {}
      }
      unawaited(_cleanup(work));
      if (task.status != DownloadStatus.completed) task.downloadedBytes = null;
    }
  }

  /// A download that stopped while working: paused (kept for later) or
  /// cancelled.
  Future<void> _settleStop(DownloadTask task) async {
    if (_pausing.containsKey(task.id)) {
      _settlePause(task);
    } else if (task.stage == 'Cancelling…') {
      task.status = DownloadStatus.cancelled;
      _tasks.remove(task);
      await _record(task);
      _finishNotification(task);
    }
  }

  /// Runs FFmpeg (or ffprobe) for [task]; cancel / pause stop it like yt-dlp.
  Future<EngineResult> _ffmpeg(DownloadTask task, List<String> args, {bool probe = false, void Function(String line)? onLine}) async {
    final run = engine.startFfmpeg(task.id, args, probe: probe);
    _runs[task.id] = run;
    final sub = onLine == null ? null : run.lines.listen(onLine);
    final result = await run.done;
    await sub?.cancel();
    _runs.remove(task.id);
    return result;
  }

  /// The song's lyrics, once it's saved: FFmpeg's copy inside the file is
  /// checked (some formats have no lyrics tag, and a failed tag step isn't
  /// always an error), and a `.lrc` next to the song stands in when they
  /// aren't there. FetchNet keeps its own copy too, so its player always
  /// shows them.
  Future<void> _finishLyrics(DownloadTask task, String path) async {
    final inside = task.lyricsInside;
    var file = task.lyricsFile;
    task
      ..lyricsInside = null
      ..lyricsFile = null;
    if (inside == null && file == null) return;
    if (inside != null && file == null) {
      Future<bool> inTheSong() async {
        try {
          return ((await AudioTags.read(path)).lyrics ?? '').trim().isNotEmpty;
        } catch (_) {
          return false;
        }
      }

      var ok = await inTheSong();
      // FFmpeg 7 (Android) leaves an MP3's lyrics in a field players don't
      // read: FetchNet writes the real lyrics tag itself.
      if (!ok && p.extension(path).toLowerCase() == '.mp3' && await Mp3Lyrics.write(path, inside)) {
        ok = await inTheSong();
        await NativeBridge.scanFile(path);
      }
      if (!ok) file = inside;
    }
    if (file != null) await _writeLyricsFile(path, file);
    await LyricsStore.save(path, inside ?? file!);
  }

  /// A sign-in / bot check or a refused request: retry with the browser's
  /// cookies for the site, when the user signed in there (the same fallback
  /// the format lookup uses).
  /// [refused]: the engine already said it needs a sign-in (gallery-dl's
  /// authorization exit status).
  Future<void> _addCookiesIfRefused(DownloadTask task, String message, {bool refused = false}) async {
    final provider = cookieArgs;
    if (provider == null || task.requestArgs.contains('--cookies')) return;
    final m = message.toLowerCase();
    if (!refused && !isSignInError(m) && !m.contains('403') && !m.contains('forbidden') && !m.contains('401')) return;
    try {
      final extra = await provider(task.url);
      if (extra.isNotEmpty) task.requestArgs = [...task.requestArgs, ...extra];
    } catch (_) {}
  }

  Future<EngineResult> _runYtDlp(DownloadTask task, String dir, Directory temp, List<String> extra) async {
    final rate = settings?.rateArg;
    final snapshot = task.creator?.isSnapshot ?? false;
    final source = _source(task);
    final args = <String>[
      // A snapshot's whole download needs only the picture.
      ...(task.cutLocally && snapshot ? videoOnlyFormatArgs(task.option.formatArgs) : task.option.formatArgs),
      if (!task.cutLocally) ...?task.creator?.ytDlpArgs(),
      ...extra,
      ...task.subtitleArgs,
      ...task.requestArgs,
      if (rate != null) ...['--limit-rate', rate],
      '--no-playlist',
      '--no-mtime',
      '--newline',
      '--progress',
      '--progress-delta', '0.5',
      '--progress-template',
      'download:FNPROG|%(progress.downloaded_bytes)s|%(progress.total_bytes)s|%(progress.total_bytes_estimate)s|%(progress.speed)s|%(progress.eta)s|%(progress.fragment_index)s|%(progress.fragment_count)s',
      '--progress-template',
      'postprocess:FNPP|%(progress.postprocessor)s|%(progress.status)s',
      '--print', 'after_move:FNFILE|%(filepath)s',
      '-P', 'home:$dir',
      '-P', 'temp:${temp.path}',
      '-o', '${task.fileBaseName.replaceAll('%', '%%')}.%(ext)s',
      ...source,
    ];

    final run = engine.start(task.id, args);
    _runs[task.id] = run;
    final sub = run.lines.listen((line) => _onLine(task, line));
    final result = await run.done;
    await sub.cancel();
    _runs.remove(task.id);
    _forgetLookupAfter(task, source, result);
    return result;
  }

  /// Saves [DownloadOption.directUrl] straight into the download folder.
  Future<void> _runDirect(DownloadTask task, String dir) async {
    final http = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    _direct[task.id] = http;
    var path = p.join(dir, '${task.fileBaseName}.${task.option.extension}');
    var part = File('$path.part');
    try {
      final req = await http.getUrl(Uri.parse(task.option.directUrl!));
      // Images from Browser Mode: the page's cookies, referer and user agent.
      task.option.directHeaders.forEach(req.headers.set);
      final res = await req.close().timeout(const Duration(seconds: 30));
      if (res.statusCode != 200) throw HttpException('The server answered with error ${res.statusCode}.');
      if (task.option.kind == MediaKind.image) {
        // Image URLs often lack an extension: trust the server's type.
        final ext = imageExtensionFor(res.headers.contentType?.mimeType);
        if (ext != null && ext != task.option.extension) {
          path = p.join(dir, '${storage.uniqueBaseName(task.fileBaseName, kind: task.option.kind)}.$ext');
          part = File('$path.part');
        }
      }
      final total = res.contentLength > 0 ? res.contentLength : null;
      task
        ..status = DownloadStatus.downloading
        ..stage = 'Downloading'
        ..totalBytes = total;
      final sink = part.openWrite();
      var received = 0;
      try {
        await for (final chunk in res) {
          sink.add(chunk);
          received += chunk.length;
          task.downloadedBytes = received;
          task.progress = total == null ? null : (received / total).clamp(0, 1).toDouble();
          _throttledNotify();
        }
      } finally {
        await sink.close();
      }
      if (task.stage == 'Cancelling…' || _pausing.containsKey(task.id)) throw const HttpException('Cancelled');
      final target = File(path);
      if (target.existsSync()) target.deleteSync();
      part.renameSync(path);
      task.filePath = path;
      await _complete(task, dir);
    } catch (e) {
      try {
        if (part.existsSync()) part.deleteSync();
      } catch (_) {}
      if (_pausing.containsKey(task.id)) {
        // A single picture: resuming simply downloads it again.
        _settlePause(task);
        task
          ..progress = null
          ..downloadedBytes = null;
      } else if (task.stage == 'Cancelling…') {
        task.status = DownloadStatus.cancelled;
        _tasks.remove(task);
        await _record(task);
        _finishNotification(task);
      } else {
        _fail(task, e is HttpException ? e.message : 'Couldn\'t download the image ($e).');
      }
    } finally {
      _direct.remove(task.id);
      http.close(force: true);
    }
  }

  /// Downloads the picked files of a post with gallery-dl into a work
  /// folder, then moves them into place: one file as `<name>.<ext>`, several
  /// into a `<name>` folder. Refusals are retried like yt-dlp downloads,
  /// with the browser's sign-in once the site asks for one.
  Future<void> _runGallery(DownloadTask task, String dir) async {
    final engine = gallery;
    final g = task.option.gallery!;
    if (engine == null || !engine.isSupported) {
      _fail(task, 'gallery-dl isn\'t available on this device.');
      return;
    }
    final temp = await storage.workDir('parts/${task.id}');
    var retriesLeft = _autoRetries;

    void showProgress() {
      final done = task.filesDone.clamp(0, g.count);
      task
        ..status = DownloadStatus.downloading
        ..progress = g.count > 1 ? (done / g.count).clamp(0, 1).toDouble() : null
        ..stage = g.count > 1 ? 'Downloading $done of ${g.count} files' : 'Downloading';
    }

    showProgress();
    notifyListeners();
    while (true) {
      final rate = settings?.rateArg;
      final args = <String>[
        '-D', temp.path,
        if (g.range != null) ...['--range', g.range!],
        if (rate != null) ...['--limit-rate', rate],
        // One line per saved (or already saved) file drives the progress.
        '--Print', 'after:FNFILE|{filename}.{extension}',
        '--Print', 'skip:FNFILE|{filename}.{extension}',
        ...galleryRequestArgs(task.requestArgs),
        '--',
        task.url,
      ];
      task.filesDone = 0;
      final run = engine.start(task.id, args);
      _runs[task.id] = run;
      final sub = run.lines.listen((line) {
        if (!line.startsWith('FNFILE|')) return;
        task.filesDone++;
        showProgress();
        _throttledNotify();
      });
      final result = await run.done;
      await sub.cancel();
      _runs.remove(task.id);

      // Paused: gallery-dl skips the files it already saved when resumed.
      if (_pausing.containsKey(task.id)) {
        _settlePause(task);
        return;
      }
      final saved = _savedFiles(temp);
      if (result.cancelled || task.stage == 'Cancelling…') {
        task.status = DownloadStatus.cancelled;
        _tasks.remove(task);
        await _record(task);
        _finishNotification(task);
        break;
      }
      if (saved.isNotEmpty && (result.ok || saved.length >= g.count)) {
        await _completeGallery(task, dir, saved);
        break;
      }
      final raw = result.stderr.isEmpty ? result.stdout : result.stderr;
      final message = result.ok ? 'No files were downloaded.' : extractGalleryError(raw);
      final unsupported = GalleryExit.has(result.exitCode, GalleryExit.unsupported);
      if (retriesLeft > 0 && !unsupported && !isPermanentEngineError(message)) {
        retriesLeft--;
        task
          ..status = DownloadStatus.starting
          ..progress = null
          ..stage = 'Retrying…';
        notifyListeners();
        _syncNotifications();
        await _addCookiesIfRefused(task, message, refused: GalleryExit.has(result.exitCode, GalleryExit.auth));
        await Future<void>.delayed(Duration(seconds: 2 * (_autoRetries - retriesLeft)));
        if (_pausing.containsKey(task.id)) {
          _settlePause(task);
          return;
        }
        if (task.stage != 'Cancelling…') {
          showProgress();
          continue;
        }
        task.status = DownloadStatus.cancelled;
        _tasks.remove(task);
        await _record(task);
        _finishNotification(task);
        break;
      }
      // Some files made it: keep them rather than losing everything.
      if (saved.isNotEmpty) {
        await _completeGallery(task, dir, saved);
        break;
      }
      _fail(
        task,
        message,
        hint: friendlyGalleryHint(message, exitCode: result.exitCode, signedIn: task.requestArgs.contains('--cookies')),
      );
      break;
    }
    unawaited(_cleanup(temp));
  }

  /// Files gallery-dl finished in [dir] (unfinished `.part` files left out),
  /// in name order (gallery-dl names files after their position).
  List<File> _savedFiles(Directory dir) {
    try {
      final files = dir
          .listSync(recursive: true, followLinks: false)
          .whereType<File>()
          .where((f) => !RegExp(r'\.(part|ytdl|tmp|temp)$', caseSensitive: false).hasMatch(f.path))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
      return files;
    } catch (_) {
      return const [];
    }
  }

  /// Files a post's downloads straight into the type folders (no folder per
  /// post): every image into `Images`, audio into `Audio`, the rest into
  /// `Video`. One file is `<name>.<ext>`; several are numbered in the post's
  /// order: `<name> 1.jpg`, `<name> 2.mp4`, ...
  Future<void> _completeGallery(DownloadTask task, String root, List<File> saved) async {
    final moved = <String>[];
    try {
      for (final (i, f) in saved.indexed) {
        moved.add(await _move(f, postFilePath(
          dir: storage.dirFor(MediaFolder.forExtension(p.extension(f.path))) ?? root,
          baseName: task.fileBaseName,
          extension: p.extension(f.path),
          number: saved.length > 1 ? i + 1 : null,
        )));
      }
    } catch (e) {
      if (moved.isEmpty) {
        _fail(task, 'The files were downloaded but couldn\'t be saved ($e).');
        return;
      }
    }
    for (final path in moved) {
      await NativeBridge.scanFile(path);
    }
    task
      ..filePath = moved.first
      ..files = moved.length > 1 ? moved : const []
      ..filesDone = moved.length
      ..status = DownloadStatus.completed
      ..progress = 1;
    _tasks.remove(task);
    await _record(task);
    _finishNotification(task);
  }

  /// Moves [file] to [target] (a copy when they're on different storage).
  Future<String> _move(File file, String target) async {
    try {
      return file.renameSync(target).path;
    } on FileSystemException {
      await file.copy(target);
      try {
        file.deleteSync();
      } catch (_) {}
      return target;
    }
  }

  void _onLine(DownloadTask task, String line) {
    // A creator's part downloading through FFmpeg: its time= lines are the
    // progress (yt-dlp itself reports nothing until the end).
    final job = task.creator;
    if (job != null && !task.cutLocally && task.status != DownloadStatus.processing) {
      if (line.startsWith('[download] Destination:')) {
        task
          ..sectionPart += 1
          ..sectionActivity = DateTime.now()
          ..status = DownloadStatus.downloading
          ..stage = _sectionStage(task);
        _throttledNotify(force: true);
        return;
      }
      final t = ffmpegTimeOf(line);
      if (t != null) {
        final span = job.isSnapshot ? CreatorJob.snapshotSpan : job.length;
        final parts = task.expectedParts;
        final index = (task.sectionPart - 1).clamp(0, parts - 1);
        final done = span.inMilliseconds <= 0 ? 0.0 : (t.inMilliseconds / span.inMilliseconds).clamp(0.0, 1.0);
        final progress = ((index + done) / parts).clamp(0.0, 0.99);
        if ((task.progress ?? 0) < progress) task.progress = progress;
        task
          ..sectionActivity = DateTime.now()
          ..status = DownloadStatus.downloading
          ..stage = _sectionStage(task);
        _throttledNotify();
        return;
      }
    }
    if (line.startsWith('FNPROG|')) {
      final parts = line.split('|');
      double? num(int i) => i < parts.length ? double.tryParse(parts[i]) : null;
      // Sizes, the share done and the parts (video, then audio) are worked
      // out by the task: estimates that move with every fragment don't
      // make the size or the percentage jump around.
      final fraction = task.reportProgress(
        downloaded: num(1)?.toInt(),
        exactTotal: num(2)?.toInt(),
        estimatedTotal: num(3)?.toInt(),
        fragmentIndex: num(6),
        fragmentCount: num(7),
      );
      task.status = DownloadStatus.downloading;
      task.speed = num(4);
      task.eta = num(5)?.round();
      final lastPartDone = fraction != null && fraction >= 0.999 && task.partIndex >= task.expectedParts - 1;
      task.stage = lastPartDone
          ? 'Finishing up…'
          : task.expectedParts > 1
              ? (task.partIndex == 0 ? 'Downloading video' : 'Downloading audio')
              : 'Downloading';
      _throttledNotify();
    } else if (line.startsWith('FNPP|')) {
      final parts = line.split('|');
      final pp = parts.length > 1 ? parts[1] : '';
      final label = switch (pp) {
        'Merger' => 'Merging video and audio…',
        'ExtractAudio' => 'Converting audio…',
        'FFmpegExtractAudio' => 'Converting audio…',
        'VideoConvertor' || 'FFmpegVideoConvertor' || 'VideoRemuxer' || 'FFmpegVideoRemuxer' => 'Converting video…',
        'Metadata' || 'FFmpegMetadata' => 'Adding metadata…',
        'EmbedThumbnail' || 'ThumbnailsConvertor' || 'FFmpegThumbnailsConvertor' => 'Adding cover art…',
        'MoveFiles' || 'MoveFilesAfterDownload' => 'Saving…',
        'FixupM3u8' || 'FFmpegFixupM3u8' || 'FixupM4a' || 'FFmpegFixupM4a' => 'Finishing up…',
        _ => 'Processing…',
      };
      task.status = DownloadStatus.processing;
      task.stage = label;
      task.progress = 1;
      _throttledNotify(force: true);
    } else if (line.startsWith('FNFILE|')) {
      task.filePath = line.substring('FNFILE|'.length).trim();
    }
  }

  Future<void> _complete(DownloadTask task, String dir) async {
    var path = task.filePath;
    if (path == null || !File(path).existsSync()) {
      // Fall back to finding the file by its chosen base name.
      try {
        path = Directory(dir)
            .listSync()
            .whereType<File>()
            .where((f) => p.basenameWithoutExtension(f.path) == task.fileBaseName)
            .map((f) => f.path)
            .firstOrNull;
      } catch (_) {
        path = null;
      }
    }
    if (path == null) {
      _fail(task, 'The download finished but the file couldn\'t be found.');
      return;
    }
    task.filePath = path;
    task.status = DownloadStatus.completed;
    task.progress = 1;
    await NativeBridge.scanFile(path);
    await _finishLyrics(task, path);
    _tasks.remove(task);
    await _record(task);
    _finishNotification(task);
  }

  void _fail(DownloadTask task, String message, {String? hint}) {
    task.status = DownloadStatus.failed;
    task.error = message;
    task.errorHint = hint ?? friendlyEngineHint(message, url: task.url, signedIn: task.requestArgs.contains('--cookies'));
    task.stage = null;
    unawaited(_record(task));
    _finishNotification(task);
    notifyListeners();
  }

  Future<void> _record(DownloadTask task) async {
    int? size;
    final path = task.filePath;
    for (final f in task.files.isNotEmpty ? task.files : [?path]) {
      try {
        size = (size ?? 0) + File(f).lengthSync();
      } catch (_) {}
    }
    await history.add(HistoryEntry(
      id: task.id,
      url: task.url,
      title: task.title,
      fileName: task.fileBaseName,
      kind: task.option.kind,
      quality: [
        task.option.label,
        if (task.option.detail != null) task.option.detail!,
        if (task.creator != null) task.creator!.describe(),
      ].join(' · '),
      status: task.status,
      createdAt: task.createdAt,
      completedAt: DateTime.now(),
      filePath: path,
      sizeBytes: size,
      thumbnail: task.thumbnail,
      extractor: task.extractor,
      error: task.error,
      files: task.files,
    ));
  }

  Future<void> _cleanup(Directory dir) async {
    try {
      if (dir.existsSync()) await dir.delete(recursive: true);
    } catch (_) {}
  }

  void _throttledNotify({bool force = false}) {
    final now = DateTime.now();
    if (force || now.difference(_lastNotify) > const Duration(milliseconds: 250)) {
      _lastNotify = now;
      _notifyTimer?.cancel();
      // Cleared, or `??=` below would never schedule another update.
      _notifyTimer = null;
      notifyListeners();
      _syncNotifications();
    } else {
      _notifyTimer ??= Timer(const Duration(milliseconds: 250), () {
        _notifyTimer = null;
        _lastNotify = DateTime.now();
        notifyListeners();
        _syncNotifications();
      });
    }
  }

  /// Last progress notification per task: (time, "percent|stage").
  final Map<String, (DateTime, String)> _lastNotified = {};

  String _fileName(DownloadTask t) =>
      t.option.extension.isEmpty ? t.fileBaseName : '${t.fileBaseName}.${t.option.extension}';

  /// Posts / updates the live notification of every active task.
  void _syncNotifications() {
    final now = DateTime.now();
    for (final t in _tasks.where((t) => t.isActive)) {
      final known = t.status == DownloadStatus.downloading && t.progress != null;
      final pct = known ? (t.progress! * 100).round().clamp(0, 100) : -1;
      final key = '$pct|${t.stage}';
      final last = _lastNotified[t.id];
      if (last != null) {
        if (last.$2 == key) continue;
        final sameStage = last.$2.substring(last.$2.indexOf('|') + 1) == '${t.stage}';
        if (sameStage && now.difference(last.$1) < const Duration(milliseconds: 700)) continue;
      }
      _lastNotified[t.id] = (now, key);
      final text = switch (t.status) {
        DownloadStatus.queued => t.stage ?? 'Waiting in queue',
        DownloadStatus.paused => 'Paused',
        DownloadStatus.downloading => [
            if (known) '$pct%',
            formatSpeed(t.speed),
            formatEta(t.eta),
          ].where((e) => e.isNotEmpty).join(' · '),
        _ => t.stage ?? 'Starting…',
      };
      unawaited(NativeBridge.downloadNotification(
        id: t.id,
        state: 'progress',
        fileName: _fileName(t),
        text: text.isEmpty ? 'Downloading…' : text,
        detail: [t.option.label, if (t.option.detail != null) t.option.detail!].join(' · '),
        progress: pct,
      ));
    }
  }

  /// Turns the task's live notification into its final state.
  void _finishNotification(DownloadTask t) {
    _lastNotified.remove(t.id);
    switch (t.status) {
      case DownloadStatus.completed:
        unawaited(NativeBridge.downloadNotification(
          id: t.id,
          state: 'complete',
          fileName: t.files.length > 1
              ? '${t.fileBaseName} · ${t.files.length} files'
              : t.filePath == null
                  ? _fileName(t)
                  : p.basename(t.filePath!),
          path: t.filePath,
          size: () {
            try {
              var bytes = 0;
              for (final f in t.files.isNotEmpty ? t.files : [t.filePath!]) {
                bytes += File(f).lengthSync();
              }
              return formatBytes(bytes);
            } catch (_) {
              return '';
            }
          }(),
        ));
      case DownloadStatus.failed:
        unawaited(NativeBridge.downloadNotification(
          id: t.id,
          state: 'failed',
          fileName: _fileName(t),
          text: t.errorHint ?? t.error ?? 'Something went wrong.',
        ));
      default:
        unawaited(NativeBridge.downloadNotification(id: t.id, state: 'cancelled', fileName: _fileName(t)));
    }
  }

  /// Cancel requested from a notification.
  Future<void> cancelById(String id) async {
    final task = _tasks.where((t) => t.id == id).firstOrNull;
    if (task == null) {
      unawaited(NativeBridge.downloadNotification(id: id, state: 'cancelled', fileName: ''));
      return;
    }
    await cancel(task);
  }

  @override
  void dispose() {
    _notifyTimer?.cancel();
    _networkTimer?.cancel();
    settings?.removeListener(_onSettings);
    engine.status.removeListener(_pump);
    gallery?.status.removeListener(_pump);
    super.dispose();
  }
}

/// File extension for an image MIME type (`image/webp` → `webp`), or `null`.
String? imageExtensionFor(String? mime) => switch (mime?.toLowerCase()) {
      'image/jpeg' || 'image/jpg' || 'image/pjpeg' => 'jpg',
      'image/png' => 'png',
      'image/webp' => 'webp',
      'image/gif' => 'gif',
      'image/avif' => 'avif',
      'image/heic' => 'heic',
      'image/heif' => 'heif',
      'image/bmp' => 'bmp',
      'image/tiff' => 'tiff',
      'image/jxl' => 'jxl',
      _ => null,
    };

/// Where a file of a post is saved: `<dir>/<baseName>[ <number>]<extension>`,
/// with " (2)", " (3)", ... added when that name is taken.
@visibleForTesting
String postFilePath({required String dir, required String baseName, required String extension, int? number}) {
  final base = number == null ? baseName : '$baseName $number';
  var name = base;
  for (var i = 2; File(p.join(dir, '$name$extension')).existsSync(); i++) {
    name = '$base ($i)';
  }
  return p.join(dir, '$name$extension');
}

/// How a direct cut ended ([DownloadManager._directCut]).
enum _Cut { done, fallback, stopped }
