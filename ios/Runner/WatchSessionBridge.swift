import Flutter
import UIKit
import WatchConnectivity

/// Flutter ⇄ Apple Watch bridge (026, contracts/watch-connectivity.md §1–2).
///
/// Owns `WCSession.default`. Dart (`WatchSessionService`) asks it for the
/// watch state and tells it what to send; it reports back when the watch asks
/// for tokens or when the pairing state changes. Payloads sent to the watch:
///
///   tokens  → `updateApplicationContext({ v: 1, kind: "tokens", accessToken,
///             refreshToken, userId, apiBaseUrl, issuedAt })`
///   clear   → `updateApplicationContext({ v: 1, kind: "clear", issuedAt })`
///   refresh → `sendMessage({ type: "refreshHint", rev })` (only when reachable)
///
/// `updateApplicationContext` is latest-wins, so a `clear` overwrites any
/// stored tokens even when the watch is off at the time.
@objc(WatchSessionBridge)
public class WatchSessionBridge: NSObject, FlutterPlugin, WCSessionDelegate {
  public static let channelName = "ciro/watch_session"

  private let channel: FlutterMethodChannel

  /// The watch asked for tokens while Dart was not listening yet (cold start).
  private var pendingTokenRequest = false

  private init(channel: FlutterMethodChannel) {
    self.channel = channel
    super.init()
  }

  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: channelName, binaryMessenger: registrar.messenger())
    let instance = WatchSessionBridge(channel: channel)
    registrar.addMethodCallDelegate(instance, channel: channel)
    instance.activate()
  }

  private func activate() {
    guard WCSession.isSupported() else { return }
    let session = WCSession.default
    session.delegate = self
    session.activate()
  }

  // MARK: Dart → native

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "getState":
      let state = stateMap(includePending: true)
      pendingTokenRequest = false
      result(state)
    case "sendTokens":
      sendTokens(call.arguments, result: result)
    case "clear":
      sendContext(["v": 1, "kind": "clear", "issuedAt": Self.nowMillis()], result: result)
    case "sendRefreshHint":
      sendRefreshHint(call.arguments, result: result)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func stateMap(includePending: Bool = false) -> [String: Any] {
    guard WCSession.isSupported() else {
      return ["isSupported": false, "isPaired": false, "isWatchAppInstalled": false,
              "isReachable": false, "activationState": 0, "pendingTokenRequest": false]
    }
    let session = WCSession.default
    return [
      "isSupported": true,
      "isPaired": session.isPaired,
      "isWatchAppInstalled": session.isWatchAppInstalled,
      "isReachable": session.isReachable,
      "activationState": session.activationState.rawValue,
      "pendingTokenRequest": includePending && pendingTokenRequest,
    ]
  }

  private func sendTokens(_ arguments: Any?, result: @escaping FlutterResult) {
    guard let map = arguments as? [String: Any],
          let accessToken = map["accessToken"] as? String,
          let refreshToken = map["refreshToken"] as? String,
          let userId = map["userId"] as? String,
          let apiBaseUrl = map["apiBaseUrl"] as? String,
          !accessToken.isEmpty, !refreshToken.isEmpty else {
      result(FlutterError(code: "bad_args", message: "sendTokens needs accessToken, refreshToken, userId, apiBaseUrl", details: nil))
      return
    }
    sendContext([
      "v": 1,
      "kind": "tokens",
      "accessToken": accessToken,
      "refreshToken": refreshToken,
      "userId": userId,
      "apiBaseUrl": apiBaseUrl,
      "issuedAt": Self.nowMillis(),
    ], result: result)
  }

  private func sendContext(_ context: [String: Any], result: @escaping FlutterResult) {
    guard WCSession.isSupported() else {
      result(false)
      return
    }
    let session = WCSession.default
    guard session.activationState == .activated else {
      session.activate()
      result(false)
      return
    }
    do {
      try session.updateApplicationContext(context)
      result(true)
    } catch {
      result(FlutterError(code: "watch_send_failed", message: error.localizedDescription, details: nil))
    }
  }

  private func sendRefreshHint(_ arguments: Any?, result: @escaping FlutterResult) {
    guard WCSession.isSupported() else {
      result(false)
      return
    }
    let session = WCSession.default
    guard session.activationState == .activated, session.isReachable else {
      result(false)
      return
    }
    var message: [String: Any] = ["type": "refreshHint"]
    if let map = arguments as? [String: Any], let rev = map["rev"] as? Int {
      message["rev"] = rev
    }
    session.sendMessage(message, replyHandler: nil, errorHandler: nil)
    result(true)
  }

  private static func nowMillis() -> Int {
    Int((Date().timeIntervalSince1970 * 1000).rounded())
  }

  // MARK: Native → Dart

  private func notifyStateChanged() {
    DispatchQueue.main.async { [weak self] in
      guard let self else { return }
      self.channel.invokeMethod("onWatchStateChanged", arguments: self.stateMap())
    }
  }

  /// If Dart is not listening yet the call is answered with
  /// `FlutterMethodNotImplemented`; the request is then kept for `getState`.
  private func forwardTokenRequest() {
    DispatchQueue.main.async { [weak self] in
      guard let self else { return }
      self.channel.invokeMethod("onWatchRequestedTokens", arguments: nil) { [weak self] reply in
        if let notImplemented = reply as? NSObject, notImplemented === FlutterMethodNotImplemented {
          self?.pendingTokenRequest = true
        }
      }
    }
  }

  // MARK: WCSessionDelegate

  public func session(
    _ session: WCSession,
    activationDidCompleteWith activationState: WCSessionActivationState,
    error: Error?
  ) {
    notifyStateChanged()
  }

  public func sessionDidBecomeInactive(_ session: WCSession) {}

  public func sessionDidDeactivate(_ session: WCSession) {
    // The user switched watches: activate again to talk to the new one.
    session.activate()
  }

  public func sessionWatchStateDidChange(_ session: WCSession) {
    notifyStateChanged()
  }

  public func sessionReachabilityDidChange(_ session: WCSession) {
    notifyStateChanged()
  }

  public func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
    handleWatchMessage(message)
  }

  public func session(
    _ session: WCSession,
    didReceiveMessage message: [String: Any],
    replyHandler: @escaping ([String: Any]) -> Void
  ) {
    handleWatchMessage(message)
    replyHandler(["ok": true])
  }

  private func handleWatchMessage(_ message: [String: Any]) {
    if (message["type"] as? String) == "requestTokens" {
      forwardTokenRequest()
    }
  }
}
