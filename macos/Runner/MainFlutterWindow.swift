import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  private var windowChannel: FlutterMethodChannel?
  private var appearanceObservation: NSKeyValueObservation?

  // Both the red close button and Command-W go through performClose.
  override func performClose(_ sender: Any?) {
    orderOut(sender)
  }

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()
    self.title = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "LAN Chat"
    let channel = FlutterMethodChannel(
      name: "lanchat/window",
      binaryMessenger: flutterViewController.engine.binaryMessenger)
    MainActor.assumeIsolated {
      Updates.shared.connect(flutterViewController.engine.binaryMessenger)
    }
    windowChannel = channel
    channel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "setStyle" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard let self = self,
        let arguments = call.arguments as? [String: String],
        let title = arguments["title"],
        let theme = arguments["theme"]
      else {
        result(FlutterError(code: "invalid_arguments", message: "Expected title and theme", details: nil))
        return
      }
      self.title = title
      switch theme {
      case "light": self.appearance = NSAppearance(named: .aqua)
      case "dark": self.appearance = NSAppearance(named: .darkAqua)
      default: self.appearance = nil
      }
      self.updateBackground(for: self.effectiveAppearance)
      result(nil)
    }
    // Keep the native title and window controls, blending the title bar into
    // the Flutter background. A nil appearance inherits the system setting.
    self.appearance = nil
    self.titlebarAppearsTransparent = true
    appearanceObservation = observe(\.effectiveAppearance, options: [.initial, .new]) {
      [weak self] window, _ in
      self?.updateBackground(for: window.effectiveAppearance)
    }
  }

  private func updateBackground(for appearance: NSAppearance) {
    // Match AppColors.background in lib/ui/theme.dart.
    let dark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
    self.backgroundColor = dark
      ? NSColor(srgbRed: 16 / 255.0, green: 25 / 255.0, blue: 29 / 255.0, alpha: 1)
      : NSColor(srgbRed: 243 / 255.0, green: 246 / 255.0, blue: 246 / 255.0, alpha: 1)
  }
}
