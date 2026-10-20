import AppKit

/// Where the library lives, and setting it up.
///
/// The folder is a saved setting, written only when you pick one in
/// Settings › General. With nothing saved, iconzzz uses the library the build
/// points at (ICON_CROPPER_ROOT, for a development build) when it exists, and
/// otherwise ~/Pictures/iconzzz. Either way the folder structure is created if
/// it is missing.
///
/// ICON_CROPPER_ROOT given on the command line beats the saved setting, so a
/// test run against a scratch library never opens the real one. The copy the
/// build bakes into Info.plist does not: it is only the build's default.
enum LibraryLocation {
    static let key = "libraryRoot"

    /// Every folder a library needs. Created on launch when missing.
    static let folders = [
        "collection", "output", "done", "input", "export",
        "icon-composer", "originals", "backups/metadata", "backups/renames",
    ]

    static var defaultURL: URL {
        FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("iconzzz", isDirectory: true)
    }

    /// The library to open, first match wins: a test library given on the
    /// command line, the saved folder, the build's folder, a library next to a
    /// development build, the default.
    static func resolve() -> URL {
        let fm = FileManager.default
        let environment = ProcessInfo.processInfo.environment["ICON_CROPPER_ROOT"]
            .flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0, isDirectory: true) }
        let baked = (Bundle.main.object(forInfoDictionaryKey: "LSEnvironment") as? [String: String])?["ICON_CROPPER_ROOT"]
        // A test library from the command line is used even when it does not
        // exist yet: prepare() creates it. Falling back here would open, and
        // change, the real library instead.
        if let environment, environment.standardizedFileURL.path != baked.map({ URL(fileURLWithPath: $0).standardizedFileURL.path }) {
            return environment
        }
        if let saved = UserDefaults.standard.string(forKey: key) {
            return URL(fileURLWithPath: saved, isDirectory: true)
        }
        // The build's folder only when a library is already there, so a build
        // from a fresh clone does not turn the source folder into the library.
        if let environment, isLibrary(environment) {
            return environment
        }
        let bundle = Bundle.main.bundleURL
        if bundle.path.contains("/native-swiftui/dist/") {
            let root = bundle.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            if isLibrary(root) { return root }
        }
        let current = URL(fileURLWithPath: fm.currentDirectoryPath)
        let devRoot = current.lastPathComponent == "native-swiftui" ? current.deletingLastPathComponent() : current
        if isLibrary(devRoot) { return devRoot }
        return defaultURL
    }

    /// True when `url` is the folder saved in Settings › General, which was a
    /// library when it was picked.
    static func isSavedLocation(_ url: URL) -> Bool {
        guard let saved = UserDefaults.standard.string(forKey: key) else { return false }
        return URL(fileURLWithPath: saved).standardizedFileURL.path == url.standardizedFileURL.path
    }

    /// True when the folder already holds an iconzzz library.
    static func isLibrary(_ url: URL) -> Bool {
        let fm = FileManager.default
        return fm.fileExists(atPath: url.appendingPathComponent("icons.meta.json").path)
            || fm.fileExists(atPath: url.appendingPathComponent("collection").path)
    }

    /// Creates whatever folders are missing. Never saves the location: a test
    /// run must not become the library the next normal launch opens.
    static func prepare(_ root: URL) {
        let fm = FileManager.default
        for folder in folders {
            try? fm.createDirectory(at: root.appendingPathComponent(folder, isDirectory: true), withIntermediateDirectories: true)
        }
    }

    // MARK: - Changing it

    /// Asks for a folder, explains what will happen, then restarts into it.
    /// Nothing is moved: the current library stays where it is.
    @MainActor
    static func chooseNewLocation(current: URL) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = current.deletingLastPathComponent()
        panel.prompt = "Use Folder"
        panel.message = "Choose a folder with an iconzzz library, or an empty folder for a new one."
        guard panel.runModal() == .OK, let url = panel.url, url.standardizedFileURL != current.standardizedFileURL else { return }

        let alert = NSAlert()
        if isLibrary(url) {
            alert.messageText = "Open the library in “\(url.lastPathComponent)”?"
            alert.informativeText = "iconzzz restarts to open it. The current library stays where it is."
        } else {
            alert.messageText = "Start a new library in “\(url.lastPathComponent)”?"
            alert.informativeText = "iconzzz sets up its folders there and restarts. The current library stays where it is, and you can switch back in Settings › General."
        }
        alert.addButton(withTitle: "Switch and Restart")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }

        prepare(url)
        UserDefaults.standard.set(url.path, forKey: key)
        relaunch()
    }

    @MainActor
    static func relaunch() {
        let path = Bundle.main.bundleURL.path
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/sh")
        task.arguments = ["-c", "sleep 0.6; /usr/bin/open \"$0\"", path]
        try? task.run()
        NSApp.terminate(nil)
    }
}
