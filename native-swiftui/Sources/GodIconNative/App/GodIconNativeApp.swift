import SwiftUI

@main
struct GodIconNativeApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var store = IconLibraryStore()
    @AppStorage("appearance") private var appearance = "system"
    @AppStorage("gridIconSize") private var gridIconSize = IconGridMetrics.defaultSize
    @AppStorage(LookSwitcher.monoKey) private var isMono = false
    @AppStorage("showInspector") private var showInspector = true
    @AppStorage(IconGridGuide.defaultsKey) private var showsIconGrid = false

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .quietScrollBars()
                .preferredColorScheme(colorScheme)
                .foregroundStyle(IconTheme.text)
                .tint(IconTheme.accent)
                // Below 980 pt the sidebar folds away, below 760 the inspector
                // (ContentView), so the grid always keeps room.
                .frame(minWidth: 640, minHeight: 560)
                .task {
                    appDelegate.store = store
                    await store.reload()
                }
        }
        // A real, empty unified toolbar: macOS places the traffic lights at 26, 26.
        .windowToolbarStyle(.unified(showsTitle: false))
        .commands {
            SidebarCommands()
            appCommands
        }

        Settings {
            // One size for every tab (settings.pane 480 x 440, under the tab strip).
            SettingsView()
                .environmentObject(store)
                .preferredColorScheme(colorScheme)
                .foregroundStyle(IconTheme.text)
                // Here the tint mostly colours text (menus, Change…): the link,
                // since the light accent on the paper is 2.2 : 1.
                .tint(IconTheme.link)
                .background(WindowPaper())
                .quietScrollBars()
                .frame(width: 480, height: 440)
        }

        Window("About iconzzz", id: "about") {
            AboutView()
                .environmentObject(store)
                .preferredColorScheme(colorScheme)
                .foregroundStyle(IconTheme.text)
                // Here the tint mostly colours text (menus, Change…): the link,
                // since the light accent on the paper is 2.2 : 1.
                .tint(IconTheme.link)
                .background(WindowPaper())
                .frame(width: 480)
        }
        .windowResizability(.contentSize)
        .windowStyle(.hiddenTitleBar)
        .restorationBehavior(.disabled)
    }

    // MARK: - Menu bar
    //
    // Everything lands in a standard menu: no second View menu, no New Window
    // for an app with one window. Window tabbing is turned off in AppDelegate,
    // which is what removes the tab items from View.
    //
    // Shortcuts follow Apple's standard ones (HIG › Keyboards): ⌘I, ⌘E and
    // ⌘P belong to Get Info, Use Selection for Find and Print, so Import is
    // ⇧⌘I as in Photos, Export ⇧⌘E, and Copy Path ⌥⌘C as Finder's Copy as
    // Pathname. The full list is in ShortcutsView (⌘?).

    @CommandsBuilder
    private var appCommands: some Commands {
        CommandGroup(replacing: .appInfo) {
            AboutMenuItem()
        }

        // File: New Window makes no sense for a single-library window, and the
        // empty save/print placeholders only leave stray separators behind.
        CommandGroup(replacing: .newItem) {
            Button("Import Images") {
                post(.importImages)
            }
            .keyboardShortcut("i", modifiers: [.command, .shift])

            Button("New Collection") {
                post(.newCollection)
            }
            .keyboardShortcut("n", modifiers: [.command, .shift])

            Button(newCollectionWithSelectionTitle) {
                NotificationCenter.default.post(name: .newCollection, object: store.orderedSelectedIDs)
            }
            .keyboardShortcut("n", modifiers: [.command, .option])
            .disabled(store.orderedSelectedIDs.isEmpty)

            Button("Rename Collection") {
                post(.renameCurrentCollection)
            }
            .disabled(store.currentCollection == nil)

            Button("Delete Collection") {
                if let collection = store.currentCollection { store.deleteCollection(collection.id) }
            }
            .disabled(store.currentCollection == nil)
        }

        // Close/Close All live in .saveItem, so that group stays; only the
        // empty print placeholder goes.
        CommandGroup(replacing: .printItem) { }

        // Undo, Copy, Paste and Select All mean the usual thing while you type
        // in a field, and act on the icons everywhere else.
        CommandGroup(replacing: .undoRedo) {
            Button("Undo") {
                // In a field with typing to take back, the field's own undo;
                // otherwise the icons' (a click on the name at the top of the
                // inspector leaves the cursor there, and ⌘Z then did nothing:
                // Kika, build 132).
                if KeyboardRouter.isEditingTextNow, KeyboardRouter.textUndoIsWanted {
                    KeyboardRouter.forward(Selector(("undo:")))
                } else {
                    post(.undoLastAction)
                }
            }
            .keyboardShortcut("z", modifiers: [.command])

            Button("Redo") {
                // Redo is for typing. The icons keep one step of Undo and no
                // Redo, so outside a field it says so instead of doing nothing.
                if KeyboardRouter.isEditingTextNow {
                    KeyboardRouter.forward(Selector(("redo:")))
                } else {
                    store.statusText = "Nothing to redo. ⌘Z undoes the last change, one step."
                }
            }
            .keyboardShortcut("z", modifiers: [.command, .shift])
        }

        CommandGroup(replacing: .pasteboard) {
            Button("Cut") {
                KeyboardRouter.forward(#selector(NSText.cut(_:)))
            }
            .keyboardShortcut("x", modifiers: [.command])

            Button("Copy") {
                if KeyboardRouter.isEditingTextNow {
                    KeyboardRouter.forward(#selector(NSText.copy(_:)))
                } else {
                    store.copySelectedIcons()
                }
            }
            .keyboardShortcut("c", modifiers: [.command])

            Button("Copy Output Path") {
                post(.copySelectedIconPath)
            }
            .keyboardShortcut("c", modifiers: [.command, .option])
            .disabled(store.selectedItem == nil)

            Button("Copy Colours") {
                post(.copySelectedColors)
            }
            .disabled(store.selectedItem == nil)

            Button("Paste") {
                if KeyboardRouter.isEditingTextNow {
                    KeyboardRouter.forward(#selector(NSText.paste(_:)))
                } else {
                    Task { await store.pasteImages() }
                }
            }
            .keyboardShortcut("v", modifiers: [.command])

            Button("Select All") {
                if KeyboardRouter.isEditingTextNow {
                    KeyboardRouter.forward(#selector(NSText.selectAll(_:)))
                } else {
                    store.selectAllVisible()
                }
            }
            .keyboardShortcut("a", modifiers: [.command])
        }

        // The standard Find items drive a text view's find bar, which this
        // app has none of; its own two searches take their place.
        CommandGroup(replacing: .textEditing) {
            Menu("Find") {
                Button("Find Icon") {
                    post(.focusSearch)
                }
                .keyboardShortcut("f", modifiers: [.command])

                Button("Clear Colour Filter") {
                    store.colorQuery = nil
                }
                .disabled(store.colorQuery == nil)
            }
        }

        // View: the real one. Library filter, grid size, appearance.
        CommandGroup(before: .toolbar) {
            Toggle("Active", isOn: filterBinding(.active))
                .keyboardShortcut("1", modifiers: [.command])
            Toggle("All Icons", isOn: filterBinding(.all))
                .keyboardShortcut("2", modifiers: [.command])
            Toggle("Used", isOn: filterBinding(.used))
                .keyboardShortcut("3", modifiers: [.command])

            Divider()

            Button("Make Icons Larger") {
                gridIconSize = min(IconGridMetrics.maximumSize, gridIconSize + IconGridMetrics.sizeStep)
            }
            .keyboardShortcut("+", modifiers: [.command])

            Button("Make Icons Smaller") {
                gridIconSize = max(IconGridMetrics.minimumSize, gridIconSize - IconGridMetrics.sizeStep)
            }
            .keyboardShortcut("-", modifiers: [.command])

            Button("Actual Size") {
                gridIconSize = IconGridMetrics.defaultSize
            }
            .keyboardShortcut("0", modifiers: [.command])

            Divider()

            Button(showInspector ? "Hide Inspector" : "Show Inspector") {
                post(.toggleInspector)
            }
            .keyboardShortcut("i", modifiers: [.command, .option])

            Divider()

            Button("Reload Library") {
                Task { await store.reload() }
            }
            .keyboardShortcut("r", modifiers: [.command])

            // Space does the same thing anywhere outside a text field — this is
            // here so the shortcut is discoverable and still works while typing.
            Button(lookMenuTitle) {
                post(.toggleAppearance)
            }
            .keyboardShortcut("l", modifiers: [.command, .option])

            Toggle("Show Icon Grid", isOn: $showsIconGrid)
                .keyboardShortcut("g", modifiers: [.command, .option])

            Divider()
        }

        CommandMenu("Icon") {
            Button("Save Crop") {
                post(.saveSelectedCrop)
            }
            .keyboardShortcut("s", modifiers: [.command])
            // The crop belongs to one icon; with several selected there is
            // nothing to save (it would re-save the first and clear Undo).
            .disabled(store.selectedItem == nil || store.selectedIDs.count > 1)

            Button("Reset Crop") {
                post(.resetSelectedCrop)
            }
            .keyboardShortcut("r", modifiers: [.command, .option])
            .disabled(store.selectedItem == nil || store.selectedItem?.hasComposerDocument == true)

            Button("Start Over from Imported Original") {
                post(.startOverFromOriginal)
            }
            .disabled(!store.canStartOverFromImportedOriginal)

            Button("Remove Background") {
                post(.removeBackground)
            }
            .disabled(!store.canRemoveBackground)

            // Hidden on a Mac that can never run Apple Intelligence.
            if RenameSuggestionService.availability.isPossible {
            Divider()

            Button(suggestNameTitle, systemImage: AppSymbol.appleIntelligence) {
                post(.suggestSelectedName)
            }
            .keyboardShortcut("n", modifiers: [.command, .control])
            .disabled(store.selectedItem == nil || store.isSuggestingName)

            Button(renameSelectedTitle, systemImage: AppSymbol.appleIntelligence) {
                post(.renameSelectedWithAI)
            }
            .keyboardShortcut("r", modifiers: [.command, .control])
            .disabled(store.selectedIDs.isEmpty || store.isSuggestingName || store.isNamingLibrary)

            Button(store.isNamingLibrary ? "Stop Naming Library" : "Name Library with Apple Intelligence", systemImage: AppSymbol.appleIntelligence) {
                post(.nameLibraryWithAI)
            }
            .disabled(!store.isNamingLibrary && !RenameSuggestionService.availability.isReady)

            // Enabled whenever this Mac could run it: without Apple
            // Intelligence on, a click says why in the window's top line.
            Button(store.isTaggingLibrary ? "Stop Tagging Library" : "Tag Library with Apple Intelligence", systemImage: AppSymbol.appleIntelligence) {
                // Starting asks first, with a time estimate (ContentView).
                if store.isTaggingLibrary { store.stopLibraryTagging() } else { post(.tagLibraryWithAI) }
            }
            .disabled(store.isNamingLibrary)
            }

            Divider()

            Button("Open in Icon Composer") {
                post(.openInIconComposer)
            }
            .keyboardShortcut("o", modifiers: [.command])
            .disabled(store.selectedItem == nil || !IconComposerService.isAvailable || store.isRenderingComposer)

            Divider()

            Button(store.actionItems.count > 1 ? "Add Tag to \(store.actionItems.count) Icons…" : "Add Tag…") {
                post(.addTag)
            }
            .keyboardShortcut("t", modifiers: [.command, .option])
            .disabled(store.actionItems.isEmpty)

            Button(store.allUsed(store.actionItems) ? "Mark Active" : "Mark Used") {
                let items = store.actionItems
                Task { await store.setUsed(items, to: !store.allUsed(items)) }
            }
            .disabled(store.actionItems.isEmpty)

            Menu("Add to Collection") {
                ForEach(store.collections) { collection in
                    Button(collection.name) {
                        store.addIcons(store.orderedSelectedIDs, to: collection.id)
                    }
                    .disabled(store.selection == .collection(collection.id))
                }
                if !store.collections.isEmpty { Divider() }
                Button(newCollectionWithSelectionTitle) {
                    NotificationCenter.default.post(name: .newCollection, object: store.orderedSelectedIDs)
                }
            }
            .disabled(store.orderedSelectedIDs.isEmpty)

            Divider()

            Button("Export Icon Set") {
                post(.exportSelectedIcon)
            }
            .keyboardShortcut("e", modifiers: [.command, .shift])
            .disabled(store.selectedItem == nil || store.selectedIDs.count > 1)

            Button("Show in Finder") {
                post(.revealSelectedIcon)
            }
            .keyboardShortcut("r", modifiers: [.command, .shift])
            .disabled(store.selectedItem == nil)

            Divider()

            // Inside a collection ⌘⌫ only takes icons out of it, as in Photos'
            // albums; the icons stay in the library.
            if let collection = store.currentCollection {
                Button("Remove from \u{201C}\(collection.name)\u{201D}") {
                    store.removeSelectionFromCurrentCollection()
                }
                .keyboardShortcut(.delete, modifiers: [.command])
                .disabled(store.selectedIDs.isEmpty)
            }

            // With several selected, all of them go, after one question
            // that says how many.
            Button(store.actionItems.count > 1 ? "Move \(store.actionItems.count) Icons to Trash" : "Move to Trash") {
                post(.trashSelectedIcon)
            }
            .keyboardShortcut(.delete, modifiers: store.currentCollection == nil ? [.command] : [.command, .option])
            .disabled(store.actionItems.isEmpty)
        }

        // No help book ships with this app; Help holds the shortcut list.
        CommandGroup(replacing: .help) {
            Button("Keyboard Shortcuts") {
                post(.showShortcuts)
            }
            .keyboardShortcut("?", modifiers: [.command])

            Button("What's New in iconzzz") {
                post(.showWhatsNew)
            }
            .disabled(WhatsNew.notes(for: WhatsNew.currentVersion) == nil)
        }
    }

    /// Names the look Space will switch to, so the shortcut explains itself.
    private var lookMenuTitle: String {
        let current: IconLook = isMono ? .mono : (LookSwitcher.isDarkNow ? .dark : .standard)
        let next = LookSwitcher.next(after: current, hasMono: store.selectedItem?.hasComposerDocument == true)
        return "Switch to \(next.rawValue)"
    }

    private var suggestNameTitle: String {
        RenameSuggestionService.availability.isReady
            ? "Suggest Name with Apple Intelligence"
            : "Suggest Name"
    }

    private var newCollectionWithSelectionTitle: String {
        let count = store.orderedSelectedIDs.count
        return count > 1 ? "New Collection with \(count) Icons" : "New Collection with Selection"
    }

    private var renameSelectedTitle: String {
        let count = store.selectedIDs.count
        return count > 1 ? "Rename \(count) Icons with Apple Intelligence" : "Rename with Apple Intelligence"
    }

    private func post(_ name: Notification.Name) {
        NotificationCenter.default.post(name: name, object: nil)
    }

    private func filterBinding(_ filter: LibraryFilter) -> Binding<Bool> {
        Binding {
            store.selection == filter
        } set: { isOn in
            if isOn { store.selection = filter }
        }
    }

    private var colorScheme: ColorScheme? {
        switch appearance {
        case "light":
            .light
        case "dark":
            .dark
        default:
            nil
        }
    }
}

/// Opens the About window; a view so it can reach `openWindow`.
private struct AboutMenuItem: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("About iconzzz") {
            openWindow(id: "about")
        }
    }
}
