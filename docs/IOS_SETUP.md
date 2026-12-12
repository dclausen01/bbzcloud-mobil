# iOS: Einrichtung und Veröffentlichung

Diese Anleitung beschreibt, wie die BBZ Cloud App in den Apple App Store kommt.
Wie bei Android übernimmt GitHub Actions den Build und den Upload.
Stand: Version 2.0.0.

## Was im Projekt schon eingerichtet ist

| Bereich | Stand |
| --- | --- |
| Bundle-ID | `com.bbzcloud.bbzcloudMobil` |
| Name auf dem Homescreen | „BBZ Cloud“ (`CFBundleDisplayName`) |
| Mindestversion | iOS 15.0 (Xcode-Projekt, `Podfile`, `AppFrameworkInfo.plist`; Vorgabe von Apple ab April 2027) |
| Geräte | iPhone und iPad, Hoch- und Querformat |
| Version und Build | kommen aus `pubspec.yaml` (`2.0.0+50` → Version 2.0.0, Build 50) |
| Benachrichtigungen | nur lokale Erinnerungen für Aufgaben, kein Push, kein Firebase |
| Netzwerk | nur https, keine Ausnahme für App Transport Security |
| Verschlüsselung | `ITSAppUsesNonExemptEncryption = false`: die App nutzt nur die Verschlüsselung des Systems (https, Schlüsselbund) |
| Berechtigungstexte | Kamera, Mikrofon, Fotos, lokales Netzwerk – in „du“-Form |
| CI | `.github/workflows/build-ios.yml` und `ios/fastlane/Fastfile` |

Benachrichtigungen zu Chat-Nachrichten kommen über die schul.cloud-App. Die
Seite „Mehr“ verlinkt sie.

## Automatischer Build in GitHub Actions

Der Workflow **Build iOS** läuft auf dem Mac von GitHub mit Xcode 27
(`xcode-27`, Apple Silicon) und Flutter 3.47. Apple nimmt ab April 2027 nur
noch Builds mit Xcode 27 an. `macos-26-intel` (Xcode 26) bleibt in „Run
workflow“ als Rückfall wählbar.

**UIScene-Lebenszyklus.** Mit dem iOS-27-SDK gebaut startet eine App unter
iOS 27 nur, wenn sie Szenen nutzt; sonst stürzt sie beim Start ab (so
geschehen bei den Builds 59–61). Seit Build 63 hat die App ihn:

- `ios/Runner/Info.plist`: `UIApplicationSceneManifest` mit
  `FlutterSceneDelegate` und dem Storyboard `Main`
- `ios/Runner/AppDelegate.swift`: Plugins werden in
  `didInitializeImplicitFlutterEngine` angemeldet, nicht mehr in
  `didFinishLaunching` (das Fenster legt jetzt die Szene an)

Fehlt das Manifest wieder, bricht der Schritt „Xcode-Version prüfen“ ab,
statt eine App hochzuladen, die nicht startet.

| Anlass | Was passiert |
| --- | --- |
| Pull Request nach `main` | Build ohne Signatur – prüft nur, dass iOS baut |
| Push auf `main` | Build, Signatur, Upload zu **TestFlight** |
| Von Hand („Run workflow“) | wie Push auf `main` |

Ohne Secrets bleibt es beim Build ohne Signatur. Der Lauf ist trotzdem grün
und zeigt einen Hinweis. Hat TestFlight die Build-Nummer schon, wird nichts
hochgeladen. Für einen neuen Upload also `+N` in `pubspec.yaml` erhöhen, wie bei
Android.

### Einmalig: Secrets anlegen

GitHub → Repository → Settings → Secrets and variables → Actions → „New
repository secret“:

| Secret | Inhalt | Woher |
| --- | --- | --- |
| `APPLE_TEAM_ID` | Team-ID, 10 Zeichen | developer.apple.com → Account → Membership details |
| `ASC_KEY_ID` | Key-ID des API-Schlüssels | siehe Schritt 1 |
| `ASC_ISSUER_ID` | Issuer-ID (UUID) | siehe Schritt 1 |
| `ASC_KEY_P8_BASE64` | `.p8`-Datei, base64-kodiert | siehe Schritt 1 |
| `IOS_DIST_CERT_P12_BASE64` | Distributionszertifikat als `.p12`, base64-kodiert | siehe Schritt 2 |
| `IOS_DIST_CERT_PASSWORD` | Passwort der `.p12`-Datei | siehe Schritt 2 |

**Schritt 1 – API-Schlüssel für App Store Connect** (braucht die Rolle Admin
oder Kontoinhaber):

1. <https://appstoreconnect.apple.com> → Benutzer und Zugriff → Integrationen →
   App Store Connect API → Teamschlüssel → „+“.
2. Name z. B. „GitHub Actions BBZ Cloud“, Zugriff **App Manager**. Falls später
   das Anlegen des Profils scheitert, Zugriff **Admin** wählen.
3. Key-ID und Issuer-ID (steht über der Tabelle) notieren, `.p8`-Datei
   herunterladen. Das geht nur einmal.
4. Auf dem Mac kodieren und in die Zwischenablage kopieren:

   ```bash
   base64 -i AuthKey_XXXXXXXXXX.p8 | pbcopy
   ```

**Schritt 2 – Distributionszertifikat als `.p12`:**

Das Zertifikat besteht aus dem Zertifikat bei Apple und einem privaten
Schlüssel auf dem Mac, der es erstellt hat.

- **Gibt es schon eins** (z. B. bei deiner Kollegin): Auf ihrem Mac in der
  Schlüsselbundverwaltung unter „Meine Zertifikate“ „Apple Distribution: …“
  (bei älteren „iPhone Distribution: …“) samt Schlüssel als `.p12`
  exportieren und dabei ein Passwort vergeben.
- **Oder ein neues anlegen** (Rolle Admin): Xcode → Settings → Accounts →
  Team wählen → „Manage Certificates…“ → „+“ → **Apple Distribution**.
  Danach wie oben aus der Schlüsselbundverwaltung exportieren.

```bash
base64 -i Zertifikat.p12 | pbcopy
```

Heißt das Zertifikat noch „iPhone Distribution“, zusätzlich unter Settings →
Secrets and variables → Actions → **Variables** die Variable
`IOS_CODE_SIGN_IDENTITY` mit dem Wert `iPhone Distribution` anlegen.

Das Bereitstellungsprofil („Provisioning Profile“) braucht kein Secret. fastlane
holt es mit dem API-Schlüssel oder legt es an.

### Einmalig: App in App Store Connect anlegen

Ohne diesen Eintrag lehnt TestFlight den Upload ab.

1. App Store Connect → Apps → „+“ → Neue App.
   - Plattform: iOS
   - Name: BBZ Cloud (muss im ganzen App Store eindeutig sein; sonst z. B.
     „BBZ Cloud RD-ECK“)
   - Primäre Sprache: Deutsch
   - Bundle-ID: `com.bbzcloud.bbzcloudMobil`. Steht sie nicht in der Liste,
     zuerst unter developer.apple.com → Identifiers registrieren
     (Capabilities: keine nötig).
   - SKU: frei wählbar, z. B. `bbzcloud-mobil`
2. Kategorie: Bildung. Altersfreigabe über den Fragebogen ermitteln.
3. **Datenschutzrichtlinie**: öffentlich erreichbare URL eintragen
   (Inhalt: `docs/privacy_policy.html`).
4. **App-Datenschutz** („Privacy Nutrition Label“): Die App sammelt keine
   Analyse- oder Werbedaten und gibt nichts an Dritte weiter. Anmeldedaten
   bleiben auf dem Gerät. Was man im Chat und in den Apps eingibt, geht nur an
   die jeweiligen Dienste der Schule.

## TestFlight

Nach dem Upload verarbeitet Apple den Build, meist in 10–30 Minuten. Danach:

- **Interne Tester** (bis zu 100 Personen, die in App Store Connect als
  Nutzer eingetragen sind): TestFlight → „Interne Tests“ → Gruppe anlegen,
  Personen und Build hinzufügen. Keine Prüfung, sofort testbar.
- **Externe Tester** (bis zu 10.000, per E-Mail oder **öffentlichem Link**):
  TestFlight → „Externe Tests“ → Gruppe anlegen, Build hinzufügen,
  Testinformationen ausfüllen (Beschreibung, Feedback-E-Mail, Testzugang,
  siehe „Hinweise für die App-Prüfung“) und zur Prüfung einreichen. Solange
  der Build „Bereit zur Übermittlung“ zeigt, ist er noch nicht eingereicht
  und für externe Tester nicht sichtbar. Die Beta-Prüfung dauert meist unter
  einem Tag.
- Ein TestFlight-Build läuft nach 90 Tagen ab.

Getestet wird mit der App „TestFlight“ auf dem iPhone oder iPad. Die
Einladungs-E-Mail auf dem Gerät öffnen und „In TestFlight anzeigen“ tippen;
erst dann erscheint die App dort.

## Veröffentlichen: nur per Link („nicht gelistet“)

Damit nur Schüler:innen und Lehrkräfte die App finden, ohne dass sie in der
Suche auftaucht:

1. Die App ganz normal zur Prüfung einreichen. Bei „Verfügbarkeit“ zunächst
   nichts Besonderes einstellen.
2. Nach der Freigabe die **nicht gelistete Verteilung** beantragen:
   <https://developer.apple.com/support/unlisted-app-distribution/>
3. Nach der Zusage ist die App nur über ihren App-Store-Link zu finden. Den
   Link kann man per Mail, Moodle oder QR-Code weitergeben; Updates kommen wie
   gewohnt über den App Store.

Bis dahin kann der öffentliche TestFlight-Link die Lücke füllen.

### Hinweise für die App-Prüfung

Apple prüft jede Version, meist innerhalb von ein bis zwei Tagen.

1. **Testzugang**: Ohne Anmeldung sieht man in der App fast nichts. Legt ein
   Testkonto an (E-Mail und Passwort) und tragt es unter „App-Prüfung →
   Anmeldeinformationen“ ein. Das Konto sollte den Chat und einige Apps
   öffnen können.
2. **Mindestfunktion (Richtlinie 4.2)**: Apple lehnt Apps ab, die nur eine
   Webseite anzeigen. Beschreibt in den Notizen für die Prüfung, was die App
   selbst kann: automatische Anmeldung in allen Schul-Apps, mehrere Apps
   gleichzeitig offen, Aufgaben mit Ordnern und Erinnerungen, Downloads mit
   Öffnen-Funktion, Chat mit Dateiversand.
3. **Screenshots**: mindestens für 6,9" iPhone (1320 × 2868) und, weil die
   App auf dem iPad läuft, für 13" iPad (2064 × 2752). Am einfachsten im
   Simulator mit ⌘S.

## Lokal bauen (optional)

Auf einem Mac mit Xcode 26 oder neuer:

```bash
flutter pub get
flutter build ios --release --no-codesign --no-tree-shake-icons   # Prüfen, dass alles baut
open ios/Runner.xcworkspace                 # Zum Testen auf dem eigenen Gerät
```

In Xcode für eigene Tests: Target **Runner** → Signing & Capabilities → Team
wählen. Diese Änderung **nicht** committen. Die CI setzt das Signing selbst.

## Fehlersuche

| Problem | Lösung |
| --- | --- |
| „TestFlight übersprungen“ im Lauf | Secrets fehlen, siehe Tabelle oben |
| Lauf bricht nach 15 Minuten ohne Schritte ab („not acquired by Runner“) | GitHub hat keinen freien Mac dieses Typs. Später erneut starten oder in „Run workflow“ einen anderen Runner wählen |
| App stürzt sofort beim Start ab, nur unter iOS 27 | Mit Xcode 27 gebaut, aber ohne UIScene-Lebenszyklus. Manifest und AppDelegate prüfen (siehe oben) oder übergangsweise mit `macos-26-intel` bauen |
| „Could not find app“ | App in App Store Connect anlegen (Bundle-ID prüfen) |
| „No signing certificate … found“ | `.p12` enthält keinen privaten Schlüssel, oder `IOS_CODE_SIGN_IDENTITY` passt nicht zum Zertifikat |
| Profil kann nicht angelegt werden | API-Schlüssel mit Zugriff Admin erstellen |
| „Invalid large app icon … alpha channel“ (90717) | Icons mit `dart run flutter_launcher_icons` neu erzeugen (`remove_alpha_ios: true` steht in `pubspec.yaml`). Die Änderung des Tools an `ios/Runner.xcodeproj/project.pbxproj` nicht committen |
| „Upload übersprungen – Build schon bei TestFlight“ | `+N` in `pubspec.yaml` erhöhen |
| Apple meldet, das SDK sei zu alt (ITMS-90725) | Mit Xcode 26 gebaut (`macos-26-intel`). Mit `xcode-27` bauen |
| „Deployment target too low“ (ITMS-90068) | Mindestversion in `ios/Podfile`, `ios/Runner.xcodeproj/project.pbxproj` (`IPHONEOS_DEPLOYMENT_TARGET`) und `ios/Flutter/AppFrameworkInfo.plist` anheben |
| E-Mail „ITMS-91053 Missing API declaration“ | `PrivacyInfo.xcprivacy` zum Target Runner hinzufügen und die genannten Gründe eintragen |

## Weitere Infos

- [Flutter: iOS-App veröffentlichen](https://docs.flutter.dev/deployment/ios)
- [fastlane: iOS-Builds in CI](https://docs.fastlane.tools/best-practices/continuous-integration/github/)
- [App Store Review Guidelines](https://developer.apple.com/app-store/review/guidelines/)
- [Nicht gelistete Verteilung](https://developer.apple.com/support/unlisted-app-distribution/)
