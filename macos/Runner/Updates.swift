import Cocoa
import FlutterMacOS
import Sparkle

/// One updater per application. Closing the Flutter window doesn't end its update cycle.
@MainActor
final class Updates: NSObject, SPUUpdaterDelegate {
  static let shared = Updates()
  private lazy var controller = SPUStandardUpdaterController(
    startingUpdater: false, updaterDelegate: self, userDriverDelegate: nil)
  private var updater: SPUUpdater { controller.updater }
  private var started = false
  private var channel: FlutterMethodChannel?
  private var busy = false
  private var pendingRelaunch: (() -> Void)?
  private var idleTimer: DispatchWorkItem?
  private let badge = NSView(frame: NSRect(x: 0, y: 0, width: 6, height: 6))
  private(set) var version: String? {
    didSet {
      badge.isHidden = version == nil
      channel?.invokeMethod("updateVersion", arguments: version)
    }
  }

  func attach(to button: NSStatusBarButton) {
    badge.wantsLayer = true
    badge.layer?.cornerRadius = 3
    badge.layer?.backgroundColor = NSColor.systemRed.cgColor
    badge.isHidden = version == nil
    badge.translatesAutoresizingMaskIntoConstraints = false
    button.addSubview(badge)
    NSLayoutConstraint.activate([
      badge.widthAnchor.constraint(equalToConstant: 6),
      badge.heightAnchor.constraint(equalToConstant: 6),
      badge.topAnchor.constraint(equalTo: button.topAnchor, constant: 2),
      badge.trailingAnchor.constraint(equalTo: button.trailingAnchor, constant: -1),
    ])
  }

  func connect(_ messenger: FlutterBinaryMessenger) {
    let bridge = FlutterMethodChannel(name: "lanchat/updates", binaryMessenger: messenger)
    channel = bridge
    bridge.setMethodCallHandler { [weak self] call, result in
      guard let self = self else { result(nil); return }
      switch call.method {
      case "state":
        self.start()
        result(["version": self.version ?? "", "automatic": self.updater.automaticallyDownloadsUpdates])
      case "check":
        self.check(nil)
        result(nil)
      case "automatic":
        self.updater.automaticallyDownloadsUpdates = call.arguments as? Bool == true
        result(self.updater.automaticallyDownloadsUpdates)
      case "busy":
        self.busy = call.arguments as? Bool == true
        self.scheduleRelaunch()
        result(nil)
      default: result(FlutterMethodNotImplemented)
      }
    }
  }

  private func start() {
    guard !started else { return }
    started = true
    controller.startUpdater()
    if updater.automaticallyChecksForUpdates && updater.canCheckForUpdates {
      updater.checkForUpdatesInBackground()
    }
  }

  @objc func check(_ sender: Any?) {
    start()
    NSApp.activate(ignoringOtherApps: true)
    if updater.canCheckForUpdates { controller.checkForUpdates(sender) }
  }

  func updater(_ updater: SPUUpdater, didFindValidUpdate item: SUAppcastItem) {
    version = item.displayVersionString
  }

  func updaterDidNotFindUpdate(_ updater: SPUUpdater, error: Error) {
    version = nil
  }

  func updater(_ updater: SPUUpdater, shouldPostponeRelaunchForUpdate item: SUAppcastItem,
               untilInvokingBlock installHandler: @escaping () -> Void) -> Bool {
    guard busy else { return false }
    pendingRelaunch = installHandler
    channel?.invokeMethod("waitingForTransfers", arguments: nil)
    return true
  }

  private func scheduleRelaunch() {
    idleTimer?.cancel()
    guard !busy, pendingRelaunch != nil else { return }
    let task = DispatchWorkItem { [weak self] in
      guard let self = self, !self.busy else { return }
      let resume = self.pendingRelaunch
      self.pendingRelaunch = nil
      resume?()
    }
    idleTimer = task
    DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: task)
  }
}
