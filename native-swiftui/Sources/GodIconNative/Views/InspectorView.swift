import SwiftUI

struct InspectorView: View {
    @EnvironmentObject private var store: IconLibraryStore
    /// The crop and name being edited; watched here only, so moving a slider
    /// or typing a name redraws the inspector and not the grid.
    @ObservedObject var draft: CropDraft
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @State private var isSaving = false
    @State private var saveFeedback: String?
    @AppStorage(LookSwitcher.monoKey) private var isMono = false
    @AppStorage(LookSwitcher.monoStyleKey) private var monoStyleRaw = MonoStyle.tinted.rawValue
    @AppStorage(MonoTint.tagKey) private var tintTag = ""
    @State private var monoImageURL: URL?
    @State private var monoError: String?
    @State private var copiedColors = false
    @FocusState private var isNameFocused: Bool
    @AppStorage(IconGridGuide.defaultsKey) private var showsIconGrid = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // The inspector's title on the traffic lights' row, level with
            // the grid's title (Kika, 13 Dec: the name "above the icon,
            // aligned with the title"): page.title.font, centred on 26.
            titleRow
                .frame(height: IconChrome.titleRowHeight)
                .padding(.leading, 20) // inspector.side
                // Clear of the inspector button (26 from the right, 24 wide).
                .padding(.trailing, IconChrome.inspectorToggleFromRight + IconChrome.buttonSize / 2 + 8)
            // The title row stays put; what scrolls is cut off under it
            // (Kika, build 132: the preview scrolled up over the name).
            panel
                .clipped()
        }
    }

    @ViewBuilder
    private var titleRow: some View {
        let count = store.selectedItems.count
        if count > 1 {
            Text("\(count) Icons Selected")
                .font(.system(size: 22, weight: .semibold))
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else if let item = store.selectedItem {
            HStack(spacing: 8) {
                InlineNameField(
                    name: $draft.name,
                    savedName: item.displayName,
                    isFocused: $isNameFocused,
                    onSubmit: save,
                    fontSize: 22,
                    weight: .semibold
                )
                // The title strip takes clicks as window drags; this hands a
                // click on the name to the field.
                .titlebarClickable { isNameFocused = true }

                // Hidden on a Mac that can never run Apple Intelligence.
                if RenameSuggestionService.availability.isPossible {
                    Button {
                        Task { await store.suggestNameForSelected() }
                    } label: {
                        // Apple's own mark for Apple Intelligence, the same one
                        // the Icon menu's naming items show.
                        Group {
                            if store.isSuggestingName {
                                ProgressView().controlSize(.mini)
                            } else {
                                Image(systemName: AppSymbol.appleIntelligence)
                            }
                        }
                        .frame(width: 16, height: 16)
                    }
                    // A plain symbol in the muted ink, with the hover ground only
                    // (Kika, 2026-12-12: no grey plate).
                    .buttonStyle(PlainSymbolButtonStyle())
                    .disabled(store.isSuggestingName || !namingAvailable)
                    .help(namingHelp)
                    .accessibilityLabel("Suggest Name with Apple Intelligence")
                    .titlebarClickable {
                        guard !store.isSuggestingName, namingAvailable else { return }
                        Task { await store.suggestNameForSelected() }
                    }
                }
            }
        } else {
            Color.clear
        }
    }

    private var panel: some View {
        VStack(alignment: .leading, spacing: 14) {
            if store.selectedItems.count > 1 {
                // Four or more selected show a 2x2 preview; with the AI and tag
                // rows that is taller than a short window, which squeezed the
                // whole split view and left a band under it. Scroll instead,
                // as the one-icon inspector does.
                ViewThatFits(in: .vertical) {
                    ManySelectedInspector()
                    ScrollView {
                        ManySelectedInspector()
                            .padding(20) // inspector.side
                    }
                    .padding(-20)
                }
            } else if let item = store.selectedItem {
                // The preview is a square as wide as the inspector, up to half
                // the inspector's height (never under 160): "way bigger, for
                // the best crop" (Kika, 13 Dec). What does not fit under it
                // scrolls. One build of the content, not two.
                GeometryReader { proxy in
                    let side = min(proxy.size.width, max(Self.previewFloor, proxy.size.height * 0.5))
                    ScrollView {
                        selectedContent(for: item, previewHeight: side)
                            .padding(20) // inspector.side
                    }
                    // No scrollIndicators here: Settings › General › Show
                    // scroll bars decides, as everywhere else (it was always
                    // .automatic, so the inspector showed one with the switch off).
                    .padding(-20)
                }
            } else {
                ContentUnavailableView("Select an Icon", systemImage: "square.grid.2x2", description: Text("Choose an icon to inspect, crop, or export."))
            }
        }
        .padding(20) // inspector.side
        .onChange(of: store.selectedID) {
            saveFeedback = nil
        }
        .task(id: MonoKey(id: store.selectedItem?.id, revision: store.selectedItem?.imageRevision, isMono: isMono, style: monoStyleRaw, isDark: colorScheme == .dark, tint: tintTag)) {
            await loadMonoPreview()
        }
        // Menu commands are handled in ContentView, which is there even
        // while the inspector is hidden; it hands these two over when the
        // inspector is showing, for the Saved feedback and the name field.
        .onReceive(NotificationCenter.default.publisher(for: .inspectorSave)) { _ in
            guard store.selectedItem != nil else { return }
            save()
        }
        .onReceive(NotificationCenter.default.publisher(for: .focusNameField)) { _ in
            isNameFocused = true
        }
    }

    private static let previewFloor: CGFloat = 160

    /// `previewHeight`: the preview's side; nil lets it grow into the free room.
    @ViewBuilder
    private func selectedContent(for item: IconItem, previewHeight: CGFloat?) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            CropStageView(
                item: item,
                crop: $draft.settings,
                cropSourceURL: store.cropSourceURL(for: item),
                styleImageURL: isMono ? monoImageURL : nil
            )
            .frame(minHeight: previewHeight == nil ? Self.previewFloor : nil)
            .frame(height: previewHeight)
            .overlay {
                if store.isRemovingBackground {
                    ProgressView()
                        .controlSize(.small)
                        .accessibilityLabel("Removing the background")
                }
            }
            // No plate: the icon sits straight on the inspector, as large as
            // its width allows; the checkerboard inside the icon shape still
            // shows what is see-through (Kika, 13 Dec: the plate read as a
            // white frame in light mode).
            .contextMenu {
                Button("Save Crop") { save() }
                Button("Reset Crop", action: resetCrop)
                    .disabled(item.hasComposerDocument)
                Divider()
                Toggle("Show Icon Grid", isOn: $showsIconGrid)
                    .disabled(item.hasComposerDocument)
                Button("Open Large") { store.isShowingLargeEditor = true }
                    .disabled(item.hasComposerDocument)
                Divider()
                Button("Copy") { store.copySelectedIcons() }
                Button("Show in Finder") { store.reveal(item) }
            }

            // Both kinds of icon get the same space under the preview, so the
            // preview is the same size either way. The sliders reserve it; for an
            // Icon Composer icon they are invisible (they would do nothing — Save
            // renders from the document) and the style controls sit in their place.
            cropControls
                .opacity(item.hasComposerDocument ? 0 : 1)
                .disabled(item.hasComposerDocument)
                .accessibilityHidden(item.hasComposerDocument)
                .overlay {
                    // An overlay gets exactly the sliders' size, so the style
                    // controls can centre in it without changing the layout.
                    if item.hasComposerDocument {
                        composerControls
                    }
                }

            // Hers in the ink, Apple Intelligence's and the file name's muted.
            TagListView(item: item)

            Button {
                save()
            } label: {
                Label(isSaving ? "Saving" : "Save", systemImage: isSaving ? "clock" : "square.and.arrow.down")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(ProminentButtonStyle())
            .disabled(isSaving)

            HStack(spacing: 8) {
                if let saveFeedback {
                    Text(saveFeedback)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .transition(.opacity)
                } else {
                    colorSwatches(for: item)
                }

                Spacer()

                Button("Reset Crop", action: resetCrop)
                    .buttonStyle(.plain)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .opacity(item.hasComposerDocument ? 0 : 1)
                    .disabled(item.hasComposerDocument)
            }
            // The chips' height even while "Saved" shows in their place, so
            // nothing below jumps; and as much room above as below.
            .frame(minHeight: 28)
            .padding(.top, 4)

            // 14 over and under (inspector.divider): the stack's own spacing.
            Divider()

            VStack(spacing: 2) {
                if store.hasCurrentExport(item) {
                    InspectorCopyRow(title: "Copy Export Path") {
                        store.copyExportPath(item)
                    }
                } else {
                    InspectorActionRow(title: "Export Icon Set", systemImage: "square.and.arrow.up") {
                        Task { await store.export(item) }
                    }
                }
                InspectorActionRow(
                    title: item.hasComposerDocument ? "Edit in Icon Composer" : "Open in Icon Composer",
                    systemImage: "square.stack.3d.down.right"
                ) {
                    Task { await store.openInIconComposer(item) }
                }
                .disabled(!IconComposerService.isAvailable || store.isRenderingComposer)
                .help(IconComposerService.unavailableReason
                      ?? "Saving in Icon Composer updates this icon here, in light and dark.")

                if !item.hasComposerDocument {
                    InspectorActionRow(
                        title: store.isRemovingBackground ? "Removing Background…" : "Remove Background",
                        systemImage: "app.background.dotted"
                    ) {
                        Task { await store.removeBackgroundFromSelected() }
                    }
                    .disabled(!store.canRemoveBackground)
                    .help("Cut the icon out of its background, on this Mac. Save keeps it; Undo or Start Over brings the old picture back.")
                }

                InspectorCopyRow(title: "Copy Path") {
                    store.copyPath(item)
                }
                InspectorActionRow(title: "Show in Finder", systemImage: "folder") {
                    store.reveal(item)
                }
                InspectorActionRow(
                    title: item.isUsed ? "Mark Active" : "Mark Used",
                    systemImage: item.isUsed ? "circle" : "checkmark.circle"
                ) {
                    Task { await store.toggleUsed(item) }
                }

                Divider()
                    .padding(.vertical, 12) // + the rows' 2 = 14

                InspectorActionRow(title: "Move to Trash", systemImage: "trash", role: .destructive) {
                    store.requestTrash(item)
                }
                .disabled(store.selectedIDs.count > 1)
            }

            Spacer()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The icon's main colours. A click searches for icons whose main colour
    /// is exactly that one — the only place an exact colour search starts.
    @ViewBuilder
    private func colorSwatches(for item: IconItem) -> some View {
        let all = ColorIndex.distinct(store.colorProfiles[item.id] ?? [])
        // A narrow inspector shows the biggest colours only, rather than
        // squeezing the chips or Reset Crop.
        ViewThatFits(in: .horizontal) {
            swatchRow(Array(all), item: item)
            swatchRow(Array(all.prefix(4)), item: item)
            swatchRow(Array(all.prefix(3)), item: item)
        }
    }

    private func swatchRow(_ swatches: [ColorSwatch], item: IconItem) -> some View {
        HStack(spacing: 8) {
            // The chips sit on the same neutral grey as the preview.
            HStack(spacing: 6) {
            ForEach(swatches, id: \.hex) { swatch in
                Button {
                    store.searchExactly(swatch)
                } label: {
                    // Rounded squares, like colour chips: big enough to read
                    // the colour, small enough to sit on one line.
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(Color(hex: swatch.hex))
                        .frame(width: 28, height: 28)
                        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(.primary.opacity(0.15), lineWidth: 1))
                        .overlay {
                            if case .precise(let active) = store.colorQuery, active.hex == swatch.hex {
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .stroke(IconTheme.accent, lineWidth: 2)
                                    .padding(-3)
                            }
                        }
                }
                .buttonStyle(.plain)
                .help("Find icons in exactly this colour (\(Int((swatch.weight * 100).rounded()))% of this icon)")
                .accessibilityLabel("Find icons in this colour")
            }

            }
            .padding(4)
            .background {
                if !swatches.isEmpty {
                    RoundedRectangle(cornerRadius: 9, style: .continuous).fill(IconTheme.iconGround) // radius.card
                }
            }

            if !swatches.isEmpty {
                Button {
                    store.copyColors(of: item)
                    copiedColors = true
                    Task {
                        try? await Task.sleep(for: .seconds(1.4))
                        copiedColors = false
                    }
                } label: {
                    Image(systemName: copiedColors ? "checkmark" : "doc.on.doc")
                        // The size of the inspector's other bare symbols.
                        .font(.system(size: 14))
                        .foregroundStyle(.secondary)
                        .frame(width: 20, height: 28)
                        .contentTransition(.symbolEffect(.replace))
                }
                .buttonStyle(.plain)
                .padding(.leading, 2)
                .help("Copy these colours as hex codes")
                .accessibilityLabel("Copy colours")
            }
        }
    }

    private var cropControls: some View {
        CropSliders(draft: draft)
    }

    private var composerControls: some View {
        VStack(spacing: 10) {
            // Default / Dark / Mono is in the toolbar: it changes how every
            // icon looks. Mono's versions stay here, next to the icon.
            // Always there, so nothing shifts when Space reaches Mono — faded
            // until Mono is on. Picking one from here switches to Mono in that
            // style: one click instead of two.
            FillingSegmentedControl(
                options: MonoStyle.allCases.map { ($0.rawValue, $0) },
                selection: monoStyleBinding,
                controlSize: .small
            )
            .opacity(isMono ? 1 : 0.4)
            .animation(.easeOut(duration: isMono ? 0.12 : 0.22), value: isMono)
            .accessibilityLabel("Mono style")
            .accessibilityHint(isMono ? "" : "Switches to Mono")

            Label("Shape and layers live in Icon Composer", systemImage: "square.stack.3d.down.right")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)

            if let monoError {
                Text(monoError)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var monoStyleBinding: Binding<MonoStyle> {
        Binding {
            MonoStyle(rawValue: monoStyleRaw) ?? .tinted
        } set: { style in
            monoStyleRaw = style.rawValue
            if !isMono {
                LookSwitcher.apply(.mono)
            }
        }
    }

    /// Renders the Mono look off the main thread. Default and Dark need nothing:
    /// their images already sit in the output folder.
    private func loadMonoPreview() async {
        monoError = nil
        guard isMono,
              let item = store.selectedItem,
              let document = item.composerDocumentURL else {
            monoImageURL = nil
            return
        }
        let rendition = (MonoStyle(rawValue: monoStyleRaw) ?? .tinted).rendition(isDark: colorScheme == .dark)
        do {
            let url = try await Task.detached(priority: .userInitiated) {
                try IconComposerService().preview(of: document, rendition: rendition)
            }.value
            guard !Task.isCancelled else { return }
            monoImageURL = url
        } catch {
            monoImageURL = nil
            monoError = error.localizedDescription
        }
    }

    private var namingAvailable: Bool {
        RenameSuggestionService.availability.isReady
    }

    private var namingHelp: String {
        RenameSuggestionService.availability.explanation ?? "Name this icon from what it looks like, on-device."
    }

    private func resetCrop() {
        store.resetSelectedCrop()
    }

    private func save() {
        isSaving = true
        saveFeedback = nil

        Task {
            let didSave = await store.saveSelectedCrop()
            isSaving = false

            guard didSave else {
                withOptionalAnimation {
                    saveFeedback = store.statusText
                }
                return
            }
            withOptionalAnimation {
                saveFeedback = "Saved"
            }

            try? await Task.sleep(for: .seconds(1.2))
            withOptionalAnimation {
                saveFeedback = nil
            }
        }
    }

    private func withOptionalAnimation(_ updates: @escaping () -> Void) {
        if reduceMotion {
            updates()
        } else {
            withAnimation(.easeOut(duration: 0.18), updates)
        }
    }
}

struct InspectorActionRow: View {
    let title: String
    let systemImage: String
    var role: ButtonRole? = nil
    let action: () -> Void

    var body: some View {
        Button(role: role, action: action) {
            InspectorRowLabel(title: title, systemImage: systemImage, isDestructive: role == .destructive)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }
}

/// A copy row that says it copied, where the click was: a check in the
/// accent and "Copied" for 1.4 s (Design Ops, hover.copy.done; Kika, 13 Dec:
/// "there is no indicator for copy").
struct InspectorCopyRow: View {
    let title: String
    let action: () -> Void
    @State private var copied = false
    @State private var resetTask: Task<Void, Never>?

    var body: some View {
        Button {
            action()
            copied = true
            resetTask?.cancel()
            resetTask = Task {
                try? await Task.sleep(for: .seconds(1.4))
                if !Task.isCancelled { copied = false }
            }
        } label: {
            InspectorRowLabel(
                title: copied ? "Copied" : title,
                systemImage: copied ? "checkmark" : "doc.on.doc",
                symbolTint: copied ? IconTheme.accent : nil
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(copied ? "Copied" : title)
    }
}

/// One line of the inspector's action list: a symbol, the title, and the
/// row's hover wash (color only, quick in and slower out).
struct InspectorRowLabel: View {
    let title: String
    let systemImage: String
    var isDestructive = false
    /// The symbol's colour when it says something (a copy's check).
    var symbolTint: Color? = nil
    var trailingSymbol: String? = nil
    @State private var isHovering = false
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: systemImage)
                .font(.system(size: 14.5, weight: .light))
                .frame(width: 18)
                .foregroundStyle(isDestructive ? Color.red : (symbolTint ?? Color.secondary))
                .accessibilityHidden(true)
            Text(title)
                .font(.system(size: 12.5))
                .foregroundStyle(isDestructive ? Color.red : Color.primary)
            Spacer()
            if let trailingSymbol {
                Image(systemName: trailingSymbol)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 28)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(isHovering && isEnabled ? Color.primary.opacity(0.05) : Color.clear)
        )
        .contentShape(Rectangle())
        .onHover { inside in
            withAnimation(.easeOut(duration: inside ? 0.12 : 0.22)) { isHovering = inside }
        }
    }
}

/// Everything the Mono preview depends on; a change to any of it re-renders.
private struct MonoKey: Equatable {
    let id: String?
    let revision: String?
    let isMono: Bool
    let style: String
    let isDark: Bool
    let tint: String
}

/// The icon's name as plain text on the inspector's paper, editable in place
/// (Kika, 2026-12-12: "no box and no frame around the name"). A click or Tab
/// puts the cursor in; Return saves; Escape puts the saved name back. While
/// editing, a 1 pt underline in the line mix; on hover, the manual's row
/// hover ground. At rest a long name truncates in the middle, whole in help.
private struct InlineNameField: View {
    @Binding var name: String
    let savedName: String
    var isFocused: FocusState<Bool>.Binding
    let onSubmit: () -> Void
    var fontSize: CGFloat = 16 // type.field
    var weight: Font.Weight = .regular
    @State private var isHovering = false

    var body: some View {
        let editing = isFocused.wrappedValue
        TextField("Name", text: $name)
            .textFieldStyle(.plain)
            .font(.system(size: fontSize, weight: weight))
            // At rest the field's own text is clear and the same name shows
            // over it, truncated in the middle. The field itself stays (zero
            // opacity would drop it from clicks, Tab and VoiceOver).
            .foregroundStyle(editing ? IconTheme.ink : Color.clear)
            .focused(isFocused)
            .onSubmit(onSubmit)
            .onExitCommand {
                name = savedName
                isFocused.wrappedValue = false
            }
            .overlay(alignment: .leading) {
                if !editing {
                    Text(name.isEmpty ? "Name" : name)
                        .font(.system(size: fontSize, weight: weight))
                        .foregroundStyle(name.isEmpty ? IconTheme.faint : IconTheme.ink)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .padding(.vertical, 4)
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(IconTheme.line)
                    .frame(height: 1)
                    .opacity(editing ? 1 : 0)
            }
            .background {
                RoundedRectangle(cornerRadius: 6, style: .continuous) // hover.row.radius
                    .fill(IconTheme.ink.opacity(isHovering && !editing ? 0.05 : 0)) // hover.row
                    .padding(.horizontal, -6)
            }
            .contentShape(Rectangle())
            .onHover { inside in
                withAnimation(.easeOut(duration: inside ? 0.12 : 0.22)) { isHovering = inside }
            }
            .help(name)
            .accessibilityLabel("Name")
    }
}

/// A bare symbol button: the muted ink, a soft ground under the pointer.
struct PlainSymbolButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14))
            .foregroundStyle(isHovering ? IconTheme.ink : IconTheme.muted)
            .frame(width: 26, height: 26)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(IconTheme.ink.opacity(isHovering && isEnabled ? 0.05 : 0))
            )
            .opacity(isEnabled ? 1 : 0.45)
            .contentShape(Rectangle())
            .onHover { inside in
                withAnimation(.easeOut(duration: inside ? 0.12 : 0.22)) { isHovering = inside }
            }
    }
}
