import SwiftUI

struct ComposerSettingsView: View {
    @EnvironmentObject private var store: IconLibraryStore
    @AppStorage(IconLibraryStore.splitLayersKey) private var splitLayers = true

    var body: some View {
        Form {
            Section {
                LabeledContent("Icon Composer") {
                    if IconComposerService.isAvailable {
                        HStack(spacing: 8) {
                            Text("Installed").foregroundStyle(.secondary)
                            Button("Open") {
                                if let app = IconComposerService.appURL {
                                    NSWorkspace.shared.openApplication(at: app, configuration: .init())
                                }
                            }
                        }
                    } else {
                        Link("Get Icon Composer", destination: URL(string: "https://developer.apple.com/icon-composer/")!)
                    }
                }
                SettingsPathRow(title: "Documents", url: store.composerURL)
            } footer: {
                Text(IconComposerService.unavailableReason
                     ?? "Icon › Open in Icon Composer (⌘O) turns an icon into a .icon document here. Save it in Icon Composer and iconzzz renders Default, Dark and Mono back into the library.")
            }

            Section {
                Toggle("Split subject and plate", isOn: $splitLayers)
                    .disabled(!IconComposerService.isAvailable)
            } header: {
                Text("New Documents")
            } footer: {
                Text("The subject goes on its own layer. Light mode shows your artwork unchanged; Dark and Mono get a plate they can recolour. Icons without a clear subject stay one layer.")
            }

            MonoTintSection()
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .padding(.horizontal, 20)
        .padding(.bottom, 20) // space.panel, as the sides
    }
}
