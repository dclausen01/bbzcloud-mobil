# Changelog

Alle wichtigen Änderungen an diesem Projekt werden in dieser Datei dokumentiert.

Das Format basiert auf [Keep a Changelog](https://keepachangelog.com/de/1.0.0/),
und dieses Projekt folgt [Semantic Versioning](https://semver.org/lang/de/).

## [2.0.0] - 2026-12-09

Großes Update: gleicher Stand wie die Desktop-App BBZ Cloud 2.6.2 und
eine neue, einfachere Bedienung.

### Neu
- Startseite mit vier Bereichen: Chat, Apps, Aufgaben, Mehr (Tablet:
  Leiste links)
- Bis zu vier Apps bleiben im Hintergrund geöffnet, ohne neu zu laden
- App-Katalog wie in der Desktop-App 2.6.2, eigene Apps, Reihenfolge und
  Sichtbarkeit einstellbar
- Twonote, die Notizbuch-App des BBZ als Ersatz für OneNote, bei den
  Schul-Apps für alle, mit automatischer Anmeldung wie bei Moodle; beim
  Zeichnen am Bildschirmrand blättert iOS nicht mehr versehentlich zurück
- Rolle (Schüler:in/Lehrkraft) wird aus der E-Mail-Adresse erkannt
- Zugangsdaten für WebUntis, Schulportal SH und BigBlueButton getrennt
  einstellbar
- Aufgaben mit Erinnerungen, Fälligkeit, Ordnern, Wischen zum Abhaken
  und Löschen (mit „Rückgängig“)
- Seite „Mehr“ mit Design (hell, dunkel, System), Systemfarben ab
  Android 12, Zoom für Chat und Apps, „Chat neu anmelden“
- Ungelesen-Zähler am Chat-Bereich und am App-Symbol
- „Nach oben“ im App-Menü (oder Titel antippen) scrollt auch in inneren
  Listen ganz nach oben, z. B. im WebUntis-Stundenplan
- Handbuch meldet sich automatisch über ADFS an (Schul-E-Mail und
  Schulpasswort)
- Tablet: Bildschirm teilen – Chat und eine App oder zwei Apps
  nebeneinander (im Hochformat übereinander). Start über den Knopf in der
  Kopfleiste einer App, „Bildschirm teilen …“ im App-Menü, „Daneben
  anzeigen“ beim langen Drücken auf eine App oder im Chat über „Teilen“
  in der Leiste; die Grenze lässt sich verschieben, an den Rand gezogen
  endet die Teilung

### Verbessert
- Automatische Anmeldung in den Apps zuverlässiger und abgesichert:
  Zugangsdaten nur auf den freigegebenen Seiten, Abbruch nach
  Fehlversuchen. Der Hinweis dazu ist eine schmale Zeile und lässt sich
  ausblenden
- Downloads aus Chat und Apps mit richtigem Dateinamen, Fortschritt und
  Öffnen-Knopf
- Zurück-Taste und -Geste einheitlich (App → Chat → App verlassen)
- Statusleiste passt sich dem Design an

### Behoben
- Aufgaben gingen beim Umsortieren mit aktivem Filter verloren
- Heute fällige Aufgaben wurden als überfällig angezeigt
- „Alle Daten löschen“ blieb am Ladekreis hängen
- Das Chat-Token erscheint nicht mehr im Protokoll
- BigBlueButton meldet sich nur noch mit dem eigenen BBB-Passwort an
  (wie in der Desktop-App), nicht mehr mit dem Schulpasswort
- WebUntis: Lehrkräfte haben ein eigenes Passwortfeld ohne Rückgriff auf
  das Schulpasswort; beim Einrichten lassen sich WebUntis- und
  BBB-Passwort gleich mit eintragen
- iOS: Seiten wie TaskCards und Nextcloud waren breiter als der
  Bildschirm; der Zoom vergrößert dort jetzt nur noch die Schrift
- WebUntis: Der Stundenplan sprang beim Hochscrollen zurück, und rechts
  war die Seite abgeschnitten. Auf dem Handy zeigt die App WebUntis jetzt
  in 600 Pixeln Breite: Desktop-Ansicht mit Seitenleiste, gut lesbar, ohne
  CSS-Zoom
- iOS: App-Symbol ohne Transparenz (sonst lehnt Apple den Upload ab)
- Das Kreuz in Fenstern (z. B. Webmail aus dem Schulportal, Links aus dem
  Chat) schloss nicht

### Technisch
- Nur noch verschlüsselte Verbindungen (HTTPS); eigene Apps mit http://
  werden auf https:// umgestellt
- iOS: App-Name „BBZ Cloud“, keine Ausnahme mehr für unverschlüsselte
  Verbindungen
- iOS-Build in GitHub Actions, Upload zu TestFlight
- iOS: mindestens iOS 15 (bisher 13), wie Apple es ab April 2027 verlangt
- iOS: Start über Szenen (UIScene), gebaut mit Xcode 27 – ohne startet
  eine damit gebaute App unter iOS 27 nicht
- iOS: Hinweistext für den Standort, den Apple verlangt: Die Dateiauswahl
  enthält eine Kamera-Komponente, die Fotos mit Ort versehen kann. Die
  App fragt selbst nie nach dem Standort, nur Webseiten in den Apps können
  das tun
- Flutter 3.47 (bisher 3.35); Android mit Gradle 8.14, Android Gradle
  Plugin 8.13, Kotlin 2.3 und Java 17
- Firebase entfernt; die App braucht keine Google-Dienste mehr

### Entfernt
- Benachrichtigungen zu Chat-Nachrichten. Dafür gibt es die
  schul.cloud-App; „Mehr → Benachrichtigungen“ führt in den Store

## [1.3.1] - 2026-07-05

### Behoben
- Weißer Bildschirm im Chatbereich nach App-Updates: Der WebView wird nach
  einem Renderer-Kill durch Android (Speicherdruck) automatisch neu erstellt,
  statt dauerhaft weiß zu bleiben. Betrifft Chat- und Embedded-WebView.

### Technisch
- GitHub-Actions-Workflow auf Node-24-kompatible Action-Versionen angehoben
  (checkout v5, setup-java v5, upload/download-artifact v6, gh-release v3).

## [1.0.1] - 2025-10-29

### Geändert
- Test des automatischen GitHub Actions Deployment-Workflows
- Verifizierung des CI/CD-Systems für zukünftige Releases

### Technisch
- Automatisches Build und Deploy zu Google Play Store Internal Testing
- GitHub Actions Workflow vollständig getestet

## [1.0.0] - 2025-10-28

### Hinzugefügt
- Erste öffentliche Release-Version
- WebView-basierte Navigation für BBZCloud-Dienste
- Integrierte Apps: Moodle, Outlook, OneDrive, SharePoint, Teams, OneNote
- Todo-Liste mit lokaler Speicherung
- Benutzerverwaltung mit sicherer Credential-Speicherung
- Custom App-Integration für zusätzliche Dienste
- Download-Funktionalität für Dateien
- Multi-Tab-WebView-Navigation
- Floating Action Button für App-Wechsel
- Dark/Light Mode Support
- Deutsche Lokalisierung

### Geändert
- Version auf 1.0.0 erhöht für ersten Play Store Release

### Behoben
- Verschiedene Stabilitätsverbesserungen
- UI/UX-Optimierungen

## [Unreleased]

### Geplant
- iOS App Store Release
- Weitere BBZCloud-Integrationen
- Offline-Funktionalität
- Push-Benachrichtigungen

---

## Versionsformat

Version: MAJOR.MINOR.PATCH+BUILD

- **MAJOR**: Große, inkompatible Änderungen
- **MINOR**: Neue Features, abwärtskompatibel
- **PATCH**: Bugfixes, abwärtskompatibel
- **BUILD**: Build-Nummer (wird automatisch bei jedem Release erhöht)

## Kategorien

- **Hinzugefügt** für neue Features
- **Geändert** für Änderungen an bestehenden Features
- **Veraltet** für bald zu entfernende Features
- **Entfernt** für entfernte Features
- **Behoben** für Bugfixes
- **Sicherheit** für Sicherheits-relevante Änderungen
