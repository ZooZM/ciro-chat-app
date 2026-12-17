import Flutter
import UIKit
import GoogleMaps
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GMSServices.provideAPIKey("AIzaSyBBw0N96bf9SGTOf8mCwfHyzPtc7WKYR-A")
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  /// UIScene lifecycle (required on iOS 27+): the Flutter engine is created by
  /// the scene (FlutterSceneDelegate in Info.plist), so plugins are registered
  /// here instead of in didFinishLaunching.
  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    let registry = engineBridge.pluginRegistry
    GeneratedPluginRegistrant.register(with: registry)
    // 026 kids allowance: the iPhone ⇄ Watch handoff and the actionable
    // notification buttons.
    registerOptionalBridge(named: "WatchSessionBridge", in: registry)
    registerOptionalBridge(named: "NotificationActionBridge", in: registry)
  }

  /// Registers an in-app plugin by class name, i.e. the same as
  /// `XxxBridge.register(with: registry.registrar(forPlugin: "XxxBridge")!)`,
  /// without a compile-time reference. If the bridge file is not in the Runner
  /// target the app still builds and the Dart side sees a missing plugin
  /// (treated as "no watch" / "no action buttons").
  private func registerOptionalBridge(named name: String, in registry: FlutterPluginRegistry) {
    guard let plugin = NSClassFromString(name) as? FlutterPlugin.Type,
          let registrar = registry.registrar(forPlugin: name) else { return }
    plugin.register(with: registrar)
  }

  /// A tap on a notification or one of its action buttons. It is forwarded to
  /// `NotificationActionBridge` as a local event (no direct dependency), then
  /// handled by `super` so firebase_messaging and flutter_local_notifications
  /// still see it.
  override func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    NotificationCenter.default.post(
      name: Notification.Name("ciro.notificationActionResponse"),
      object: nil,
      userInfo: [
        "actionIdentifier": response.actionIdentifier,
        "userInfo": response.notification.request.content.userInfo,
      ]
    )
    super.userNotificationCenter(center, didReceive: response, withCompletionHandler: completionHandler)
  }
}
