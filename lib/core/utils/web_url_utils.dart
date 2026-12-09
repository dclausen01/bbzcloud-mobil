/// BBZ Cloud Mobile - URL-Helfer
///
/// User-Agent, Host-Prüfungen und Sonderfälle (OnlyOffice, Konferenzen,
/// externe Schemata) an einer Stelle.
library;

/// Zusatz zum User-Agent der System-WebView. Server können die App daran
/// erkennen, ohne dass wir einen veralteten Browser vortäuschen.
const String kUserAgentSuffix = 'BBZCloud/2';

/// Desktop-Chrome. Nur für Seiten, die mobilen Browsern eine schlechtere
/// Version oder ein "Lade die App"-Banner zeigen (WebUntis, OnlyOffice).
const String kDesktopUserAgent =
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) '
    'AppleWebKit/537.36 (KHTML, like Gecko) '
    'Chrome/131.0.0.0 Safari/537.36';

/// Host von [url] in Kleinbuchstaben, oder `''`.
String hostOf(String? url) {
  if (url == null || url.isEmpty) return '';
  return (Uri.tryParse(url)?.host ?? '').toLowerCase();
}

/// `true`, wenn [host] gleich einer der [domains] ist oder eine Subdomain
/// davon (`moodle.bbz-rd-eck.de` passt zu `bbz-rd-eck.de`,
/// `evil-bbz-rd-eck.de` nicht).
bool hostMatches(String host, Iterable<String> domains) {
  final h = host.toLowerCase();
  for (final d in domains) {
    final dl = d.toLowerCase();
    if (h == dl || h.endsWith('.$dl')) return true;
  }
  return false;
}

/// `true`, wenn [url] per https auf einer der [domains] liegt. Nur dann
/// dürfen Zugangsdaten eingetragen werden.
bool isTrustedLoginUrl(String? url, Iterable<String> domains) {
  if (url == null) return false;
  final uri = Uri.tryParse(url);
  if (uri == null || uri.scheme != 'https') return false;
  return hostMatches(uri.host, domains);
}

/// OnlyOffice-Editor der Schule – braucht den Desktop-User-Agent, sonst
/// liefert der Server den abgespeckten Mobil-Editor.
bool isOnlyOfficeUrl(String? url) =>
    hostMatches(hostOf(url), const ['office.bbz-rd-eck.de']);

/// Beitritt zu einer Videokonferenz (BigBlueButton auf beliebigem Server,
/// stashcat-Meetings). Diese Links öffnen wir im Browser, der Kamera und
/// Mikrofon zuverlässiger bedient.
bool isConferenceJoinUrl(String? url) {
  if (url == null) return false;
  final uri = Uri.tryParse(url);
  if (uri == null) return false;
  final path = uri.path.toLowerCase();
  return path.contains('/bigbluebutton/api/join') ||
      path.startsWith('/html5client/') ||
      hostMatches(uri.host, const ['meet.stashcat.com']);
}

/// Schemata, die eine WebView nicht selbst öffnen kann
/// (mailto:, tel:, msteams:, intent: …).
bool isExternalScheme(String? url) {
  if (url == null || url.isEmpty) return false;
  final scheme = (Uri.tryParse(url)?.scheme ?? '').toLowerCase();
  return scheme.isNotEmpty &&
      !const {
        'http',
        'https',
        'about',
        'data',
        'blob',
        'javascript',
        'file',
      }.contains(scheme);
}

/// Android-`intent:`-Links tragen oft eine Ausweich-Adresse für den
/// Browser (`S.browser_fallback_url`).
String? intentFallbackUrl(String url) {
  final m = RegExp(r'S\.browser_fallback_url=([^;]+)').firstMatch(url);
  if (m == null) return null;
  try {
    final fallback = Uri.decodeComponent(m.group(1)!);
    return fallback.startsWith('https://') || fallback.startsWith('http://')
        ? fallback
        : null;
  } catch (_) {
    return null;
  }
}
