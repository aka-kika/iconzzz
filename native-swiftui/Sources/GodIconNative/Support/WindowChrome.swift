import AppKit
import SwiftUI

/// The window's top, by the Design Ops Manual (Traffic lights, Titles, Sidebar,
/// Inspector), the same as Kika's Ops Manual and reshelf: no title bar, an empty
/// unified toolbar so macOS puts the traffic lights at 26, 26, the column's
/// title on that row, and the sidebar and inspector buttons fixed on the window.
enum IconChrome {
    /// The traffic lights' row.
    static let titleRowHeight: CGFloat = 52
    /// Where a column's content starts (Titles: content.top).
    static let contentTop: CGFloat = 84
    /// The window's first line: the count stands on it (Titles: page.subtitle.baseline).
    static let firstBaseline: CGFloat = 72
    /// How far below the title row a 12.5 pt line starts so it stands on 72.
    @MainActor static let subtitleTop: CGFloat = firstBaseline - titleRowHeight - NSFont.systemFont(ofSize: 12.5).ascender
    /// Sidebar: toggle.centerX 110.5, centerY 26. Inspector: toggle 26 from the right.
    static let sidebarToggleCenter = CGPoint(x: 110.5, y: 26)
    static let inspectorToggleFromRight: CGFloat = 26
    /// The look symbol stands one nav step (31) after the sidebar toggle, where
    /// the manual puts a back button (nav.back.centerX 141.5).
    static let lookButtonCenter = CGPoint(x: 141.5, y: 26)
    /// A header at the window's left edge clears the traffic lights, the
    /// sidebar button and the look symbol (its right edge at 153.5).
    static let headerInsetWithoutSidebar: CGFloat = 164
    /// Room a header leaves at its right end for the inspector button.
    static let inspectorToggleRoom: CGFloat = 32
    static let columnPadding: CGFloat = 16
    /// icon.toggle.size 13.5, in a 24 pt target.
    static let toggleSymbolSize: CGFloat = 13.5
    static let buttonSize: CGFloat = 24
}

/// A quiet symbol on the traffic lights' row: 13.5 light, no frame, dim (0.46)
/// and a little brighter under the pointer (0.72). Design Ops Manual, Icons.
struct ChromeButton: View {
    let systemImage: String
    let label: String
    var help: String = ""
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: IconChrome.toggleSymbolSize, weight: .light))
                .foregroundStyle(Color.primary.opacity(hover ? 0.72 : 0.46))
                .frame(width: IconChrome.buttonSize, height: IconChrome.buttonSize)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .onHover { hover = $0 }
        .help(help.isEmpty ? label : help)
        .accessibilityLabel(label)
        .titlebarClickable(action: action)
    }
}

/// Default, Dark or Mono as one quiet symbol on the traffic lights' row,
/// beside the sidebar toggle (Kika, 13 Dec: off the grid's title row, icons
/// only). The symbol is the look on show; a click steps to the next one, as
/// ⌥⌘L does, and a right-click lists all three. One symbol, not three: it
/// fits beside the toggle at every sidebar width, so nothing on the title
/// row ever folds or swaps.
struct LookButton: View {
    @Binding var look: IconLook
    /// An icon without an Icon Composer document has no Mono.
    var hasMono: Bool
    @State private var hover = false

    var body: some View {
        Button {
            look = LookSwitcher.next(after: look, hasMono: hasMono)
        } label: {
            Image(systemName: Self.symbol(for: look))
                .font(.system(size: IconChrome.toggleSymbolSize, weight: .light))
                .foregroundStyle(Color.primary.opacity(hover ? 0.72 : 0.46))
                .frame(width: IconChrome.buttonSize, height: IconChrome.buttonSize)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .onHover { hover = $0 }
        .contextMenu {
            Picker("Look", selection: $look) {
                ForEach(IconLook.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.inline)
        }
        .help("Look: \(look.rawValue). Click for \(LookSwitcher.next(after: look, hasMono: hasMono).rawValue) (⌥⌘L)")
        .accessibilityLabel("Look")
        .accessibilityValue(look.rawValue)
        .accessibilityHint("Steps to the next look")
        .titlebarClickable {
            look = LookSwitcher.next(after: look, hasMono: hasMono)
        }
    }

    static func symbol(for look: IconLook) -> String {
        switch look {
        case .standard: "sun.max"
        case .dark: "moon"
        case .mono: "circle.lefthalf.striped.horizontal"
        }
    }
}

/// The grid column's top: its title on the traffic lights' row (22 semibold,
/// middle at 26), the count standing on the first line (72), the content from
/// 84. The title never gives way; the count truncates.
struct ColumnHeader<Trailing: View>: View {
    let title: String
    let subtitle: String
    var leadingInset: CGFloat = IconChrome.columnPadding
    var trailingInset: CGFloat = IconChrome.columnPadding
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Text(title)
                    .font(.system(size: 22, weight: .semibold))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .layoutPriority(1)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                HStack(spacing: 6) { trailing() }
            }
            .frame(height: IconChrome.titleRowHeight)
            Text(subtitle.isEmpty ? " " : subtitle)
                .font(.system(size: 12.5))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.tail)
                .padding(.top, IconChrome.subtitleTop)
        }
        .padding(.leading, leadingInset)
        .padding(.trailing, trailingInset)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .frame(height: IconChrome.contentTop, alignment: .top)
    }
}

/// Makes the title bar see-through and keeps the system's glass strip from
/// painting over the column tops (as in the Ops Manual and reshelf).
struct MainWindowChromeConfigurator: NSViewRepresentable {
    final class ChromeView: NSView {
        nonisolated(unsafe) private var windowTokens: [NSObjectProtocol] = []
        private var checkPending = false

        deinit {
            windowTokens.forEach(NotificationCenter.default.removeObserver)
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            windowTokens.forEach(NotificationCenter.default.removeObserver)
            windowTokens = []
            guard let window else { return }
            Task { @MainActor in IconWindowChrome.apply(to: window) }
            // AppKit recreates title-bar glass lazily; SwiftUI can drop the click
            // router when it rebuilds the toolbar. Both are put back here.
            let token = NotificationCenter.default.addObserver(
                forName: NSWindow.didUpdateNotification, object: window, queue: .main
            ) { [weak self, weak window] _ in
                // The window updates after nearly every event: one check
                // waits at a time instead of one per update.
                // Posted on the main queue (queue: .main above).
                MainActor.assumeIsolated {
                    guard let self, let window, !self.checkPending else { return }
                    self.checkPending = true
                    Task { @MainActor in
                        self.checkPending = false
                        IconWindowChrome.ensureToolbar(in: window)
                        IconWindowChrome.hideTitlebarBackdrops(in: window)
                        IconWindowChrome.installTitlebarClickRouter(in: window)
                    }
                }
            }
            windowTokens.append(token)
        }
    }

    func makeNSView(context: Context) -> NSView { ChromeView(frame: .zero) }
    func updateNSView(_ nsView: NSView, context: Context) {}
}

extension View {
    /// The column lays out from the window's top edge, under the traffic lights.
    func titleBarColumn() -> some View {
        ignoresSafeArea(.container, edges: .top)
            .scrollEdgeEffectHidden(true, for: .top)
    }
}
