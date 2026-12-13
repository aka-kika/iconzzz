import SwiftUI

/// General (open at login, appearance, scroll bars, where the library is,
/// import), Library (its folders and data), Icon Composer (documents, layers,
/// the Mono tint), About. No Appearance tab since 0.9.0: Appearance is a
/// General row and the Mono tint belongs to Icon Composer (Kika, 2026-12-12).
struct SettingsView: View {
    var body: some View {
        TabView {
            GeneralSettingsView()
                .tabItem { Label("General", systemImage: "gearshape") }
            LibrarySettingsView()
                .tabItem { Label("Library", systemImage: "books.vertical") }
            ComposerSettingsView()
                .tabItem { Label("Icon Composer", systemImage: "square.stack.3d.down.right") }
            ScrollView {
                AboutView()
            }
            .tabItem { Label("About", systemImage: "info.circle") }
        }
        .padding(.top, 8)
    }
}
