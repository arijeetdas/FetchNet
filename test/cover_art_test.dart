import 'dart:convert';

import 'package:fetchnet/models/media_info.dart';
import 'package:fetchnet/services/cover_art.dart';
import 'package:flutter_test/flutter_test.dart';

MediaInfo _info(String link, {String extractor = 'Youtube'}) => MediaInfo.parse(
      jsonEncode({
        'id': 'dQw4w9WgXcQ',
        'title': 'Song',
        'extractor_key': extractor,
        // yt-dlp reports www.youtube.com even for music links.
        'webpage_url': 'https://www.youtube.com/watch?v=dQw4w9WgXcQ',
        'original_url': link,
        'formats': [],
      }),
      sourceUrl: link,
    );

DownloadOption _audio(String ext) =>
    DownloadOption(kind: MediaKind.audio, label: ext.toUpperCase(), formatArgs: const [], extension: ext);

void main() {
  const music = 'https://music.youtube.com/watch?v=dQw4w9WgXcQ';
  const video = 'https://www.youtube.com/watch?v=dQw4w9WgXcQ';

  test('music.youtube.com links are recognised and keep their host for history', () {
    final m = _info(music);
    expect(m.isYouTubeMusic, isTrue);
    expect(m.url, music);
    // Fetching the saved history URL again still recognises YouTube Music.
    final refetched = _info(m.url);
    expect(refetched.isYouTubeMusic, isTrue);
    expect(refetched.url, music);

    final v = _info(video);
    expect(v.isYouTubeMusic, isFalse);
    expect(v.url, video);
    expect(_info('https://vimeo.com/1', extractor: 'Vimeo').isYouTubeMusic, isFalse);
  });

  test('music.youtube.com playlists keep music.youtube.com on their entries', () {
    final playlist = MediaInfo.parse(
      jsonEncode({
        '_type': 'playlist',
        'title': 'Album',
        'extractor_key': 'YoutubeTab',
        'webpage_url': 'https://www.youtube.com/playlist?list=PL123',
        'original_url': 'https://music.youtube.com/playlist?list=PL123',
        'entries': [
          {'id': 'dQw4w9WgXcQ', 'title': 'Song', 'url': 'https://www.youtube.com/watch?v=dQw4w9WgXcQ'},
        ],
      }),
      sourceUrl: 'https://music.youtube.com/playlist?list=PL123',
    );
    expect(playlist.url, 'https://music.youtube.com/playlist?list=PL123');
    expect(playlist.entries.single.url, music);
  });

  test('YouTube Music audio gets a square album cover', () {
    final args = coverArtArgs(_info(music), _audio('mp3'), ffmpeg: true, music: true, video: false);
    expect(args, containsAllInOrder(['--embed-thumbnail', '--convert-thumbnails', 'jpg']));
    expect(args.join(' '), contains('crop='));
  });

  test('video audio gets the thumbnail as it is', () {
    final args = coverArtArgs(_info(video), _audio('m4a'), ffmpeg: true, music: false, video: true);
    expect(args, contains('--embed-thumbnail'));
    expect(args.join(' '), isNot(contains('crop=')));
  });

  test('each setting only covers its own kind of link', () {
    expect(coverArtArgs(_info(music), _audio('mp3'), ffmpeg: true, music: false, video: true), isEmpty);
    expect(coverArtArgs(_info(video), _audio('mp3'), ffmpeg: true, music: true, video: false), isEmpty);
  });

  test('nothing without FFmpeg, for video, for other formats or other sites', () {
    expect(coverArtArgs(_info(music), _audio('mp3'), ffmpeg: false, music: true, video: true), isEmpty);
    expect(coverArtArgs(_info(music), _audio('opus'), ffmpeg: true, music: true, video: true), isEmpty);
    final mp4 = const DownloadOption(kind: MediaKind.video, label: '720p', formatArgs: [], extension: 'mp4');
    expect(coverArtArgs(_info(video), mp4, ffmpeg: true, music: true, video: true), isEmpty);
    expect(
      coverArtArgs(_info('https://vimeo.com/1', extractor: 'Vimeo'), _audio('mp3'), ffmpeg: true, music: true, video: true),
      isEmpty,
    );
  });
}
