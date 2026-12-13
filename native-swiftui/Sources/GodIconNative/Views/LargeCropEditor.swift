import SwiftUI

/// The selected icon as large as the window allows, with its crop sliders:
/// Space opens it, Space or Esc closes it, Return saves (Kika, 13 Dec: "space
/// open the icon with edit on full app size, like preview").
///
/// It edits the same draft as the inspector, so nothing is lost or doubled
/// between the two. A solid ground, not glass, so the icon is judged on a
/// plain surface.
struct LargeCropEditor: View {
    @EnvironmentObject private var store: IconLibraryStore
    @ObservedObject var draft: CropDraft
    @AppStorage(IconGridGuide.defaultsKey) private var showsIconGrid = false
    @State private var isSaving = false
    @State private var feedback: String?

    var body: some View {
        ZStack {
            IconTheme.paper.ignoresSafeArea()
            if let item = store.selectedItem, !item.hasComposerDocument {
                editor(for: item)
            } else {
                // The selection went away or became an Icon Composer icon.
                Color.clear.onAppear { store.isShowingLargeEditor = false }
            }
        }
        // A click on the title strip closes the editor instead of reaching a
        // button hidden under it.
        .background(TitlebarOverlayGuard(dismiss: close))
        .accessibilityAddTraits(.isModal)
    }

    /// The column beside the icon: the name, the sliders, Save and Close,
    /// all on one left and one right edge (Kika, 13 Dec: "all beside the
    /// icon"). Its top is the icon's top.
    private static let columnWidth: CGFloat = 280
    private static let gap: CGFloat = 32 // between groups
    /// Under this the icon would get small beside the column: the column
    /// goes under the icon instead.
    private static let smallestSideIcon: CGFloat = 360

    private func editor(for item: IconItem) -> some View {
        GeometryReader { proxy in
            let size = proxy.size
            let besideSide = min(size.width - Self.columnWidth - Self.gap, size.height)
            if besideSide >= Self.smallestSideIcon {
                HStack(alignment: .top, spacing: Self.gap) {
                    stage(for: item)
                        .frame(width: besideSide, height: besideSide)
                    column(for: item)
                        .frame(width: Self.columnWidth)
                }
                .frame(width: size.width, height: size.height)
            } else {
                // A narrow window: the column under the icon, as wide as
                // the icon, and the icon as large as what is left allows.
                let underSide = max(200, min(size.width, size.height - 300))
                VStack(alignment: .leading, spacing: 24) {
                    stage(for: item)
                        .frame(width: underSide, height: underSide)
                    column(for: item)
                        .frame(width: max(Self.columnWidth, underSide))
                }
                .frame(width: size.width, height: size.height)
            }
        }
        // Clear of the traffic lights' row; the page's room on the sides
        // and the bottom (space.page).
        .padding(.top, IconChrome.titleRowHeight)
        .padding([.horizontal, .bottom], 28)
    }

    private func stage(for item: IconItem) -> some View {
        CropStageView(
            item: item,
            crop: $draft.settings,
            cropSourceURL: store.cropSourceURL(for: item)
        )
        .contextMenu {
            Button("Save Crop") { save() }
            Toggle("Show Icon Grid", isOn: $showsIconGrid)
            Divider()
            Button("Close") { close() }
        }
    }

    private func column(for item: IconItem) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(item.displayName)
                .font(.system(size: 22, weight: .semibold)) // type.title
                .lineLimit(2)
                .truncationMode(.middle)
                .accessibilityAddTraits(.isHeader)
                .help(item.displayName)

            CropSliders(draft: draft)
                .padding(.top, 20)

            VStack(spacing: 8) {
                Button {
                    save()
                } label: {
                    Label(isSaving ? "Saving" : "Save", systemImage: isSaving ? "clock" : "square.and.arrow.down")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(ProminentButtonStyle())
                .disabled(isSaving)
                .help("Save the crop (Return)")

                Button {
                    close()
                } label: {
                    Text("Close").frame(maxWidth: .infinity)
                }
                .buttonStyle(QuietButtonStyle())
                .help("Close (Space or Esc)")
            }
            .padding(.top, Self.gap)

            // Only after a save: what happened, under the buttons.
            if let feedback {
                Text(feedback)
                    .font(.system(size: 11)) // type.note
                    .foregroundStyle(.secondary)
                    .padding(.top, 10) // space.label
                    .frame(maxWidth: .infinity, alignment: .center)
            }
        }
    }

    private func close() {
        store.isShowingLargeEditor = false
    }

    private func save() {
        guard !isSaving else { return }
        isSaving = true
        Task {
            let saved = await store.saveSelectedCrop()
            isSaving = false
            feedback = saved ? "Saved" : store.statusText
            try? await Task.sleep(for: .seconds(1.6))
            feedback = nil
        }
    }
}
