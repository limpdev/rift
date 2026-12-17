import AppKit
import Combine

final class RippleWindowsManager {
  private var windows: [CGDirectDisplayID: RippleOverlayWindow] = [:]
  private var clickMonitor: ClickMonitor?
  private var screenObserver: NSObjectProtocol?
  private var monitorSubscription: AnyCancellable?
  private var rippleSeed: UInt32 = 0
  private let settings = RippleFXSettings.shared

  func start() {
    guard clickMonitor == nil else { return }

    screenObserver = NotificationCenter.default.addObserver(
      forName: NSApplication.didChangeScreenParametersNotification,
      object: nil,
      queue: .main
    ) { [weak self] _ in
      self?.updateWindows()
    }

    clickMonitor = ClickMonitor { [weak self] location in
      self?.handleClick(at: location)
    }

    // nil means monitoring is paused. Use the published values because
    // @Published delivers changes before updating the stored properties.
    monitorSubscription = settings.$enabled
      .combineLatest(settings.$trackRightClicks)
      .map { enabled, rightClicks in enabled ? rightClicks : nil }
      .removeDuplicates()
      .sink { [weak self] rightClicks in
        if let rightClicks {
          self?.clickMonitor?.start(includeRightClick: rightClicks)
        } else {
          self?.clickMonitor?.stop()
          self?.clearWindows()
        }
      }
  }

  func stop() {
    monitorSubscription = nil
    clickMonitor?.stop()
    clickMonitor = nil
    if let screenObserver {
      NotificationCenter.default.removeObserver(screenObserver)
    }
    screenObserver = nil
    clearWindows()
  }

  private func clearWindows() {
    windows.values.forEach { $0.clearRipples() }
    windows.removeAll()
  }

  private func updateWindows() {
    guard !windows.isEmpty else { return }
    let screens = NSScreen.screens
    for (id, window) in windows {
      if let screen = screens.first(where: { $0.riftDisplayID == id }) {
        if window.frame != screen.frame {
          window.moveToScreen(screen)
        }
      } else {
        window.clearRipples()
        windows.removeValue(forKey: id)
      }
    }
  }

  private func handleClick(at location: NSPoint) {
    guard settings.enabled else { return }

    let appearance = settings.makeAppearanceSnapshot()
    rippleSeed &+= 1
    let seed = rippleSeed

    if let window = findWindow(containing: location) {
      window.spawnRipple(at: location, appearance: appearance, seed: seed)
      return
    }

    guard
      let screen = findScreen(containing: location),
      let id = screen.riftDisplayID
    else { return }

    let window = RippleOverlayWindow(screen: screen)
    windows[id] = window
    window.spawnRipple(at: location, appearance: appearance, seed: seed)
  }

  /// Matches standard half-open rect first, falling back to closed-edge match
  /// so clicks on the exact top (`maxY`) or right (`maxX`) screen pixel still
  /// spawn a ripple.
  private func findWindow(containing point: NSPoint) -> RippleOverlayWindow? {
    if let match = windows.values.first(where: {
      NSMouseInRect(point, $0.frame, false)
    }) {
      return match
    }
    return windows.values.first { Self.closedContains($0.frame, point: point) }
  }

  private func findScreen(containing point: NSPoint) -> NSScreen? {
    let screens = NSScreen.screens
    if let match = screens.first(where: {
      NSMouseInRect(point, $0.frame, false)
    }) {
      return match
    }
    return screens.first { Self.closedContains($0.frame, point: point) }
  }

  private static func closedContains(_ rect: NSRect, point: NSPoint) -> Bool {
    point.x >= rect.minX && point.x <= rect.maxX
      && point.y >= rect.minY && point.y <= rect.maxY
  }
}

extension NSScreen {
  fileprivate var riftDisplayID: CGDirectDisplayID? {
    (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?
      .uint32Value
  }
}
