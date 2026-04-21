//
//  DisplayObserver.swift
//  vignette
//

import AppKit
import Foundation

/// Debouncing is handled by the owner; this forwards `NSApplication.didChangeScreenParametersNotification`.
final class DisplayObserver {
    private var token: NSObjectProtocol?

    init(onChange: @escaping @Sendable () -> Void) {
        token = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { _ in
            onChange()
        }
    }

    deinit {
        if let token {
            NotificationCenter.default.removeObserver(token)
        }
    }
}
