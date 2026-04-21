//
//  OverlayRootView.swift
//  vignette
//
//  Ensures mouse events reach windows below when the panel has `ignoresMouseEvents == true`.
//  `MTKView` can otherwise participate in hit-testing even when the window is marked click-through.
//

import AppKit

final class OverlayRootView: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let window else { return super.hitTest(point) }
        if window.ignoresMouseEvents {
            return nil
        }
        return super.hitTest(point)
    }
}
