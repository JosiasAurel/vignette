//
//  vignetteApp.swift
//  vignette
//

import AppKit
import SwiftUI

@main
struct vignetteApp: App {
    @StateObject private var appModel = AppContainer()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(appModel)
        }
        .defaultSize(width: 440, height: 560)

        MenuBarExtra("Vignette", systemImage: "circle.hexagongrid.fill") {
            Button("Toggle overlay") {
                appModel.settings.isEnabled.toggle()
            }
            .keyboardShortcut("o", modifiers: [.control, .option])

            Toggle(
                "Click-through",
                isOn: Binding(
                    get: { appModel.settings.isClickThrough },
                    set: { appModel.settings.isClickThrough = $0 }
                )
            )
            .toggleStyle(.automatic)

            Menu {
                Picker(
                    "Style",
                    selection: Binding(
                        get: { appModel.settings.selectedEffect },
                        set: { appModel.settings.selectedEffect = $0 }
                    )
                ) {
                    ForEach(ShaderEffect.allCases) { effect in
                        Text(effect.menuBarTitle).tag(effect)
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } label: {
                Text("Style: \(appModel.settings.selectedEffect.menuBarTitle)")
            }

            Divider()

            Button("Settings…") {
                NSApp.activate(ignoringOtherApps: true)
                NSApp.windows.first { $0.isVisible }?.makeKeyAndOrderFront(nil)
            }
            .keyboardShortcut(",", modifiers: [.command])

            Divider()

            Button("Quit") {
                NSApp.terminate(nil)
            }
            .keyboardShortcut("q", modifiers: [.command])
        }
    }
}
