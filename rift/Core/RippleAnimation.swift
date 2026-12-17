import AppKit
import CoreGraphics
import Foundation
import QuartzCore

/// Resolved sRGB color components, safe to read without triggering
/// `NSColor` catalog-color exceptions.
struct RippleRGBA: Equatable, Sendable {
  let red: CGFloat
  let green: CGFloat
  let blue: CGFloat
  let alpha: CGFloat

  static let whiteOpaqueCGColor = CGColor(
    srgbRed: 1,
    green: 1,
    blue: 1,
    alpha: 1
  )

  init(red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat) {
    self.red = min(max(red, 0), 1)
    self.green = min(max(green, 0), 1)
    self.blue = min(max(blue, 0), 1)
    self.alpha = min(max(alpha, 0), 1)
  }

  /// Safely resolves dynamic / catalog `NSColor` values using the app's
  /// current appearance and converts them to sRGB.
  init(nsColor: NSColor) {
    var resolved: NSColor?
    if let appearance = NSApp?.effectiveAppearance {
      appearance.performAsCurrentDrawingAppearance {
        resolved = nsColor.usingColorSpace(.sRGB)
      }
    } else {
      resolved = nsColor.usingColorSpace(.sRGB)
    }

    if let srgb = resolved {
      var r: CGFloat = 1
      var g: CGFloat = 1
      var b: CGFloat = 1
      var a: CGFloat = 1
      srgb.getRed(&r, green: &g, blue: &b, alpha: &a)
      self.init(red: r, green: g, blue: b, alpha: a)
    } else {
      self.init(red: 1, green: 1, blue: 1, alpha: 1)
    }
  }

  /// Opaque sRGB `CGColor` (alpha = 1.0); animated `CALayer.opacity` carries
  /// the resolved alpha so the GPU avoids double-premultiplication.
  var opaqueCGColor: CGColor {
    CGColor(srgbRed: red, green: green, blue: blue, alpha: 1.0)
  }

  func isApproximatelyEqual(to other: RippleRGBA, tolerance: CGFloat = 0.01)
    -> Bool
  {
    abs(red - other.red) <= tolerance
      && abs(green - other.green) <= tolerance
      && abs(blue - other.blue) <= tolerance
      && abs(alpha - other.alpha) <= tolerance
  }
}

/// Immutable per-click snapshot of ripple configuration so active animations
/// never jump when settings sliders move mid-animation.
struct RippleAppearance: Sendable {
  let style: RippleStyle
  let size: CGFloat
  let duration: TimeInterval
  let opacity: CGFloat
  let thickness: CGFloat
  let color: RippleRGBA
  let echoDelay: Double
  let ringGlow: Double
  let sparkCount: Int
  let sparkSize: CGFloat
  let contactFlash: Double

  /// Target outer radius in points. Consistent with Rift's `size * 4 pt`
  /// diameter readout (`maxRadius = size * 2`).
  var targetRadius: CGFloat {
    size * 2
  }

  /// Maximum half-size (radius from click center in points) needed to contain
  /// any primitive (including 3x halo stroke and spark particles).
  var extent: CGFloat {
    targetRadius + max(thickness * 3, sparkSize) + 4
  }

  /// Base alpha (`color.a * opacity`), clamped to `0...1`.
  var baseAlpha: Float {
    Float(min(max(color.alpha * opacity, 0), 1))
  }

  /// Contact flash radius in points (`min(size * 0.22, 4.0)` from FX.md).
  var contactFlashRadius: CGFloat {
    min(size * 0.22, 4.0)
  }
}

/// Pure-value geometry & timing primitives for Rift's click effects.
enum RippleAnimation {
  struct SparkParticle: Sendable {
    let endOffset: CGPoint
    let initialRadius: CGFloat
  }

  // Exact analytical cubic Bezier timing curves:
  //
  // 1. Cubic ease-out: ease(p) = 1 - (1 - p)^3
  //    Control points (1/3, 1, 2/3, 1) satisfy x(t) = t and y(t) = 1 - (1 - t)^3.
  static let cubicEaseOut = CAMediaTimingFunction(
    controlPoints: 1.0 / 3.0,
    1.0,
    2.0 / 3.0,
    1.0
  )

  // 2. Quadratic fade-out: fade(p) = (1 - p)^2
  //    For a property animating from A -> 0, V(p) = A * (1 - y(p)), so we need
  //    y(p) = 1 - (1 - p)^2 = 2p - p^2. Control points (1/3, 2/3, 2/3, 1)
  //    satisfy x(t) = t and y(t) = 2t - t^2 identically.
  static let quadraticFadeOut = CAMediaTimingFunction(
    controlPoints: 1.0 / 3.0,
    2.0 / 3.0,
    2.0 / 3.0,
    1.0
  )

  static let linear = CAMediaTimingFunction(name: .linear)

  // Preserved curves for the original Ring and Filled styles.
  static let legacyScaleOut = CAMediaTimingFunction(
    controlPoints: 0.22,
    1.0,
    0.36,
    1.0
  )
  static let legacyEaseOut = CAMediaTimingFunction(name: .easeOut)

  /// Deterministic Murmur3-style 32-bit finalizer matching FX.md.
  static func hash(_ input: UInt32) -> UInt32 {
    var x = input
    x ^= x >> 16
    x &*= 0x7feb_352d
    x ^= x >> 15
    x &*= 0x846c_a68b
    return x ^ (x >> 16)
  }

  /// Computes deterministic trajectory and initial radius for spark `index`.
  static func sparkParticle(
    index: Int,
    count: Int,
    seed: UInt32,
    targetRadius: CGFloat,
    sparkSize: CGFloat
  ) -> SparkParticle {
    let h = hash(seed &+ UInt32(index) &* 747_796_405)
    let jitter = Double(h & 0xFFFF) / 65535.0
    let distRand = Double(h >> 16) / 65535.0
    let angle = (2.0 * .pi) * (Double(index) + jitter * 0.65) / Double(count)
    let travel = Double(targetRadius) * (0.55 + 0.45 * distRand)
    let endOffset = CGPoint(x: cos(angle) * travel, y: sin(angle) * travel)
    let initialRadius = sparkSize * CGFloat(0.65 + 0.35 * jitter)
    return SparkParticle(endOffset: endOffset, initialRadius: initialRadius)
  }

  /// Cubic ease-out value `1 - (1 - p)^3` for `p` in `0...1`.
  static func cubicEaseOutValue(_ p: Double) -> Double {
    let inv = 1.0 - p
    return 1.0 - inv * inv * inv
  }
}
