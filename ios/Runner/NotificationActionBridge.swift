import Flutter
import UIKit
import UserNotifications

/// Actionable "request" notifications (026, contracts/watch-connectivity.md §3,
/// push-notifications.md "Actionable request notification").
///
/// Registers the `ALLOWANCE_REQUEST` category with Approve and Decline. Both
/// actions are `authenticationRequired`, so iOS demands Face ID or the passcode
/// before running them (FR-014), and `foreground`, so the app opens and Flutter
/// makes the API call. `AppDelegate` forwards every notification response as a
/// local `NotificationCenter` event (see `AppDelegate.swift`); this class picks
/// out the two actions, hands them to Dart on the channel
/// `ciro/notification_actions`, and keeps those Dart has not taken yet
/// (cold start) until `takePendingActions`.
@objc(NotificationActionBridge)
public class NotificationActionBridge: NSObject, FlutterPlugin {
  public static let channelName = "ciro/notification_actions"
  public static let categoryId = "ALLOWANCE_REQUEST"
  public static let approveActionId = "APPROVE_FULL"
  public static let declineActionId = "DECLINE"

  /// Posted by `AppDelegate.userNotificationCenter(_:didReceive:…)`. The name is
  /// duplicated there on purpose: the AppDelegate must not depend on this file.
  public static let responseNotification = Notification.Name("ciro.notificationActionResponse")

  private let channel: FlutterMethodChannel
  private var pending: [[String: String]] = []

  private init(channel: FlutterMethodChannel) {
    self.channel = channel
    super.init()
  }

  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: channelName, binaryMessenger: registrar.messenger())
    let instance = NotificationActionBridge(channel: channel)
    registrar.addMethodCallDelegate(instance, channel: channel)
    NotificationCenter.default.addObserver(
      instance,
      selector: #selector(onResponse(_:)),
      name: responseNotification,
      object: nil
    )
    registerCategory()
  }

  // MARK: Category

  private static func isArabic() -> Bool {
    (Locale.preferredLanguages.first ?? "en").hasPrefix("ar")
  }

  /// Adds the category to whatever other plugins registered; replacing the set
  /// would drop `flutter_local_notifications` categories.
  private static func registerCategory() {
    let arabic = isArabic()
    let approve = UNNotificationAction(
      identifier: approveActionId,
      title: arabic ? "موافقة" : "Approve",
      options: [.authenticationRequired, .foreground]
    )
    let decline = UNNotificationAction(
      identifier: declineActionId,
      title: arabic ? "رفض" : "Decline",
      options: [.authenticationRequired, .foreground, .destructive]
    )
    let category = UNNotificationCategory(
      identifier: categoryId,
      actions: [approve, decline],
      intentIdentifiers: [],
      options: []
    )
    let center = UNUserNotificationCenter.current()
    center.getNotificationCategories { existing in
      var categories = existing
      categories.update(with: category)
      center.setNotificationCategories(categories)
    }
  }

  // MARK: Dart → native

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "takePendingActions":
      let actions = pending
      pending = []
      result(actions)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // MARK: Notification responses

  @objc private func onResponse(_ note: Notification) {
    guard let info = note.userInfo,
          let actionId = info["actionIdentifier"] as? String,
          actionId == Self.approveActionId || actionId == Self.declineActionId,
          let payload = info["userInfo"] as? [AnyHashable: Any],
          let requestId = payload["requestId"] as? String, !requestId.isEmpty else { return }

    let action: [String: String] = [
      "actionId": actionId,
      "requestId": requestId,
      "childId": (payload["childId"] as? String) ?? "",
    ]
    pending.append(action)
    deliver(action)
  }

  /// Warm app: Dart is listening and takes it now. Cold start: Dart answers
  /// "not implemented", so the action stays buffered for `takePendingActions`.
  private func deliver(_ action: [String: String]) {
    DispatchQueue.main.async { [weak self] in
      self?.channel.invokeMethod("onAction", arguments: action) { [weak self] reply in
        if let notImplemented = reply as? NSObject, notImplemented === FlutterMethodNotImplemented { return }
        self?.pending.removeAll { $0 == action }
      }
    }
  }
}
