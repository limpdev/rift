Here is the complete technical breakdown of the two new effects—**Ripple Ring** (`RippleRing`) and **Sparkle Burst** (`SparkleBurst`, referred to as "Starburst" in your request)—extracted from the Windows codebase so you can port them 1:1 to Swift.

---

### 1. Enum & UI Metadata

Defined in [RippleStyle.cs](file:///C:/Users/drewg/bin/exe/wipple/Settings/RippleStyle.cs#L3-L9), [SettingsWindow.xaml](file:///C:/Users/drewg/bin/exe/wipple/UI/SettingsWindow.xaml#L150-L160), and [SettingsWindow.xaml.cs](file:///C:/Users/drewg/bin/exe/wipple/UI/SettingsWindow.xaml.cs#L114-L141):

| Enum Case | UI Display Name | UI Description |
| :--- | :--- | :--- |
| `RippleRing` | `Ripple Ring` | `"An expanding, thinning ring with a soft halo and delayed echo."` |
| `SparkleBurst` | `Sparkle Burst` | `"A quick burst of sparks that spreads outward and fades."` |

**UI Visibility & Label Rules:**
- **Thickness** control: shown for `Ring` and `RippleRing`; hidden for `Filled` and `SparkleBurst`.
- **Size** label: displays `"Spread"` when `SparkleBurst` is selected, `"Size"` otherwise.
- **Effect Details** section: shown only for `RippleRing` and `SparkleBurst`.
  - `RippleRing` shows: **Echo Delay**, **Ring Glow**, **Contact Flash**.
  - `SparkleBurst` shows: **Particles**, **Particle Size**, **Contact Flash**.

---

### 2. Settings, Defaults, Ranges & Slider Steps

From [RippleFXSettings.cs](file:///C:/Users/drewg/bin/exe/wipple/Settings/RippleFXSettings.cs#L80-L137) and [SettingsWindow.xaml](file:///C:/Users/drewg/bin/exe/wipple/UI/SettingsWindow.xaml#L254-L363):

#### New Effect-Specific Settings
| Property | Type | Default | Model Clamp | UI Slider Min–Max (Step) | UI Format |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `EchoDelay` | `Double` | `0.18` | `0.05...0.5` | `0.05` – `0.5` (`0.01`) | `"{v*100:0}%"` (e.g. `18%`) |
| `RingGlow` | `Double` | `0.25` | `0.0...1.0` | `0` – `1` (`0.05`) | `"{v*100:0}%"` (e.g. `25%`) |
| `SparkCount` | `Int` | `12` | `4...32` | `4` – `32` (`1`) | `"{v}"` (e.g. `12`) |
| `SparkSize` | `Double` | `2.0` | `0.5...6.0` | `0.5` – `6` (`0.5`) | `"{v:0.#} px"` (e.g. `2 px`) |
| `ContactFlash` | `Double` | `0.5` | `0.0...1.0` | `0` – `1` (`0.05`) | `"{v*100:0}%"` (e.g. `50%`) |

*(Setting `RingGlow` or `ContactFlash` to `0` disables that component.)*

#### Shared Appearance Settings Used by Both Effects
| Property | Default | Model Clamp | UI Slider Min–Max (Step) |
| :--- | :--- | :--- | :--- |
| `Size` (Spread) | `16.0` | `4...48` | `4` – `24` (`1`) |
| `Duration` | `0.50` s | `0.15...1.0` | `0.15` – `1.0` (`0.025`) |
| `Opacity` | `0.20` | `0.05...1.0` | `0.05` – `1.0` (`0.05`) |
| `Thickness` | `3.0` px | `1...10` | `1` – `10` (`0.5`) |
| `Color` | White (`#FFFFFFFF`) | RGBA | 8 presets + color picker |

---

### 3. Per-Click State & Lifecycle

From [RippleAnimation.cs](file:///C:/Users/drewg/bin/exe/wipple/Core/RippleAnimation.cs#L8-L26), [RippleScene.cs](file:///C:/Users/drewg/bin/exe/wipple/Core/RippleScene.cs#L5-L46), and [RippleWindowsManager.cs](file:///C:/Users/drewg/bin/exe/wipple/Core/RippleWindowsManager.cs#L115-L123):

- **Immutable Snapshot**: On mouse-down, all settings are copied into an immutable `RippleAppearance` value type so active animations never jump if the user drags a slider mid-animation.
- **Seed Generation**: Each accepted click increments a monotonic `UInt32` counter (`++_rippleSeed`) and stores it on the `RippleInstance`. This makes each `SparkleBurst` click visually unique yet 100% deterministic across every frame of that click's lifetime (zero RNG state or heap allocations during rendering).
- **Bounds / Extent**: Maximum half-size (radius from click center) needed to contain any primitive (including halo stroke and particles) at any `progress`:
  ```swift
  extent = (appearance.size + max(appearance.thickness * 3, appearance.sparkSize) + 4) * dpi
  ```
- **Capacity**: Scene holds at most `32` concurrent `RippleInstance`s (FIFO drop-oldest on overflow), and each click evaluates to at most `MaxPrimitives = 40` circles (`32` sparks + `1` flash = `33` max).
- **Expiration**: Active while `0 <= progress < 1`, where `progress = (nowMs - startedMs) / durationMs`.

---

### 4. Exact Animation Math & Draw Order

Everything lives in [RippleAnimation.Evaluate](file:///C:/Users/drewg/bin/exe/wipple/Core/RippleAnimation.cs#L28-L97). Every visual element is a single primitive:
```swift
struct RippleCircle {
    var center: SIMD2<Float>   // Offset relative to click origin
    var radius: Float
    var stroke: Float          // > 0: stroked ring (centered on radius); == 0: filled disc
    var color: SIMD4<Float>    // RGBA in 0...1
}
```

#### Shared Curves (for `progress` $p \in [0, 1)$)
- **Quadratic fade-out**: $\text{fade} = (1 - p)^2$
- **Cubic ease-out**: $\text{ease} = 1 - (1 - p)^3$
- **Target radius**: $R = \text{size} \times \text{dpi}$
- **Primitive alpha helper (`Add`)**: Skip if `radius <= 0` or `alpha <= 0`. Otherwise:
  $$\text{finalColor} = (r, g, b,\; a \times \text{opacity} \times \text{clamp}(\text{alpha}, 0, 1))$$

#### A. Ripple Ring (`RippleStyle.RippleRing`)
Drawn in this exact back-to-front order (2 primitives before `echoDelay`, 3 after, plus optional flash):

1. **Primary Radius & Thinning Stroke**:
   - $r = R \times (0.12 + 0.88 \times \text{ease})$
   - $\text{stroke} = \text{thickness} \times \text{dpi} \times (1 - 0.75 \times \text{ease})$
2. **Soft Outer Halo**:
   - `center`: `(0, 0)`, `radius`: $r$, `stroke`: $\text{stroke} \times 3$, `alpha`: $\text{fade} \times \text{ringGlow}$
3. **Primary Ring**:
   - `center`: `(0, 0)`, `radius`: $r$, `stroke`: $\text{stroke}$, `alpha`: $\text{fade}$
4. **Delayed Echo Ring** (only when $p > \text{echoDelay}$):
   - $\text{echo} = \dfrac{p - \text{echoDelay}}{1 - \text{echoDelay}}$
   - $\text{echoR} = R \times 0.72 \times (1 - (1 - \text{echo})^3)$
   - `center`: `(0, 0)`, `radius`: $\text{echoR}$, `stroke`: $\text{stroke} \times 0.65$, `alpha`: $(1 - \text{echo})^2 \times 0.55$

#### B. Sparkle Burst (`RippleStyle.SparkleBurst`)
For `i` in `0 ..< sparkCount` (all filled discs, `stroke = 0`):

1. **Deterministic Hash** (Murmur3-style 32-bit finalizer — use wrapping operators `&+`, `&*` in Swift):
   ```swift
   func hash(_ input: UInt32) -> UInt32 {
       var x = input
       x ^= x >> 16
       x &*= 0x7feb352d
       x ^= x >> 15
       x &*= 0x846ca68b
       return x ^ (x >> 16)
   }
   let h = hash(seed &+ UInt32(i) &* 747796405)
   ```
2. **Per-Particle Jitter & Geometry**:
   - `jitter = Float(h & 0xFFFF) / 65535.0` (low 16 bits, $[0, 1]$)
   - `distRand = Float(h >> 16) / 65535.0` (high 16 bits, $[0, 1]$)
   - `angle = (2 * .pi) * (Float(i) + jitter * 0.65) / Float(sparkCount)`
   - `travel = R * (0.55 + 0.45 * distRand) * ease`
   - `center = SIMD2(cos(angle), sin(angle)) * travel`
   - `particleRadius = sparkSize * dpi * (0.65 + 0.35 * jitter) * (1 - 0.65 * p)`
   - `stroke = 0` (filled circle), `alpha = fade`

#### C. Contact Flash (Shared by BOTH `RippleRing` and `SparkleBurst`)
Appended **last** (drawn on top) when $p < 0.25$ and `contactFlash > 0`:
- `flash = 1 - p * 4`
- `center = (0, 0)`
- `radius = min(size * 0.22, 4.0) * dpi`
- `stroke = 0` (filled disc)
- `color = (1, 1, 1, appearance.color.a * opacity * contactFlash * flash * flash)` *(always pure white RGB, inheriting the configured color's alpha channel)*

---

### 5. Rendering & macOS/Swift Porting Notes

From [DirectCompositionOverlay.cs](file:///C:/Users/drewg/bin/exe/wipple/Core/DirectCompositionOverlay.cs#L210-L239):
- **Simple Draw Loop**: Each frame clears to transparent `(0, 0, 0, 0)` and draws each `RippleCircle` in order with standard source-over alpha blending (no special blend modes or blur shaders—the "glow" on `RippleRing` is simply the 3×-width lower-alpha stroke drawn behind the main ring).
- **Stroke vs. Fill**: `stroke > 0` calls `DrawEllipse` (centered stroke of width `stroke`); `stroke == 0` calls `FillEllipse`.
- **Coordinate / DPI Scaling on macOS**: Windows multiplies by `dpi = monitorDpi / 96.0` because Direct2D renders in physical pixels here. If your macOS renderer draws in **points** (Core Graphics `CGContext`, `CALayer`, or SwiftUI `Canvas`), pass `dpi = 1.0`—AppKit/Core Graphics handles Retina `backingScaleFactor` automatically. If you render into a pixel-sized Metal texture, pass `dpi = Float(screen.backingScaleFactor)`.
- **No Allocations / Main-Thread Safety**: Because `Evaluate` is pure math over value types, you can run it directly inside a `CVDisplayLink` / `CADisplayLink` callback or SwiftUI `TimelineView` / `Canvas` with zero allocations.
