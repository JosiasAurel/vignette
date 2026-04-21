# Vignette

**Vignette** is a small macOS app that draws a **real-time, GPU-composited overlay** on top of your desktop—tint, vignette, CRT-style treatment, dither, glitch accents, or film-style grain. It runs in **one Metal pass per display**, stays out of the way when you want it, and is built for people who work late or just like a calmer, more cinematic screen.

- **True overlay** — not a full-screen “dimmer” window that steals the whole screen: effects blend over whatever you are doing, per pixel.
- **Per-display** — one independent overlay for each display; turn the effect off for specific screens (e.g. a shared projector).
- **Menu bar and settings** — control from the main window, the menu bar extra, or keyboard shortcuts.
- **Click-through (optional)** — by default, mouse events pass to the windows below so the overlay is visual-only until you need to interact with the app.

---

## What you can do

| Area | What it does |
|------|----------------|
| **Enable overlay** | Turn the effect on or off without quitting. |
| **Style** | Pick from the built-in looks (vignette, amber night, CRT variants, sepia, cool dim, dither, chromatic glitch, film grain, …). |
| **Intensity** | How strong the effect is (0–100%). |
| **Animation speed** | How fast time-based parts of the shader move (0–3×). |
| **Displays** | Enable or skip each display by name and ID. |
| **Click-through** | If on, the overlay does not receive mouse input. |
| **Open at login** | Register with the system to start when you log in (via SMAppService). |

---

## Built-in looks (overview)

- **Vignette** — Soft cinematic falloff and subtle animated color in the frame.
- **90s Amber** — Warm phosphor / night-light friendly tint with scanline-style modulation.
- **CRT (color) / CRT + 90s amber** — Curved “tube” geometry, glass falloff, scanlines, aperture-style grille, and animated flicker.
- **Green phosphor terminal** — Same CRT base with a matrix-style green cast.
- **Sepia film** — Photochemical warmth and gentle variation.
- **Cool night dim** — Slightly pulls cool tones for a calmer late-night look.
- **Ordered dither** — Packed 4×4 Bayer–style banding and posterized procedural color.
- **Chromatic glitch (cool)** — Intermittent RGB-split bursts in random regions of the screen.
- **Film grain** — Procedural, time-varying grain that moves across the field (no screen capture; grain is generated in the shader).

Exact wording in the app may evolve; the **Style** menu is the source of truth.

---

## Keyboard shortcuts

Global shortcuts use **Control + Option** plus a key. They are implemented with `NSEvent` monitoring; for **global** shortcuts (while another app is focused), **Accessibility** must be enabled for Vignette under **System Settings → Privacy & Security → Accessibility**.

| Shortcut | Action |
|----------|--------|
| **Control + Option + O** | Toggle overlay (also in the menu bar) |
| **Control + Option + C** | Toggle click-through |
| **Control + Option + E** | Next effect |
| **Control + Option + ↑ / ↓** | Increase / decrease intensity |

From the **menu bar extra**, you can also use **⌘,** for Settings and **⌘Q** to quit (standard menu bar behavior).

---

## Requirements

- **macOS 15.7** or later (see `MACOSX_DEPLOYMENT_TARGET` in the Xcode project).
- A **Metal**-capable Mac (the default for current hardware).
- The app is **self-contained** for rendering: it does not upload your screen as a texture for the main effects; shaders are **procedural** and composited with premultiplied alpha for correct transparency.

---

## Build from source

1. Open **`vignette.xcodeproj`** in Xcode.
2. Select the **vignette** scheme and a **My Mac** destination.
3. **Product → Run** (⌘R).

The overlay appears on your connected displays; use the main settings window to tune or disable the effect.

**Bundle ID** (as set in the project): `dev.josiasw.vignette`.

---

## How it is put together (short)

- **SwiftUI** for the main settings window, **AppKit** for `NSPanel`-based, borderless, full-screen-auxiliary **overlay** windows (one per active display you did not disable).
- **Metal + MetalKit** — a single `MTKView` per overlay, a tiny vertex stage (full-screen triangle), and a **fragment** shader with one path per `ShaderEffect` index.
- **Blending** is configured for **premultiplied** output so subtle effects and grain do not get accidentally crushed by a second alpha multiply.
- **Display** changes are observed and overlay geometry is **debounced** so plugging monitors in or out does not thrash the UI.

For day-to-day use you do not need to know any of this—run the app, pick a look, and adjust intensity to taste.

---

## Project layout (high level)

| Path | Role |
|------|------|
| `vignette/vignetteApp.swift` | App entry, main window, menu bar extra |
| `vignette/ContentView.swift` | Settings form |
| `vignette/App/OverlaySettings.swift` | Effect enum and `@Published` settings |
| `vignette/Overlay/` | `OverlayWindowManager`, `OverlayPanel` |
| `vignette/Metal/` | `Shaders.metal`, `OverlayRenderer`, pipeline, uniforms |
| `vignette/Utilities/` | Hotkeys, display observation, launch at login |

---

## Troubleshooting

- **Shortcuts do not work in other apps** — Grant **Accessibility** for Vignette (see above). Local shortcuts may still work when Vignette is frontmost.
- **Effect missing on one display** — Check the **Displays** section: that display may be excluded, or a rebuild may be needed after sleep/plug; toggling the overlay or exclusion often refreshes.
- **Performance** — While the overlay is **enabled**, each included display runs a continuous 60 fps Metal presentation by design. Turn the overlay off, lower **Intensity**, or use a calmer effect if you need to save power.

---

*Vignette is meant to be a light, local utility: no network requirement for core behavior, and your desktop content is not sent off-device for the built-in shader effects.*
