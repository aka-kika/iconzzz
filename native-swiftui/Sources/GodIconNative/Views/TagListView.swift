import AppKit
import SwiftUI

/// An icon's tags under its name, in one row: hers in the ink on a soft
/// ground, Apple Intelligence's and the file name's as plain muted words with
/// no ground, so she sees at a glance which are hers. A × shows on hover on
/// both kinds; "+ Tag" types a new one.
struct TagListView: View {
    @EnvironmentObject private var store: IconLibraryStore
    let item: IconItem
    @State private var isAdding = false
    @State private var draft = ""
    @FocusState private var draftFocused: Bool

    private enum Kind { case own, ai, file }

    var body: some View {
        let tags = store.tags(for: item.id)
        let shown: [(String, Kind)] = tags.own.map { ($0, .own) }
            + tags.aiTags.map { ($0, .ai) }
            + tags.fileTags(source: item.sourceFile).map { ($0, .file) }

        FlowLayout(spacing: 6, lineSpacing: 6) {
            ForEach(shown, id: \.0) { tag, kind in
                TagChip(
                    text: tag,
                    isOwn: kind == .own,
                    source: kind == .own ? nil : kind == .ai ? "From Apple Intelligence" : "From the file name",
                    onRemove: { store.removeTag(tag, from: [item.id]) },
                    onSearch: { store.searchText = tag }
                )
            }
            if isAdding {
                TextField("Tag", text: $draft)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .frame(width: 110)
                    .focused($draftFocused)
                    .onSubmit(commit)
                    .onExitCommand { isAdding = false; draft = "" }
                    .padding(.vertical, 3)
                    .overlay(alignment: .bottom) {
                        Rectangle().fill(IconTheme.line).frame(height: 1)
                    }
                    .help("Type a tag, then Return. Commas add several.")
                    .accessibilityLabel("New tag")
                    // Focus once the field is in the window: set in onAppear it
                    // was too early, and typing went on into the Name field.
                    .task {
                        try? await Task.sleep(for: .milliseconds(60))
                        draftFocused = true
                    }
                    .onChange(of: draftFocused) { _, focused in
                        if !focused { commit() }
                    }
            } else {
                Button {
                    // The Name field gives up focus first, so a half-typed
                    // name can never take the tag's letters.
                    NSApp.keyWindow?.makeFirstResponder(nil)
                    isAdding = true
                } label: {
                    Label("Tag", systemImage: "plus")
                        .font(.system(size: 12))
                        .labelStyle(TightLabelStyle())
                }
                .buttonStyle(QuietWordButtonStyle())
                .help("Add a tag")
                .accessibilityLabel("Add Tag")
            }
        }
        .onChange(of: item.id) { _, _ in isAdding = false; draft = "" }
    }

    private func commit() {
        let text = draft
        draft = ""
        isAdding = false
        store.addTag(text, to: [item.id])
    }
}

/// One tag. Hers: ink on the soft ground. Others: a plain muted word, with the
/// manual's hover ground only while the pointer is on it. × on hover takes
/// either kind off.
private struct TagChip: View {
    let text: String
    let isOwn: Bool
    /// Where a tag that is not hers came from, for the help text.
    let source: String?
    let onRemove: () -> Void
    let onSearch: () -> Void
    @State private var hover = false

    var body: some View {
        HStack(spacing: 3) {
            Text(text)
                .font(.system(size: 12))
                .foregroundStyle(isOwn || hover ? IconTheme.ink : IconTheme.muted)
                .lineLimit(1)
            Button(action: onRemove) {
                Image(systemName: "xmark")
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(IconTheme.muted)
                    .frame(width: 12, height: 12)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .opacity(hover ? 1 : 0)
            .help("Remove this tag")
            .accessibilityHidden(true)
        }
        .padding(.leading, 7)
        .padding(.trailing, 3)
        .padding(.vertical, 3)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                // Hers: the soft mix, a step up on hover. Others: no ground,
                // only the manual's hover ground while the pointer is on it.
                .fill(IconTheme.ink.opacity(isOwn ? (hover ? 0.1 : 0.06) : (hover ? 0.05 : 0)))
        )
        .animation(.easeOut(duration: hover ? 0.12 : 0.22), value: hover)
        .onHover { hover = $0 }
        .help("\(text) · \(source ?? "Your tag")")
        .contextMenu {
            Button("Search for “\(text)”", action: onSearch)
            Divider()
            Button("Remove Tag", action: onRemove)
        }
        .accessibilityElement(children: .ignore)
        // "from Apple Intelligence": only the first letter goes down, the name keeps its case.
        .accessibilityLabel("Tag \(text), \(source.map { $0.prefix(1).lowercased() + $0.dropFirst() } ?? "your tag")")
        .accessibilityAction(named: "Remove Tag", onRemove)
        .accessibilityAction(named: "Search for this tag", onSearch)
    }
}

/// A muted word with the manual's row hover ground.
struct QuietWordButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        QuietWord(configuration: configuration)
    }

    private struct QuietWord: View {
        let configuration: ButtonStyle.Configuration
        @State private var hover = false
        var body: some View {
            configuration.label
                .foregroundStyle(hover ? IconTheme.ink : IconTheme.muted)
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(IconTheme.ink.opacity(hover ? 0.05 : 0)))
                .contentShape(Rectangle())
                .onHover { hover = $0 }
                .animation(.easeOut(duration: hover ? 0.12 : 0.22), value: hover)
        }
    }
}

private struct TightLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 3) {
            configuration.icon.font(.system(size: 9, weight: .semibold))
            configuration.title
        }
    }
}

/// Lays its views out in rows, wrapping when a row is full.
struct FlowLayout: Layout {
    var spacing: CGFloat = 6
    var lineSpacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        let height = rows.map(\.height).reduce(0, +) + lineSpacing * CGFloat(max(rows.count - 1, 0))
        let width = rows.map(\.width).max() ?? 0
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y + (row.height - size.height) / 2), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + lineSpacing
        }
    }

    private struct Row { var indices: [Int] = []; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func arrange(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = []
        var row = Row()
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let needed = row.indices.isEmpty ? size.width : row.width + spacing + size.width
            if needed > width, !row.indices.isEmpty {
                rows.append(row)
                row = Row()
            }
            row.width = row.indices.isEmpty ? size.width : row.width + spacing + size.width
            row.height = max(row.height, size.height)
            row.indices.append(index)
        }
        if !row.indices.isEmpty { rows.append(row) }
        return rows
    }
}
