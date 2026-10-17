import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var keyMonitor: Any?
    /// Set by the app on launch, so keys can act on the library.
    weak var store: IconLibraryStore?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        MonoTint.refresh()

        // Space, the arrows, Return and Escape — see KeyboardRouter.
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            KeyboardRouter.handle(event, store: self?.store)
        }

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleWindowDidBecomeMain(_:)),
            name: NSWindow.didBecomeMainNotification,
            object: nil
        )

        // SwiftUI leaves a separator behind for every command group it emits,
        // including the ones we empty out, so File opens with a double rule and
        // a trailing one. Tidy right before the menu is drawn — SwiftUI rebuilds
        // the menus whenever command state changes, so doing it once is not enough.
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleMenuWillOpen(_:)),
            name: NSMenu.didBeginTrackingNotification,
            object: nil
        )

        DispatchQueue.main.async {
            NSApp.windows.forEach(self.configureWindowChrome)
        }
    }

    /// The Mac's icon tint may have changed in System Settings meanwhile.
    func applicationDidBecomeActive(_ notification: Notification) {
        MonoTint.refresh()
    }

    @objc private func handleMenuWillOpen(_ notification: Notification) {
        guard let menu = notification.object as? NSMenu, menu === NSApp.mainMenu else { return }
        // SwiftUI repopulates each submenu in menuNeedsUpdate, which runs after
        // this notification — so the tidy is queued to land just behind it.
        // Menu tracking spins the run loop in .eventTracking, where this runs.
        DispatchQueue.main.async {
            menu.items.compactMap(\.submenu).forEach(Self.removeRedundantSeparators)
        }
    }

    /// Drops leading, trailing and repeated separators from a menu.
    private static func removeRedundantSeparators(in menu: NSMenu) {
        var previousWasSeparator = true // treat the top of the menu as one
        for item in menu.items {
            guard item.isSeparatorItem else {
                previousWasSeparator = false
                continue
            }
            if previousWasSeparator {
                menu.removeItem(item)
            } else {
                previousWasSeparator = true
            }
        }
        if let last = menu.items.last, last.isSeparatorItem {
            menu.removeItem(last)
        }
    }

    @objc private func handleWindowDidBecomeMain(_ notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }
        configureWindowChrome(window)
    }

    private func configureWindowChrome(_ window: NSWindow) {
        if window.title == "About iconzzz" {
            // Like every Mac About window: close only.
            window.styleMask.remove([.miniaturizable, .resizable])
            window.standardWindowButton(.zoomButton)?.isHidden = true
            window.standardWindowButton(.miniaturizeButton)?.isHidden = true
        }
        // The library window's frame (sidebar, toolbar, title and subtitle)
        // is the standard one SwiftUI's split view draws; nothing to change.
        // One library, one window. Turning tabbing off is what keeps Show Tab
        // Bar / Show All Tabs and the Window-menu tab items out of the menus.
        window.tabbingMode = .disallowed
    }
}
