import 'package:fetchnet/core/user_themes/user_theme.dart';
import 'package:fetchnet/features/settings/settings_screen.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Settings theme tiles', () {
    final first = UserTheme.values.take(3).toList();

    test('show the first three themes while one of them is chosen', () {
      for (final chosen in first) {
        expect(settingsThemeTiles(chosen), first);
      }
    });

    test("put any other chosen theme second, after FetchNet's own", () {
      for (final chosen in UserTheme.values.skip(3)) {
        expect(settingsThemeTiles(chosen), [first[0], chosen, first[1]]);
      }
    });
  });
}
