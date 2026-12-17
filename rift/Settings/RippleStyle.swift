import Foundation

/// Represents the visual rendering style for spawned click ripples.
enum RippleStyle: String, CaseIterable, Identifiable {
  case ring
  case filled
  case rippleRing
  case sparkleBurst

  var id: String {
    rawValue
  }

  var title: String {
    switch self {
    case .ring:
      return "Ring"
    case .filled:
      return "Filled"
    case .rippleRing:
      return "Ripple Ring"
    case .sparkleBurst:
      return "Sparkle Burst"
    }
  }

  var subtitle: String {
    switch self {
    case .ring:
      return "A clean expanding ring around each click."
    case .filled:
      return "A soft expanding disc that fades outward."
    case .rippleRing:
      return "An expanding, thinning ring with a soft halo and delayed echo."
    case .sparkleBurst:
      return "A quick burst of sparks that spreads outward and fades."
    }
  }

  var systemImage: String {
    switch self {
    case .ring:
      return "wave.3.down.circle"
    case .filled:
      return "wave.3.down.circle.fill"
    case .rippleRing:
      return "circle.circle"
    case .sparkleBurst:
      return "sparkles"
    }
  }

  /// Whether the Thickness slider applies to this style.
  var supportsThickness: Bool {
    switch self {
    case .ring, .rippleRing:
      return true
    case .filled, .sparkleBurst:
      return false
    }
  }

  /// Whether the Effect Details section applies to this style.
  var hasEffectDetails: Bool {
    switch self {
    case .rippleRing, .sparkleBurst:
      return true
    case .ring, .filled:
      return false
    }
  }

  /// Label for the shared Size / Spread slider.
  var sizeLabel: String {
    self == .sparkleBurst ? "Spread" : "Size"
  }
}
