# iOS: Einrichtung und Veröffentlichung

Diese Anleitung beschreibt, wie die BBZ Cloud App in den Apple App Store kommt.
Stand: Version 2.0.0.

## Was im Projekt schon eingerichtet ist

| Bereich | Stand |
| --- | --- |
| Bundle-ID | `com.bbzcloud.bbzcloudMobil` |
| Name auf dem Homescreen | „BBZ Cloud“ (`CFBundleDisplayName`) |
| Mindestversion | iOS 13.0 (Xcode-Projekt und `Podfile`) |
| Geräte | iPhone und iPad, Hoch- und Querformat |
| Version und Build | kommen aus `pubspec.yaml` (`2.0.0+50` → Version 2.0.0, Build 50) |
| Push | `ios/Runner/Runner.entitlements` mit `aps-environment`, Background Mode „Remote notifications“ |
| Erinnerungen | lokale Benachrichtigungen für Aufgaben, kein Server nötig |
| Netzwerk | nur https, keine Ausnahme für App Transport Security |
| Berechtigungstexte | Kamera, Mikrofon, Fotos, lokales Netzwerk – in „du“-Form |

`aps-environment` steht im Projekt auf `development`. Beim Export für den App
Store setzt Xcode den Wert über das Distributionsprofil automatisch auf
`production`. Daran muss man nichts ändern.

## Was einmalig noch fehlt

### 1. Apple-Developer-Konto

- Für eine Schule ist ein **Organisationskonto** sinnvoll. Dann erscheint die
  Schule als Anbieter im App Store, nicht eine Privatperson.
- Dafür braucht die Schule eine **D-U-N-S-Nummer**. Apple prüft sie bei der
  Anmeldung, das kann einige Tage dauern.
- Die Gebühr beträgt 99 USD im Jahr. Bildungseinrichtungen und Behörden können
  eine **Gebührenbefreiung** beantragen (Apple „Fee Waiver“).
- Wer die App hochlädt, braucht im Team mindestens die Rolle „App Manager“.

### 2. App-ID mit Push

1. <https://developer.apple.com/account> → Certificates, Identifiers & Profiles
   → Identifiers → „+“ → App IDs.
2. Bundle-ID `com.bbzcloud.bbzcloudMobil` eintragen.
3. Bei den Capabilities **Push Notifications** anhaken und speichern.

Wenn in Xcode „Automatically manage signing“ an ist, legt Xcode die App-ID beim
ersten Build selbst an. Push muss man trotzdem prüfen.

### 3. Firebase für iOS

Ohne diese Schritte läuft die App auf iOS, bekommt aber keine Chat-Pushes.
Erinnerungen für Aufgaben funktionieren auch ohne Firebase.

1. In der Firebase-Konsole eine iOS-App mit der Bundle-ID oben anlegen
   (siehe [FIREBASE_SETUP.md](FIREBASE_SETUP.md), Abschnitt 3).
2. `GoogleService-Info.plist` herunterladen und in Xcode zum Target **Runner**
   hinzufügen („Copy items if needed“ anhaken). Die Datei liegt dann unter
   `ios/Runner/GoogleService-Info.plist`.
3. Im Apple-Konto einen **APNs-Schlüssel** (`.p8`) erzeugen und in Firebase
   unter Projekteinstellungen → Cloud Messaging hochladen
   (siehe [FIREBASE_SETUP.md](FIREBASE_SETUP.md), Abschnitt 4).

Die `GoogleService-Info.plist` enthält keine Geheimnisse im engeren Sinn und
darf wie `android/app/google-services.json` ins Repository.

### 4. App Store Connect

1. <https://appstoreconnect.apple.com> → Apps → „+“ → Neue App.
   - Plattform: iOS
   - Name: BBZ Cloud
   - Primäre Sprache: Deutsch
   - Bundle-ID: `com.bbzcloud.bbzcloudMobil`
   - SKU: frei wählbar, z. B. `bbzcloud-mobil`
2. Kategorie: Bildung. Altersfreigabe über den Fragebogen ermitteln.
3. **Datenschutzrichtlinie**: öffentlich erreichbare URL eintragen
   (Inhalt: `docs/privacy_policy.html`).
4. **App-Datenschutz** („Privacy Nutrition Label“): Die App selbst sammelt keine
   Analyse- oder Werbedaten. Angeben muss man aber, was für den Betrieb nötig
   ist: Anmeldedaten (nur auf dem Gerät gespeichert), Gerätekennung für Push
   (an den Chat-Server) und Inhalte, die man im Chat verschickt.
5. **Exportbestimmungen**: Bei jedem Upload fragt Apple nach Verschlüsselung.
   Die App nutzt https und die Verschlüsselung des Chats in der Webansicht.
   Klärt einmal, welche Antwort für euch gilt. Danach kann man
   `ITSAppUsesNonExemptEncryption` in die `Info.plist` schreiben, dann entfällt
   die Frage.

### 5. Signing in Xcode

```bash
open ios/Runner.xcworkspace
```

Target **Runner** → Signing & Capabilities:

- „Automatically manage signing“ anhaken.
- Team auswählen.
- Prüfen, dass **Push Notifications** und **Background Modes → Remote
  notifications** in der Liste stehen. Beides ist im Projekt schon eingetragen.

Xcode schreibt dabei die Team-ID (`DEVELOPMENT_TEAM`) in
`ios/Runner.xcodeproj/project.pbxproj`. Diese Änderung gehört ins Repository.

## Build und Upload

Auf einem Mac mit aktuellem Xcode und CocoaPods:

```bash
flutter pub get
cd ios && pod install && cd ..
flutter build ipa --release
```

Das Ergebnis liegt in `build/ios/ipa/`. Hochladen geht auf zwei Wegen:

- mit der App **Transporter** (aus dem Mac App Store): `.ipa` hineinziehen;
- oder in Xcode: `build/ios/archive/Runner.xcarchive` öffnen → Organizer →
  „Distribute App“ → App Store Connect.

Die Build-Nummer (`+50`) muss bei jedem Upload höher sein als die letzte.
Android und iOS zählen getrennt, man kann aber dieselbe Nummer verwenden.

## TestFlight

Nach dem Upload verarbeitet Apple den Build (meist 10–30 Minuten). Danach:

- **Interne Tester** (bis zu 100 Personen aus dem Team in App Store Connect)
  können sofort testen.
- **Externe Tester** (bis zu 10.000, per E-Mail oder öffentlichem Link) brauchen
  eine kurze Beta-Prüfung durch Apple, meist unter einem Tag.

Getestet wird mit der App „TestFlight“ auf dem iPhone oder iPad.

## App-Prüfung

Apple prüft jede Version, meist innerhalb von ein bis zwei Tagen. Für diese App
sind drei Punkte wichtig:

1. **Testzugang**: Ohne Anmeldung sieht man in der App fast nichts. Legt ein
   Testkonto an (E-Mail und Passwort) und tragt es unter „App-Prüfung →
   Anmeldeinformationen“ ein. Das Konto sollte Chat und einige Apps öffnen
   können.
2. **Mindestfunktion (Richtlinie 4.2)**: Apple lehnt Apps ab, die nur eine
   Webseite anzeigen. Beschreibt in den Notizen für die Prüfung, was die App
   selbst kann: Chat mit Push-Benachrichtigungen, Aufgaben mit Ordnern und
   Erinnerungen, automatische Anmeldung in allen Schul-Apps, Downloads,
   mehrere Apps gleichzeitig offen.
3. **Zielgruppe**: Die App ist nur für Personen der Schule nutzbar. Wenn sie
   nicht in der Suche auftauchen soll, kann man bei Apple die
   **nicht gelistete Verteilung** („Unlisted App Distribution“) beantragen.
   Dann findet man die App nur über einen direkten Link.

## Automatischer Build (später, optional)

Bisher baut GitHub Actions nur Android. Für iOS gibt es zwei Wege:

- **GitHub Actions mit macOS-Runner** und fastlane: braucht einen App Store
  Connect API-Schlüssel und die Signing-Zertifikate als Secrets.
  macOS-Minuten zählen bei GitHub zehnfach.
- **Codemagic** oder ein ähnlicher Dienst: übernimmt Signing und Upload zu
  TestFlight mit wenig Einrichtung.

Für die ersten Versionen reicht der Build auf einem Mac.

## Fehlersuche

| Problem | Lösung |
| --- | --- |
| „No signing certificate“ | In Xcode → Settings → Accounts das Konto anmelden, Team im Target wählen |
| Push kommt nicht an | APNs-Schlüssel in Firebase fehlt oder `GoogleService-Info.plist` gehört nicht zum Target Runner |
| Push nur bei offener App | Background Mode „Remote notifications“ prüfen |
| `pod install` schlägt fehl | `cd ios && pod repo update && pod install`, sonst `flutter clean` und neu bauen |
| Upload abgelehnt: Build-Nummer existiert | `+N` in `pubspec.yaml` erhöhen |
| E-Mail „ITMS-91053 Missing API declaration“ | `PrivacyInfo.xcprivacy` zum Target Runner hinzufügen und die genannten Gründe eintragen |

## Weitere Infos

- [Flutter: iOS-App veröffentlichen](https://docs.flutter.dev/deployment/ios)
- [App Store Review Guidelines](https://developer.apple.com/app-store/review/guidelines/)
- [App Store Connect Hilfe](https://developer.apple.com/help/app-store-connect/)
