import Flutter
import UIKit
import GoogleMaps
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GMSServices.provideAPIKey("AIzaSyBBw0N96bf9SGTOf8mCwfHyzPtc7WKYR-A")
    GeneratedPluginRegistrant.register(with: self)
    // 026 kids allowance: the iPhone ⇄ Watch handoff and the actionable
    // notification buttons. Registered before `super` so a notification action
    // that launched the app is already observed.
    registerOptionalBridge(named: "WatchSessionBridge")
    registerOptionalBridge(named: "NotificationActionBridge")
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  /// Registers an in-app plugin by class name, i.e. the same as
  /// `XxxBridge.register(with: registrar(forPlugin: "XxxBridge")!)`, without a
  /// compile-time reference. If the bridge file is not in the Runner target the
  /// app still builds and the Dart side sees a missing plugin (treated as "no
  /// watch" / "no action buttons").
  private func registerOptionalBridge(named name: String) {
    guard let plugin = NSClassFromString(name) as? FlutterPlugin.Type,
          let registrar = self.registrar(forPlugin: name) else { return }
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
