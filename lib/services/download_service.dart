/// BBZ Cloud Mobile - Downloads
///
/// Speichert Dateien aus den WebViews (Chat und Apps):
/// * http(s): wird direkt auf den Datenträger gestreamt (kein Puffern im
///   Arbeitsspeicher), mit Cookies und User-Agent der WebView.
/// * data: und blob: werden aus der Seite gelesen und gespeichert.
///
/// Android: öffentlicher Ordner "Download" (ab Android 11 ohne
/// Berechtigung, bis Android 10 mit Speicherberechtigung), sonst der
/// App-Ordner. iOS: Dokumente/Downloads der App; geöffnet wird über die
/// Vorschau, die auch „In Dateien sichern“ anbietet.
///
/// Meldungen laufen über den globalen ScaffoldMessenger, damit sie auch
/// ankommen, wenn die auslösende Seite inzwischen geschlossen wurde.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:http/http.dart' as http;
import 'package:open_file/open_file.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

import 'package:bbzcloud_mobil/core/utils/app_logger.dart';
import 'package:bbzcloud_mobil/core/utils/download_utils.dart';
import 'package:bbzcloud_mobil/core/utils/global_keys.dart';

/// Fortschritt: [total] ist 0, wenn die Größe unbekannt ist.
typedef DownloadProgressCallback = void Function(int received, int total);

/// Größte Datei, die aus einer Seite (blob:/data:) übernommen wird. Größere
/// Dateien würden als Base64 durch die JS-Brücke den Speicher sprengen.
const int kMaxInPageDownloadBytes = 100 * 1024 * 1024;

class DownloadRequest {
  const DownloadRequest({
    required this.url,
    this.filename,
    this.headers,
    this.mimeType,
    this.contentDisposition,
  });

  final String url;

  /// Vorschlag (z. B. von der WebView). Wird bereinigt.
  final String? filename;
  final Map<String, String>? headers;
  final String? mimeType;
  final String? contentDisposition;
}

class DownloadService {
  DownloadService._();

  static final DownloadService instance = DownloadService._();

  factory DownloadService() => instance;

  int? _androidSdk;
  Directory? _directory;

  // --- Einstieg für WebViews -------------------------------------------------

  /// Verarbeitet einen Download-Wunsch aus einer WebView. [referer] ist
  /// die Adresse der Seite, von der der Download kommt.
  Future<String?> downloadFromWebView({
    required InAppWebViewController web,
    required DownloadStartRequest request,
    String? referer,
    DownloadProgressCallback? onProgress,
  }) async {
    final scheme = request.url.scheme.toLowerCase();
    switch (scheme) {
      case 'http':
      case 'https':
        final headers = <String, String>{};
        if (referer != null && referer.startsWith('http')) {
          headers['Referer'] = referer;
        }
        var ua = request.userAgent;
        if (ua == null || ua.isEmpty) {
          try {
            final v = await web.evaluateJavascript(
              source: 'navigator.userAgent',
            );
            if (v is String) ua = v;
          } catch (_) {}
        }
        if (ua != null && ua.isNotEmpty) headers['User-Agent'] = ua;
        try {
          final cookies = await CookieManager.instance().getCookies(
            url: request.url,
            webViewController: web,
          );
          if (cookies.isNotEmpty) {
            headers['Cookie'] = cookies
                .map((c) => '${c.name}=${c.value}')
                .join('; ');
          }
        } catch (e) {
          logger.warning('Download: Cookies nicht lesbar: $e');
        }
        return downloadFile(
          request: DownloadRequest(
            url: request.url.toString(),
            filename: request.suggestedFilename,
            headers: headers,
            mimeType: request.mimeType,
            contentDisposition: request.contentDisposition,
          ),
          onProgress: onProgress,
        );
      case 'data':
        return _saveDataUrl(request);
      case 'blob':
        return _saveBlob(web, request);
      default:
        _notify('Dieser Download wird nicht unterstützt.', error: true);
        return null;
    }
  }

  // --- http(s) ---------------------------------------------------------------

  /// Lädt [request] herunter und gibt den Pfad der Datei zurück, bei einem
  /// Fehler `null` (der Nutzer bekommt dann eine Meldung).
  Future<String?> downloadFile({
    required DownloadRequest request,
    DownloadProgressCallback? onProgress,
  }) async {
    final uri = Uri.tryParse(request.url);
    if (uri == null || !(uri.isScheme('https') || uri.isScheme('http'))) {
      _notify('Dieser Download wird nicht unterstützt.', error: true);
      return null;
    }

    final client = http.Client();
    File? part;
    try {
      final dir = await _targetDirectory();
      final origin = '${uri.scheme}://${uri.authority}';
      final req = http.Request('GET', uri)
        // Ohne diese Header antworten manche Dienste (schul.cloud u. a.)
        // mit 403. Die Header der WebView haben Vorrang.
        ..headers.addAll({
          'Referer': origin,
          'Origin': origin,
          'X-Requested-With': 'XMLHttpRequest',
          'Accept': '*/*',
        })
        ..headers.addAll(request.headers ?? const {});

      logger.info('Download startet (${uri.host})');
      final res = await client.send(req).timeout(const Duration(seconds: 30));
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw HttpException('HTTP ${res.statusCode}', uri: uri);
      }

      final name = resolveFilename(
        suggested: request.filename,
        contentDisposition:
            res.headers['content-disposition'] ?? request.contentDisposition,
        url: request.url,
        mimeType: res.headers['content-type'] ?? request.mimeType,
      );
      final target = _freeFile(dir, name);
      final partFile = File('${target.path}.part');
      part = partFile;

      final total = res.contentLength ?? 0;
      var received = 0;
      final sink = partFile.openWrite();
      try {
        // Bricht ab, wenn eine Minute lang keine Daten kommen.
        await for (final chunk in res.stream.timeout(
          const Duration(seconds: 60),
        )) {
          sink.add(chunk);
          received += chunk.length;
          onProgress?.call(received, total);
        }
        await sink.flush();
      } finally {
        await sink.close();
      }
      if (received == 0) {
        throw const FileSystemException('Leere Antwort');
      }

      final file = await partFile.rename(target.path);
      part = null;
      logger.info('Download gespeichert ($received Bytes)');
      _notifyDone(file.path, _basename(file.path));
      return file.path;
    } catch (e, st) {
      logger.error('Download fehlgeschlagen', e, st);
      _notify(_errorText(e), error: true);
      return null;
    } finally {
      client.close();
      final leftover = part;
      if (leftover != null) {
        try {
          if (await leftover.exists()) await leftover.delete();
        } catch (_) {}
      }
    }
  }

  // --- data: und blob: -------------------------------------------------------

  Future<String?> _saveDataUrl(DownloadStartRequest request) async {
    try {
      final data = UriData.fromUri(request.url);
      final bytes = data.contentAsBytes();
      if (bytes.length > kMaxInPageDownloadBytes) {
        _notify('Die Datei ist zu groß für einen Download.', error: true);
        return null;
      }
      return await saveBytes(
        bytes,
        filename: resolveFilename(
          suggested: request.suggestedFilename,
          contentDisposition: request.contentDisposition,
          mimeType: data.mimeType,
        ),
      );
    } catch (e, st) {
      logger.error('data:-Download fehlgeschlagen', e, st);
      _notify('Download fehlgeschlagen.', error: true);
      return null;
    }
  }

  Future<String?> _saveBlob(
    InAppWebViewController web,
    DownloadStartRequest request,
  ) async {
    try {
      final result = await web.callAsyncJavaScript(
        functionBody: r'''
          const res = await fetch(url);
          const blob = await res.blob();
          if (blob.size > max) return { error: 'too_large' };
          const dataUrl = await new Promise((resolve, reject) => {
            const reader = new FileReader();
            reader.onload = () => resolve(reader.result);
            reader.onerror = () => reject(reader.error);
            reader.readAsDataURL(blob);
          });
          return {
            type: blob.type || '',
            data: dataUrl.substring(dataUrl.indexOf(',') + 1),
          };
        ''',
        arguments: {
          'url': request.url.toString(),
          'max': kMaxInPageDownloadBytes,
        },
      );
      final value = result?.value;
      if (result?.error != null || value is! Map) {
        throw StateError(result?.error ?? 'keine Daten');
      }
      if (value['error'] == 'too_large') {
        _notify('Die Datei ist zu groß für einen Download.', error: true);
        return null;
      }
      final bytes = base64Decode(value['data'] as String);
      final type = (value['type'] as String?) ?? request.mimeType;
      return await saveBytes(
        bytes,
        filename: resolveFilename(
          suggested: request.suggestedFilename,
          contentDisposition: request.contentDisposition,
          mimeType: (type == null || type.isEmpty) ? request.mimeType : type,
        ),
      );
    } catch (e, st) {
      logger.error('blob:-Download fehlgeschlagen', e, st);
      _notify('Download fehlgeschlagen.', error: true);
      return null;
    }
  }

  /// Speichert [bytes] unter einem freien Namen ähnlich [filename].
  Future<String?> saveBytes(Uint8List bytes, {required String filename}) async {
    try {
      final dir = await _targetDirectory();
      final target = _freeFile(dir, sanitizeFilename(filename));
      await target.writeAsBytes(bytes, flush: true);
      _notifyDone(target.path, _basename(target.path));
      return target.path;
    } catch (e, st) {
      logger.error('Datei konnte nicht gespeichert werden', e, st);
      _notify('Datei konnte nicht gespeichert werden.', error: true);
      return null;
    }
  }

  // --- Ablageort -------------------------------------------------------------

  Future<Directory> _targetDirectory() async {
    final cached = _directory;
    if (cached != null && await cached.exists()) return cached;

    Directory? dir;
    if (Platform.isAndroid) dir = await _androidDownloads();
    dir ??= await _appDownloads();
    _directory = dir;
    return dir;
  }

  Future<Directory?> _androidDownloads() async {
    final sdk = await _androidSdkInt();
    if (sdk <= 29) {
      // Bis Android 10 braucht der öffentliche Ordner die Berechtigung
      // (Android 10 zusätzlich requestLegacyExternalStorage im Manifest).
      final status = await Permission.storage.request();
      if (!status.isGranted) return _androidAppDownloads();
    }
    try {
      final ext = await getExternalStorageDirectory();
      // /storage/emulated/<user>/Android/data/<paket>/files -> Wurzel
      final root = ext == null
          ? '/storage/emulated/0'
          : ext.path.split('/Android/').first;
      final public = Directory('$root/Download');
      if (await _isWritable(public)) return public;
    } catch (e) {
      logger.warning('Download-Ordner nicht beschreibbar: $e');
    }
    return _androidAppDownloads();
  }

  Future<Directory?> _androidAppDownloads() async {
    final ext = await getExternalStorageDirectory();
    if (ext == null) return null;
    return Directory('${ext.path}/Download').create(recursive: true);
  }

  Future<Directory> _appDownloads() async {
    final docs = await getApplicationDocumentsDirectory();
    return Directory('${docs.path}/Downloads').create(recursive: true);
  }

  Future<bool> _isWritable(Directory dir) async {
    if (!await dir.exists()) return false;
    final probe = File(
      '${dir.path}/.bbzcloud_${DateTime.now().microsecondsSinceEpoch}',
    );
    try {
      await probe.writeAsBytes(const [], flush: true);
      await probe.delete();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<int> _androidSdkInt() async {
    final cached = _androidSdk;
    if (cached != null) return cached;
    try {
      final info = await DeviceInfoPlugin().androidInfo;
      return _androidSdk = info.version.sdkInt;
    } catch (e) {
      logger.warning('Android-Version nicht lesbar: $e');
      return _androidSdk = 33;
    }
  }

  File _freeFile(Directory dir, String name) {
    final free = uniqueFilename(
      name,
      (candidate) =>
          File('${dir.path}/$candidate').existsSync() ||
          File('${dir.path}/$candidate.part').existsSync(),
    );
    return File('${dir.path}/$free');
  }

  static String _basename(String path) => path.split('/').last;

  // --- Öffnen und Meldungen --------------------------------------------------

  /// Öffnet eine heruntergeladene Datei mit einer passenden App (iOS: in
  /// der Vorschau, von dort lässt sie sich teilen oder sichern).
  Future<void> open(String path) async {
    try {
      final result = await OpenFile.open(path);
      if (result.type == ResultType.noAppToOpen) {
        _notify('Keine App zum Öffnen dieser Datei gefunden.', error: true);
      } else if (result.type != ResultType.done) {
        _notify('Datei konnte nicht geöffnet werden.', error: true);
      }
    } catch (e) {
      logger.warning('Datei öffnen fehlgeschlagen: $e');
      _notify('Datei konnte nicht geöffnet werden.', error: true);
    }
  }

  String _errorText(Object e) {
    if (e is SocketException || e is TimeoutException) {
      return 'Download fehlgeschlagen: keine Verbindung.';
    }
    if (e is HttpException) {
      final code = RegExp(r'HTTP (\d+)').firstMatch(e.message)?.group(1);
      if (code == '401' || code == '403') {
        return 'Download nicht erlaubt. Bist du noch angemeldet?';
      }
      if (code == '404') return 'Datei nicht gefunden.';
    }
    if (e is FileSystemException) {
      return 'Datei konnte nicht gespeichert werden.';
    }
    return 'Download fehlgeschlagen.';
  }

  static Color _iconColor(ScaffoldMessengerState messenger) =>
      Theme.of(messenger.context).colorScheme.onInverseSurface;

  void _notify(String text, {bool error = false}) {
    final messenger = rootScaffoldMessengerKey.currentState;
    if (messenger == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Row(
            children: [
              Icon(
                error ? Icons.error_outline : Icons.download,
                color: _iconColor(messenger),
              ),
              const SizedBox(width: 12),
              Expanded(child: Text(text)),
            ],
          ),
          behavior: SnackBarBehavior.floating,
          duration: Duration(seconds: error ? 5 : 3),
        ),
      );
  }

  void _notifyDone(String path, String name) {
    final messenger = rootScaffoldMessengerKey.currentState;
    if (messenger == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Row(
            children: [
              Icon(Icons.download_done, color: _iconColor(messenger)),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Gespeichert: $name',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 6),
          action: SnackBarAction(label: 'Öffnen', onPressed: () => open(path)),
        ),
      );
  }
}
