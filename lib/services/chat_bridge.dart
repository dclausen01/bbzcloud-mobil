/// BBZCloud Mobile - Chat ⇄ Flutter Bridge
///
/// Implements the JS bridge contract from
/// docs/STASHCAT_CHAT_INTEGRATION.md §2.
///
/// Inbound (Chat → Flutter): handlers registered on the WebView controller.
/// Every handler first checks that the page in the WebView really is the
/// chat (https + chat host). Anything else that ends up in the WebView
/// (a link target, a redirect) cannot use the bridge.
///
/// Outbound (Flutter → Chat): methods that call `window.bbzChat.*`.
library;

import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:bbzcloud_mobil/core/constants/app_config.dart';
import 'package:bbzcloud_mobil/core/utils/app_logger.dart';
import 'package:bbzcloud_mobil/core/utils/global_keys.dart';
import 'package:bbzcloud_mobil/core/utils/web_url_utils.dart';
import 'package:bbzcloud_mobil/presentation/providers/chat_state_provider.dart';
import 'package:bbzcloud_mobil/presentation/screens/app_screen.dart';
import 'package:bbzcloud_mobil/services/account_service.dart';
import 'package:bbzcloud_mobil/services/app_icon_badge.dart';
import 'package:bbzcloud_mobil/services/push_service.dart';

typedef OnLogoutCallback = Future<void> Function();

/// Größte Datei, die `readFile` an den Chat übergibt. Die Bytes gehen als
/// Base64 durch die JS-Brücke; deutlich größere Dateien bringen schwächere
/// Geräte an die Speichergrenze.
const int kMaxBridgeFileBytes = 100 * 1024 * 1024;

/// Schemata, die der Chat über `openExternal` öffnen darf.
const Set<String> _externalSchemes = {'https', 'http', 'mailto', 'tel'};

/// `true`, wenn [url] eine Seite des Chats ist.
bool isChatPageUrl(String? url) {
  final uri = url == null ? null : Uri.tryParse(url);
  if (uri == null || uri.scheme != 'https') return false;
  return uri.host.toLowerCase() == Uri.parse(AppConfig.chatBaseUrl).host;
}

/// Lifecycle helper that attaches the JS handlers to a freshly created
/// [InAppWebViewController] and exposes the outbound helpers.
class ChatBridge {
  ChatBridge({
    required this.controller,
    required this.ref,
    this.onLogout,
    this.isChatVisible,
  });

  final InAppWebViewController controller;
  final WidgetRef ref;
  final OnLogoutCallback? onLogout;

  /// Ob der Chat gerade zu sehen ist. Sonst zeigt `notify` eine
  /// Benachrichtigung an.
  final bool Function()? isChatVisible;

  /// Dateien, die der Nutzer in dieser Sitzung ausgewählt oder
  /// aufgenommen hat. Nur diese darf `readFile` lesen.
  final Set<String> _grantedFiles = {};

  // --- Inbound handlers ----------------------------------------------------

  /// Registriert [name]; [callback] läuft nur, wenn die Seite der Chat ist.
  void _on(String name, JavaScriptHandlerCallback callback) {
    controller.addJavaScriptHandler(
      handlerName: name,
      callback: (args) async {
        String? url;
        try {
          url = (await controller.getUrl())?.toString();
        } catch (_) {}
        if (!isChatPageUrl(url)) {
          logger.warning(
            'ChatBridge: $name von fremder Seite (${hostOf(url ?? '')}) '
            'abgelehnt',
          );
          return null;
        }
        return callback(args);
      },
    );
  }

  void attachHandlers() {
    _on('bridgeReady', (args) {
      logger.info('ChatBridge: bridgeReady');
      ref.read(chatStateProvider.notifier).setReady(true);
      return {'ok': true};
    });

    _on('unread', (args) {
      final n = _firstInt(args);
      if (n != null) {
        ref.read(chatStateProvider.notifier).setUnread(n);
      }
      return null;
    });

    _on('setBadge', (args) async {
      final n = _firstInt(args);
      if (n != null) {
        ref.read(chatStateProvider.notifier).setUnread(n);
        // OS-Level Icon-Badge (Launcher-Punkt mit Zahl). Wird nur auf
        // unterstuetzten Geraeten / Launchern angezeigt; sonst no-op.
        await AppIconBadge.set(n);
      }
      return null;
    });

    _on('notify', (args) async {
      // Solange der Chat verbunden ist, schickt der Server keine Pushes.
      // Ist der Chat gerade verdeckt (eine App ist offen), zeigen wir die
      // Meldung deshalb selbst an.
      if (isChatVisible?.call() ?? true) return null;
      final first = args.isNotEmpty ? args.first : null;
      if (first is! Map) return null;
      final title = first['title']?.toString();
      final body = first['body']?.toString();
      if ((title == null || title.isEmpty) && (body == null || body.isEmpty)) {
        return null;
      }
      await PushService.instance.showChatNotification(
        title: title ?? 'BBZ Chat',
        body: body ?? '',
        deeplink: first['deeplink']?.toString(),
      );
      return null;
    });

    _on('openExternal', (args) async {
      final url = _firstString(args);
      if (url == null || url.isEmpty) return null;
      await _launchExternal(url);
      return null;
    });

    _on('jitsi', (args) async {
      final url = _firstString(args);
      if (url == null || url.isEmpty) return null;
      // Öffnet die Jitsi-App, wenn sie den Link übernimmt, sonst den
      // Browser.
      await _launchExternal(url, preferApp: true);
      return null;
    });

    _on('logout', (args) async {
      logger.info('ChatBridge: logout requested');
      if (onLogout != null) await onLogout!.call();
      return {'ok': true};
    });

    _on('pickFiles', (args) async {
      // args[0] kann ein Optionsobjekt sein:
      // { allowMultiple: bool, type: 'image' | 'video' | 'audio' | 'any' }
      bool allowMultiple = true;
      FileType fileType = FileType.any;
      if (args.isNotEmpty && args.first is Map) {
        final opts = (args.first as Map).cast<String, dynamic>();
        allowMultiple = opts['allowMultiple'] != false;
        fileType = switch (opts['type']?.toString()) {
          'image' => FileType.image,
          'video' => FileType.video,
          'audio' => FileType.audio,
          _ => FileType.any,
        };
      }

      try {
        final result = await FilePicker.platform.pickFiles(
          type: fileType,
          allowMultiple: allowMultiple,
          withData: false,
        );
        if (result == null || result.files.isEmpty) return <String>[];
        final paths = result.files.map((f) => f.path).whereType<String>();
        return [for (final p in paths) _grant(p)];
      } catch (e) {
        logger.warning('pickFiles failed: $e');
        return <String>[];
      }
    });

    _on('notifyRouteChange', (args) {
      final path = _firstString(args);
      if (path != null && path.isNotEmpty) {
        ref.read(chatStateProvider.notifier).setCurrentPath(path);
      }
      return null;
    });

    _on('haptic', (args) async {
      // String ('light'|'medium'|'heavy'|'selection'|'success'|'warning'
      // |'error') oder { type: '...' }.
      String type = 'light';
      if (args.isNotEmpty) {
        final a = args.first;
        if (a is String) {
          type = a;
        } else if (a is Map && a['type'] is String) {
          type = a['type'] as String;
        }
      }
      try {
        switch (type) {
          case 'medium':
          case 'success':
          case 'warning':
            await HapticFeedback.mediumImpact();
          case 'heavy':
          case 'error':
            await HapticFeedback.heavyImpact();
          case 'selection':
            await HapticFeedback.selectionClick();
          default:
            await HapticFeedback.lightImpact();
        }
      } catch (_) {
        // Geräte ohne Haptik.
      }
      return null;
    });

    _on('captureImage', (args) async {
      // { maxWidth?, maxHeight?, imageQuality? (0..100), preferFrontCamera? }
      // Ergebnis: file:// URI oder null bei Abbruch.
      double? maxWidth;
      double? maxHeight;
      int? imageQuality;
      CameraDevice cam = CameraDevice.rear;
      if (args.isNotEmpty && args.first is Map) {
        final opts = (args.first as Map).cast<String, dynamic>();
        maxWidth = (opts['maxWidth'] as num?)?.toDouble();
        maxHeight = (opts['maxHeight'] as num?)?.toDouble();
        imageQuality = (opts['imageQuality'] as num?)?.toInt().clamp(0, 100);
        if (opts['preferFrontCamera'] == true) cam = CameraDevice.front;
      }
      try {
        final XFile? photo = await ImagePicker().pickImage(
          source: ImageSource.camera,
          maxWidth: maxWidth,
          maxHeight: maxHeight,
          imageQuality: imageQuality,
          preferredCameraDevice: cam,
        );
        return photo == null ? null : _grant(photo.path);
      } catch (e) {
        logger.warning('captureImage failed: $e');
        return null;
      }
    });

    _on('captureVideo', (args) async {
      // { maxDurationSeconds?, preferFrontCamera? }
      // Ergebnis: file:// URI oder null bei Abbruch.
      Duration? maxDur;
      CameraDevice cam = CameraDevice.rear;
      if (args.isNotEmpty && args.first is Map) {
        final opts = (args.first as Map).cast<String, dynamic>();
        final secs = (opts['maxDurationSeconds'] as num?)?.toInt();
        if (secs != null && secs > 0) maxDur = Duration(seconds: secs);
        if (opts['preferFrontCamera'] == true) cam = CameraDevice.front;
      }
      try {
        final XFile? video = await ImagePicker().pickVideo(
          source: ImageSource.camera,
          maxDuration: maxDur,
          preferredCameraDevice: cam,
        );
        return video == null ? null : _grant(video.path);
      } catch (e) {
        logger.warning('captureVideo failed: $e');
        return null;
      }
    });

    _on('readFile', (args) async {
      // Liest eine vorher über pickFiles/captureImage/captureVideo
      // gewählte Datei als Base64. Args: [fileUri]
      if (args.isEmpty) return null;
      final raw = args.first?.toString() ?? '';
      final path = _grantedPath(raw);
      if (path == null) {
        logger.warning('readFile: Datei wurde nicht ausgewählt, abgelehnt');
        return null;
      }
      try {
        final file = File(path);
        if (!await file.exists()) return null;
        final size = await file.length();
        if (size > kMaxBridgeFileBytes) {
          logger.warning('readFile: Datei zu groß ($size Bytes)');
          _toast('Die Datei ist zu groß (höchstens 100 MB).');
          return null;
        }
        final bytes = await file.readAsBytes();
        return {
          'name': path.split('/').last,
          'size': bytes.length,
          'base64': base64Encode(bytes),
        };
      } catch (e) {
        logger.warning('readFile failed: $e');
        return null;
      }
    });
  }

  /// Merkt sich [path] als vom Nutzer gewählt und gibt die file:// URI
  /// zurück, die der Chat später an `readFile` übergibt.
  String _grant(String path) {
    final normalized = File(path).absolute.path;
    _grantedFiles.add(normalized);
    return Uri.file(normalized).toString();
  }

  String? _grantedPath(String raw) {
    if (raw.isEmpty) return null;
    final uri = Uri.tryParse(raw);
    String? path;
    try {
      path = (uri != null && uri.scheme == 'file') ? uri.toFilePath() : raw;
    } catch (_) {
      return null;
    }
    final normalized = File(path).absolute.path;
    return _grantedFiles.contains(normalized) ? normalized : null;
  }

  // --- Outbound helpers ----------------------------------------------------

  /// `true`, wenn die Seite der Chat ist und `window.bbzChat` bereitsteht.
  Future<bool> isAvailable() async {
    try {
      if (!isChatPageUrl((await controller.getUrl())?.toString())) {
        return false;
      }
      final v = await controller.evaluateJavascript(
        source: "typeof window.bbzChat === 'object' && window.bbzChat !== null",
      );
      return v == true || v == 'true';
    } catch (_) {
      return false;
    }
  }

  /// Sends the mobile bridge token. The chat then calls
  /// /api/auth/mobile-session and bootstraps its auth context.
  /// Gibt `true` zurück, wenn der Chat den Aufruf annehmen konnte.
  Future<bool> setToken(String token) => _call('setToken', [token]);

  Future<bool> setTheme(ThemeMode mode) {
    final value = mode == ThemeMode.dark ? 'dark' : 'light';
    return _call('setTheme', [value]);
  }

  Future<bool> navigate(String path) => _call('navigate', [path]);

  Future<bool> reload() => _call('reload', const []);

  /// Ruft `window.bbzChat.<fn>(...args)` auf, aber nur auf der Chat-Seite.
  /// Argumente gehen als echte Werte durch (kein Einbau in Quelltext).
  Future<bool> _call(String fn, List<Object?> args) async {
    try {
      if (!isChatPageUrl((await controller.getUrl())?.toString())) {
        logger.warning('ChatBridge: $fn übersprungen, Seite ist nicht der Chat');
        return false;
      }
      final result = await controller.callAsyncJavaScript(
        functionBody: '''
          const chat = window.bbzChat;
          if (!chat || typeof chat[fn] !== 'function') return false;
          chat[fn](...args);
          return true;
        ''',
        arguments: {'fn': fn, 'args': args},
      );
      return result?.value == true;
    } catch (e) {
      logger.warning('ChatBridge: $fn failed: $e');
      return false;
    }
  }

  // --- Helpers -------------------------------------------------------------

  static Future<void> _launchExternal(
    String url, {
    bool preferApp = false,
  }) async {
    final uri = Uri.tryParse(url);
    if (uri == null || !_externalSchemes.contains(uri.scheme.toLowerCase())) {
      logger.warning('ChatBridge: Link mit Schema "${uri?.scheme}" abgelehnt');
      return;
    }

    // OnlyOffice: in der App mit Desktop-Kennung öffnen, sonst liefert der
    // Server nur den abgespeckten Mobil-Editor.
    if (isOnlyOfficeUrl(url)) {
      final nav = rootNavigatorKey.currentState;
      if (nav != null) {
        await AppScreen.openUrl(
          nav.context,
          url: url,
          title: 'OnlyOffice',
          desktopUserAgent: true,
        );
        return;
      }
    }

    try {
      // Erst eine passende App (Jitsi, Moodle-App, Mail ...), sonst der
      // Browser. externalNonBrowserApplication liefert false, wenn nur ein
      // Browser den Link öffnen kann.
      var ok = false;
      if (preferApp || uri.scheme.startsWith('http')) {
        ok = await launchUrl(
          uri,
          mode: LaunchMode.externalNonBrowserApplication,
        );
      }
      if (!ok) ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok) {
        logger.warning('ChatBridge: Link ließ sich nicht öffnen');
        _toast('Der Link konnte nicht geöffnet werden.');
      }
    } on PlatformException catch (e) {
      logger.warning('ChatBridge: Link öffnen fehlgeschlagen: $e');
      _toast('Der Link konnte nicht geöffnet werden.');
    }
  }

  static void _toast(String text) {
    rootScaffoldMessengerKey.currentState?.showSnackBar(
      SnackBar(content: Text(text), behavior: SnackBarBehavior.floating),
    );
  }

  static int? _firstInt(List<dynamic> args) {
    if (args.isEmpty) return null;
    final v = args.first;
    if (v is int) return v;
    if (v is double) return v.toInt();
    if (v is String) return int.tryParse(v);
    if (v is Map && v['value'] is num) {
      return (v['value'] as num).toInt();
    }
    return null;
  }

  static String? _firstString(List<dynamic> args) {
    if (args.isEmpty) return null;
    final v = args.first;
    if (v is String) return v;
    if (v is Map && v['url'] is String) return v['url'] as String;
    return null;
  }
}

/// Abmelden vom Chat (aus der Bridge oder den Einstellungen).
Future<void> performChatLogout() => AccountService.signOutOfChat();
