import 'dart:io';

import 'package:fetchnet/core/app_prefs.dart';
import 'package:fetchnet/core/app_services.dart';
import 'package:fetchnet/core/theme.dart';
import 'package:fetchnet/features/home/media_preview.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

// 1x1 valid PNG bytes.
const _png1x1 = <int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, 0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
  0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
  0x42, 0x60, 0x82,
];

void main() {
  testWidgets('opening media preview on a cached thumbnail with Hero does not throw or disappear', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final services = AppServices.create(await AppPrefs.load());
    final dir = Directory.systemTemp.createTempSync('fetchnet_preview_test_');
    addTearDown(() {
      try {
        dir.deleteSync(recursive: true);
      } catch (_) {}
    });
    final file = File('${dir.path}/thumb.png')..writeAsBytesSync(_png1x1);

    await tester.pumpWidget(
      AppScope(
        services: services,
        child: MaterialApp(
          theme: AppTheme.light(services.activeLook),
          home: Scaffold(
            body: Builder(
              builder: (context) => GestureDetector(
                key: const ValueKey('thumb'),
                onTap: () => showMediaPreview(
                  context,
                  items: [PreviewItem(url: '', filePath: file.path, caption: 'thumb.png', heroTag: 'test-hero')],
                ),
                child: SizedBox(
                  width: 160,
                  height: 90,
                  child: Hero(tag: 'test-hero', child: Image.file(file, fit: BoxFit.cover)),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    // Let Image.file decode and enter ImageCache so opening preview resolves synchronously.
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pump();

    // Tap the thumbnail to open preview.
    await tester.tap(find.byKey(const ValueKey('thumb')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('thumb.png'), findsOneWidget);
    expect(find.byType(Image), findsWidgets);

    // Close preview and verify the source thumbnail is still visible.
    await tester.tap(find.byTooltip('Close'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('thumb')), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);
  });
}
