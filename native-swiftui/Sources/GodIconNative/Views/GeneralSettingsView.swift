import ServiceManagement
import SwiftUI

struct GeneralSettingsView: View {
    @AppStorage(ScrollBars.key) private var showScrollBars = false
    @State private var opensAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?

    var body: some View {
        Form {
            // The manual's General rows first: Open at login, Appearance, Show scroll bars.
            Section {
                Toggle("Open at login", isOn: Binding(get: { opensAtLogin }, set: setOpensAtLogin))
                AppearanceRow()
                Toggle("Show scroll bars", isOn: $showScrollBars)
            } footer: {
                if let loginError {
                    Text(loginError)
                }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .padding(.horizontal, 20)
        .padding(.bottom, 20) // space.panel, as the sides
    }

    private func setOpensAtLogin(_ on: Bool) {
        do {
            if on {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            loginError = nil
        } catch {
            loginError = "Could not change it: \(error.localizedDescription)"
        }
        opensAtLogin = SMAppService.mainApp.status == .enabled
    }
}
