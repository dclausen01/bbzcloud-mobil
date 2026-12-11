import Flutter
import UIKit
import UserNotifications

// Die App läuft im Scene-Lebenszyklus (UIApplicationSceneManifest in der
// Info.plist), wie Apple es ab dem iOS-27-SDK verlangt. Fenster und
// FlutterViewController legt dann die Szene an, nicht mehr der AppDelegate.
// Die Plugins werden deshalb erst angemeldet, wenn die Flutter-Engine dazu
// steht.
@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Erinnerungen für Aufgaben auch bei geöffneter App zeigen und Tipps
    // an Flutter weiterreichen. Das muss vor dem Ende des App-Starts gesetzt
    // sein, sonst geht ein Tipp, der die App startet, verloren.
    UNUserNotificationCenter.current().delegate = self as? UNUserNotificationCenterDelegate
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
  }
}
