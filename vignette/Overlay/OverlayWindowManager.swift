//
//  OverlayWindowManager.swift
//  vignette
//

import AppKit
import Combine
import Foundation
import Metal
import MetalKit

extension NSScreen {
    var vignetteDisplayID: UInt32 {
        guard let num = deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
            return 0
        }
        return num.uint32Value
    }
}

@MainActor
final class OverlayWindowManager: ObservableObject {
    /// Required explicitly: no `@Published` properties on this type.
    let objectWillChange = ObservableObjectPublisher()

    private let settings: OverlaySettings
    private var cancellables = Set<AnyCancellable>()
    private var overlays: [UInt32: ScreenOverlay] = [:]
    private var displayObserver: DisplayObserver?
    private var rebuildWorkItem: DispatchWorkItem?

    private struct ScreenOverlay {
        let screen: NSScreen
        let panel: OverlayPanel
        let mtkView: MTKView
        let metalRenderer: OverlayRenderer
    }

    init(settings: OverlaySettings) {
        self.settings = settings
        settings.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                DispatchQueue.main.async {
                    self?.syncFromSettings()
                }
            }
            .store(in: &cancellables)

        displayObserver = DisplayObserver { [weak self] in
            /// The handler is `@Sendable` / nonisolated even when the notification uses `queue: .main`.
            /// Hop explicitly to the main executor so `scheduleRebuildOverlays()` is called on the main actor.
            DispatchQueue.main.async { [weak self] in
                self?.scheduleRebuildOverlays()
            }
        }

        syncFromSettings()
    }

    private func scheduleRebuildOverlays() {
        rebuildWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.rebuildOverlays()
        }
        rebuildWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12, execute: work)
    }

    private func visibleScreens() -> [NSScreen] {
        let all = NSScreen.screens
        let blocked = settings.disabledDisplayIDs
        if blocked.isEmpty { return all }
        return all.filter { !blocked.contains($0.vignetteDisplayID) }
    }

    func rebuildOverlays() {
        tearDownOverlays()
        guard settings.isEnabled else { return }
        guard let device = MTLCreateSystemDefaultDevice() else { return }

        let pipelineState: MTLRenderPipelineState
        do {
            pipelineState = try OverlayMetalPipeline.renderPipelineState(device: device)
        } catch {
            assertionFailure("Metal pipeline build failed: \(error)")
            return
        }

        for screen in visibleScreens() {
            let displayID = screen.vignetteDisplayID
            guard displayID != 0 else { continue }

            let panel = OverlayPanel(screen: screen)
            let logicalSize = screen.frame.size
            let container = OverlayRootView(frame: NSRect(origin: .zero, size: logicalSize))
            container.wantsLayer = true
            container.layer?.isOpaque = false

            let mtkView = MTKView(frame: container.bounds, device: device)
            mtkView.autoresizingMask = [.width, .height]

            let metalRenderer = OverlayRenderer(device: device, mtkView: mtkView, pipelineState: pipelineState)

            container.addSubview(mtkView)

            panel.contentView = container
            panel.apply(screen: screen)
            panel.ignoresMouseEvents = settings.isClickThrough
            panel.alphaValue = 1

            metalRenderer.apply(uniforms: makeUniforms(for: mtkView))

            if settings.isEnabled {
                panel.orderFrontRegardless()
            }

            overlays[displayID] = ScreenOverlay(
                screen: screen,
                panel: panel,
                mtkView: mtkView,
                metalRenderer: metalRenderer
            )
        }
    }

    private func tearDownOverlays() {
        for pair in overlays.values {
            pair.panel.orderOut(nil)
            pair.panel.contentView = nil
        }
        overlays.removeAll()
    }

    private func syncFromSettings() {
        if !settings.isEnabled {
            for o in overlays.values {
                o.mtkView.isPaused = true
                o.panel.orderOut(nil)
            }
            return
        }

        if overlays.isEmpty {
            rebuildOverlays()
        } else {
            let wanted = Set(visibleScreens().map(\.vignetteDisplayID))
            let have = Set(overlays.keys)
            if wanted != have {
                rebuildOverlays()
                return
            }

            for (id, o) in overlays {
                guard let screen = NSScreen.screens.first(where: { $0.vignetteDisplayID == id }) else {
                    scheduleRebuildOverlays()
                    return
                }
                o.panel.apply(screen: screen)
                o.panel.ignoresMouseEvents = settings.isClickThrough
                o.mtkView.isPaused = false
                o.metalRenderer.apply(uniforms: makeUniforms(for: o.mtkView))
                o.panel.orderFrontRegardless()
            }
        }

        syncPausedStates()
    }

    private func syncPausedStates() {
        for o in overlays.values {
            o.mtkView.isPaused = !settings.isEnabled
        }
    }

    private func makeUniforms(for mtkView: MTKView) -> ShaderUniforms {
        var u = ShaderUniforms()
        u.intensity = settings.intensity
        u.speed = settings.speed
        u.effectIndex = UInt32(settings.selectedEffect.rawValue)
        let size = mtkView.drawableSize
        u.resolution = SIMD2(Float(size.width), Float(size.height))
        return u
    }

    func refresh() {
        syncFromSettings()
    }
}
