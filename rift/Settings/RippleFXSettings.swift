import AppKit
import Combine

/// Persisted configuration for the ripple effect, backed by `UserDefaults`.
final class RippleFXSettings: ObservableObject {
  static let shared = RippleFXSettings()

  enum Bounds {
    static let size: ClosedRange<CGFloat> = 4...48
    static let duration: ClosedRange<TimeInterval> = 0.15...1.0
    static let opacity: ClosedRange<CGFloat> = 0.05...1.0
    static let thickness: ClosedRange<CGFloat> = 1.0...10.0
    static let echoDelay: ClosedRange<Double> = 0.05...0.5
    static let ringGlow: ClosedRange<Double> = 0.0...1.0
    static let sparkCount: ClosedRange<Int> = 4...32
    static let sparkSize: ClosedRange<CGFloat> = 0.5...6.0
    static let contactFlash: ClosedRange<Double> = 0.0...1.0
  }

  private enum Keys {
    static let enabled = "rippleFX.enabled"
    static let style = "rippleFX.style"
    static let size = "rippleFX.size"
    static let duration = "rippleFX.duration"
    static let opacity = "rippleFX.opacity"
    static let thickness = "rippleFX.thickness"
    static let colorData = "rippleFX.colorData"
    static let trackRightClicks = "rippleFX.trackRightClicks"
    static let echoDelay = "rippleFX.echoDelay"
    static let ringGlow = "rippleFX.ringGlow"
    static let sparkCount = "rippleFX.sparkCount"
    static let sparkSize = "rippleFX.sparkSize"
    static let contactFlash = "rippleFX.contactFlash"
  }

  private enum Defaults {
    static let enabled = true
    static let style: RippleStyle = .ring
    static let size: CGFloat = 16
    static let duration: TimeInterval = 0.375
    static let opacity: CGFloat = 0.45
    static let thickness: CGFloat = 3.0
    static let color = NSColor.controlAccentColor
    static let trackRightClicks = true
    static let echoDelay: Double = 0.18
    static let ringGlow: Double = 0.25
    static let sparkCount: Int = 12
    static let sparkSize: CGFloat = 2.0
    static let contactFlash: Double = 0.5
  }

  private let store = UserDefaults.standard
  private var pendingColorSaveWorkItem: DispatchWorkItem?

  @Published var enabled: Bool {
    didSet {
      guard enabled != oldValue else { return }
      store.set(enabled, forKey: Keys.enabled)
    }
  }

  @Published var style: RippleStyle {
    didSet {
      guard style != oldValue else { return }
      store.set(style.rawValue, forKey: Keys.style)
    }
  }

  @Published var size: CGFloat {
    didSet {
      let clamped = Self.clamp(size, to: Bounds.size)
      if size != clamped {
        size = clamped
        return
      }
      guard size != oldValue else { return }
      store.set(Double(size), forKey: Keys.size)
    }
  }

  @Published var duration: TimeInterval {
    didSet {
      let clamped = Self.clamp(duration, to: Bounds.duration)
      if duration != clamped {
        duration = clamped
        return
      }
      guard duration != oldValue else { return }
      store.set(duration, forKey: Keys.duration)
    }
  }

  @Published var opacity: CGFloat {
    didSet {
      let clamped = Self.clamp(opacity, to: Bounds.opacity)
      if opacity != clamped {
        opacity = clamped
        return
      }
      guard opacity != oldValue else { return }
      store.set(Double(opacity), forKey: Keys.opacity)
    }
  }

  @Published var thickness: CGFloat {
    didSet {
      let clamped = Self.clamp(thickness, to: Bounds.thickness)
      if thickness != clamped {
        thickness = clamped
        return
      }
      guard thickness != oldValue else { return }
      store.set(Double(thickness), forKey: Keys.thickness)
    }
  }

  @Published var trackRightClicks: Bool {
    didSet {
      guard trackRightClicks != oldValue else { return }
      store.set(trackRightClicks, forKey: Keys.trackRightClicks)
    }
  }

  @Published var color: NSColor {
    didSet {
      guard color != oldValue else { return }
      scheduleColorSave(color)
    }
  }

  @Published var echoDelay: Double {
    didSet {
      let clamped = Self.clamp(echoDelay, to: Bounds.echoDelay)
      if echoDelay != clamped {
        echoDelay = clamped
        return
      }
      guard echoDelay != oldValue else { return }
      store.set(echoDelay, forKey: Keys.echoDelay)
    }
  }

  @Published var ringGlow: Double {
    didSet {
      let clamped = Self.clamp(ringGlow, to: Bounds.ringGlow)
      if ringGlow != clamped {
        ringGlow = clamped
        return
      }
      guard ringGlow != oldValue else { return }
      store.set(ringGlow, forKey: Keys.ringGlow)
    }
  }

  @Published var sparkCount: Int {
    didSet {
      let clamped = Self.clamp(sparkCount, to: Bounds.sparkCount)
      if sparkCount != clamped {
        sparkCount = clamped
        return
      }
      guard sparkCount != oldValue else { return }
      store.set(sparkCount, forKey: Keys.sparkCount)
    }
  }

  @Published var sparkSize: CGFloat {
    didSet {
      let clamped = Self.clamp(sparkSize, to: Bounds.sparkSize)
      if sparkSize != clamped {
        sparkSize = clamped
        return
      }
      guard sparkSize != oldValue else { return }
      store.set(Double(sparkSize), forKey: Keys.sparkSize)
    }
  }

  @Published var contactFlash: Double {
    didSet {
      let clamped = Self.clamp(contactFlash, to: Bounds.contactFlash)
      if contactFlash != clamped {
        contactFlash = clamped
        return
      }
      guard contactFlash != oldValue else { return }
      store.set(contactFlash, forKey: Keys.contactFlash)
    }
  }

  private init() {
    store.register(defaults: [
      Keys.enabled: Defaults.enabled,
      Keys.style: Defaults.style.rawValue,
      Keys.size: Double(Defaults.size),
      Keys.duration: Defaults.duration,
      Keys.opacity: Double(Defaults.opacity),
      Keys.thickness: Double(Defaults.thickness),
      Keys.trackRightClicks: Defaults.trackRightClicks,
      Keys.echoDelay: Defaults.echoDelay,
      Keys.ringGlow: Defaults.ringGlow,
      Keys.sparkCount: Defaults.sparkCount,
      Keys.sparkSize: Double(Defaults.sparkSize),
      Keys.contactFlash: Defaults.contactFlash,
    ])

    enabled = store.bool(forKey: Keys.enabled)
    style =
      RippleStyle(rawValue: store.string(forKey: Keys.style) ?? "")
      ?? Defaults.style
    size = Self.clamp(CGFloat(store.double(forKey: Keys.size)), to: Bounds.size)
    duration = Self.clamp(store.double(forKey: Keys.duration), to: Bounds.duration)
    opacity = Self.clamp(
      CGFloat(store.double(forKey: Keys.opacity)),
      to: Bounds.opacity
    )
    thickness = Self.clamp(
      CGFloat(store.double(forKey: Keys.thickness)),
      to: Bounds.thickness
    )
    trackRightClicks = store.bool(forKey: Keys.trackRightClicks)
    color = Self.loadColor(from: store) ?? Defaults.color
    echoDelay = Self.clamp(
      store.double(forKey: Keys.echoDelay),
      to: Bounds.echoDelay
    )
    ringGlow = Self.clamp(
      store.double(forKey: Keys.ringGlow),
      to: Bounds.ringGlow
    )
    sparkCount = Self.clamp(
      store.integer(forKey: Keys.sparkCount),
      to: Bounds.sparkCount
    )
    sparkSize = Self.clamp(
      CGFloat(store.double(forKey: Keys.sparkSize)),
      to: Bounds.sparkSize
    )
    contactFlash = Self.clamp(
      store.double(forKey: Keys.contactFlash),
      to: Bounds.contactFlash
    )
  }

  func resetToDefaults() {
    enabled = Defaults.enabled
    style = Defaults.style
    size = Defaults.size
    duration = Defaults.duration
    opacity = Defaults.opacity
    thickness = Defaults.thickness
    trackRightClicks = Defaults.trackRightClicks
    color = Defaults.color
    echoDelay = Defaults.echoDelay
    ringGlow = Defaults.ringGlow
    sparkCount = Defaults.sparkCount
    sparkSize = Defaults.sparkSize
    contactFlash = Defaults.contactFlash
  }

  /// Creates an immutable, appearance-resolved snapshot for spawning a ripple.
  func makeAppearanceSnapshot() -> RippleAppearance {
    RippleAppearance(
      style: style,
      size: size,
      duration: duration,
      opacity: opacity,
      thickness: thickness,
      color: RippleRGBA(nsColor: color),
      echoDelay: echoDelay,
      ringGlow: ringGlow,
      sparkCount: sparkCount,
      sparkSize: sparkSize,
      contactFlash: contactFlash
    )
  }

  /// Flushes any debounced persistence writes (call on app termination).
  func flushPendingSaves() {
    if let pending = pendingColorSaveWorkItem {
      pending.cancel()
      pendingColorSaveWorkItem = nil
      saveColor(color)
    }
  }

  private func scheduleColorSave(_ color: NSColor) {
    pendingColorSaveWorkItem?.cancel()
    let item = DispatchWorkItem { [weak self] in
      guard let self else { return }
      self.pendingColorSaveWorkItem = nil
      self.saveColor(color)
    }
    pendingColorSaveWorkItem = item
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: item)
  }

  private func saveColor(_ color: NSColor) {
    guard
      let data = try? NSKeyedArchiver.archivedData(
        withRootObject: color,
        requiringSecureCoding: true
      )
    else { return }
    store.set(data, forKey: Keys.colorData)
  }

  private static func loadColor(from store: UserDefaults) -> NSColor? {
    guard let data = store.data(forKey: Keys.colorData) else { return nil }
    return try? NSKeyedUnarchiver.unarchivedObject(
      ofClass: NSColor.self,
      from: data
    )
  }

  private static func clamp<T: Comparable>(
    _ value: T,
    to range: ClosedRange<T>
  ) -> T {
    min(max(value, range.lowerBound), range.upperBound)
  }
}
