# FetchNet: notes for agents

## Themes: two kinds, kept apart

Read `docs/THEMES.md` before changing any theme.

- **Occasion themes**: put on by date (Christmas, Durga Puja…). They take top priority and are **dark only**; while one is on, the theme settings are locked. Code: `lib/core/occasions/`, scenes in `lib/widgets/scenes/occasion_scenes.dart`.
- **User themes**: chosen in Settings → Theme → Themes (Summer, Rainy…). Second priority, and they must work in **light and dark**. Code: `lib/core/user_themes/`, scenes in `lib/widgets/scenes/theme_scenes.dart`.

Don't mix them. They share only `lib/core/looks/look.dart` and the drawing kit (`lib/widgets/scenes/scene_layers.dart`, `nature_layers.dart`).

**After any change to either kind, update `docs/THEMES.md`.** `test/occasions_test.dart` fails if a theme is missing from it.

## Patched web view plugin (Android)

`packages/flutter_inappwebview_android` is a patched copy used through `dependency_overrides`: its ad blocker no longer sends a HEAD request per resource. When updating `flutter_inappwebview`, redo the patch (see `FETCHNET_PATCH.md` there). Don't move Android's ad blocking into Dart's `shouldInterceptRequest`: it deadlocks with the plugin's cookie flush (an ANR).
