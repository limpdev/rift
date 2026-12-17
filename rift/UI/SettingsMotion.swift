import AppKit
import QuartzCore
import SwiftUI

/// Centralized timing, curves, and transitions shared between `SettingsView`
/// and `MenuBarController` so SwiftUI content and `NSPopover` resizing stay
/// synchronized.
enum SettingsMotion {
  static let duration: Double = 0.24

  // Snappy ease-out curve with zero overshoot so AppKit popover frames
  // and SwiftUI layouts settle together cleanly.
  private static let c1x: Double = 0.22
  private static let c1y: Double = 0.85
  private static let c2x: Double = 0.32
  private static let c2y: Double = 1.0

  static var timingFunction: CAMediaTimingFunction {
    CAMediaTimingFunction(
      controlPoints: Float(c1x),
      Float(c1y),
      Float(c2x),
      Float(c2y)
    )
  }

  static func animation(reduceMotion: Bool) -> Animation {
    if reduceMotion {
      return .easeInOut(duration: 0.14)
    }
    return .timingCurve(c1x, c1y, c2x, c2y, duration: duration)
  }

  static func drawerTransition(reduceMotion: Bool) -> AnyTransition {
    if reduceMotion {
      return .opacity
    }
    return .modifier(
      active: DrawerRevealModifier(progress: 0),
      identity: DrawerRevealModifier(progress: 1)
    )
  }

  static func inPlaceSwapTransition(reduceMotion: Bool) -> AnyTransition {
    if reduceMotion {
      return .opacity
    }
    return .asymmetric(
      insertion: .opacity.combined(with: .offset(y: 4)),
      removal: .opacity.combined(with: .offset(y: -4))
    )
  }
}

/// Smoothly reveals or collapses a section from its top edge while masking
/// vertically so departing controls never bleed over siblings sliding upward.
private struct DrawerRevealModifier: ViewModifier, Animatable {
  var progress: CGFloat

  var animatableData: CGFloat {
    get { progress }
    set { progress = newValue }
  }

  func body(content: Content) -> some View {
    content
      .opacity(Double(progress))
      .scaleEffect(0.97 + 0.03 * progress, anchor: .top)
      .offset(y: (1 - progress) * -6)
      .mask(alignment: .top) {
        // Horizontal padding prevents clipping macOS slider knobs/focus rings
        // while keeping vertical clipping tight to the animated height.
        Rectangle()
          .padding(.horizontal, -12)
          .scaleEffect(x: 1, y: max(0.001, progress), anchor: .top)
      }
      .compositingGroup()
  }
}

/// Reusable collapsible container for conditional settings sections.
struct AnimatedDrawerSection<Content: View>: View {
  let isVisible: Bool
  @ViewBuilder let content: () -> Content

  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    if isVisible {
      content()
        .transition(SettingsMotion.drawerTransition(reduceMotion: reduceMotion))
    }
  }
}

/// Smoothly dims and disables a control when it doesn't apply to the active style.
private struct StyleOptionAvailabilityModifier: ViewModifier {
  let isAvailable: Bool
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  func body(content: Content) -> some View {
    content
      .opacity(isAvailable ? 1 : 0.35)
      .disabled(!isAvailable)
      .animation(
        SettingsMotion.animation(reduceMotion: reduceMotion),
        value: isAvailable
      )
  }
}

extension View {
  func styleOptionAvailable(_ isAvailable: Bool) -> some View {
    modifier(StyleOptionAvailabilityModifier(isAvailable: isAvailable))
  }
}
