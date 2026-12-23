import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

/// Small OS integrations: media scanning, opening files, the Android
/// download service and links shared into the app.
class NativeBridge {
  NativeBridge._();

  static const MethodChannel _channel = MethodChannel('fetchnet/platform');
  static const EventChannel _shareChannel = EventChannel('fetchnet/share');

  static bool get _isAndroid => !kIsWeb && Platform.isAndroid;

  /// `<Internal storage>/Download/FetchNet`, created if missing (Android only).
  static Future<({String path, bool exists})?> androidDownloadDirectory() async {
    if (!_isAndroid) return null;
    try {
      final result = await _channel.invokeMapMethod<String, dynamic>('getDownloadDirectory');
      if (result == null) return null;
      return (path: result['path'] as String, exists: result['exists'] == true);
    } catch (_) {
      return null;
    }
  }

  /// Android 10 and older need WRITE_EXTERNAL_STORAGE for the public Download folder.
  static Future<bool> needsLegacyStoragePermission() async {
    if (!_isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>('needsLegacyStoragePermission') ?? false;
    } catch (_) {
      return false;
    }
  }

  static bool get isAndroid => _isAndroid;

  /// The occasion wishes to show on their days (see OccasionWish.toMap);
  /// Android keeps them and shows each one on its day, even after a reboot.
  /// An empty list clears them.
  static Future<void> planOccasionWishes(List<Map<String, Object>> wishes) async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod('planOccasionWishes', {'wishes': wishes});
    } catch (_) {}
  }

  /// Debug: shows one occasion wish now.
  static Future<void> showOccasionWish(Map<String, Object> wish) async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod('showOccasionWish', {'wish': wish});
    } catch (_) {}
  }

  /// Requests `storage` (Android 10 and older) or `notifications` (Android
  /// 13+). Returns true when granted or not needed.
  static Future<bool> requestPermission(String name) async {
    if (!_isAndroid) return true;
    try {
      return await _channel.invokeMethod<bool>('requestPermission', {'name': name}) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Makes a finished (or deleted) file show up in / vanish from Gallery and
  /// music apps.
  static Future<void> scanFile(String path) async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod('scanFile', {'path': path});
    } catch (_) {}
  }

  /// Opens a downloaded file in the user's default app.
  static Future<bool> openFile(String path) async {
    if (kIsWeb) return false;
    if (_isAndroid) {
      try {
        return await _channel.invokeMethod<bool>('openFile', {'path': path}) ?? false;
      } catch (_) {
        return false;
      }
    }
    return launchUrl(Uri.file(path));
  }

  /// Lets the user pick another app for a downloaded file: Android's app
  /// chooser, Windows' "How do you want to open this file?" dialog; other
  /// systems open their default app.
  static Future<bool> openWith(String path) async {
    if (kIsWeb) return false;
    if (_isAndroid) return openFile(path);
    if (Platform.isWindows) {
      try {
        // The dialog belongs to FetchNet's window (windows/runner), so it
        // shows in front of it; the runner opens the default app when it
        // can't.
        return await _windows.invokeMethod<bool>('openWith', {'path': path}) ?? false;
      } catch (_) {
        // An older runner without the channel: the default app.
        return launchUrl(Uri.file(path));
      }
    }
    return launchUrl(Uri.file(path));
  }

  static const MethodChannel _windows = MethodChannel('fetchnet/windows');

  /// Whether the OS has a share sheet FetchNet can open (Android).
  static bool get canShareNatively => _isAndroid;

  /// Opens the Android share sheet for a downloaded file. Returns `null` when
  /// the sheet opened, otherwise why it couldn't.
  static Future<String?> shareFile(String path, {String? title}) async {
    if (!_isAndroid) return 'Sharing isn\'t available on this device.';
    try {
      final ok = await _channel.invokeMethod<bool>('shareFile', {'path': path, 'title': title});
      return ok == true ? null : 'The share sheet didn\'t open.';
    } on PlatformException catch (e) {
      return e.message ?? e.code;
    } on MissingPluginException {
      return 'This build of FetchNet can\'t share yet. Reinstall the latest build.';
    } catch (e) {
      return '$e';
    }
  }

  /// The installed app (Android) that opens [url], for Browser Mode's "Open
  /// in app?": `null` when none does (a web page no app claims, or not
  /// Android).
  static Future<LinkApp?> linkApp(String url) async {
    if (!_isAndroid) return null;
    try {
      final m = await _channel.invokeMapMethod<String, dynamic>('linkApp', {'url': url});
      if (m == null) return null;
      return LinkApp(
        label: m['label'] as String?,
        package: m['package'] as String?,
        icon: m['icon'] as Uint8List?,
        fallback: m['fallback'] as String?,
      );
    } catch (_) {
      return null;
    }
  }

  /// Opens [url] in [package] (or any app but a browser); false if none did.
  static Future<bool> openLinkInApp(String url, {String? package}) async {
    if (!_isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>('openLinkInApp', {'url': url, 'package': package}) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Opens the Android share sheet for a piece of text (e.g. a link).
  static Future<bool> shareText(String text, {String? subject}) async {
    if (!_isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>('shareText', {'text': text, 'subject': subject}) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Desktop "share": puts the file itself on the clipboard so it can be
  /// pasted into a chat, an email or a folder.
  static Future<bool> copyFileToClipboard(String path) async {
    if (kIsWeb || !File(path).existsSync()) return false;
    try {
      if (Platform.isWindows) {
        // Windows PowerShell 5.1 (always installed) puts files on the clipboard as a file drop list.
        final literal = path.replaceAll("'", "''");
        final r = await Process.run(
          'powershell.exe',
          ['-NoProfile', '-NonInteractive', '-Command', "Set-Clipboard -LiteralPath '$literal'"],
        );
        return r.exitCode == 0;
      }
      if (Platform.isMacOS) {
        final r = await Process.run('osascript', [
          '-e', 'on run argv',
          '-e', 'set the clipboard to (POSIX file (item 1 of argv))',
          '-e', 'end run',
          path,
        ]);
        return r.exitCode == 0;
      }
      if (Platform.isLinux) {
        final uri = '${Uri.file(path)}\n';
        final wayland = (Platform.environment['WAYLAND_DISPLAY'] ?? '').isNotEmpty;
        final candidates = [
          if (wayland) ('wl-copy', ['--type', 'text/uri-list']),
          ('xclip', ['-selection', 'clipboard', '-t', 'text/uri-list']),
        ];
        for (final (exe, args) in candidates) {
          try {
            final proc = await Process.start(exe, args);
            proc.stdin.write(uri);
            await proc.stdin.close();
            if (await proc.exitCode.timeout(const Duration(seconds: 5), onTimeout: () => 0) == 0) return true;
          } catch (_) {}
        }
      }
    } catch (_) {}
    return false;
  }

  /// Opens the folder containing [path] with the file selected where possible.
  static Future<void> revealInFolder(String path) async {
    if (kIsWeb) return;
    try {
      if (Platform.isWindows) {
        await Process.run('explorer.exe', ['/select,', path]);
      } else if (Platform.isMacOS) {
        await Process.run('open', ['-R', path]);
      } else if (Platform.isLinux) {
        await Process.run('xdg-open', [File(path).parent.path]);
      }
    } catch (_) {}
  }

  static Future<void> openFolder(String dir) async {
    if (kIsWeb) return;
    try {
      if (Platform.isWindows) {
        await Process.run('explorer.exe', [dir]);
      } else if (Platform.isMacOS) {
        await Process.run('open', [dir]);
      } else if (Platform.isLinux) {
        await Process.run('xdg-open', [dir]);
      }
    } catch (_) {}
  }

  /// Link the app was launched with through Android's share sheet.
  static Future<String?> consumeSharedText() async {
    if (!_isAndroid) return null;
    try {
      return await _channel.invokeMethod<String>('consumeSharedText');
    } catch (_) {
      return null;
    }
  }

  /// Links shared into the app while it is running.
  static Stream<String> sharedTextStream() {
    if (!_isAndroid) return const Stream.empty();
    return _shareChannel.receiveBroadcastStream().map((e) => e.toString());
  }

  static const EventChannel _actionChannel = EventChannel('fetchnet/notification_actions');

  /// Chrome-style per-download notification. [state] is `progress`,
  /// `complete`, `failed` or `cancelled`.
  static Future<void> downloadNotification({
    required String id,
    required String state,
    required String fileName,
    String text = '',
    String detail = '',
    int progress = -1,
    String? path,
    String size = '',
  }) async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod('downloadNotification', {
        'id': id,
        'state': state,
        'fileName': fileName,
        'text': text,
        'detail': detail,
        'progress': progress,
        'path': path,
        'size': size,
      });
    } catch (_) {}
  }

  /// Actions from notifications: `{action: cancel, id}` or `{action: open_downloads}`.
  static Stream<Map<String, String?>> notificationActions() {
    if (!_isAndroid) return const Stream.empty();
    return _actionChannel.receiveBroadcastStream().map((e) {
      final m = (e as Map).cast<Object?, Object?>();
      return {'action': m['action']?.toString(), 'id': m['id']?.toString()};
    });
  }

  /// Whether the phone is on Wi-Fi, Ethernet or another network that isn't
  /// mobile data ("Wi-Fi only" downloads). `true` off Android and when
  /// unknown, so downloads never wait for nothing.
  static Future<bool> isOnWifi() async {
    if (!_isAndroid) return true;
    try {
      return await _channel.invokeMethod<bool>('isOnWifi') ?? true;
    } catch (_) {
      return true;
    }
  }

  /// `open_downloads` when the app was launched from a download notification.
  static Future<String?> consumeLaunchAction() async {
    if (!_isAndroid) return null;
    try {
      return await _channel.invokeMethod<String>('consumeLaunchAction');
    } catch (_) {
      return null;
    }
  }
}

/// An app that opens a link (see [NativeBridge.linkApp]).
@immutable
class LinkApp {
  const LinkApp({this.label, this.package, this.icon, this.fallback});

  /// Its name; `null` when the link is for an app that can't be seen (it
  /// may still open, or not be installed).
  final String? label;
  final String? package;

  /// Its icon (PNG).
  final Uint8List? icon;

  /// A non-web link's page to show instead when no app opens it.
  final String? fallback;

  /// An app was found for the link.
  bool get found => label != null;
}
