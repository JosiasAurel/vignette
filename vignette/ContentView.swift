//
//  ContentView.swift
//  vignette
//

import AppKit
import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var appModel: AppContainer
    @State private var accessibilityNoticeDismissed = false
    @State private var launchLoginError: String?
    @State private var didRegisterHotkeys = false

    var body: some View {
        Form {
            Section {
                Toggle("Enable overlay", isOn: $appModel.settings.isEnabled)
                Toggle("Click-through (ignore mouse)", isOn: $appModel.settings.isClickThrough)
            }

            Section("Effect") {
                Picker("Style", selection: $appModel.settings.selectedEffect) {
                    ForEach(ShaderEffect.allCases) { effect in
                        Text(effect.title).tag(effect)
                    }
                }
                .pickerStyle(.menu)
                Text(appModel.settings.selectedEffect.subtitle)
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                VStack(alignment: .leading) {
                    Text("Intensity: \(Int(appModel.settings.intensity * 100))%")
                    Slider(value: $appModel.settings.intensity, in: 0 ... 1)
                }
                VStack(alignment: .leading) {
                    Text("Animation speed: \(String(format: "%.2f", appModel.settings.speed))×")
                    Slider(value: $appModel.settings.speed, in: 0 ... 3)
                }
            }

            Section("Displays") {
                Text("Turn a display off to exclude it from the shader overlay.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                ForEach(NSScreen.screens, id: \.vignetteDisplayID) { screen in
                    let id = screen.vignetteDisplayID
                    if id != 0 {
                        Toggle(isOn: displayBinding(for: id)) {
                            VStack(alignment: .leading) {
                                Text(screen.localizedName)
                                Text("ID \(id)")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }

            Section("Startup") {
                Toggle("Open at login", isOn: $appModel.settings.launchAtLogin)
                    .onChange(of: appModel.settings.launchAtLogin) { _, newValue in
                        do {
                            try LaunchAtLogin.setEnabled(newValue)
                            appModel.settings.launchAtLogin = LaunchAtLogin.isEnabled
                        } catch {
                            launchLoginError = error.localizedDescription
                            appModel.settings.launchAtLogin = LaunchAtLogin.isEnabled
                        }
                    }
            }

            Section("Shortcuts") {
                Text("Control–Option–O: toggle • C: click-through • E: next effect • ↑↓: intensity")
                    .font(.footnote)
                if !accessibilityNoticeDismissed {
                    Text("Global shortcuts need Accessibility enabled for this app in System Settings → Privacy & Security.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Button("Dismiss") {
                        accessibilityNoticeDismissed = true
                    }
                    .buttonStyle(.borderless)
                }
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 420, minHeight: 520)
        .onAppear {
            appModel.settings.launchAtLogin = LaunchAtLogin.isEnabled
            guard !didRegisterHotkeys else { return }
            didRegisterHotkeys = true
            appModel.hotkeyManager.start(
                settings: appModel.settings,
                overlayManager: appModel.overlayManager
            ) {
                accessibilityNoticeDismissed = false
            }
        }
        .alert("Launch at login", isPresented: Binding(
            get: { launchLoginError != nil },
            set: { if !$0 { launchLoginError = nil } }
        )) {
            Button("OK", role: .cancel) { launchLoginError = nil }
        } message: {
            Text(launchLoginError ?? "")
        }
    }

    private func displayBinding(for id: UInt32) -> Binding<Bool> {
        Binding(
            get: {
                !appModel.settings.disabledDisplayIDs.contains(id)
            },
            set: { newValue in
                if newValue {
                    appModel.settings.disabledDisplayIDs.remove(id)
                } else {
                    appModel.settings.disabledDisplayIDs.insert(id)
                }
                appModel.overlayManager.refresh()
            }
        )
    }
}

#Preview {
    Text("Open the Vignette scheme for a live preview.")
        .padding()
}
