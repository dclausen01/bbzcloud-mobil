/// BBZ Cloud Mobile - App-Katalog
///
/// Eine Quelle für alle eingebauten Web-Apps. Stand: BBZ Cloud Desktop 2.6.3
/// (`bbzcloud-2/src/context/SettingsContext.js` und `src/utils/constants.js`).
///
/// Wer hier eine URL ändert, sollte sie auch in der Desktop-App ändern –
/// und umgekehrt. Das gilt auch für die Anmeldeskripte, etwa Twonote
/// (Desktop: `src/utils/twonoteLogin.js`).
library;

import 'package:flutter/material.dart';

import 'package:bbzcloud_mobil/core/constants/app_config.dart';

/// Wer eine App sieht.
enum AppAudience {
  /// Schüler:innen und Lehrkräfte.
  everyone,

  /// Nur Lehrkräfte (E-Mail endet auf `@bbz-rd-eck.de`).
  teachers,
}

/// Wo eine App auf der Apps-Seite erscheint.
enum AppSection {
  /// Schul-Apps (in der Desktop-App: die Leiste oben).
  school,

  /// Weitere Apps (in der Desktop-App: das Apps-Menü).
  more,
}

/// Welche automatische Anmeldung eine App bekommt.
enum LoginKind {
  none,
  moodle,
  webuntis,
  bbb,
  outlook,
  nextcloud,

  /// Nur das ADFS-Formular mit Schul-E-Mail und Schulpasswort (Handbuch).
  adfs,
  wiki,
  notenapp,
  schulportal,

  /// Twonote: Anmeldefenster in der App, LDAP wie Moodle.
  twonote,
}

/// Welcher User-Agent geschickt wird.
enum UserAgentMode {
  /// Der echte User-Agent der System-WebView plus `BBZCloud/<version>`.
  standard,

  /// Desktop-Chrome. Nötig, wenn der Server sonst eine schlechtere
  /// Mobilversion oder ein "Lade die App"-Banner ausliefert.
  desktop,
}

/// Domains, auf denen die Schul-Zugangsdaten (E-Mail + Passwort)
/// eingetragen werden dürfen. ADFS, Moodle, Nextcloud usw. laufen alle
/// unter diesen Domains.
const List<String> kBbzDomains = ['bbz-rd-eck.de', 'bbz-rd-eck.com'];

class AppDefinition {
  const AppDefinition({
    required this.id,
    required this.title,
    required this.url,
    required this.icon,
    required this.color,
    this.iconAsset,
    this.description,
    this.audience = AppAudience.everyone,
    this.section = AppSection.school,
    this.login = LoginKind.none,
    this.loginDomains = const [],
    this.userAgent = UserAgentMode.standard,
    this.reloadAfterIdle,
    this.swipeNavigation = true,
    this.dormant = false,
    this.hiddenByDefault = false,
  });

  final String id;
  final String title;
  final String url;

  /// Ersatz-Icon, wenn kein [iconAsset] vorhanden ist.
  final IconData icon;

  /// SVG unter `assets/app_icons/` (Linien-Icons aus der Desktop-App).
  final String? iconAsset;
  final Color color;
  final String? description;
  final AppAudience audience;
  final AppSection section;
  final LoginKind login;

  /// Host-Suffixe, auf denen die automatische Anmeldung laufen darf. Auf
  /// allen anderen Hosts werden niemals Zugangsdaten eingetragen.
  final List<String> loginDomains;
  final UserAgentMode userAgent;

  /// Nach so langer Zeit im Hintergrund neu laden (z. B. Outlook, dessen
  /// Sitzung dann meist abgelaufen ist und das nur noch Fehler zeigt).
  final Duration? reloadAfterIdle;

  /// iOS: Wischen vom Bildschirmrand blättert in der Seite zurück bzw. vor.
  /// Aus bei Apps, in denen man zeichnet (Twonote): Ein Strich, der am Rand
  /// beginnt, würde sonst die Seite verlassen.
  final bool swipeNavigation;

  /// Vorerst stillgelegt: erscheint nirgends.
  final bool dormant;

  /// Standardmäßig ausgeblendet, lässt sich unter "Apps verwalten"
  /// einschalten (z. B. Beamer-Werkzeuge, die auf dem Handy wenig nützen).
  final bool hiddenByDefault;

  bool get hasAutoLogin => login != LoginKind.none;
  bool get teacherOnly => audience == AppAudience.teachers;
}

class AppUrls {
  AppUrls._();

  static const String moodle = 'https://moodle.bbz-rd-eck.de';
  // Greenlight 3: /signin (Greenlight 2 hatte /b/signin)
  static const String bbb = 'https://bbb.bbz-rd-eck.de/signin';
  static const String outlook =
      'https://exchange.bbz-rd-eck.de/owa/#path=/mail';
  static const String nextcloud = 'https://cloud.bbz-rd-eck.de';
  static const String twonote = 'https://twonotes.bbz-rd-eck.com';
  static const String notenapp = 'https://noten.bbz-rd-eck.com';
  static const String taskcards = 'https://bbzrdeck.taskcards.app';
  static const String webuntis =
      'https://bbz-rd-eck.webuntis.com/WebUntis/?school=bbz-rd-eck#/basic/login';
  static const String fobizz = 'https://tools.fobizz.com/';
  static const String wiki = 'https://wiki.bbz-rd-eck.com';
  static const String schulportal = 'https://portal.schule-sh.de/';
  static const String cryptpad = 'https://cryptpad.fr/drive';
  static const String handbook = 'https://viflow.bbz-rd-eck.de/viflow/';
  static const String antraege = 'https://dms.bbz-rd-eck.de/';
  static const String bbzWebsite = 'https://www.bbz-rd-eck.de';
}

class AppCatalog {
  AppCatalog._();

  /// Reihenfolge = Standard-Reihenfolge auf der Apps-Seite.
  static const List<AppDefinition> all = [
    // --- Schul-Apps (Desktop: Leiste) -------------------------------------
    AppDefinition(
      id: 'moodle',
      title: 'Moodle',
      url: AppUrls.moodle,
      icon: Icons.school_outlined,
      iconAsset: 'assets/app_icons/moodle.svg',
      color: Color(0xFFF98012),
      description: 'Lernplattform',
      login: LoginKind.moodle,
      loginDomains: kBbzDomains,
    ),
    AppDefinition(
      id: 'webuntis',
      title: 'WebUntis',
      url: AppUrls.webuntis,
      icon: Icons.calendar_month_outlined,
      iconAsset: 'assets/app_icons/untis.svg',
      color: Color(0xFFE8710A),
      description: 'Stundenplan',
      login: LoginKind.webuntis,
      loginDomains: ['webuntis.com'],
      userAgent: UserAgentMode.desktop,
    ),
    AppDefinition(
      id: 'nextcloud',
      title: 'Nextcloud',
      url: AppUrls.nextcloud,
      icon: Icons.cloud_outlined,
      iconAsset: 'assets/app_icons/nextcloud.svg',
      color: Color(0xFF0082C9),
      description: 'Dateien',
      login: LoginKind.nextcloud,
      loginDomains: kBbzDomains,
    ),
    // Eigenentwicklung des BBZ als Ersatz für OneNote. Speichert zuerst auf
    // dem Gerät; nach der Anmeldung (LDAP, Zugangsdaten wie Moodle) wird
    // synchronisiert. "Mit Nextcloud verbinden" öffnet ein Popup in der
    // App, das die Sitzung teilt.
    AppDefinition(
      id: 'twonote',
      title: 'Twonote',
      url: AppUrls.twonote,
      icon: Icons.edit_note_outlined,
      color: Color(0xFF1F3A5F),
      description: 'Notizbücher',
      login: LoginKind.twonote,
      loginDomains: kBbzDomains,
      swipeNavigation: false,
    ),
    AppDefinition(
      id: 'wiki',
      title: 'Intranet',
      url: AppUrls.wiki,
      icon: Icons.menu_book_outlined,
      iconAsset: 'assets/app_icons/wiki.svg',
      color: Color(0xFF2E7D32),
      description: 'Wiki und Infos',
      login: LoginKind.wiki,
      loginDomains: kBbzDomains,
    ),
    AppDefinition(
      id: 'outlook',
      title: 'Outlook',
      url: AppUrls.outlook,
      icon: Icons.mail_outline,
      iconAsset: 'assets/app_icons/outlook.svg',
      color: Color(0xFF0F6CBD),
      description: 'E-Mail',
      audience: AppAudience.teachers,
      login: LoginKind.outlook,
      loginDomains: kBbzDomains,
      reloadAfterIdle: Duration(minutes: 30),
    ),
    AppDefinition(
      id: 'bbb',
      title: 'BigBlueButton',
      url: AppUrls.bbb,
      icon: Icons.videocam_outlined,
      iconAsset: 'assets/app_icons/bigbluebutton.svg',
      color: Color(0xFF283274),
      description: 'Videokonferenzen',
      audience: AppAudience.teachers,
      login: LoginKind.bbb,
      loginDomains: kBbzDomains,
    ),
    AppDefinition(
      id: 'notenapp',
      title: 'NotenApp',
      url: AppUrls.notenapp,
      icon: Icons.grading_outlined,
      iconAsset: 'assets/app_icons/notenapp.svg',
      color: Color(0xFF7B1FA2),
      description: 'Notenverwaltung',
      audience: AppAudience.teachers,
      login: LoginKind.notenapp,
      loginDomains: kBbzDomains,
    ),
    AppDefinition(
      id: 'taskcards',
      title: 'TaskCards',
      url: AppUrls.taskcards,
      icon: Icons.dashboard_outlined,
      iconAsset: 'assets/app_icons/taskcards.svg',
      color: Color(0xFFE5484D),
      description: 'Digitale Pinnwände',
      audience: AppAudience.teachers,
    ),
    AppDefinition(
      id: 'fobizz',
      title: 'Fobizz Tools',
      url: AppUrls.fobizz,
      icon: Icons.construction_outlined,
      iconAsset: 'assets/app_icons/fobizztools.svg',
      color: Color(0xFFA71930),
      description: 'Werkzeuge für den Unterricht',
      audience: AppAudience.teachers,
    ),
    AppDefinition(
      id: 'schulportal',
      title: 'Schulportal',
      url: AppUrls.schulportal,
      icon: Icons.account_balance_outlined,
      iconAsset: 'assets/app_icons/schulportal.svg',
      color: Color(0xFF00589C),
      description: 'Schulportal SH',
      audience: AppAudience.teachers,
      login: LoginKind.schulportal,
      loginDomains: ['schule-sh.de'],
    ),

    // --- Weitere Apps (Desktop: Apps-Menü, für alle sichtbar) -------------
    AppDefinition(
      id: 'handbuch',
      title: 'Handbuch',
      url: AppUrls.handbook,
      icon: Icons.account_tree_outlined,
      iconAsset: 'assets/app_icons/handbook.svg',
      color: Color(0xFF455A64),
      description: 'Prozesshandbuch',
      section: AppSection.more,
      // Liegt hinter dem ADFS-Anwendungsproxy wie Outlook.
      login: LoginKind.adfs,
      loginDomains: kBbzDomains,
    ),
    AppDefinition(
      id: 'cryptpad',
      title: 'CryptPad',
      url: AppUrls.cryptpad,
      icon: Icons.lock_outline,
      iconAsset: 'assets/app_icons/cryptpad.svg',
      color: Color(0xFF0087FF),
      description: 'Verschlüsselte Dokumente',
      section: AppSection.more,
    ),
    AppDefinition(
      id: 'msoffice',
      title: 'MS Office',
      url: 'https://m365.cloud.microsoft/apps/?auth=2',
      icon: Icons.description_outlined,
      iconAsset: 'assets/app_icons/office.svg',
      color: Color(0xFFD83B01),
      description: 'Microsoft 365',
      section: AppSection.more,
    ),
    AppDefinition(
      id: 'onenote',
      title: 'OneNote',
      url: 'https://www.onenote.com/notebooks?auth=2&nf=1',
      icon: Icons.sticky_note_2_outlined,
      color: Color(0xFF7719AA),
      description: 'Notizbücher',
      section: AppSection.more,
    ),
    AppDefinition(
      id: 'hubbs',
      title: 'Hubbs',
      url: 'https://hubbs.schule/',
      icon: Icons.hub_outlined,
      color: Color(0xFF00897B),
      section: AppSection.more,
    ),
    AppDefinition(
      id: 'bibox',
      title: 'BiBox',
      url: 'https://bibox2.westermann.de/',
      icon: Icons.auto_stories_outlined,
      color: Color(0xFF1565C0),
      description: 'Digitale Schulbücher',
      section: AppSection.more,
    ),
    AppDefinition(
      id: 'raabits',
      title: 'RAABits',
      url: 'https://www.raabits.de/',
      icon: Icons.library_books_outlined,
      color: Color(0xFFC62828),
      description: 'Unterrichtsmaterial',
      section: AppSection.more,
    ),
    AppDefinition(
      id: 'oncoo',
      title: 'Oncoo',
      url: 'https://www.oncoo.de/',
      icon: Icons.forum_outlined,
      color: Color(0xFF6A1B9A),
      description: 'Kooperatives Lernen',
      section: AppSection.more,
    ),
    AppDefinition(
      id: 'miro',
      title: 'Miro',
      url: 'https://miro.com/app/dashboard/',
      icon: Icons.gesture_outlined,
      color: Color(0xFFF9A825),
      description: 'Whiteboard',
      section: AppSection.more,
    ),
    AppDefinition(
      id: 'excalidraw',
      title: 'Excalidraw',
      url: 'https://excalidraw.com/',
      icon: Icons.draw_outlined,
      color: Color(0xFF6965DB),
      description: 'Skizzen',
      section: AppSection.more,
    ),
    AppDefinition(
      id: 'plagscan',
      title: 'PlagScan',
      url: 'https://my.plagaware.com/dashboard',
      icon: Icons.plagiarism_outlined,
      color: Color(0xFF37474F),
      description: 'Plagiatsprüfung',
      section: AppSection.more,
    ),
    AppDefinition(
      id: 'kurzelinks',
      title: 'Kurze Links',
      url: 'https://kurzelinks.de',
      icon: Icons.link,
      color: Color(0xFF5D4037),
      section: AppSection.more,
    ),
    // Beamer-Werkzeuge: auf dem Handy standardmäßig ausgeblendet.
    AppDefinition(
      id: 'digiscreen',
      title: 'Digiscreen',
      url: 'https://ladigitale.dev/digiscreen/',
      icon: Icons.cast_for_education_outlined,
      color: Color(0xFF00838F),
      section: AppSection.more,
      hiddenByDefault: true,
    ),
    AppDefinition(
      id: 'classroomscreen',
      title: 'ClassroomScreen',
      url: 'https://classroomscreen.com/app/screen/',
      icon: Icons.co_present_outlined,
      color: Color(0xFF2E7D32),
      section: AppSection.more,
      hiddenByDefault: true,
    ),

    // --- Stillgelegt -------------------------------------------------------
    // Dokumentenmanagement wird derzeit nicht genutzt.
    AppDefinition(
      id: 'antraege',
      title: 'Anträge',
      url: AppUrls.antraege,
      icon: Icons.description_outlined,
      color: Color(0xFF5A5A5A),
      description: 'Dokumentenmanagement',
      audience: AppAudience.teachers,
      dormant: true,
    ),
  ];

  static final Map<String, AppDefinition> _byId = {
    for (final app in all) app.id: app,
  };

  static AppDefinition? byId(String id) => _byId[id];

  /// Alle Apps, die eine Person mit dieser Rolle sehen darf.
  static List<AppDefinition> forRole(UserRole role) {
    final isTeacher = role != UserRole.student;
    return all
        .where((a) => !a.dormant)
        .where((a) => isTeacher || a.audience == AppAudience.everyone)
        .toList(growable: false);
  }
}
