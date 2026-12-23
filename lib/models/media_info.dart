import 'dart:convert';

enum MediaKind {
  video,
  audio,
  thumbnail,

  /// A picture (gallery-dl, or found by Browser Mode).
  image,

  /// Several files of one post, saved together in a folder.
  post,

  /// A subtitle file (`.srt`, `.vtt`, ...) found in Browser Mode; saved
  /// next to the videos.
  subtitle,
}

/// Which files of a post gallery-dl downloads.
class GalleryDownload {
  const GalleryDownload({required this.count, this.range});

  /// gallery-dl's `--range` (`1-3,5`); `null` downloads every file.
  final String? range;

  /// Files selected, for progress ("3 of 12").
  final int count;
}

/// One selectable download choice ("1080p", "MP3 · 320 kbps", ...).
class DownloadOption {
  const DownloadOption({
    required this.kind,
    required this.label,
    required this.formatArgs,
    required this.extension,
    this.detail,
    this.badge,
    this.sizeBytes,
    this.needsMerge = false,
    this.directUrl,
    this.directHeaders = const {},
    this.gallery,
  });

  final MediaKind kind;

  /// Main label, e.g. `1080p` or `MP3`.
  final String label;

  /// Secondary text, e.g. `60 fps · MP4` or `320 kbps`.
  final String? detail;

  /// Small highlight, e.g. `4K`, `HD`, `Best`.
  final String? badge;

  /// Estimated output size.
  final int? sizeBytes;

  /// Expected final file extension (for the rename dialog).
  final String extension;

  /// yt-dlp arguments that select / convert the format.
  final List<String> formatArgs;

  /// Whether video and audio are downloaded separately and merged.
  final bool needsMerge;

  /// Saved with a plain HTTP download instead of yt-dlp (thumbnails).
  final String? directUrl;

  /// Headers for [directUrl] (cookies, referer and user agent of the page
  /// an image was found on).
  final Map<String, String> directHeaders;

  /// Downloaded by gallery-dl (files of a post) instead of yt-dlp.
  final GalleryDownload? gallery;

  Map<String, dynamic> toJson() => {
        'kind': kind.name,
        'label': label,
        if (detail != null) 'detail': detail,
        if (badge != null) 'badge': badge,
        if (sizeBytes != null) 'sizeBytes': sizeBytes,
        'extension': extension,
        'formatArgs': formatArgs,
        if (needsMerge) 'needsMerge': true,
        if (directUrl != null) 'directUrl': directUrl,
        if (directHeaders.isNotEmpty) 'directHeaders': directHeaders,
        if (gallery != null) 'gallery': {'count': gallery!.count, if (gallery!.range != null) 'range': gallery!.range},
      };

  static DownloadOption? fromJson(Map<String, dynamic> j) {
    try {
      final g = j['gallery'];
      return DownloadOption(
        kind: MediaKind.values.byName(j['kind'] as String),
        label: j['label'] as String,
        detail: j['detail'] as String?,
        badge: j['badge'] as String?,
        sizeBytes: (j['sizeBytes'] as num?)?.toInt(),
        extension: j['extension'] as String? ?? '',
        formatArgs: [for (final a in (j['formatArgs'] as List?) ?? const []) if (a is String) a],
        needsMerge: j['needsMerge'] == true,
        directUrl: j['directUrl'] as String?,
        directHeaders: {
          for (final e in ((j['directHeaders'] as Map?) ?? const {}).entries)
            if (e.key is String && e.value is String) e.key as String: e.value as String,
        },
        gallery: g is Map ? GalleryDownload(count: (g['count'] as num).toInt(), range: g['range'] as String?) : null,
      );
    } catch (_) {
      return null;
    }
  }
}

/// One YouTube thumbnail size (see [MediaInfo.youtubeThumbnailCandidates]).
class ThumbnailCandidate {
  const ThumbnailCandidate({required this.url, required this.label, required this.width, required this.height});

  final String url;
  final String label;
  final int width;
  final int height;

  String get extension => url.toLowerCase().contains('.webp') ? 'webp' : 'jpg';
}

/// One entry of a playlist / channel URL.
class PlaylistEntry {
  const PlaylistEntry({
    required this.url,
    required this.title,
    this.duration,
    this.thumbnail,
    this.id,
    this.channel,
    this.viewCount,
    this.isList = false,
  });

  final String url;
  final String title;
  final double? duration;
  final String? thumbnail;
  final String? id;
  final String? channel;
  final int? viewCount;

  /// A list of its own (a channel's Videos, Shorts or Live tab, or a
  /// playlist of a channel): opened, not downloaded.
  final bool isList;

  static PlaylistEntry? fromJson(Map<String, dynamic> e) {
    final url = (e['url'] ?? e['webpage_url'])?.toString();
    if (url == null) return null;
    final ie = '${e['ie_key'] ?? ''}';
    final type = '${e['_type'] ?? ''}';
    final path = Uri.tryParse(url)?.path ?? '';
    final isList = type == 'playlist' ||
        ie == 'YoutubeTab' ||
        url.contains('/playlist?') ||
        RegExp(r'/(videos|shorts|streams|live|playlists|podcasts|releases)/?$').hasMatch(path);
    return PlaylistEntry(
      url: url,
      title: (e['title'] ?? e['id'] ?? 'Untitled').toString(),
      duration: (e['duration'] as num?)?.toDouble(),
      thumbnail: MediaInfo._bestThumb(e),
      id: e['id']?.toString(),
      channel: (e['channel'] ?? e['uploader'])?.toString(),
      viewCount: (e['view_count'] as num?)?.toInt(),
      isList: isList,
    );
  }
}

/// What yt-dlp reported for a link (`yt-dlp -J`).
class MediaInfo {
  MediaInfo({
    required this.url,
    required this.title,
    required this.raw,
    this.thumbnail,
    this.uploader,
    this.duration,
    this.extractor,
    this.viewCount,
    this.isLive = false,
    this.entries = const [],
    this.requestArgs = const [],
    this.preferAudio = false,
    this.listedAsPlaylist = false,
    DateTime? fetchedAt,
  }) : fetchedAt = fetchedAt ?? DateTime.now();

  /// yt-dlp answered with a playlist (even an empty page of one).
  final bool listedAsPlaylist;

  /// When yt-dlp answered: its stream links are good for a while only
  /// (a download reuses them while fresh, see `DownloadManager`).
  final DateTime fetchedAt;

  /// The URL yt-dlp should be given when downloading.
  final String url;
  final String title;
  final String? thumbnail;
  final String? uploader;
  final double? duration;
  final String? extractor;
  final int? viewCount;
  final bool isLive;

  /// Non-empty when the link was a playlist.
  final List<PlaylistEntry> entries;

  /// Extra yt-dlp arguments needed to reach this media again (cookies,
  /// referer, user agent from Browser Mode).
  final List<String> requestArgs;

  /// Open the result on the Audio tab (media picked as audio in Browser Mode).
  final bool preferAudio;

  final Map<String, dynamic> raw;

  bool get isPlaylist => entries.isNotEmpty;

  /// A single YouTube video (not a playlist / channel).
  bool get isYouTube {
    if (isPlaylist) return false;
    final e = (extractor ?? '').toLowerCase();
    if (e == 'youtube') return true;
    final host = Uri.tryParse(url)?.host.toLowerCase() ?? '';
    return e.isEmpty && (host.endsWith('youtube.com') || host == 'youtu.be');
  }

  String? get videoId => raw['id']?.toString();

  /// The link was a YouTube Music one (yt-dlp reports www.youtube.com as the
  /// page, so the link the user gave is checked too).
  bool get isYouTubeMusic {
    if (!isYouTube) return false;
    for (final u in [raw['original_url'], url]) {
      final host = Uri.tryParse('${u ?? ''}')?.host.toLowerCase() ?? '';
      if (host == 'music.youtube.com') return true;
    }
    return false;
  }

  /// The uploader's tags (YouTube), in order, without duplicates.
  List<String> get tags {
    final t = raw['tags'];
    if (t is! List) return const [];
    final seen = <String>{};
    return [
      for (final e in t)
        if (e is String && e.trim().isNotEmpty && seen.add(e.trim().toLowerCase())) e.trim(),
    ];
  }

  /// Thumbnail sizes YouTube may serve for this video, largest first. Not
  /// every video has every size: probe them before offering.
  List<ThumbnailCandidate> get youtubeThumbnailCandidates {
    final id = videoId;
    if (id == null || id.isEmpty) return const [];
    final names = <String>{};
    final thumbs = raw['thumbnails'];
    if (thumbs is List) {
      for (final t in thumbs.whereType<Map>()) {
        final m = RegExp(r'/vi(?:_webp)?/[^/]+/([a-z0-9_]+)\.').firstMatch('${t['url'] ?? ''}');
        if (m != null) names.add(m.group(1)!);
      }
    }
    final vertical = names.contains('oardefault') || names.contains('oar2');
    return [
      if (vertical)
        ThumbnailCandidate(url: 'https://i.ytimg.com/vi/$id/oardefault.jpg', label: 'Vertical', width: 1080, height: 1920),
      ThumbnailCandidate(url: 'https://i.ytimg.com/vi/$id/maxresdefault.jpg', label: 'Max resolution', width: 1280, height: 720),
      ThumbnailCandidate(url: 'https://i.ytimg.com/vi_webp/$id/maxresdefault.webp', label: 'Max resolution', width: 1280, height: 720),
      ThumbnailCandidate(url: 'https://i.ytimg.com/vi/$id/sddefault.jpg', label: 'Standard', width: 640, height: 480),
      ThumbnailCandidate(url: 'https://i.ytimg.com/vi/$id/hqdefault.jpg', label: 'High', width: 480, height: 360),
      ThumbnailCandidate(url: 'https://i.ytimg.com/vi/$id/mqdefault.jpg', label: 'Medium', width: 320, height: 180),
    ];
  }

  List<Map<String, dynamic>> get _formats {
    final list = raw['formats'];
    if (list is List && list.isNotEmpty) {
      return list.whereType<Map>().map((e) => e.cast<String, dynamic>()).toList();
    }
    // Single-format extractors put the format fields at the top level.
    if (raw['url'] != null) return [raw];
    return const [];
  }

  static MediaInfo parse(String json, {required String sourceUrl, List<String> requestArgs = const []}) {
    // yt-dlp may print warnings before the JSON on some platforms.
    final start = json.indexOf('{');
    final end = json.lastIndexOf('}');
    if (start < 0 || end <= start) throw const FormatException('yt-dlp returned no data.');
    final map = (jsonDecode(json.substring(start, end + 1)) as Map).cast<String, dynamic>();

    final musicSources = [sourceUrl, map['original_url']];
    final entries = <PlaylistEntry>[];
    final isPlaylist = map['_type'] == 'playlist' && map['entries'] is List;
    if (isPlaylist) {
      for (final e in (map['entries'] as List).whereType<Map>()) {
        final entry = PlaylistEntry.fromJson(e.cast<String, dynamic>());
        if (entry != null) {
          final entryUrl = _keepMusicHost(entry.url, musicSources);
          entries.add(
            entryUrl == entry.url
                ? entry
                : PlaylistEntry(
                    url: entryUrl,
                    title: entry.title,
                    duration: entry.duration,
                    thumbnail: entry.thumbnail,
                    id: entry.id,
                    channel: entry.channel,
                    viewCount: entry.viewCount,
                    isList: entry.isList,
                  ),
          );
        }
      }
    }

    return MediaInfo(
      url: _keepMusicHost((map['webpage_url'] ?? map['original_url'] ?? sourceUrl).toString(), musicSources),
      title: (map['title'] ?? map['fulltitle'] ?? map['id'] ?? 'Untitled').toString(),
      thumbnail: _bestThumb(map),
      uploader: (map['uploader'] ?? map['channel'] ?? map['creator'] ?? map['playlist_uploader'])?.toString(),
      duration: (map['duration'] as num?)?.toDouble(),
      extractor: (map['extractor_key'] ?? map['extractor'])?.toString(),
      viewCount: (map['view_count'] as num?)?.toInt(),
      isLive: map['is_live'] == true,
      entries: entries,
      requestArgs: requestArgs,
      raw: map,
      listedAsPlaylist: isPlaylist,
    );
  }

  /// How many entries the playlist has in all, when the site says.
  int? get playlistCount => (raw['playlist_count'] as num?)?.toInt();

  /// Keeps the `music.youtube.com` host when yt-dlp canonicalised a YouTube
  /// Music link to `www.youtube.com`, so history and "Fetch again" keep it
  /// as YouTube Music.
  static String _keepMusicHost(String url, Iterable<Object?> sources) {
    final fromMusic = sources.any((u) => Uri.tryParse('${u ?? ''}')?.host.toLowerCase() == 'music.youtube.com');
    if (!fromMusic) return url;
    final parsed = Uri.tryParse(url);
    if (parsed == null) return url;
    final host = parsed.host.toLowerCase();
    if (host == 'youtube.com' || host == 'www.youtube.com' || host == 'm.youtube.com') {
      return parsed.replace(host: 'music.youtube.com').toString();
    }
    return url;
  }

  static String? _bestThumb(Map<String, dynamic> map) {
    final t = map['thumbnail']?.toString();
    if (t != null && t.startsWith('http')) return t;
    final thumbs = map['thumbnails'];
    if (thumbs is List && thumbs.isNotEmpty) {
      final last = thumbs.whereType<Map>().lastWhere((e) => e['url'] != null, orElse: () => const {});
      final url = last['url']?.toString();
      if (url != null && url.startsWith('http')) return url;
    }
    return null;
  }

  // ───── Options ─────

  static bool _hasVideo(Map<String, dynamic> f) {
    final v = f['vcodec']?.toString();
    if (v == 'none') return false;
    return v != null || f['height'] != null || f['width'] != null;
  }

  static bool _hasAudio(Map<String, dynamic> f) {
    final a = f['acodec']?.toString();
    if (a == 'none') return false;
    // Unknown codec info usually means a muxed stream (HLS, direct mp4).
    return true;
  }

  static int? _size(Map<String, dynamic> f, double? duration) {
    final s = (f['filesize'] ?? f['filesize_approx']) as num?;
    if (s != null && s > 0) return s.toInt();
    final tbr = (f['tbr'] as num?)?.toDouble();
    if (tbr != null && duration != null && duration > 0) return (tbr * 1000 / 8 * duration).round();
    return null;
  }

  Map<String, dynamic>? get _bestAudioOnly {
    final audio = _formats.where((f) => !_hasVideo(f) && _hasAudio(f) && f['acodec'] != null).toList();
    if (audio.isEmpty) return null;
    double score(Map<String, dynamic> f) => ((f['abr'] ?? f['tbr'] ?? 0) as num).toDouble();
    audio.sort((a, b) => score(b).compareTo(score(a)));
    return audio.first;
  }

  bool get hasAudio => _formats.isEmpty || _formats.any(_hasAudio);

  /// Video qualities, highest first.
  List<DownloadOption> videoOptions({required bool ffmpeg}) {
    final formats = _formats.where(_hasVideo).toList();
    final bestAudio = _bestAudioOnly;
    final audioSize = bestAudio == null ? null : _size(bestAudio, duration);

    // Best format per height.
    final byHeight = <int, Map<String, dynamic>>{};
    for (final f in formats) {
      final h = (f['height'] as num?)?.toInt();
      if (h == null || h <= 0) continue;
      final merge = !_hasAudio(f);
      if (merge && !ffmpeg) continue; // can't merge without FFmpeg
      final current = byHeight[h];
      double rank(Map<String, dynamic> x) =>
          ((x['fps'] ?? 0) as num).toDouble() * 10000 + ((x['tbr'] ?? 0) as num).toDouble();
      if (current == null || rank(f) > rank(current)) byHeight[h] = f;
    }

    final heights = byHeight.keys.toList()..sort((a, b) => b.compareTo(a));
    final options = <DownloadOption>[];
    for (final h in heights) {
      final f = byHeight[h]!;
      final fps = (f['fps'] as num?)?.round();
      // Quality is named after the shorter side, so a vertical 1080x1920
      // Short is "1080p" (as YouTube shows it), not "1920p". The format
      // selector still matches on the real height.
      final w = (f['width'] as num?)?.toInt();
      final res = (w != null && w > 0 && w < h) ? w : h;
      final merge = !_hasAudio(f);
      final videoSize = _size(f, duration);
      final size = videoSize == null ? null : videoSize + (merge ? (audioSize ?? 0) : 0);
      final selector = ffmpeg
          ? 'bv*[height=$h][ext=mp4]+ba[ext=m4a]/bv*[height=$h]+ba/b[height=$h]/bv*[height<=$h]+ba/b[height<=$h]/b'
          : 'b[height=$h]/b[height<=$h]/b';
      options.add(DownloadOption(
        kind: MediaKind.video,
        label: '${res}p',
        detail: [if (fps != null && fps > 30) '$fps fps', ffmpeg ? 'MP4' : (f['ext'] ?? 'video').toString().toUpperCase()]
            .join(' · '),
        badge: res >= 2160
            ? '4K'
            : res >= 1440
                ? '2K'
                : res >= 720
                    ? 'HD'
                    : null,
        sizeBytes: size,
        extension: ffmpeg ? 'mp4' : (f['ext'] ?? 'mp4').toString(),
        needsMerge: merge,
        formatArgs: ['-f', selector, if (ffmpeg) ...['--merge-output-format', 'mp4']],
      ));
    }

    if (options.isEmpty && (formats.isNotEmpty || _formats.isEmpty)) {
      options.add(DownloadOption(
        kind: MediaKind.video,
        label: 'Best available',
        detail: 'Highest quality the site offers',
        badge: 'Best',
        extension: ffmpeg ? 'mp4' : 'video',
        needsMerge: ffmpeg,
        formatArgs: ffmpeg ? ['-f', 'bv*+ba/b', '--merge-output-format', 'mp4'] : ['-f', 'b'],
      ));
    }
    return options;
  }

  /// Audio choices.
  List<DownloadOption> audioOptions({required bool ffmpeg}) {
    if (!hasAudio) return const [];
    final best = _bestAudioOnly;
    final abr = (best?['abr'] as num?)?.round();
    final codec = best == null ? null : _codecName(best);
    final bestSize = best == null ? null : _size(best, duration);
    int? estimate(int kbps) => duration == null ? null : (kbps * 1000 / 8 * duration!).round();

    if (!ffmpeg) {
      if (best == null) return const [];
      final ext = (best['ext'] ?? 'm4a').toString();
      return [
        DownloadOption(
          kind: MediaKind.audio,
          label: 'Original',
          detail: [ext.toUpperCase(), if (abr != null) '$abr kbps'].join(' · '),
          badge: 'Best',
          sizeBytes: bestSize,
          extension: ext,
          formatArgs: ['-f', '${best['format_id'] ?? 'ba'}/ba'],
        ),
      ];
    }

    const meta = ['--embed-metadata'];
    return [
      DownloadOption(
        kind: MediaKind.audio,
        label: 'MP3',
        detail: '320 kbps · plays everywhere',
        badge: 'Best',
        sizeBytes: estimate(320),
        extension: 'mp3',
        formatArgs: const ['-f', 'ba/b', '-x', '--audio-format', 'mp3', '--audio-quality', '320K', ...meta],
      ),
      DownloadOption(
        kind: MediaKind.audio,
        label: 'MP3',
        detail: '192 kbps',
        sizeBytes: estimate(192),
        extension: 'mp3',
        formatArgs: const ['-f', 'ba/b', '-x', '--audio-format', 'mp3', '--audio-quality', '192K', ...meta],
      ),
      DownloadOption(
        kind: MediaKind.audio,
        label: 'MP3',
        detail: '128 kbps · smallest',
        sizeBytes: estimate(128),
        extension: 'mp3',
        formatArgs: const ['-f', 'ba/b', '-x', '--audio-format', 'mp3', '--audio-quality', '128K', ...meta],
      ),
      DownloadOption(
        kind: MediaKind.audio,
        label: 'M4A',
        detail: 'AAC · great for Apple devices',
        sizeBytes: estimate(abr ?? 160),
        extension: 'm4a',
        formatArgs: const ['-f', 'ba[ext=m4a]/ba/b', '-x', '--audio-format', 'm4a', ...meta],
      ),
      if (best != null)
        DownloadOption(
          kind: MediaKind.audio,
          label: 'Original',
          detail: [codec ?? 'Source', if (abr != null) '$abr kbps', 'no re-encoding'].join(' · '),
          sizeBytes: bestSize,
          extension: _originalAudioExt(best),
          formatArgs: ['-f', '${best['format_id'] ?? 'ba'}/ba/b', '-x', '--audio-format', 'best', ...meta],
        ),
    ];
  }

  static String? _codecName(Map<String, dynamic> f) {
    final c = f['acodec']?.toString().toLowerCase() ?? '';
    if (c.startsWith('opus')) return 'Opus';
    if (c.startsWith('mp4a') || c.contains('aac')) return 'AAC';
    if (c.startsWith('mp3')) return 'MP3';
    if (c.startsWith('vorbis')) return 'Vorbis';
    if (c.startsWith('flac')) return 'FLAC';
    return f['ext']?.toString().toUpperCase();
  }

  static String _originalAudioExt(Map<String, dynamic> f) {
    final c = f['acodec']?.toString().toLowerCase() ?? '';
    if (c.startsWith('opus')) return 'opus';
    if (c.startsWith('mp4a')) return 'm4a';
    if (c.startsWith('vorbis')) return 'ogg';
    return (f['ext'] ?? 'm4a').toString();
  }
}
