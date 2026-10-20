import SwiftUI

struct InspectorView: View {
    @EnvironmentObject private var store: IconLibraryStore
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

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let item = store.selectedItem {
                selectedContent(for: item)
            } else {
                ContentUnavailableView("Select an Icon", systemImage: "square.grid.2x2", description: Text("Choose an icon to inspect, crop, or export."))
            }
        }
        .padding(18)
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

    @ViewBuilder
    private func selectedContent(for item: IconItem) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            CropStageView(
                item: item,
                crop: $store.cropSettings,
                cropSourceURL: store.cropSourceURL(for: item),
                styleImageURL: isMono ? monoImageURL : nil
            )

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

            HStack(spacing: 8) {
                TextField("Name", text: $store.cropDraftName)
                    .textFieldStyle(.roundedBorder)
                    .focused($isNameFocused)
                    .onSubmit { save() }

                Button {
                    Task { await store.suggestNameForSelected() }
                } label: {
                    Image(systemName: store.isSuggestingName ? "ellipsis" : "sparkles")
                        .frame(width: 16)
                }
                .buttonStyle(.bordered)
                .disabled(store.isSuggestingName || !namingAvailable)
                .help(namingHelp)
            }

            Button {
                save()
            } label: {
                Label(isSaving ? "Saving" : "Save", systemImage: isSaving ? "clock" : "square.and.arrow.down")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(isSaving)

            HStack(spacing: 8) {
                if let saveFeedback {
                    Text(saveFeedback)
                        .font(.caption)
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

            Divider()
                .padding(.vertical, 6)

            VStack(spacing: 1) {
                if store.hasCurrentExport(item) {
                    InspectorActionRow(title: "Copy Export Path", systemImage: "doc.on.doc") {
                        store.copyExportPath(item)
                    }
                } else {
                    InspectorActionRow(title: "Export Icon Set…", systemImage: "square.and.arrow.up") {
                        Task { await store.export(item) }
                    }
                }
                InspectorActionRow(
                    title: item.hasComposerDocument ? "Edit in Icon Composer" : "Open in Icon Composer",
                    systemImage: "square.stack.3d.up"
                ) {
                    Task { await store.openInIconComposer(item) }
                }
                .disabled(!IconComposerService.isAvailable || store.isRenderingComposer)
                .help(IconComposerService.unavailableReason
                      ?? "Saving in Icon Composer updates this icon here, in light and dark.")

                InspectorActionRow(title: "Copy Path", systemImage: "doc.on.doc") {
                    store.copyPath(item)
                }
                InspectorActionRow(title: "Reveal in Finder", systemImage: "folder") {
                    store.reveal(item)
                }
                InspectorActionRow(
                    title: item.isUsed ? "Mark Active" : "Mark Used",
                    systemImage: item.isUsed ? "circle" : "checkmark.circle"
                ) {
                    Task { await store.toggleUsed(item) }
                }

                Divider()
                    .padding(.vertical, 4)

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
                                    .stroke(Color.accentColor, lineWidth: 2)
                                    .padding(-3)
                            }
                        }
                }
                .buttonStyle(.plain)
                .help("Find icons in exactly this colour (\(Int((swatch.weight * 100).rounded()))% of this icon)")
                .accessibilityLabel("Find icons in this colour")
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
                        .font(.system(size: 13, weight: .medium))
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
        VStack(spacing: 8) {
            CropControlRow(title: "Zoom", value: $store.cropSettings.zoom, range: 0.45...2.4, valueText: store.cropSettings.zoom.formatted(.number.precision(.fractionLength(2))))
            CropControlRow(title: "X", value: $store.cropSettings.offsetX, range: -360...360, valueText: store.cropSettings.offsetX.formatted(.number.precision(.fractionLength(0))))
            CropControlRow(title: "Y", value: $store.cropSettings.offsetY, range: -360...360, valueText: store.cropSettings.offsetY.formatted(.number.precision(.fractionLength(0))))
            CropControlRow(
                title: store.cropSettings.roundness == CropSettings.appleHIGRoundness ? "Round" : "Round •",
                value: $store.cropSettings.roundness,
                range: CropSettings.roundnessRange,
                valueText: store.cropSettings.roundness.formatted(.number.precision(.fractionLength(2)))
            )
            .help(store.cropSettings.roundness == CropSettings.appleHIGRoundness
                  ? "Apple's icon-grid corner radius."
                  : "This icon only — the library default stays at Apple's icon-grid radius.")
        }
        .padding(.top, 2)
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
            .animation(.easeOut(duration: 0.15), value: isMono)
            .accessibilityLabel("Mono style")
            .accessibilityHint(isMono ? "" : "Switches to Mono")

            Label("Shape and layers live in Icon Composer", systemImage: "square.stack.3d.up")
                .font(.caption)
                .foregroundStyle(.secondary)

            if let monoError {
                Text(monoError)
                    .font(.caption)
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

private struct InspectorActionRow: View {
    let title: String
    let systemImage: String
    var role: ButtonRole? = nil
    let action: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(role: role, action: action) {
            HStack(spacing: 10) {
                Image(systemName: systemImage)
                    .frame(width: 18)
                    .foregroundStyle(role == .destructive ? Color.red : Color.secondary)
                    .accessibilityHidden(true)
                Text(title)
                    .foregroundStyle(role == .destructive ? Color.red : Color.primary)
                Spacer()
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 7)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(isHovering ? Color.primary.opacity(0.08) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .onHover { isHovering = $0 }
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
