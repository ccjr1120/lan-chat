import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  private var statusItem: NSStatusItem?

  override func awakeFromNib() {
    super.awakeFromNib()
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    statusItem = item
    if let button = item.button {
      button.image = NSImage(systemSymbolName: "bubble.left.and.bubble.right.fill",
                             accessibilityDescription: "LAN Chat")
      button.toolTip = "LAN Chat"
      button.target = self
      button.action = #selector(statusClick(_:))
      button.sendAction(on: [.leftMouseUp, .rightMouseUp])
    }
  }

  @objc private func statusClick(_ sender: NSStatusBarButton) {
    guard NSApp.currentEvent?.type == .rightMouseUp else {
      showChat()
      return
    }
    let chinese = Locale.preferredLanguages.first?.hasPrefix("zh") == true
    let menu = NSMenu()
    menu.addItem(withTitle: chinese ? "打开聊天" : "Open LAN Chat",
                 action: #selector(showChat), keyEquivalent: "").target = self
    menu.addItem(.separator())
    menu.addItem(withTitle: chinese ? "退出" : "Quit LAN Chat",
                 action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q").target = NSApp
    menu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.maxY), in: sender)
  }

  @objc private func showChat() {
    NSApp.unhide(nil)
    NSApp.activate(ignoringOtherApps: true)
    mainFlutterWindow?.deminiaturize(nil)
    mainFlutterWindow?.makeKeyAndOrderFront(nil)
  }

  override func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
    showChat()
    return false
  }

  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return false
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }
}
