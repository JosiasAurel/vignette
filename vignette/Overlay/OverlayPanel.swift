//
//  OverlayPanel.swift
//  vignette
//

import AppKit

/// Borderless, non-activating panel sized to a single display.
final class OverlayPanel: NSPanel {
    init(screen: NSScreen) {
        let contentRect = screen.frame
        super.init(
            contentRect: contentRect,
            styleMask: [.nonactivatingPanel, .borderless, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = false
        hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        level = .floating
        isMovable = false
        isMovableByWindowBackground = false
        backingType = .buffered

        autorecalculatesKeyViewLoop = false
        becomesKeyOnlyIfNeeded = true
        isExcludedFromWindowsMenu = true

        setFrame(contentRect, display: true)
    }

    override var canBecomeKey: Bool { false }

    override var canBecomeMain: Bool { false }

    func apply(screen: NSScreen) {
        setFrame(screen.frame, display: true)
    }
}
