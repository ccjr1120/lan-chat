import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  private var windowChannel: FlutterMethodChannel?
  private let fileBridge = FileBridge()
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
    fileBridge.connect(flutterViewController.engine.binaryMessenger)
    // The main menu is installed after the window nib loads; wire the app menu's
    // Settings… item (Command-,) to the Flutter settings page on the next turn.
    DispatchQueue.main.async { [weak self] in
      let items = NSApp.mainMenu?.items.first?.submenu?.items ?? []
      if let settings = items.first(where: { $0.keyEquivalent == "," }) {
        settings.target = self
        settings.action = #selector(MainFlutterWindow.showSettings(_:))
      }
    }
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

  /// App menu "Settings…" (Command-,) opens the Flutter settings page.
  @objc func showSettings(_ sender: Any?) {
    NSApp.activate(ignoringOtherApps: true)
    makeKeyAndOrderFront(nil)
    windowChannel?.invokeMethod("openSettings", arguments: nil)
  }

  private func updateBackground(for appearance: NSAppearance) {
    // Match AppColors.background in lib/ui/theme.dart.
    let dark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
    self.backgroundColor = dark
      ? NSColor(srgbRed: 16 / 255.0, green: 25 / 255.0, blue: 29 / 255.0, alpha: 1)
      : NSColor(srgbRed: 243 / 255.0, green: 246 / 255.0, blue: 246 / 255.0, alpha: 1)
  }
}

/// `lanchat/files`: download folder access, copying files to the pasteboard,
/// revealing files in Finder and reading files or images from the pasteboard.
final class FileBridge {
  private var channel: FlutterMethodChannel?
  private var scopedURL: URL?

  func connect(_ messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "lanchat/files", binaryMessenger: messenger)
    self.channel = channel
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else {
        result(nil)
        return
      }
      self.handle(call, result: result)
    }
  }

  deinit {
    scopedURL?.stopAccessingSecurityScopedResource()
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "bookmark":
      guard let path = call.arguments as? String else { return invalid(result) }
      do {
        let data = try URL(fileURLWithPath: path, isDirectory: true).bookmarkData(
          options: [.withSecurityScope], includingResourceValuesForKeys: nil, relativeTo: nil)
        result(data.base64EncodedString())
      } catch {
        result(FlutterError(code: "bookmark_failed", message: error.localizedDescription, details: nil))
      }
    case "resolveBookmark":
      guard let text = call.arguments as? String, let data = Data(base64Encoded: text) else {
        return invalid(result)
      }
      var stale = false
      guard let url = try? URL(
        resolvingBookmarkData: data, options: [.withSecurityScope], relativeTo: nil,
        bookmarkDataIsStale: &stale)
      else {
        result(nil)
        return
      }
      scopedURL?.stopAccessingSecurityScopedResource()
      scopedURL = nil
      guard url.startAccessingSecurityScopedResource() else {
        result(nil)
        return
      }
      scopedURL = url
      var refreshed: Any = NSNull()
      if stale,
        let fresh = try? url.bookmarkData(
          options: [.withSecurityScope], includingResourceValuesForKeys: nil, relativeTo: nil)
      {
        refreshed = fresh.base64EncodedString()
      }
      result(["path": url.path, "bookmark": refreshed])
    case "copyFiles":
      guard let paths = call.arguments as? [String], !paths.isEmpty else { return invalid(result) }
      let pasteboard = NSPasteboard.general
      pasteboard.clearContents()
      let urls = paths.map { URL(fileURLWithPath: $0) as NSURL }
      if pasteboard.writeObjects(urls) {
        result(nil)
      } else {
        result(FlutterError(code: "copy_failed", message: "Unable to write to the pasteboard", details: nil))
      }
    case "reveal":
      guard let path = call.arguments as? String else { return invalid(result) }
      NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
      result(nil)
    case "openFolder":
      guard let path = call.arguments as? String else { return invalid(result) }
      if NSWorkspace.shared.open(URL(fileURLWithPath: path, isDirectory: true)) {
        result(nil)
      } else {
        result(FlutterError(code: "open_failed", message: "Unable to open \(path)", details: nil))
      }
    case "clipboardFiles":
      result(clipboardFiles())
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func invalid(_ result: FlutterResult) {
    result(FlutterError(code: "invalid_arguments", message: nil, details: nil))
  }

  /// File URLs copied in Finder, or a screenshot / image written to a temporary PNG.
  private func clipboardFiles() -> [String] {
    let pasteboard = NSPasteboard.general
    if let urls = pasteboard.readObjects(
      forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
      !urls.isEmpty
    {
      return urls.filter { !$0.hasDirectoryPath }.map { $0.path }
    }
    var png = pasteboard.data(forType: .png)
    if png == nil, let tiff = pasteboard.data(forType: .tiff) {
      png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:])
    }
    guard let image = png else { return [] }
    let formatter = DateFormatter()
    formatter.dateFormat = "yyyy-MM-dd HH.mm.ss"
    let folder = FileManager.default.temporaryDirectory
      .appendingPathComponent("Pasted", isDirectory: true)
      .appendingPathComponent(UUID().uuidString, isDirectory: true)
    let file = folder.appendingPathComponent("Image \(formatter.string(from: Date())).png")
    do {
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      try image.write(to: file)
      return [file.path]
    } catch {
      return []
    }
  }
}
