import 'package:fetchnet/core/app_prefs.dart';
import 'package:fetchnet/core/app_services.dart';
import 'package:fetchnet/core/theme.dart';
import 'package:fetchnet/features/home/fetch_progress.dart';
import 'package:fetchnet/services/fetch_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('Cookie retry', () {
    const yt = 'https://www.youtube.com/watch?v=abc';
    const insta = 'https://www.instagram.com/p/abc/';

    test('only when a sign-in could change the answer', () {
      expect(FetchService.cookiesMayHelp("Sign in to confirm you're not a bot", yt), isTrue);
      expect(FetchService.cookiesMayHelp('Sign in to confirm your age', yt), isTrue);
      expect(FetchService.cookiesMayHelp('Private video. Sign in if you\'ve been granted access', yt), isTrue);
      expect(FetchService.cookiesMayHelp('Join this channel to get access to members-only content', yt), isTrue);
    });

    test("YouTube's passing refusals and lost connections aren't retried twice over", () {
      expect(FetchService.cookiesMayHelp('HTTP Error 403: Forbidden', yt), isFalse);
      expect(FetchService.cookiesMayHelp('Requested format is not available', yt), isFalse);
      expect(FetchService.cookiesMayHelp('Video unavailable', yt), isFalse);
      expect(FetchService.cookiesMayHelp('[Errno 11001] getaddrinfo failed', yt), isFalse);
      expect(FetchService.cookiesMayHelp('Unsupported URL: https://example.com', insta), isFalse);
    });

    test('other sites that answer a missing sign-in with a refusal still get one', () {
      expect(FetchService.cookiesMayHelp('HTTP Error 401: Unauthorized', insta), isTrue);
      expect(FetchService.cookiesMayHelp('HTTP Error 403: Forbidden', insta), isTrue);
      expect(
        FetchService.cookiesMayHelp('Requested content is not available, rate-limit reached or login required', insta),
        isTrue,
      );
    });
  });

  group('Reading a YouTube link', () {
    late AppServices services;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      services = AppServices.create(await AppPrefs.load());
    });

    Future<void> pump(WidgetTester tester, FetchPreview? preview) async {
      await tester.pumpWidget(
        AppScope(
          services: services,
          child: MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: SingleChildScrollView(
                child: FetchProgressCard(
                  host: 'youtube.com',
                  ytdlp: LaneState.working,
                  gallery: LaneState.skipped,
                  preview: preview,
                  onCancel: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
    }

    testWidgets('shows the thumbnail at once, then the title and channel', (tester) async {
      await pump(tester, const FetchPreview(thumbnail: 'https://i.ytimg.com/vi/abc/hqdefault.jpg'));
      expect(find.byType(Image), findsOneWidget);
      expect(find.text('Reading the link…'), findsOneWidget);

      await pump(
        tester,
        const FetchPreview(thumbnail: 'https://i.ytimg.com/vi/abc/hqdefault.jpg', title: 'A song', channel: 'A singer'),
      );
      expect(find.text('A song'), findsOneWidget);
      expect(find.text('A singer'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
