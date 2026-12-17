import SwiftUI

struct SettingsView: View {
  static let popoverWidth: CGFloat = 304

  @ObservedObject var settings: RippleFXSettings
  @ObservedObject private var loginItem = LoginItemController.shared
  var onQuit: () -> Void = { NSApp.terminate(nil) }

  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var isHovered = false
  @State private var lastDetailStyle: RippleStyle = .rippleRing

  /// Quick presets for convenience
  private let presetColors: [NSColor] = [
    .controlAccentColor,
    .systemRed,
    .systemOrange,
    .systemYellow,
    .systemGreen,
    .systemCyan,
    .systemBlue,
    .systemPurple,
    .white,
    .lightGray,
  ]

  private let styleColumns = [
    GridItem(.flexible(), spacing: 6),
    GridItem(.flexible(), spacing: 6),
  ]

  var body: some View {
    let selectedRGBA = RippleRGBA(nsColor: settings.color)

    VStack(alignment: .leading, spacing: 14) {
      // Header & Master Toggle
      HStack {
        Label("Rift", systemImage: "wave.3.down")
          .font(.headline)
        Spacer()
        AnimatedButton(
          animation: .squish(0.2),
          duration: 0.2,
          icon: "wand.and.rays"
        ) {
          settings.enabled.toggle()
        } label: { icon in
          icon
            .font(.title3)
            .foregroundStyle(settings.enabled ? Color.accentColor : .secondary)
        }
        .cornerRadius(5)
        .buttonStyle(.borderless)
        .help(settings.enabled ? "Disable Rift" : "Enable Rift")
        // A Button has no on/off state of its own, so tell VoiceOver what the switch used to
        .accessibilityLabel("Rift")
        .accessibilityValue(settings.enabled ? "On" : "Off")
      }

      Divider()

      VStack(alignment: .leading, spacing: 12) {
        // Style Selector (2x2 grid + description)
        VStack(alignment: .leading, spacing: 6) {
          Text("Style")

          LazyVGrid(columns: styleColumns, spacing: 6) {
            ForEach(RippleStyle.allCases) { style in
              styleOptionButton(for: style)
            }
          }

          ZStack(alignment: .topLeading) {
            // Reserve a consistent 2-line slot so switching styles never jitters vertically
            Text(" \n ")
              .font(.caption)
              .hidden()
              .accessibilityHidden(true)

            Text(settings.style.subtitle)
              .font(.caption)
              .foregroundColor(.secondary)
              .fixedSize(horizontal: false, vertical: true)
              .id(settings.style)
              .transition(.opacity)
          }
        }

        // Color Selection with Presets + Native ColorWell
        VStack(alignment: .leading, spacing: 8) {
          HStack {
            Text("Color")
            Spacer()
            // Native NSColorWell that properly activates NSColorPanel
            ColorWellView(color: $settings.color)
              .frame(width: 36, height: 24)
          }

          // Quick Palette Swatches
          HStack(spacing: 6) {
            ForEach(presetColors, id: \.self) { preset in
              let isSelected = selectedRGBA.isApproximatelyEqual(
                to: RippleRGBA(nsColor: preset)
              )
              Circle()
                .fill(Color(nsColor: preset))
                .frame(width: 18, height: 18)
                .overlay(
                  Circle()
                    .stroke(Color.primary.opacity(0.3), lineWidth: 1)
                )
                .overlay(
                  Circle()
                    .stroke(Color.white, lineWidth: 2)
                    .opacity(isSelected ? 1 : 0)
                )
                .onTapGesture {
                  settings.color = preset
                }
            }
          }
        }

        // Size / Spread Slider
        sliderRow(
          title: settings.style.sizeLabel,
          valueText: "\(Int((settings.size * 4).rounded())) pt"
        ) {
          Slider(
            value: $settings.size,
            in: RippleFXSettings.Bounds.size,
            step: 1
          )
        }

        // Duration Slider
        sliderRow(
          title: "Duration",
          valueText: String(format: "%.2f s", settings.duration)
        ) {
          Slider(
            value: $settings.duration,
            in: RippleFXSettings.Bounds.duration,
            step: 0.025
          )
        }

        // Opacity Slider
        sliderRow(
          title: "Opacity",
          valueText: formatPercent(Double(settings.opacity))
        ) {
          Slider(
            value: $settings.opacity,
            in: RippleFXSettings.Bounds.opacity,
            step: 0.05
          )
        }

        // Ring Thickness (always shown; smoothly dimmed when inapplicable)
        sliderRow(
          title: "Thickness",
          valueText: formatPoints(settings.thickness)
        ) {
          Slider(
            value: $settings.thickness,
            in: RippleFXSettings.Bounds.thickness,
            step: 0.5
          )
        }
        .styleOptionAvailable(settings.style.supportsThickness)

        // Effect Details drawer (for Ripple Ring and Sparkle Burst)
        AnimatedDrawerSection(isVisible: settings.style.hasEffectDetails) {
          effectDetailsSection
        }

        // Right-Click Toggle
        Toggle("Track Right Clicks", isOn: $settings.trackRightClicks)
      }
      .disabled(!settings.enabled)

      Toggle("Launch at Login", isOn: launchAtLoginBinding)

      Divider()

      // Footer
      HStack {
        Button("Reset Defaults") {
          withAnimation(SettingsMotion.animation(reduceMotion: reduceMotion)) {
            settings.resetToDefaults()
          }
        }
        .buttonStyle(.borderless)
        .font(.caption)

        Spacer()

        Button("Quit Rift", role: .destructive, action: onQuit)
          .buttonStyle(.borderedProminent)
          .controlSize(.small)
          .scaleEffect(isHovered ? 1.08 : 1)
          .animation(.easeOut(duration: 0.145), value: isHovered)
          .onHover { hovering in
            isHovered = hovering
          }
      }
    }
    .padding(16)
    .frame(width: Self.popoverWidth)
    .animation(
      SettingsMotion.animation(reduceMotion: reduceMotion),
      value: settings.style
    )
    .onAppear {
      if settings.style.hasEffectDetails {
        lastDetailStyle = settings.style
      }
      // Re-sync with System Settings in case the user changed
      // the registration state outside Rift.
      loginItem.refreshStatus()
    }
    .onChange(of: settings.style) { newStyle in
      if newStyle.hasEffectDetails {
        lastDetailStyle = newStyle
      }
    }
  }

  /// Keeps the outgoing Effect Details sliders intact while the drawer collapses.
  private var activeDetailStyle: RippleStyle {
    settings.style.hasEffectDetails ? settings.style : lastDetailStyle
  }

  private var effectDetailsSection: some View {
    VStack(alignment: .leading, spacing: 12) {
      Divider()

      VStack(alignment: .leading, spacing: 10) {
        Text("Effect Details")
          .font(.caption.weight(.semibold))
          .foregroundColor(.secondary)

        // ZStack keeps Ripple Ring and Sparkle Burst locked to the exact same
        // vertical footprint so Contact Flash and the popover never bounce.
        ZStack(alignment: .topLeading) {
          if activeDetailStyle == .rippleRing {
            rippleRingDetailSliders
              .transition(
                SettingsMotion.inPlaceSwapTransition(reduceMotion: reduceMotion)
              )
          } else if activeDetailStyle == .sparkleBurst {
            sparkleBurstDetailSliders
              .transition(
                SettingsMotion.inPlaceSwapTransition(reduceMotion: reduceMotion)
              )
          }
        }

        // Shared Contact Flash (for both Ripple Ring and Sparkle Burst)
        sliderRow(
          title: "Contact Flash",
          valueText: formatPercent(settings.contactFlash)
        ) {
          Slider(
            value: $settings.contactFlash,
            in: RippleFXSettings.Bounds.contactFlash,
            step: 0.05
          )
        }
      }
    }
  }

  private var rippleRingDetailSliders: some View {
    VStack(alignment: .leading, spacing: 10) {
      sliderRow(
        title: "Echo Delay",
        valueText: formatPercent(settings.echoDelay)
      ) {
        Slider(
          value: $settings.echoDelay,
          in: RippleFXSettings.Bounds.echoDelay,
          step: 0.01
        )
      }

      sliderRow(
        title: "Ring Glow",
        valueText: formatPercent(settings.ringGlow)
      ) {
        Slider(
          value: $settings.ringGlow,
          in: RippleFXSettings.Bounds.ringGlow,
          step: 0.05
        )
      }
    }
  }

  private var sparkleBurstDetailSliders: some View {
    VStack(alignment: .leading, spacing: 10) {
      sliderRow(
        title: "Particles",
        valueText: "\(settings.sparkCount)"
      ) {
        Slider(
          value: sparkCountBinding,
          in: Double(
            RippleFXSettings.Bounds.sparkCount.lowerBound
          )...Double(
            RippleFXSettings.Bounds.sparkCount.upperBound
          ),
          step: 1
        )
      }

      sliderRow(
        title: "Particle Size",
        valueText: formatPoints(settings.sparkSize)
      ) {
        Slider(
          value: $settings.sparkSize,
          in: RippleFXSettings.Bounds.sparkSize,
          step: 0.5
        )
      }
    }
  }

  private func styleOptionButton(for style: RippleStyle) -> some View {
    StyleOptionButton(
      style: style,
      isSelected: settings.style == style
    ) {
      withAnimation(SettingsMotion.animation(reduceMotion: reduceMotion)) {
        settings.style = style
      }
    }
  }

  private struct PressScaleStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
      configuration.label
        .scaleEffect(configuration.isPressed ? 0.97 : 1)
        .opacity(configuration.isPressed ? 0.85 : 1)
        .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
    }
  }

  private struct StyleOptionButton: View {
    let style: RippleStyle
    let isSelected: Bool
    let action: () -> Void

    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    var body: some View {
      Button(action: action) {
        HStack(spacing: 5) {
          Image(systemName: style.systemImage)
            .font(.caption)
            .frame(width: 14)
          Text(style.title)
            .font(.caption.weight(isSelected ? .semibold : .regular))
            .lineLimit(1)
          Spacer(minLength: 0)
        }
        // Before padding/background: only the content scales
        .scaleEffect(isHovered ? 1.07 : 1, anchor: .leading)
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
          RoundedRectangle(cornerRadius: 6, style: .continuous)
            .fill(fillColor)
        )
        .overlay(
          RoundedRectangle(cornerRadius: 6, style: .continuous)
            .stroke(
              isSelected
                ? Color.accentColor
                : Color.primary.opacity(isHovered ? 0.2 : 0.1),
              lineWidth: isSelected ? 1.25 : 0.75
            )
        )
        .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
      }
      .buttonStyle(PressScaleStyle())
      .foregroundStyle(isSelected ? Color.accentColor : Color.primary)
      .opacity(isEnabled ? 1 : 0.4)
      .onHover { isHovered = $0 && isEnabled }
      .animation(.easeOut(duration: 0.12), value: isHovered)
      .animation(.easeOut(duration: 0.16), value: isSelected)
      .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var fillColor: Color {
      if isSelected {
        return Color.accentColor.opacity(isHovered ? 0.24 : 0.18)
      }
      return Color.primary.opacity(isHovered ? 0.09 : 0.05)
    }
  }

  private func sliderRow<SliderContent: View>(
    title: String,
    valueText: String,
    @ViewBuilder slider: () -> SliderContent
  ) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      HStack {
        Text(title)
          .id(title)
          .transition(.opacity)
        Spacer()
        Text(valueText)
          .foregroundColor(.secondary)
          .font(.caption.monospacedDigit())
      }
      slider()
    }
  }

  private var sparkCountBinding: Binding<Double> {
    Binding(
      get: { Double(settings.sparkCount) },
      set: { settings.sparkCount = Int($0.rounded()) }
    )
  }

  private func formatPercent(_ value: Double) -> String {
    "\(Int((value * 100).rounded()))%"
  }

  private func formatPoints(_ value: CGFloat) -> String {
    let rounded = (Double(value) * 10).rounded() / 10
    if rounded.truncatingRemainder(dividingBy: 1) == 0 {
      return "\(Int(rounded)) pt"
    }
    return String(format: "%.1f pt", rounded)
  }

  /// Toggle binding that drives `SMAppService` registration.
  private var launchAtLoginBinding: Binding<Bool> {
    Binding(
      get: { loginItem.isRegistered },
      set: { newValue in
        if let failure = loginItem.setLaunchAtLogin(newValue) {
          // Registration failed (e.g. the item was turned off in
          // System Settings); state has been re-synced so the
          // toggle snaps back to the real value.
          NSSound.beep()
          print("Rift: launch-at-login change failed — \(failure)")
        }
      }
    )
  }
}

#Preview {
  SettingsView(settings: .shared, onQuit: {})
}
