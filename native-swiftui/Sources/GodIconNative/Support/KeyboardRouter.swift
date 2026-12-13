import AppKit

/// The keys that act on the library without a menu item: Space, the arrows
/// (Shift-arrows grow the selection), Return, Delete and Escape — and ⌘?,
/// which the system would otherwise take. None
/// of them fire while you type in a field (the search field included), while
/// a control that uses the key has focus, or while a sheet or alert is up.
/// With the sidebar list focused only Space and Esc get through, so the
/// arrows never move in two places at once.
@MainActor
enum KeyboardRouter {
    /// ⌘? or ⌘/, by the character the layout types.
    static func opensShortcuts(modifiers: NSEvent.ModifierFlags, characters: String?) -> Bool {
        modifiers.contains(.command) && !modifiers.contains(.option) && !modifiers.contains(.control)
            && ["?", "/"].contains(characters ?? "")
    }

    static func handle(_ event: NSEvent, store: IconLibraryStore?) -> NSEvent? {
        let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])

        // ⌘? — macOS would open the Help menu's search; here it opens the
        // shortcut list instead, which is the help this app has. ⌘/ too: it is
        // the same key, and easy to press without Shift. Matched by the
        // character, never the key code: code 44 is "-" on a German keyboard,
        // where ⌘- makes the icons smaller.
        if Self.opensShortcuts(modifiers: modifiers, characters: event.charactersIgnoringModifiers) {
            post(.showShortcuts)
            return nil
        }

        // Alerts, sheets and other windows (Settings, About) keep every key.
        // Shift counts only on the arrows, where it grows the selection.
        let isArrow = (123...126).contains(event.keyCode)
        guard modifiers.isEmpty || (modifiers == .shift && isArrow),
              let window = event.window,
              window.attachedSheet == nil,
              NSApp.modalWindow == nil,
              window === NSApp.mainWindow,
              isLibraryWindow(window) else { return event }

        // While the shortcut list is up, Esc closes it and the other plain
        // keys do nothing — they would act on the grid hidden behind it.
        if let store, store.isShowingShortcuts {
            if event.keyCode == 53 || event.keyCode == 36 || event.keyCode == 76 {
                store.isShowingShortcuts = false
            }
            return nil
        }

        guard !isEditingText(in: window) else { return event }

        // The large crop editor: Space and Esc close it, Return saves. Other
        // plain keys go to its sliders when one has focus, never to the grid
        // hidden behind it.
        if let store, store.isShowingLargeEditor {
            switch event.keyCode {
            case 49, 53: store.isShowingLargeEditor = false
            case 36, 76: post(.saveSelectedCrop)
            default: return window.firstResponder is NSControl ? event : nil
            }
            return nil
        }

        // The sidebar list keeps its own arrows and Return (moving between
        // rows), so only Space and Esc reach the library from there. Other
        // controls with focus (a slider, a picker) keep every key.
        if window.firstResponder is NSTableView {
            guard event.keyCode == 49 || event.keyCode == 53 else { return event }
        } else if window.firstResponder is NSControl {
            return event
        }

        if modifiers == .shift {
            let step = store?.gridColumnCount ?? 1
            switch event.keyCode {
            case 123: store?.extendSelection(by: -1)
            case 124: store?.extendSelection(by: 1)
            case 125: store?.extendSelection(by: step)
            default: store?.extendSelection(by: -step)
            }
            return nil
        }

        switch event.keyCode {
        case 51, 117: // Delete, Forward Delete — as ⌘⌫, but it always asks.
            guard let store, !store.actionItems.isEmpty else { return event }
            if store.currentCollection != nil {
                // In a collection it only takes icons out, as in Photos' albums.
                store.removeSelectionFromCurrentCollection()
            } else {
                NotificationCenter.default.post(name: .trashSelectedIcon, object: true)
            }
            return nil
        case 49: // Space — the selected icon large, to crop (Kika, 13 Dec).
            if let store, let item = store.selectedItem, !item.hasComposerDocument, store.selectedItems.count == 1 {
                store.isShowingLargeEditor = true
            }
            return nil
        case 123: // ←
            store?.moveSelection(by: -1)
            return nil
        case 124: // →
            store?.moveSelection(by: 1)
            return nil
        case 125: // ↓
            store?.moveSelection(by: store?.gridColumnCount ?? 1)
            return nil
        case 126: // ↑
            store?.moveSelection(by: -(store?.gridColumnCount ?? 1))
            return nil
        case 36, 76: // Return — edit the name, like Finder.
            guard store?.selectedItem != nil else { return event }
            post(.editName)
            return nil
        case 53: // Escape — clear the colour, then the search.
            return closeFilter(store: store) ? nil : event
        default:
            return event
        }
    }

    /// Clears the colour filter, or else the search text; false when neither
    /// was on.
    static func closeFilter(store: IconLibraryStore?) -> Bool {
        guard let store else { return false }
        if store.colorQuery != nil {
            store.colorQuery = nil
            return true
        }
        if !store.searchText.isEmpty {
            store.searchText = ""
            return true
        }
        return false
    }

    /// True when the keystroke belongs to a field the user is typing in.
    static func isEditingText(in window: NSWindow?) -> Bool {
        switch window?.firstResponder {
        case let textView as NSTextView:
            // Selectable text (About, a path in Settings) counts while some
            // of it is selected, so ⌘C copies the text, not the icon.
            return textView.isEditable || textView.selectedRange().length > 0
        case is NSText, is NSTextField:
            return true
        default:
            return false
        }
    }

    /// For Edit-menu commands that mean one thing in a text field and another
    /// on the grid (Copy, Paste, Select All, Undo). In About and Settings
    /// they always belong to that window, never to the icons.
    static var isEditingTextNow: Bool {
        guard let window = NSApp.keyWindow else { return false }
        return !isLibraryWindow(window) || isEditingText(in: window)
    }

    /// The library window, not About or Settings. Both of those can become
    /// the main window too, so being main is not enough.
    static func isLibraryWindow(_ window: NSWindow) -> Bool {
        let identifier = window.identifier?.rawValue ?? ""
        return identifier != "about" && !identifier.localizedCaseInsensitiveContains("settings")
    }

    /// ⌘Z belongs to the text: in About or Settings always, in the library
    /// window only while the field has typing to take back.
    static var textUndoIsWanted: Bool {
        guard let window = NSApp.keyWindow else { return false }
        guard isLibraryWindow(window) else { return true }
        return window.firstResponder?.undoManager?.canUndo == true
    }

    /// Hands a standard action (copy:, paste:…) to whatever has focus.
    static func forward(_ action: Selector) {
        NSApp.sendAction(action, to: nil, from: nil)
    }

    private static func post(_ name: Notification.Name) {
        NotificationCenter.default.post(name: name, object: nil)
    }
}
