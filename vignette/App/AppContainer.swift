//
//  AppContainer.swift
//  vignette
//

import Combine
import Foundation

@MainActor
final class AppContainer: ObservableObject {
    /// Required explicitly: `ObservableObject` only synthesizes this for `@Published` members.
    let objectWillChange = ObservableObjectPublisher()

    /// Must be `var` so SwiftUI can form bindings like `$appModel.settings.isEnabled` through the container.
    var settings: OverlaySettings
    let overlayManager: OverlayWindowManager
    let hotkeyManager = HotkeyManager()

    private var cancellables = Set<AnyCancellable>()

    init() {
        let settings = OverlaySettings()
        self.settings = settings
        self.overlayManager = OverlayWindowManager(settings: settings)

        settings.objectWillChange
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)
    }
}
