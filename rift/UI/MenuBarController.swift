import AppKit
import SwiftUI

final class MenuBarController: NSObject {
  static let shared = MenuBarController()

  private var statusItem: NSStatusItem?
  private let popover = NSPopover()
  private let popoverWidth = SettingsView.popoverWidth
  private var currentPopoverHeight: CGFloat = 0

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
    popover.animates = true

    let settingsView = SettingsView(
      settings: settings,
      onQuit: {
        NSApp.terminate(nil)
      }
    )

    // Pre-measure initial height so the first open never jumps
    let sizingHost = NSHostingController(rootView: settingsView)
    let initialHeight = ceil(
      sizingHost.sizeThatFits(
        in: CGSize(width: popoverWidth, height: .greatestFiniteMagnitude)
      ).height
    )
    currentPopoverHeight = initialHeight
    popover.contentSize = NSSize(width: popoverWidth, height: initialHeight)

    let hostingController = NSHostingController(
      rootView: PopoverHostView(
        width: popoverWidth,
        onHeightChange: { [weak self] newHeight in
          self?.updatePopoverHeight(newHeight)
        }
      ) {
        settingsView
      }
    )
    hostingController.sizingOptions = []
    popover.contentViewController = hostingController
  }

  private func updatePopoverHeight(_ rawHeight: CGFloat) {
    let targetHeight = ceil(rawHeight)
    guard targetHeight > 0, abs(targetHeight - currentPopoverHeight) > 0.5
    else { return }
    currentPopoverHeight = targetHeight

    let targetSize = NSSize(width: popoverWidth, height: targetHeight)
    guard popover.isShown else {
      popover.contentSize = targetSize
      return
    }

    let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    if reduceMotion {
      popover.animates = false
      popover.contentSize = targetSize
      popover.animates = true
    } else {
      NSAnimationContext.runAnimationGroup { context in
        context.duration = SettingsMotion.duration
        context.timingFunction = SettingsMotion.timingFunction
        context.allowsImplicitAnimation = true
        popover.contentSize = targetSize
      }
    }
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

private struct PopoverHeightPreferenceKey: PreferenceKey {
  static var defaultValue: CGFloat = 0

  static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
    let next = nextValue()
    if next > 0 {
      value = next
    }
  }
}

/// Pins SwiftUI popover content strictly to the top edge so `NSPopover` height
/// animations never vertically center or shift the header while resizing.
private struct PopoverHostView<Content: View>: View {
  let width: CGFloat
  let onHeightChange: (CGFloat) -> Void
  @ViewBuilder let content: () -> Content

  var body: some View {
    Color.clear
      .frame(width: width)
      .overlay(alignment: .top) {
        content()
          .fixedSize(horizontal: false, vertical: true)
          .background(
            GeometryReader { proxy in
              Color.clear.preference(
                key: PopoverHeightPreferenceKey.self,
                value: proxy.size.height
              )
            }
          )
      }
      .onPreferenceChange(PopoverHeightPreferenceKey.self) { height in
        if height > 0 {
          onHeightChange(height)
        }
      }
  }
}
