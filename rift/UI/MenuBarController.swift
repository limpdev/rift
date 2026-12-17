import AppKit
import SwiftUI

final class MenuBarController: NSObject {
  static let shared = MenuBarController()

  private var statusItem: NSStatusItem?
  private let popover = NSPopover()

  func start(settings: RippleFXSettings, windowsManager _: RippleWindowsManager)
  {
    // Prevent duplicate status items
    guard statusItem == nil else { return }

    let item = NSStatusBar.system.statusItem(
      withLength: NSStatusItem.squareLength
    )
    if let button = item.button {
      button.image = NSImage(
        systemSymbolName: "wave.3.down",
        accessibilityDescription: "Rift"
      )
      button.action = #selector(togglePopover(_:))
      button.target = self
    }
    statusItem = item

    // .semitransient keeps the popover open when opening the color panel
    popover.behavior = .semitransient
    let hostingController = NSHostingController(
      rootView: SettingsView(
        settings: settings,
        onQuit: {
          NSApp.terminate(nil)
        }
      )
    )
    hostingController.sizingOptions = .preferredContentSize
    popover.contentViewController = hostingController
  }

  func stop() {
    if let statusItem = statusItem {
      NSStatusBar.system.removeStatusItem(statusItem)
      self.statusItem = nil
    }
  }

  @objc private func togglePopover(_ sender: NSStatusBarButton) {
    if popover.isShown {
      popover.performClose(sender)
    } else {
      // Activate the app so NSColorPanel and sub-windows receive focus
      NSApp.activate(ignoringOtherApps: true)
      popover.show(relativeTo: sender.bounds, of: sender, preferredEdge: .minY)
      popover.contentViewController?.view.window?.becomeKey()
    }
  }

  deinit {
    stop()
  }
}
