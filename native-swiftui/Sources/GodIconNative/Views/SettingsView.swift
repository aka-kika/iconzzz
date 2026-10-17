import SwiftUI

/// General (where the library is, import), Library (its folders and data),
/// Appearance (light/dark, Mono tint), Icon Composer, About.
struct SettingsView: View {
    var body: some View {
        TabView {
            GeneralSettingsView()
                .tabItem { Label("General", systemImage: "gearshape") }
            LibrarySettingsView()
                .tabItem { Label("Library", systemImage: "folder") }
            AppearanceSettingsView()
                .tabItem { Label("Appearance", systemImage: "circle.lefthalf.filled") }
            ComposerSettingsView()
                .tabItem { Label("Icon Composer", systemImage: "square.3.layers.3d") }
            ScrollView {
                AboutView()
            }
            .tabItem { Label("About", systemImage: "info.circle") }
        }
        .padding(.top, 8)
    }
}
