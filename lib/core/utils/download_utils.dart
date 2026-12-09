/// BBZ Cloud Mobile - Hilfsfunktionen für Downloads
///
/// Reine Funktionen ohne Ein-/Ausgabe, damit sie sich testen lassen:
/// Dateinamen bestimmen und bereinigen, Content-Disposition lesen,
/// freie Dateinamen finden.
library;

/// Längster Dateiname, den wir anlegen (Zeichen, Endung eingeschlossen).
const int kMaxFilenameLength = 120;

const Map<String, String> _extensionsByMime = {
  'application/pdf': 'pdf',
  'application/zip': 'zip',
  'application/json': 'json',
  'application/msword': 'doc',
  'application/vnd.ms-excel': 'xls',
  'application/vnd.ms-powerpoint': 'ppt',
  'application/vnd.openxmlformats-officedocument.wordprocessingml.document':
      'docx',
  'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet': 'xlsx',
  'application/vnd.openxmlformats-officedocument.presentationml.presentation':
      'pptx',
  'application/vnd.oasis.opendocument.text': 'odt',
  'application/vnd.oasis.opendocument.spreadsheet': 'ods',
  'application/vnd.oasis.opendocument.presentation': 'odp',
  'text/plain': 'txt',
  'text/csv': 'csv',
  'text/calendar': 'ics',
  'image/png': 'png',
  'image/jpeg': 'jpg',
  'image/gif': 'gif',
  'image/webp': 'webp',
  'image/heic': 'heic',
  'image/svg+xml': 'svg',
  'audio/mpeg': 'mp3',
  'audio/mp4': 'm4a',
  'audio/ogg': 'ogg',
  'audio/webm': 'weba',
  'video/mp4': 'mp4',
  'video/webm': 'webm',
  'video/quicktime': 'mov',
};

/// Dateiendung (ohne Punkt) für einen MIME-Typ, sonst `null`.
String? extensionForMime(String? mime) {
  if (mime == null) return null;
  final base = mime.split(';').first.trim().toLowerCase();
  return _extensionsByMime[base];
}

/// Macht aus [raw] einen Dateinamen, der sicher angelegt werden kann:
/// keine Pfadanteile, keine Steuer- oder reservierten Zeichen, kein
/// führender Punkt, höchstens [kMaxFilenameLength] Zeichen (die Endung
/// bleibt erhalten). Ist danach nichts übrig, wird [fallback] genutzt.
String sanitizeFilename(String raw, {String fallback = 'download'}) {
  var name = raw.replaceAll('\u0000', '');
  // Nur den letzten Pfadteil behalten ("../../x" -> "x").
  name = name.split(RegExp(r'[/\\]')).last;
  name = name.replaceAll(RegExp(r'[\x00-\x1f\x7f<>:"|?*]'), '_');
  name = name.trim();
  // Führende Punkte verstecken Dateien bzw. ergeben "." und "..".
  name = name.replaceFirst(RegExp(r'^\.+'), '').trim();
  // Unter Windows/Android-Dateisystemen problematisch: Punkt am Ende.
  name = name.replaceFirst(RegExp(r'[. ]+$'), '');
  if (name.isEmpty) name = fallback;

  if (name.length > kMaxFilenameLength) {
    final dot = name.lastIndexOf('.');
    final ext = (dot > 0 && name.length - dot <= 10) ? name.substring(dot) : '';
    final stem = name.substring(0, kMaxFilenameLength - ext.length).trimRight();
    name = '$stem$ext';
  }
  return name;
}

/// Liest den Dateinamen aus einem `Content-Disposition`-Header.
/// `filename*` (RFC 5987) hat Vorrang vor `filename`.
String? filenameFromContentDisposition(String? header) {
  if (header == null || header.isEmpty) return null;

  final extended = RegExp(
    r"filename\*\s*=\s*([^']*)'[^']*'([^;]+)",
    caseSensitive: false,
  ).firstMatch(header);
  if (extended != null) {
    final value = extended.group(2)!.trim().replaceAll('"', '');
    try {
      return Uri.decodeComponent(value);
    } catch (_) {
      return value;
    }
  }

  final quoted = RegExp(
    r'filename\s*=\s*"((?:[^"\\]|\\.)*)"',
    caseSensitive: false,
  ).firstMatch(header);
  if (quoted != null) {
    return quoted.group(1)!.replaceAll(r'\"', '"').trim();
  }

  final plain = RegExp(
    r'filename\s*=\s*([^;]+)',
    caseSensitive: false,
  ).firstMatch(header);
  return plain?.group(1)?.trim();
}

/// Dateiname aus einer URL: letzter Pfadteil mit Endung oder der
/// Query-Parameter `filename`/`name`.
String? filenameFromUrl(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null || uri.scheme == 'blob' || uri.scheme == 'data') return null;
  for (final key in const ['filename', 'name', 'file']) {
    final v = uri.queryParameters[key];
    if (v != null && v.contains('.')) return v;
  }
  if (uri.pathSegments.isNotEmpty) {
    final last = uri.pathSegments.last;
    if (last.contains('.') && !last.endsWith('.')) {
      try {
        return Uri.decodeComponent(last);
      } catch (_) {
        return last;
      }
    }
  }
  return null;
}

/// `true`, wenn ein von der WebView vorgeschlagener Name brauchbar ist.
/// Android meldet für unbekannte Typen gern "null" oder "*.bin".
bool isUsefulSuggestedName(String? name) {
  if (name == null) return false;
  final n = name.trim();
  return n.isNotEmpty &&
      n != 'null' &&
      n != 'undefined' &&
      !n.toLowerCase().endsWith('.bin');
}

/// Wählt den besten Dateinamen aus den verfügbaren Hinweisen und hängt
/// bei Bedarf eine Endung passend zum MIME-Typ an.
String resolveFilename({
  String? suggested,
  String? contentDisposition,
  String? url,
  String? mimeType,
  DateTime? now,
}) {
  String? name = filenameFromContentDisposition(contentDisposition);
  if (!isUsefulSuggestedName(name)) {
    name = isUsefulSuggestedName(suggested) ? suggested : null;
  }
  name ??= url == null ? null : filenameFromUrl(url);
  final stamp = (now ?? DateTime.now()).millisecondsSinceEpoch;
  var result = sanitizeFilename(name ?? '', fallback: 'download_$stamp');

  final ext = extensionForMime(mimeType);
  if (ext != null && !result.contains('.')) result = '$result.$ext';
  return result;
}

/// Liefert [name], wenn [exists] ihn nicht kennt, sonst "name (1).ext",
/// "name (2).ext" usw.
String uniqueFilename(String name, bool Function(String candidate) exists) {
  if (!exists(name)) return name;
  final dot = name.lastIndexOf('.');
  final stem = dot > 0 ? name.substring(0, dot) : name;
  final ext = dot > 0 ? name.substring(dot) : '';
  for (var i = 1; i < 1000; i++) {
    final candidate = '$stem ($i)$ext';
    if (!exists(candidate)) return candidate;
  }
  return '${stem}_${DateTime.now().millisecondsSinceEpoch}$ext';
}
