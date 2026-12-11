# BBZ Cloud Mobile

Die App des BBZ Rendsburg-Eckernförde für Android und iOS: Schul-Chat,
Lernplattformen und Werkzeuge der Schule an einem Ort, mit einmaliger
Anmeldung. Gegenstück zur Desktop-App BBZ Cloud (Stand 2.6.2).

## 📱 Funktionen (2.0)

- **Chat als Startseite** – der BBZ-Chat (schul.cloud) mit Ungelesen-
  Zähler. Benachrichtigungen zu neuen Nachrichten kommen über die
  schul.cloud-App; die Seite „Mehr“ verlinkt sie im passenden Store.
- **Vier Bereiche** – Chat, Apps, Aufgaben, Mehr. Auf Telefonen als Leiste
  unten, auf Tablets als Leiste links.
- **Apps bleiben offen** – bis zu vier Apps laufen im Hintergrund weiter
  (Moodle, WebUntis, …), ohne neu zu laden. Zurück-Taste und -Geste
  funktionieren überall gleich.
- **Automatische Anmeldung** – E-Mail und Passwort werden einmal
  eingegeben und verschlüsselt gespeichert. Abweichende Zugangsdaten für
  WebUntis, Schulportal SH und BigBlueButton sind möglich. Die Rolle
  (Schüler:in oder Lehrkraft) ergibt sich aus der E-Mail-Adresse.
- **App-Katalog wie am Desktop** – Schul-Apps, weitere Werkzeuge und
  eigene Apps; Reihenfolge und Sichtbarkeit lassen sich anpassen.
- **Aufgaben** – Ordner, Prioritäten, Fälligkeit, Erinnerungen als
  Benachrichtigung, Wischen zum Abhaken und Löschen (mit „Rückgängig“).
- **Downloads** – Dateien aus Chat und Apps landen unter Android im
  Ordner „Download“, unter iOS im Speicher der App; sie lassen sich direkt
  öffnen.
- **Design** – Material 3, hell und dunkel, auf Android 12+ wahlweise mit
  Systemfarben; Zoom für Chat und Apps.

## 🔐 Sicherheit und Datenschutz

- Zugangsdaten liegen nur auf dem Gerät (Android Keystore bzw. iOS
  Keychain über `flutter_secure_storage`).
- Anmeldeskripte tragen Zugangsdaten nur auf den freigegebenen Seiten
  der jeweiligen App ein und brechen nach Fehlversuchen ab.
- Nur verschlüsselte Verbindungen (HTTPS), kein gemischter Inhalt.
- Die Brücke zwischen Chat und App nimmt Befehle nur von der Chat-Seite
  an; Dateien gibt sie nur heraus, wenn sie vorher ausgewählt wurden.
- Das Protokoll (Mehr → Protokoll) enthält keine Tokens oder Passwörter.

## 🏗️ Aufbau

```
lib/
├── core/            # Konfiguration, App-Katalog, Theme, Hilfsfunktionen
├── data/            # Modelle und Speicher (SQLite, Secure Storage)
├── presentation/
│   ├── providers/   # Riverpod-Zustand (Startseite, Apps, Aufgaben, …)
│   ├── screens/     # HomeShell, Apps, Aufgaben, Mehr, Einrichtung, …
│   └── widgets/     # Chat- und App-WebView, Editor, Banner, …
├── services/        # Chat-Brücke, Downloads, Erinnerungen, Anmeldung
└── main.dart
```

- **Framework**: Flutter 3.47.9 / Dart 3.13
- **Zustand**: Riverpod 2
- **WebView**: flutter_inappwebview 6
- **Benachrichtigungen**: nur lokal (Erinnerungen), kein Firebase
- **Speicher**: sqflite, flutter_secure_storage, shared_preferences

## 🚀 Entwicklung

```bash
flutter pub get
dart run flutter_launcher_icons   # nur nach Änderung von assets/icon.png
flutter analyze
flutter test
flutter run
```

Die App braucht kein Firebase und keine zusätzlichen Konfigurationsdateien.

### Builds

```bash
flutter build apk --release --no-tree-shake-icons
flutter build appbundle --release --no-tree-shake-icons
flutter build ipa --release --no-tree-shake-icons   # nur macOS mit Xcode
```

## 🏪 Veröffentlichung

- **Android**: Push auf `main` baut, testet und lädt das App-Bundle in den
  Play-Store-Track „Alpha“ (geschlossener Test). Tester:innen bekommen das
  Update über den Play Store, bei eingeschalteter automatischer
  Aktualisierung von selbst. Siehe
  [docs/RELEASE_PROCESS.md](docs/RELEASE_PROCESS.md).
- **iOS**: Push auf `main` baut die App auf einem macOS-Runner, signiert sie
  und lädt sie zu TestFlight hoch, sobald die Secrets eingetragen sind.
  Pull Requests prüfen nur, dass iOS baut. Siehe
  [docs/IOS_SETUP.md](docs/IOS_SETUP.md).

Ablauf für ein Update: Version in `pubspec.yaml` erhöhen (die Build-Nummer
hinter dem `+` muss steigen), `CHANGELOG.md` ergänzen, nach `main`
mergen.

Weitere Dokumente: [Keystore](docs/KEYSTORE_SETUP.md),
[Play Store](docs/PLAY_STORE_SETUP.md), [GitHub Secrets](docs/GITHUB_SECRETS.md),
[Store-Grafiken](docs/STORE_ASSETS.md),
[Chat-Integration](docs/STASHCAT_CHAT_INTEGRATION.md),
[Datenschutz](docs/PRIVACY_POLICY.md).

## 🤝 Contributing

Contributions sind willkommen! Bitte erstelle einen Pull Request oder öffne ein Issue.

### Development Setup

1. Fork das Repository
2. Erstelle einen Feature Branch (`git checkout -b feature/AmazingFeature`)
3. Commit deine Änderungen (`git commit -m 'Add some AmazingFeature'`)
4. Push zum Branch (`git push origin feature/AmazingFeature`)
5. Öffne einen Pull Request

## 📄 License

Dieses Projekt ist unter der MIT License lizenziert - siehe [LICENSE](LICENSE) Datei für Details.

## 👥 Team

- **Development**: BBZ Cloud Team
- **Design**: Material Design 3
- **Institution**: BBZ Rendsburg-Eckernförde

## 📞 Support

Bei Fragen oder Problemen:
- Issue erstellen auf GitHub
- Email: support@bbz-rd-eck.de
- Website: https://www.bbz-rd-eck.de

---

Made with ❤️ by BBZ Rendsburg-Eckernförde
