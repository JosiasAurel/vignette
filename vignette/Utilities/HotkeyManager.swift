//
//  HotkeyManager.swift
//  vignette
//

import AppKit
import Foundation

/// Global shortcuts via `NSEvent.addGlobalMonitorForEvents` — requires **Accessibility** for the global path; local monitoring still applies while the app is active.
@MainActor
final class HotkeyManager {
    private var globalMonitor: Any?
    private var localMonitor: Any?

    /// - ctrl+option+O: toggle overlay
    /// - ctrl+option+C: toggle click-through
    /// - ctrl+option+E: cycle effect
    /// - ctrl+option+↑ / ↓: intensity
    func start(settings: OverlaySettings, overlayManager: OverlayWindowManager, onAccessibilityUnavailable: @escaping () -> Void) {
        stop()

        let mask: NSEvent.EventTypeMask = [.keyDown]
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] event in
            guard let self else { return }
            Task { @MainActor in
                self.process(event: event, settings: settings, overlayManager: overlayManager)
            }
        }
        if globalMonitor == nil {
            onAccessibilityUnavailable()
        }

        localMonitor = NSEvent.addLocalMonitorForEvents(matching: mask) { [weak self] event in
            guard let self else { return event }
            Task { @MainActor in
                self.process(event: event, settings: settings, overlayManager: overlayManager)
            }
            return event
        }
    }

    func stop() {
        if let globalMonitor {
            NSEvent.removeMonitor(globalMonitor)
        }
        globalMonitor = nil
        if let localMonitor {
            NSEvent.removeMonitor(localMonitor)
        }
        localMonitor = nil
    }

    private func process(event: NSEvent, settings: OverlaySettings, overlayManager: OverlayWindowManager) {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        guard flags.contains([.control, .option]) else { return }

        switch event.keyCode {
        case 31: // O
            settings.isEnabled.toggle()
        case 8: // C
            settings.isClickThrough.toggle()
        case 14: // E
            let all = ShaderEffect.allCases
            if let idx = all.firstIndex(of: settings.selectedEffect) {
                settings.selectedEffect = all[(idx + 1) % all.count]
            }
        case 126: // Up
            settings.intensity = min(1.0, settings.intensity + 0.05)
        case 125: // Down
            settings.intensity = max(0.0, settings.intensity - 0.05)
        default:
            return
        }
        overlayManager.refresh()
    }
}
