import '../engine/engine.dart';
import '../models/media_info.dart';

class FetchException implements Exception {
  FetchException(this.message, {this.hint, this.cancelled = false});

  final String message;
  final String? hint;
  final bool cancelled;

  @override
  String toString() => message;
}

/// Returns yt-dlp arguments with the built-in browser's cookies for a URL
/// (empty when there are none worth sending).
typedef CookieArgsProvider = Future<List<String>> Function(String url);

/// Asks yt-dlp what a link contains (`yt-dlp -J`).
class FetchService {
  FetchService(this._engine, {this.cookieArgs});

  final YtDlpEngine _engine;
  final CookieArgsProvider? cookieArgs;

  /// yt-dlp runs in flight; several fetches may overlap.
  final Set<String> _running = {};

  /// Bumped by [cancel]: fetches started before it give up.
  int _generation = 0;
  int _seq = 0;

  /// Entries of a playlist or channel listed at a time: a channel can have
  /// thousands of videos, read page by page ("Load more").
  static const playlistPageSize = 10;

  /// Fetches anonymously first. When that fails for want of a sign-in and
  /// the browser holds one for the site, tries once more with its cookies
  /// (age-restricted, private or bot-checked media).
  ///
  /// A playlist or channel lists [playlistPageSize] entries, from entry
  /// [playlistStart] (1-based).
  Future<MediaInfo> fetch(String url, {List<String> requestArgs = const [], int playlistStart = 1}) async {
    final generation = _generation;
    try {
      return await _fetchOnce(url, requestArgs, playlistStart);
    } on FetchException catch (e) {
      final provider = cookieArgs;
      if (e.cancelled || provider == null || requestArgs.contains('--cookies') || !cookiesMayHelp(e.message, url)) {
        rethrow;
      }
      final extra = await provider(url);
      if (generation != _generation) throw FetchException('Cancelled', cancelled: true);
      if (extra.isEmpty) rethrow;
      return _fetchOnce(url, [...requestArgs, ...extra], playlistStart);
    }
  }

  /// Whether a failed lookup could work with the user's sign-in. Anything
  /// else fails as it is: a second whole lookup (a second YouTube check,
  /// slow on a phone) would only double the wait for the same error.
  static bool cookiesMayHelp(String message, String url) {
    final m = message.toLowerCase();
    if (isSignInError(m) || m.contains('private') || m.contains('members')) return true;
    // Other sites often answer a missing sign-in with a refusal. YouTube's
    // refusals are passing hiccups that a sign-in doesn't change.
    if (isYouTubeLink(url)) return false;
    return m.contains('401') ||
        m.contains('403') ||
        m.contains('forbidden') ||
        m.contains('rate-limit') ||
        m.contains('rate limit');
  }

  Future<MediaInfo> _fetchOnce(String url, List<String> requestArgs, int playlistStart) async {
    final id = 'info-${DateTime.now().microsecondsSinceEpoch}-${_seq++}';
    _running.add(id);
    final result = await _engine.run([
      '-J',
      '--no-playlist',
      '--flat-playlist',
      // Only this page of a playlist / channel (ignored for one video).
      '--playlist-items', '$playlistStart:${playlistStart + playlistPageSize - 1}',
      '--no-warnings',
      ...requestArgs,
      '--',
      url,
    ], id: id);
    final wasCancelled = !_running.remove(id);

    if (wasCancelled || result.cancelled) throw FetchException('Cancelled', cancelled: true);
    if (!result.ok || result.stdout.trim().isEmpty) {
      final message = extractEngineError(result.stderr.isEmpty ? result.stdout : result.stderr);
      throw FetchException(
        message,
        hint: friendlyEngineHint(message, url: url, signedIn: requestArgs.contains('--cookies')),
      );
    }
    try {
      return MediaInfo.parse(result.stdout, sourceUrl: url, requestArgs: requestArgs);
    } on FormatException catch (e) {
      throw FetchException('Couldn\'t read the media information (${e.message}).');
    }
  }

  /// Cancels every fetch in flight.
  Future<void> cancel() async {
    _generation++;
    final ids = _running.toList();
    _running.clear();
    await Future.wait(ids.map(_engine.cancel));
  }
}
