import AppKit
import CoreGraphics
import QuartzCore

final class RippleOverlayWindow: NSWindow {
  private static let idleHideDelay: TimeInterval = 2.0

  private let rippleContainer = RippleContainerView()
  private var idleHideWorkItem: DispatchWorkItem?

  override var canBecomeKey: Bool { false }
  override var canBecomeMain: Bool { false }

  init(screen: NSScreen) {
    super.init(
      contentRect: screen.frame,
      styleMask: .borderless,
      backing: .buffered,
      defer: false
    )

    level = .screenSaver
    isOpaque = false
    backgroundColor = .clear
    hasShadow = false
    ignoresMouseEvents = true
    isReleasedWhenClosed = false
    animationBehavior = .none
    collectionBehavior = [
      .canJoinAllSpaces,
      .stationary,
      .fullScreenAuxiliary,
      .ignoresCycle,
    ]
    contentView = rippleContainer
    setFrame(screen.frame, display: false)

    rippleContainer.onIdle = { [weak self] in
      self?.scheduleIdleHide()
    }
  }

  deinit {
    idleHideWorkItem?.cancel()
  }

  func moveToScreen(_ screen: NSScreen) {
    setFrame(screen.frame, display: false)
  }

  func spawnRipple(
    at location: NSPoint,
    appearance: RippleAppearance,
    seed: UInt32
  ) {
    idleHideWorkItem?.cancel()
    idleHideWorkItem = nil

    if !isVisible {
      orderFrontRegardless()
    }

    let local = NSPoint(x: location.x - frame.minX, y: location.y - frame.minY)
    rippleContainer.spawnRipple(at: local, appearance: appearance, seed: seed)
  }

  func clearRipples() {
    idleHideWorkItem?.cancel()
    idleHideWorkItem = nil
    rippleContainer.clearAll()
    orderOut(nil)
  }

  private func scheduleIdleHide() {
    idleHideWorkItem?.cancel()
    let workItem = DispatchWorkItem { [weak self] in
      guard let self else { return }
      self.idleHideWorkItem = nil
      if !self.rippleContainer.hasActiveRipples {
        self.orderOut(nil)
      }
    }
    idleHideWorkItem = workItem
    DispatchQueue.main.asyncAfter(
      deadline: .now() + Self.idleHideDelay,
      execute: workItem
    )
  }
}

private final class RippleContainerView: NSView {
  private static let maxRipples = 32
  private static let disabledActions: [String: CAAction] = [
    "bounds": NSNull(),
    "position": NSNull(),
    "opacity": NSNull(),
    "cornerRadius": NSNull(),
    "borderWidth": NSNull(),
    "borderColor": NSNull(),
    "backgroundColor": NSNull(),
    "transform": NSNull(),
    "sublayers": NSNull(),
    "onOrderIn": NSNull(),
    "onOrderOut": NSNull(),
  ]

  private var activeContainers: [CALayer] = []

  var onIdle: (() -> Void)?

  var hasActiveRipples: Bool {
    !activeContainers.isEmpty
  }

  override init(frame frameRect: NSRect) {
    super.init(frame: frameRect)
    wantsLayer = true
    layer?.masksToBounds = false
    layer?.actions = Self.disabledActions
  }

  @available(*, unavailable)
  required init?(coder _: NSCoder) {
    fatalError("init(coder:) is not supported")
  }

  func spawnRipple(
    at point: NSPoint,
    appearance: RippleAppearance,
    seed: UInt32
  ) {
    guard
      let hostLayer = layer,
      appearance.baseAlpha > 0,
      appearance.duration > 0
    else { return }

    if activeContainers.count >= Self.maxRipples,
      let oldest = activeContainers.first
    {
      removeContainer(oldest, notifyIfIdle: false)
    }

    let container = CALayer()
    container.position = point
    container.bounds = .zero
    container.masksToBounds = false
    container.actions = Self.disabledActions

    CATransaction.begin()
    CATransaction.setDisableActions(true)

    hostLayer.addSublayer(container)
    activeContainers.append(container)

    CATransaction.begin()
    CATransaction.setCompletionBlock { [weak self, weak container] in
      guard let self, let container else { return }
      self.removeContainer(container, notifyIfIdle: true)
    }

    populate(container: container, appearance: appearance, seed: seed)

    CATransaction.commit()
    CATransaction.commit()
  }

  func clearAll() {
    guard !activeContainers.isEmpty else { return }
    let containers = activeContainers
    activeContainers.removeAll()

    CATransaction.begin()
    CATransaction.setDisableActions(true)
    for container in containers {
      container.removeAllAnimations()
      container.sublayers?.forEach { $0.removeAllAnimations() }
      container.removeFromSuperlayer()
    }
    CATransaction.commit()
  }

  private func removeContainer(_ container: CALayer, notifyIfIdle: Bool) {
    guard
      let index = activeContainers.firstIndex(where: { $0 === container })
    else { return }
    activeContainers.remove(at: index)

    CATransaction.begin()
    CATransaction.setDisableActions(true)
    container.removeAllAnimations()
    container.sublayers?.forEach { $0.removeAllAnimations() }
    container.removeFromSuperlayer()
    CATransaction.commit()

    if notifyIfIdle && activeContainers.isEmpty {
      onIdle?()
    }
  }

  // MARK: - Effect Builders

  private func populate(
    container: CALayer,
    appearance: RippleAppearance,
    seed: UInt32
  ) {
    switch appearance.style {
    case .ring:
      addSimpleRing(to: container, appearance: appearance)
    case .filled:
      addSimpleFilled(to: container, appearance: appearance)
    case .rippleRing:
      addRippleRing(to: container, appearance: appearance)
    case .sparkleBurst:
      addSparkleBurst(to: container, appearance: appearance, seed: seed)
    }
  }

  private func addSimpleRing(to container: CALayer, appearance: RippleAppearance)
  {
    let radius = appearance.targetRadius
    let stroke = appearance.thickness
    let diameter = 2 * radius + stroke

    let ring = makePrimitiveLayer()
    ring.bounds = CGRect(x: 0, y: 0, width: diameter, height: diameter)
    ring.cornerRadius = diameter * 0.5
    ring.borderColor = appearance.color.opaqueCGColor
    ring.borderWidth = min(stroke, diameter * 0.5)
    container.addSublayer(ring)

    let scaleAnim = CABasicAnimation(keyPath: "transform.scale")
    scaleAnim.fromValue = 0.1
    scaleAnim.toValue = 1.0
    scaleAnim.timingFunction = RippleAnimation.legacyScaleOut

    let opacityAnim = CABasicAnimation(keyPath: "opacity")
    opacityAnim.fromValue = appearance.baseAlpha
    opacityAnim.toValue = Float(0.0)
    opacityAnim.timingFunction = RippleAnimation.legacyEaseOut

    let group = CAAnimationGroup()
    group.animations = [scaleAnim, opacityAnim]
    group.duration = appearance.duration
    ring.add(group, forKey: "ring")
  }

  private func addSimpleFilled(
    to container: CALayer,
    appearance: RippleAppearance
  ) {
    let diameter = appearance.targetRadius * 2

    let disc = makePrimitiveLayer()
    disc.bounds = CGRect(x: 0, y: 0, width: diameter, height: diameter)
    disc.cornerRadius = appearance.targetRadius
    disc.backgroundColor = appearance.color.opaqueCGColor
    container.addSublayer(disc)

    let scaleAnim = CABasicAnimation(keyPath: "transform.scale")
    scaleAnim.fromValue = 0.1
    scaleAnim.toValue = 1.0
    scaleAnim.timingFunction = RippleAnimation.legacyScaleOut

    let opacityAnim = CABasicAnimation(keyPath: "opacity")
    opacityAnim.fromValue = appearance.baseAlpha
    opacityAnim.toValue = Float(0.0)
    opacityAnim.timingFunction = RippleAnimation.legacyEaseOut

    let group = CAAnimationGroup()
    group.animations = [scaleAnim, opacityAnim]
    group.duration = appearance.duration
    disc.add(group, forKey: "filled")
  }

  /// Ripple Ring (`FX.md` Section 4A + 4C):
  /// 1. Soft Outer Halo (drawn behind primary)
  /// 2. Primary expanding, thinning ring
  /// 3. Delayed Echo Ring (starts at `echoDelay`)
  /// 4. Contact Flash (drawn on top)
  private func addRippleRing(to container: CALayer, appearance: RippleAppearance)
  {
    let color = appearance.color.opaqueCGColor
    let baseAlpha = appearance.baseAlpha
    let radius = appearance.targetRadius
    let startRadius = radius * 0.12
    let startStroke = appearance.thickness
    let endStroke = appearance.thickness * 0.25
    let duration = appearance.duration
    let now = CACurrentMediaTime()

    // 1. Soft Outer Halo
    let haloAlpha = baseAlpha * Float(appearance.ringGlow)
    if haloAlpha > 0 {
      addThinningRing(
        to: container,
        startRadius: startRadius,
        endRadius: radius,
        startStroke: startStroke * 3.0,
        endStroke: endStroke * 3.0,
        startAlpha: haloAlpha,
        borderColor: color,
        duration: duration,
        beginTime: nil,
        key: "halo"
      )
    }

    // 2. Primary Ring
    addThinningRing(
      to: container,
      startRadius: startRadius,
      endRadius: radius,
      startStroke: startStroke,
      endStroke: endStroke,
      startAlpha: baseAlpha,
      borderColor: color,
      duration: duration,
      beginTime: nil,
      key: "primary"
    )

    // 3. Delayed Echo Ring
    let echoDelay = appearance.echoDelay
    let echoDuration = (1.0 - echoDelay) * duration
    let echoAlpha = baseAlpha * 0.55
    if echoDuration > 0 && echoAlpha > 0 {
      let easeAtDelay = RippleAnimation.cubicEaseOutValue(echoDelay)
      let echoStartStroke =
        appearance.thickness * CGFloat(1.0 - 0.75 * easeAtDelay) * 0.65
      let echoEndStroke = endStroke * 0.65

      addThinningRing(
        to: container,
        startRadius: 0,
        endRadius: radius * 0.72,
        startStroke: echoStartStroke,
        endStroke: echoEndStroke,
        startAlpha: echoAlpha,
        borderColor: color,
        duration: echoDuration,
        beginTime: now + echoDelay * duration,
        key: "echo"
      )
    }

    // 4. Contact Flash (on top)
    addContactFlash(to: container, appearance: appearance)
  }

  /// Sparkle Burst (`FX.md` Section 4B + 4C):
  /// `sparkCount` deterministic filled discs spreading outward, shrinking, and
  /// fading quadratically, followed by the shared Contact Flash on top.
  private func addSparkleBurst(
    to container: CALayer,
    appearance: RippleAppearance,
    seed: UInt32
  ) {
    let color = appearance.color.opaqueCGColor
    let count = appearance.sparkCount
    let duration = appearance.duration
    let targetRadius = appearance.targetRadius
    let sparkSize = appearance.sparkSize

    // Shared immutable animation templates across all particles in this click.
    let scaleAnim = CABasicAnimation(keyPath: "transform.scale")
    scaleAnim.fromValue = 1.0
    scaleAnim.toValue = 0.35
    scaleAnim.timingFunction = RippleAnimation.linear

    let opacityAnim = CABasicAnimation(keyPath: "opacity")
    opacityAnim.fromValue = appearance.baseAlpha
    opacityAnim.toValue = Float(0.0)
    opacityAnim.timingFunction = RippleAnimation.quadraticFadeOut

    for index in 0..<count {
      let particle = RippleAnimation.sparkParticle(
        index: index,
        count: count,
        seed: seed,
        targetRadius: targetRadius,
        sparkSize: sparkSize
      )
      guard particle.initialRadius > 0 else { continue }

      let diameter = particle.initialRadius * 2
      let spark = makePrimitiveLayer()
      spark.bounds = CGRect(x: 0, y: 0, width: diameter, height: diameter)
      spark.cornerRadius = particle.initialRadius
      spark.backgroundColor = color
      spark.position = particle.endOffset
      container.addSublayer(spark)

      let positionAnim = CABasicAnimation(keyPath: "position")
      positionAnim.fromValue = CGPoint.zero
      positionAnim.toValue = particle.endOffset
      positionAnim.timingFunction = RippleAnimation.cubicEaseOut

      let group = CAAnimationGroup()
      group.animations = [positionAnim, scaleAnim, opacityAnim]
      group.duration = duration
      spark.add(group, forKey: "spark")
    }

    // Contact Flash (on top)
    addContactFlash(to: container, appearance: appearance)
  }

  /// Shared Contact Flash (`FX.md` Section 4C):
  /// Pure-white filled disc at origin active for `0 <= p < 0.25`,
  /// fading as `flash^2 = (1 - 4p)^2`.
  private func addContactFlash(
    to container: CALayer,
    appearance: RippleAppearance
  ) {
    let flashAlpha = appearance.baseAlpha * Float(appearance.contactFlash)
    let flashRadius = appearance.contactFlashRadius
    let flashDuration = appearance.duration * 0.25
    guard flashAlpha > 0, flashRadius > 0, flashDuration > 0 else { return }

    let diameter = flashRadius * 2
    let flash = makePrimitiveLayer()
    flash.bounds = CGRect(x: 0, y: 0, width: diameter, height: diameter)
    flash.cornerRadius = flashRadius
    flash.backgroundColor = RippleRGBA.whiteOpaqueCGColor
    container.addSublayer(flash)

    let opacityAnim = CABasicAnimation(keyPath: "opacity")
    opacityAnim.fromValue = flashAlpha
    opacityAnim.toValue = Float(0.0)
    opacityAnim.duration = flashDuration
    opacityAnim.timingFunction = RippleAnimation.quadraticFadeOut
    flash.add(opacityAnim, forKey: "flash")
  }

  private func addThinningRing(
    to container: CALayer,
    startRadius: CGFloat,
    endRadius: CGFloat,
    startStroke: CGFloat,
    endStroke: CGFloat,
    startAlpha: Float,
    borderColor: CGColor,
    duration: TimeInterval,
    beginTime: CFTimeInterval?,
    key: String
  ) {
    let startDiameter = 2 * startRadius + startStroke
    let endDiameter = 2 * endRadius + endStroke
    guard endDiameter > 0 else { return }

    let startBounds = CGRect(
      x: 0,
      y: 0,
      width: startDiameter,
      height: startDiameter
    )
    let endBounds = CGRect(x: 0, y: 0, width: endDiameter, height: endDiameter)

    let ring = makePrimitiveLayer()
    ring.bounds = endBounds
    ring.cornerRadius = endDiameter * 0.5
    ring.borderColor = borderColor
    ring.borderWidth = min(endStroke, endDiameter * 0.5)
    container.addSublayer(ring)

    let boundsAnim = CABasicAnimation(keyPath: "bounds")
    boundsAnim.fromValue = startBounds
    boundsAnim.toValue = endBounds
    boundsAnim.timingFunction = RippleAnimation.cubicEaseOut

    let cornerAnim = CABasicAnimation(keyPath: "cornerRadius")
    cornerAnim.fromValue = startDiameter * 0.5
    cornerAnim.toValue = endDiameter * 0.5
    cornerAnim.timingFunction = RippleAnimation.cubicEaseOut

    let borderAnim: CAAnimation
    if startStroke <= startDiameter * 0.5 && endStroke <= endDiameter * 0.5 {
      let basic = CABasicAnimation(keyPath: "borderWidth")
      basic.fromValue = startStroke
      basic.toValue = endStroke
      basic.timingFunction = RippleAnimation.cubicEaseOut
      borderAnim = basic
    } else {
      // Prevent `borderWidth` from exceeding `bounds.width / 2` during frames
      // where `stroke > 2 * radius` (e.g., echo onset or thick halo on small size).
      let steps = 16
      var values: [CGFloat] = []
      var keyTimes: [NSNumber] = []
      values.reserveCapacity(steps + 1)
      keyTimes.reserveCapacity(steps + 1)
      for step in 0...steps {
        let p = Double(step) / Double(steps)
        let e = CGFloat(RippleAnimation.cubicEaseOutValue(p))
        let r = startRadius + (endRadius - startRadius) * e
        let s = startStroke + (endStroke - startStroke) * e
        values.append(min(s, r + s * 0.5))
        keyTimes.append(NSNumber(value: p))
      }
      let keyframe = CAKeyframeAnimation(keyPath: "borderWidth")
      keyframe.values = values
      keyframe.keyTimes = keyTimes
      keyframe.calculationMode = .linear
      borderAnim = keyframe
    }

    let opacityAnim = CABasicAnimation(keyPath: "opacity")
    opacityAnim.fromValue = startAlpha
    opacityAnim.toValue = Float(0.0)
    opacityAnim.timingFunction = RippleAnimation.quadraticFadeOut

    let group = CAAnimationGroup()
    group.animations = [boundsAnim, cornerAnim, borderAnim, opacityAnim]
    group.duration = duration
    if let beginTime {
      group.beginTime = beginTime
    }
    ring.add(group, forKey: key)
  }

  private func makePrimitiveLayer() -> CALayer {
    let layer = CALayer()
    layer.position = .zero
    layer.opacity = 0
    layer.actions = Self.disabledActions
    return layer
  }
}
