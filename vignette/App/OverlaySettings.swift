//
//  OverlaySettings.swift
//  vignette
//

import Combine
import Foundation

enum ShaderEffect: Int, CaseIterable, Identifiable, Sendable {
    /// Soft gradient + vignette (original look).
    case vignetteGradient = 0
    /// Warm 90s amber / phosphor tint — easy on eyes; pairs well with Night Shift / Night Light.
    case amberNight90s = 1
    /// Color CRT: scanlines, slot-mask vibe, subtle screen curvature, phosphor tint.
    case crtColor = 2
    /// CRT treatment + amber phosphor — retro terminal on warm glass.
    case crtAmberNight = 3
    /// Phosphor green terminal (classic “matrix” desk vibe).
    case matrixTerminal = 4
    /// Photochemical / paper warmth.
    case sepiaFilm = 5
    /// Slightly dims cool channels — calmer for late nights without heavy color cast.
    case coolNightDim = 6
    /// Ordered 4×4 Bayer dither pattern over a soft base.
    case orderedDither = 7
    /// Chromatic aberration + cool cyan/magenta/blue RGB fringing (data-glitch vibe).
    case glitchCool = 8
    /// Per-pixel animated film grain — monochrome noise texture that makes everything look grainy.
    case filmGrain = 9

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .vignetteGradient: return "Vignette"
        case .amberNight90s: return "90s Amber (night-light friendly)"
        case .crtColor: return "CRT screen"
        case .crtAmberNight: return "CRT + 90s amber"
        case .matrixTerminal: return "Green phosphor terminal"
        case .sepiaFilm: return "Sepia film"
        case .coolNightDim: return "Cool night dim"
        case .orderedDither: return "Ordered dither"
        case .glitchCool: return "Chromatic glitch (cool)"
        case .filmGrain: return "Film grain"
        }
    }

    var subtitle: String {
        switch self {
        case .vignetteGradient: return "Subtle cinematic vignette."
        case .amberNight90s: return "Warm amber glow; complements system night modes."
        case .crtColor: return "Scanlines, aperture grille, barrel distortion."
        case .crtAmberNight: return "Full CRT treatment with amber cast."
        case .matrixTerminal: return "CRT + green phosphor."
        case .sepiaFilm: return "Soft brown photo warmth."
        case .coolNightDim: return "Gentle cool-tone reduction."
        case .orderedDither: return "Packed 4×4 Bayer posterize (moni-dz–style) on animated procedural color."
        case .glitchCool: return "Intermittent violent RGB‑split bursts — magenta / green / cyan slices at random screen locations."
        case .filmGrain: return "Dense high-visibility film grain — fine speckle, organic clumping, and stronger desktop contrast."
        }
    }

    /// Short labels for the menu bar submenu.
    var menuBarTitle: String {
        switch self {
        case .vignetteGradient: return "Vignette"
        case .amberNight90s: return "90s Amber"
        case .crtColor: return "CRT (color)"
        case .crtAmberNight: return "CRT + Amber"
        case .matrixTerminal: return "Green Phosphor"
        case .sepiaFilm: return "Sepia"
        case .coolNightDim: return "Cool night dim"
        case .orderedDither: return "Dither"
        case .glitchCool: return "Chroma glitch"
        case .filmGrain: return "Film grain"
        }
    }
}

@MainActor
final class OverlaySettings: ObservableObject {
    @Published var isEnabled = true
    @Published var intensity: Float = 0.35
    @Published var speed: Float = 1.0
    /// Default on so the desktop stays usable until the user chooses an interactive overlay.
    @Published var isClickThrough = true
    @Published var selectedEffect: ShaderEffect = .amberNight90s
    /// Displays listed here are excluded from the overlay.
    @Published var disabledDisplayIDs: Set<UInt32> = []
    @Published var launchAtLogin = false
}
