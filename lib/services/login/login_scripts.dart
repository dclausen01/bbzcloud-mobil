/// BBZ Cloud Mobile - Anmeldeskripte
///
/// Portiert aus der Desktop-App 2.6 (`WebViewContainer.js`). Jedes Skript
/// ist der Rumpf einer async-Funktion für `callAsyncJavaScript`. Die
/// Zugangsdaten kommen als Argumente `u` (Benutzer) und `p` (Passwort),
/// dazu `after` (wurde in dieser Runde schon abgeschickt?). Rückgabe ist
/// der Name eines [LoginOutcome].
///
/// Grundregeln aus der Desktop-App:
/// * Nie eingreifen, während die Person tippt.
/// * Werte über den nativen Setter plus `input`-Event setzen, damit
///   React-Formulare (WebUntis, BBB) sie übernehmen.
/// * Erst gegenprüfen, dann abschicken – ein leeres Formular abzuschicken
///   kostet einen Versuch.
/// * Fehlermeldung nach eigenem Versuch → `invalid`, nicht erneut senden.
library;

import 'package:bbzcloud_mobil/core/constants/app_catalog.dart';
import 'package:bbzcloud_mobil/data/models/credentials.dart';

class LoginScript {
  const LoginScript({
    required this.body,
    required this.user,
    required this.password,
  });

  final String body;
  final String user;
  final String password;

  Map<String, dynamic> arguments({required bool after}) => {
    'u': user,
    'p': password,
    'after': after,
  };
}

class LoginScripts {
  LoginScripts._();

  /// Skript und Zugangsdaten für [kind], oder `null`, wenn die nötigen
  /// Zugangsdaten fehlen.
  static LoginScript? build(LoginKind kind, Credentials c) {
    String? user;
    String? pass;
    String? body;
    switch (kind) {
      case LoginKind.none:
        return null;
      case LoginKind.moodle:
        (user, pass, body) = (c.email?.toLowerCase(), c.password, _moodle);
      case LoginKind.twonote:
        // LDAP wie Moodle: Schul-E-Mail und Schulpasswort.
        (user, pass, body) = (c.email?.toLowerCase(), c.password, _twonote);
      case LoginKind.outlook:
      case LoginKind.nextcloud:
        (user, pass, body) = (c.email, c.password, _adfsApps);
      case LoginKind.adfs:
        (user, pass, body) = (c.email, c.password, _adfsOnly);
      case LoginKind.bbb:
        (user, pass, body) = (c.email, c.bbbPassword, _bbb);
      case LoginKind.wiki:
        (user, pass, body) = (c.email, c.password, _wiki);
      case LoginKind.webuntis:
        (user, pass, body) = (
          c.webuntisUsername,
          c.effectiveWebuntisPassword,
          _webuntis,
        );
      case LoginKind.notenapp:
        // Benutzer = Lehrerkürzel (WebUntis-Login), Passwort = Schulpasswort.
        (user, pass, body) = (c.webuntisUsername, c.password, _notenapp);
      case LoginKind.schulportal:
        (user, pass, body) = (
          c.schulportalUsername,
          c.effectiveSchulportalPassword,
          _schulportal,
        );
    }
    if (user == null || user.trim().isEmpty || pass == null || pass.isEmpty) {
      return null;
    }
    return LoginScript(body: body, user: user.trim(), password: pass);
  }

  /// Wie viele erfolglose Anmeldungen erlaubt sind. Mehrstufige Abläufe
  /// (ADFS) und WebUntis haben eigene Fehlererkennung, die anderen nicht.
  static int maxSubmits(LoginKind kind) => switch (kind) {
    LoginKind.outlook ||
    LoginKind.nextcloud ||
    LoginKind.adfs ||
    LoginKind.webuntis => 5,
    _ => 3,
  };

  /// Sperrzeit nach erfolgreicher Anmeldung.
  static Duration? cooldown(LoginKind kind) =>
      kind == LoginKind.webuntis ? const Duration(minutes: 3) : null;

  // ---------------------------------------------------------------------------

  static const String _prelude = r'''
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const q = (s) => document.querySelector(s);
const shown = (el) => !!el && !!(el.offsetWidth || el.offsetHeight || el.getClientRects().length);
const setVal = (el, v) => {
  const proto = el instanceof HTMLTextAreaElement ? HTMLTextAreaElement.prototype : HTMLInputElement.prototype;
  Object.getOwnPropertyDescriptor(proto, 'value').set.call(el, v);
  el.dispatchEvent(new Event('input', { bubbles: true }));
  el.dispatchEvent(new Event('change', { bubbles: true }));
};
const typing = () => {
  const a = document.activeElement;
  if (!a || a === document.body) return false;
  if (a.isContentEditable) return true;
  return (a.tagName === 'INPUT' || a.tagName === 'TEXTAREA') && a.type !== 'hidden' && !!a.value;
};
if (typing()) return 'busy';
''';

  /// ADFS-Formular (Outlook, Nextcloud, Handbuch) und "Angemeldet bleiben?".
  static const String _adfs = r'''
const adfs = () => {
  const user = q('#userNameInput'), pass = q('#passwordInput'), btn = q('#submitButton');
  if (user && pass && btn) {
    const err = q('#errorText');
    if (after && err && err.textContent.trim()) return 'invalid';
    setVal(user, u);
    setVal(pass, p);
    btn.click();
    return 'submitted';
  }
  const ja = q('#idSIButton9');
  if (ja && /^(ja|yes)$/i.test((ja.value || ja.textContent || '').trim())) {
    ja.click();
    return 'step';
  }
  return null;
};
''';

  static const String _adfsApps =
      '''
$_prelude
$_adfs
const r = adfs();
if (r) return r;
${r'''
// Nextcloud: Anmeldeseite mit Knopf "BBZ ADFS" (SAML)
const loggedIn = q('#header') || q('.app-navigation') || q('#nextcloud') || location.href.includes('/apps/');
if (loggedIn) return 'none';
const saml = q('a[href*="user_saml/saml/login"]') ||
  Array.from(document.querySelectorAll('a')).find((a) => a.textContent.trim() === 'BBZ ADFS');
if (saml) { saml.click(); return 'step'; }
return 'none';
'''}
''';

  /// Nur ADFS (Handbuch hinter dem ADFS-Anwendungsproxy).
  static const String _adfsOnly =
      '''
$_prelude
$_adfs
return adfs() || 'none';
''';

  static const String _moodle =
      '''
$_prelude
${r'''
const user = q('input#username'), pass = q('input#password'), btn = q('#loginbtn');
if (!user || !pass || !btn) return 'none';
const err = q('#loginerrormessage, .loginerrors .error, .alert-danger');
if (after && err && shown(err)) return 'invalid';
setVal(user, u);
setVal(pass, p);
btn.click();
return 'submitted';
'''}
''';

  /// Twonote (React, Single-Page-App). Abgemeldet zeigt die Kopfleiste den
  /// Knopf `button.account` mit `aria-label="Anmelden"` (auf dem Handy im
  /// Menü versteckt – `click()` wirkt trotzdem), angemeldet „Konto: …“. Der
  /// Knopf öffnet `dialog.accountdialog`, in breiter Ansicht über das
  /// Konto-Menü. Weil dabei keine Seite geladen wird, wartet das Skript
  /// selbst auf das Ergebnis.
  ///
  /// Die Meldungen stammen aus Twonote: 401 „Benutzername oder Passwort
  /// falsch“, 403 „Kein Twonote-Konto“, 429 „Zu viele Versuche …“ – dann
  /// nicht erneut senden (LDAP kann das Schulkonto sperren). Andere
  /// Meldungen (Server nicht erreichbar) zählen als Fehlversuch.
  static const String _twonote =
      '''
$_prelude
${r'''
const form = () => {
  const d = q('dialog.accountdialog');
  if (!d || !d.open) return null;
  const user = d.querySelector('input[name="username"]');
  const pass = d.querySelector('input[name="password"]');
  const btn = d.querySelector('button[type="submit"]');
  return user && pass && btn ? { d, user, pass, btn } : null;
};
const failure = (d) => {
  const e = d.querySelector('[role="alert"]');
  return e ? e.textContent.trim() : '';
};
const refused = (t) => /falsch|kein twonote-konto|zu viele/i.test(t);
let acc = null;
for (let i = 0; i < 50 && !(acc = q('button.account')) && !form(); i++) await sleep(100);
let f = form();
if (!f) {
  // Kein Knopf: Server nicht erreichbar (offline) – Twonote arbeitet lokal.
  if (!acc || acc.getAttribute('aria-label') !== 'Anmelden') return 'none';
  acc.click();
  // Breite Ansicht: Der Knopf öffnet erst das Konto-Menü, darin
  // „Bei Twonote anmelden“. Schmale Ansicht: gleich das Anmeldefenster.
  let item = null;
  for (let i = 0; i < 10 && !(f = form()); i++) {
    await sleep(100);
    item = q('[data-menu="konto"] button[data-konto="open"]');
    if (item && shown(item)) break;
  }
  if (!f && item && shown(item)) {
    item.click();
    for (let i = 0; i < 20 && !(f = form()); i++) await sleep(100);
  }
  if (!f) return 'retry';
}
if (after && refused(failure(f.d))) return 'invalid';
setVal(f.user, u);
setVal(f.pass, p);
await sleep(150);
if (f.user.value !== u || f.pass.value !== p) return 'retry';
f.btn.click();
for (let i = 0; i < 80; i++) {
  await sleep(100);
  if (!f.d.isConnected || !f.d.open) return 'success';
  const t = failure(f.d);
  if (t) return refused(t) ? 'invalid' : 'still';
}
return 'still';
'''}
''';

  /// Greenlight 3 (React), Greenlight 2 als Rückfall.
  static const String _bbb =
      '''
$_prelude
${r'''
const find = () => ({
  e: q('#signInFormEmail') || q('#session_email'),
  pw: q('#signInFormPwd') || q('#session_password'),
});
let { e, pw } = find();
if (/\/signin\/?$/.test(location.pathname)) {
  for (let i = 0; i < 50 && !(e && pw); i++) { await sleep(100); ({ e, pw } = find()); }
}
if (!e || !pw) {
  // Abgelaufene Sitzung landet auf "/", dort gibt es nur "Anmelden".
  if (location.pathname === '/') {
    const b = Array.from(document.querySelectorAll('button, a'))
      .find((el) => el.textContent.trim() === 'Anmelden' && el.offsetParent !== null);
    if (b) { b.click(); return 'step'; }
  }
  return 'none';
}
setVal(e, u);
setVal(pw, p);
const form = e.closest('form');
const btn = (form && form.querySelector('button[type="submit"], input[type="submit"]')) || q('.signin-button');
if (btn) { btn.click(); return 'submitted'; }
if (form && typeof form.requestSubmit === 'function') { form.requestSubmit(); return 'submitted'; }
return 'retry';
'''}
''';

  /// DokuWiki (Intranet). Prüft gegen LDAP – Fehlversuche können das
  /// Schulkonto sperren.
  static const String _wiki =
      '''
$_prelude
${r'''
const user = q('input[name="u"]'), pass = q('input[name="p"]');
if (user && pass) {
  const err = q('div.error, .alert-danger, .notify.error');
  if (after && err && /passwort|password/i.test(err.textContent)) return 'invalid';
  setVal(user, u);
  setVal(pass, p);
  const remember = q('input[name="r"]');
  if (remember) remember.checked = true;
  const form = user.closest('form');
  const btn = q('button[type="submit"][data-dw-icon="mdi:lock"]') ||
    (form && form.querySelector('button[type="submit"], input[type="submit"]'));
  if (btn) { btn.click(); return 'submitted'; }
  if (form) { form.requestSubmit ? form.requestSubmit() : form.submit(); return 'submitted'; }
  return 'retry';
}
const login = q('a.login.btn') || q('a.action.login');
if (login) { login.click(); return 'step'; }
return 'none';
'''}
''';

  /// WebUntis (React). Stand Desktop 2.5.10+: füllen, gegenprüfen, ohne
  /// Reload abschicken, danach Ergebnis lesen.
  static const String _webuntis =
      '''
$_prelude
${r'''
const onLogin = () => /login/i.test(location.href) || !!q('.un2-login-form');
const find = () => ({
  user: q('input[type="text"].un-input-group__input') || q('.un2-login-form input[type="text"]') || q('input[type="text"]'),
  pass: q('input[type="password"].un-input-group__input') || q('input[type="password"]'),
  btn: q('.un2-login-form button[type="submit"]') || q('button[type="submit"]'),
});
let f = find();
for (let i = 0; i < 100 && !(f.user && f.pass && f.btn); i++) {
  if (i === 15 && !onLogin()) return 'none';
  await sleep(100);
  f = find();
}
if (!f.user || !f.pass || !f.btn) return onLogin() ? 'retry' : 'none';
const body = () => document.body.innerText || '';
if (after && body().includes('Ungültiger Benutzername und/oder Passwort')) return 'invalid';
let filled = false;
for (let i = 0; i < 20 && !filled; i++) {
  setVal(f.user, u);
  setVal(f.pass, p);
  await sleep(150);
  filled = f.user.value === u && f.pass.value === p;
}
if (!filled) return 'retry';
for (let i = 0; i < 20 && f.btn.disabled; i++) await sleep(100);
if (f.btn.disabled) return 'retry';
f.btn.click();
await sleep(2000);
if (body().includes('Ungültiger Benutzername und/oder Passwort')) return 'invalid';
const label = q('.un-input-group__label');
if (label && label.textContent.trim() === 'Bestätigungscode') return 'success';
return (q('.un2-login-form') || q('input[type="password"]')) ? 'still' : 'success';
'''}
''';

  static const String _notenapp =
      '''
$_prelude
${r'''
const form = q('form[action="/login"]');
const user = form && form.querySelector('input[name="username"]');
const pass = form && form.querySelector('input[name="password"]');
if (!user || !pass) return 'none';
const err = q('p.err');
if (after && err && err.textContent.trim()) return 'invalid';
setVal(user, u);
setVal(pass, p);
const stay = form.querySelector('input[name="angemeldet_bleiben"]');
if (stay) stay.checked = true;
if (typeof form.requestSubmit === 'function') form.requestSubmit(); else form.submit();
return 'submitted';
'''}
''';

  /// Keycloak des Schulportals. Nur mit `#kc-login`, damit andere Seiten
  /// unter schule-sh.de nie Schulportal-Zugangsdaten bekommen.
  static const String _schulportal =
      '''
$_prelude
${r'''
const find = () => ({ user: q('input#username'), pass: q('input#password'), btn: q('#kc-login') });
let f = find();
for (let i = 0; i < 30 && !(f.user && f.pass && f.btn); i++) { await sleep(100); f = find(); }
if (!f.user || !f.pass || !f.btn) return 'none';
const err = q('#input-error, .kc-feedback-text, .alert-error, .pf-m-danger');
if (after && err && err.textContent.trim()) return 'invalid';
setVal(f.user, u);
setVal(f.pass, p);
await sleep(300);
f.btn.click();
return 'submitted';
'''}
''';
}

/// Seitenanpassungen ohne Zugangsdaten. Laufen als User-Script bei jedem
/// Seitenaufruf der App; jedes prüft selbst den Host.
class PageTweaks {
  PageTweaks._();

  static List<String> forApp(AppDefinition? app) {
    if (app == null) return const [];
    return switch (app.id) {
      'webuntis' => [_webuntis],
      'outlook' => [_outlookErrorPage],
      _ => const [],
    };
  }

  /// Layoutbreite für WebUntis auf dem Handy (CSS-Pixel), siehe [_webuntis].
  static const int _webuntisPhoneWidth = 600;

  /// WebUntis: "Im Browser öffnen" wegklicken, App-Banner ausblenden und
  /// die Desktop-Ansicht auf dem Handy lesbar machen.
  ///
  /// Mit Desktop-User-Agent legt WebUntis seine Seite rund 900 Pixel breit
  /// an; auf dem Handy wird alles winzig. Deshalb bekommt die Seite dort
  /// einen Viewport von [_webuntisPhoneWidth] Pixeln: Seitenleiste und Inhalt
  /// passen nebeneinander, alles ist etwa 1,5-mal so groß, und nichts ragt
  /// über den Rand. Nicht über CSS `zoom` – das verschob `vh`-Höhen, der
  /// Stundenplan federte beim Hochscrollen zurück. Und nicht schmaler: Bei
  /// 260 Pixeln füllte die Seitenleiste den ganzen Bildschirm. Tablets (ab
  /// 600 Pixeln kurzer Seite) behalten WebUntis' eigene Darstellung.
  static const String _webuntis =
      '''
(function() {
  if (!/(^|\\.)webuntis\\.com\$/.test(location.hostname)) return;
  if (!document.getElementById('bbz-webuntis-style')) {
    const style = document.createElement('style');
    style.id = 'bbz-webuntis-style';
    style.textContent =
      'div.mobile-banner, .mobile-banner, [class*="mobile-banner"], [class*="app-banner"]' +
      ' { display: none !important; }';
    (document.head || document.documentElement).appendChild(style);
  }
  const phoneWidth = $_webuntisPhoneWidth;
  const short = Math.min(screen.width, screen.height);
  const fit = () => {
    const landscape = matchMedia('(orientation: landscape)').matches;
    const side = landscape ? Math.max(screen.width, screen.height) : short;
    const width = Math.max(phoneWidth, side);
    const content = 'width=' + width + ', initial-scale=' + (side / width).toFixed(3);
    let vp = document.querySelector('meta[name="viewport"]');
    if (!vp) {
      vp = document.createElement('meta');
      vp.name = 'viewport';
      (document.head || document.documentElement).appendChild(vp);
    }
    if (vp.getAttribute('content') !== content) vp.setAttribute('content', content);
  };
  if (short < phoneWidth) {
    fit();
    if (!window.__bbzViewport) {
      window.__bbzViewport = true;
      // WebUntis setzt seinen Viewport selbst (#app-viewport) – zurückholen.
      new MutationObserver(fit).observe(document.head || document.documentElement, {
        subtree: true, childList: true, attributes: true, attributeFilter: ['content'],
      });
      addEventListener('orientationchange', () => setTimeout(fit, 300));
      addEventListener('resize', fit);
    }
  }
  const closeDialog = () => {
    for (const el of document.querySelectorAll('a, button')) {
      const t = (el.textContent || '').trim();
      if (t === 'Im Browser öffnen' || t === 'Open in browser') { el.click(); return true; }
    }
    return false;
  };
  if (!closeDialog()) { setTimeout(closeDialog, 500); setTimeout(closeDialog, 1500); }
})();
''';

  /// Outlook: Nach der ADFS-Anmeldung zeigt OWA manchmal "Sie sind nicht
  /// autorisiert …", obwohl die Sitzung gilt. Dann die Startseite laden.
  static const String _outlookErrorPage =
      '''
(function() {
  if (!/(^|\\.)bbz-rd-eck\\.de\$/.test(location.hostname)) return;
  if (window.__bbzOwaFallback) return;
  window.__bbzOwaFallback = true;
  const target = "${AppUrls.outlook}";
  let checks = 0;
  const check = () => {
    const t = (document.body && document.body.textContent) || '';
    if (t.includes('nicht autorisiert') && t.includes('auf diese Website zuzugreifen')) {
      location.href = target;
      return true;
    }
    return false;
  };
  const timer = setInterval(() => { if (check() || ++checks >= 6) clearInterval(timer); }, 1500);
})();
''';
}
