# FetchNet's patch of flutter_inappwebview_android

A copy of `flutter_inappwebview_android` **1.2.0-beta.3** from pub.dev (its
`example/` and `test/` folders left out), used through `dependency_overrides`
in FetchNet's `pubspec.yaml`.

## The change

`android/.../content_blocker/ContentBlockerHandler.java`,
`getResourceTypeFromUrl`: the resource type is worked out from the address
(main frame, file extension) instead of a `HEAD` request to the server.

Upstream, any content blocker made the web view send a `HEAD` request for
**every** resource of every page and wait for it before the real request.
Pages loaded far slower (and hung on networks with broken IPv6). FetchNet's
rules (`lib/features/browser/ad_blocker.dart`) match hosts only, so the type
isn't needed.

Doing the check in Dart instead (`shouldInterceptRequest`) isn't an option on
Android: the web view waits on the main thread for Dart's answer, while the
plugin's `onPageFinished` flushes cookies on the main thread, waiting on the
web view. The two deadlock (an ANR).

## Updating the plugin

When `flutter_inappwebview` is updated, copy the new
`flutter_inappwebview_android` here, apply the same change to
`getResourceTypeFromUrl`, and keep this file. Drop the copy and the override
once upstream stops sending the `HEAD` request.
