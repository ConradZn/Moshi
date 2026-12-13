import SwiftUI
import AppKit

/// Shared layout & focus state (dynamically sized to the user's screen DPI & resolution).
final class LauncherMotionState: ObservableObject {
    @Published var cardWidth: CGFloat = 920
    @Published var cardHeight: CGFloat = 585
    @Published var iconSize: CGFloat = 72
    @Published var labelFontSize: CGFloat = 12.5
    @Published var columnCount: Int = 7

    /// Non-published direct hooks so opening/closing causes ZERO SwiftUI re-renders.
    weak var searchField: NSTextField?
    var clearSearchIfNeeded: (() -> Void)?
    var resetScrollAndFilters: (() -> Void)?

    func resetForNextOpen() {
        resetScrollAndFilters?()
    }

    func updateMetrics(for screen: NSScreen?) {
        let vf = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 810)
        let scale = screen?.backingScaleFactor ?? 1.0

        // Comfortable window proportional to screen (~66% width, ~74% height)
        let w = min(max(round(vf.width * 0.66), 840), 1060)
        let h = min(max(round(vf.height * 0.74), 560), 700)

        // DPI-aware icon & typography sizing
        let baseIcon: CGFloat = (scale < 1.5) ? 74 : 70
        let widthFactor = min(max(w / 920.0, 0.92), 1.12)
        let computedIcon = round(baseIcon * widthFactor)
        let computedFont: CGFloat = (scale < 1.5) ? 12.5 : 12.0
        let computedCols = (w >= 860) ? 7 : 6

        // Only mutate @Published properties when screen metrics actually change (avoids full SwiftUI redraw on every open)
        if self.cardWidth != w { self.cardWidth = w }
        if self.cardHeight != h { self.cardHeight = h }
        if self.iconSize != computedIcon { self.iconSize = computedIcon }
        if self.labelFontSize != computedFont { self.labelFontSize = computedFont }
        if self.columnCount != computedCols { self.columnCount = computedCols }
    }

    func focusSearchBar() {
        clearSearchIfNeeded?()
        if let tf = searchField, let win = tf.window {
            win.makeFirstResponder(tf)
            if let editor = tf.currentEditor() {
                editor.selectedRange = NSRange(location: tf.stringValue.count, length: 0)
            }
        }
    }
}

/// Lighter, crisper macOS glass backdrop with reduced blur intensity (auto Light & Dark Mode).
struct GlassBackdropView: NSViewRepresentable {
    var isDark: Bool

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.blendingMode = .behindWindow
        view.state = .active
        view.isEmphasized = false
        applyStyle(to: view)
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.state = .active
        applyStyle(to: nsView)
    }

    private func applyStyle(to view: NSVisualEffectView) {
        view.material = isDark ? .menu : .underWindowBackground
        view.alphaValue = isDark ? 0.68 : 0.56
    }
}

/// Crisp custom "A" Applications tripod glyph for the window header.
struct ApplicationsGlyph: View {
    let color: Color

    var body: some View {
        Canvas { ctx, size in
            let w = size.width
            let h = size.height
            let lw = max(1.7, w * 0.095)
            let style = StrokeStyle(lineWidth: lw, lineCap: .round, lineJoin: .round)

            var left = Path()
            left.move(to: CGPoint(x: w * 0.50, y: h * 0.14))
            left.addLine(to: CGPoint(x: w * 0.20, y: h * 0.84))
            ctx.stroke(left, with: .color(color), style: style)

            var right = Path()
            right.move(to: CGPoint(x: w * 0.50, y: h * 0.14))
            right.addLine(to: CGPoint(x: w * 0.80, y: h * 0.84))
            ctx.stroke(right, with: .color(color), style: style)

            var bar = Path()
            bar.move(to: CGPoint(x: w * 0.14, y: h * 0.66))
            bar.addLine(to: CGPoint(x: w * 0.86, y: h * 0.66))
            ctx.stroke(bar, with: .color(color), style: style)
        }
        .frame(width: 24, height: 24)
    }
}

/// Auto-focused native search text field that reports Return / Escape keys directly.
struct LauncherSearchField: NSViewRepresentable {
    @Binding var text: String
    var placeholder: String
    var isDark: Bool
    var onRegisterField: (NSTextField) -> Void
    var onSubmit: () -> Void
    var onEscape: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSTextField {
        let tf = NSTextField()
        tf.isBordered = false
        tf.drawsBackground = false
        tf.focusRingType = .none
        tf.font = NSFont.systemFont(ofSize: 23, weight: .regular)
        tf.delegate = context.coordinator
        tf.lineBreakMode = .byTruncatingTail
        applyAppearance(to: tf)
        onRegisterField(tf)
        return tf
    }

    func updateNSView(_ nsView: NSTextField, context: Context) {
        context.coordinator.parent = self
        if nsView.stringValue != text {
            nsView.stringValue = text
        }
        applyAppearance(to: nsView)
        onRegisterField(nsView)
    }

    private func applyAppearance(to tf: NSTextField) {
        let primaryColor = isDark ? NSColor.white.withAlphaComponent(0.95) : NSColor.black.withAlphaComponent(0.88)
        let placeholderColor = isDark ? NSColor.white.withAlphaComponent(0.46) : NSColor.black.withAlphaComponent(0.42)
        tf.textColor = primaryColor
        tf.placeholderAttributedString = NSAttributedString(
            string: placeholder,
            attributes: [
                .font: NSFont.systemFont(ofSize: 23, weight: .regular),
                .foregroundColor: placeholderColor
            ]
        )
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: LauncherSearchField

        init(_ parent: LauncherSearchField) {
            self.parent = parent
        }

        func controlTextDidChange(_ obj: Notification) {
            guard let tf = obj.object as? NSTextField else { return }
            parent.text = tf.stringValue
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            switch commandSelector {
            case #selector(NSResponder.insertNewline(_:)):
                parent.onSubmit()
                return true
            case #selector(NSResponder.cancelOperation(_:)):
                parent.onEscape()
                return true
            default:
                return false
            }
        }
    }
}

struct LauncherView: View {
    @ObservedObject var catalog: AppCatalog
    @ObservedObject var motion: LauncherMotionState
    @Environment(\.colorScheme) private var colorScheme

    var forceDark: Bool? = nil
    var onLaunch: (LaunchAppItem) -> Void
    var onDismiss: () -> Void
    var onToggleHotkey: (Bool) -> Void
    var onToggleLoginItem: (Bool) -> Void
    var isLoginItemEnabled: () -> Bool

    @State private var searchText: String = ""
    @State private var selectedCategory: AppCategory = .all
    @State private var loginItemOn: Bool = false

    private var isDark: Bool { forceDark ?? (colorScheme == .dark) }
    private var s: MoshiStrings { catalog.strings }

    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 10), count: motion.columnCount)
    }

    private var unhiddenApps: [LaunchAppItem] {
        catalog.apps.filter { !catalog.hiddenAppPaths.contains($0.id) }
    }

    private var hiddenAppsList: [LaunchAppItem] {
        catalog.apps.filter { catalog.hiddenAppPaths.contains($0.id) }
    }

    private var visibleApps: [LaunchAppItem] {
        let q = LaunchAppItem.normalizeQuery(searchText)
        if !q.isEmpty {
            // Instant <0.2 ms search using pre-folded searchKey (diacritics- & case-insensitive)
            return unhiddenApps.filter { $0.searchKey.contains(q) }
        }
        var list = unhiddenApps
        if !catalog.showUtilities && selectedCategory != .utilities {
            list = list.filter { !$0.isUtility }
        }
        if selectedCategory != .all {
            return list.filter { $0.category == selectedCategory }
        }
        return list
    }

    private var primaryApps: [LaunchAppItem] {
        visibleApps.filter { !$0.isUtility && $0.category != .other }
    }

    private var secondaryApps: [LaunchAppItem] {
        visibleApps.filter { $0.isUtility || $0.category == .other }
    }

    private var flattenedOrder: [LaunchAppItem] {
        if searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && selectedCategory == .all {
            return primaryApps + secondaryApps
        }
        return visibleApps
    }

    var body: some View {
        ZStack {
            // Transparent 30px halo outside the rounded card dismisses Moshi cleanly when clicked
            Color.white.opacity(0.001)
                .contentShape(Rectangle())
                .onTapGesture {
                    onDismiss()
                }

            // Static outer shadow layer SEPARATED from the ScrollView so scrolling never re-blurs the window shadow (60 FPS!)
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(isDark ? Color.black.opacity(0.28) : Color.white.opacity(0.22))
                .frame(width: motion.cardWidth, height: motion.cardHeight)
                .shadow(
                    color: Color.black.opacity(isDark ? 0.44 : 0.22),
                    radius: 22,
                    x: 0,
                    y: 10
                )
                .allowsHitTesting(false)

            cardContent
                .frame(width: motion.cardWidth, height: motion.cardHeight)
        }
        .frame(width: motion.cardWidth + 60, height: motion.cardHeight + 60)
        .onAppear {
            loginItemOn = isLoginItemEnabled()
            motion.clearSearchIfNeeded = {
                if !searchText.isEmpty {
                    searchText = ""
                }
            }
        }
    }

    private var cardContent: some View {
        ZStack {
            // Lighter vibrancy glass layer (reduced blur)
            GlassBackdropView(isDark: isDark)

            // Clean translucent tint
            LinearGradient(
                colors: isDark
                    ? [Color(white: 0.13).opacity(0.72), Color(white: 0.09).opacity(0.78)]
                    : [Color.white.opacity(0.62), Color.white.opacity(0.48)],
                startPoint: .top,
                endPoint: .bottom
            )
            .allowsHitTesting(false)

            VStack(spacing: 0) {
                headerBar
                    .padding(.horizontal, 24)
                    .padding(.top, 18)
                    .padding(.bottom, 12)

                categoryBar
                    .padding(.horizontal, 20)
                    .padding(.bottom, 14)

                contentArea
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: isDark
                            ? [Color.white.opacity(0.28), Color.white.opacity(0.08)]
                            : [Color.white.opacity(0.90), Color.white.opacity(0.34)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1
                )
        )
    }

    // MARK: - Top Search Header

    private var headerBar: some View {
        HStack(spacing: 12) {
            ApplicationsGlyph(color: isDark ? Color.white.opacity(0.76) : Color.black.opacity(0.58))

            LauncherSearchField(
                text: $searchText,
                placeholder: s.applications,
                isDark: isDark,
                onRegisterField: { tf in
                    motion.searchField = tf
                },
                onSubmit: handleSubmit,
                onEscape: handleEscape
            )
            .frame(height: 30)

            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 16))
                        .foregroundColor(isDark ? Color.white.opacity(0.5) : Color.black.opacity(0.38))
                }
                .buttonStyle(.plain)
            }

            Menu {
                Button {
                    catalog.isListMode = false
                } label: {
                    Label(s.gridView, systemImage: catalog.isListMode ? "square.grid.3x3" : "checkmark")
                }
                Button {
                    catalog.isListMode = true
                } label: {
                    Label(s.listView, systemImage: catalog.isListMode ? "checkmark" : "list.bullet")
                }

                Divider()

                Toggle(isOn: $catalog.showUtilities) {
                    Text(s.showUtilities)
                }
                Toggle(isOn: Binding(
                    get: { catalog.hotkeyEnabled },
                    set: { catalog.hotkeyEnabled = $0; onToggleHotkey($0) }
                )) {
                    Text(s.globalHotkey)
                }
                Toggle(isOn: Binding(
                    get: { loginItemOn },
                    set: { loginItemOn = $0; onToggleLoginItem($0) }
                )) {
                    Text(s.launchAtLogin)
                }

                Divider()

                Menu(s.language) {
                    ForEach(MoshiLang.allCases) { lang in
                        Button {
                            catalog.language = lang
                        } label: {
                            HStack {
                                Text(lang.displayName)
                                if catalog.language == lang {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                }

                if !hiddenAppsList.isEmpty {
                    Menu("\(s.hiddenApps) (\(hiddenAppsList.count))") {
                        ForEach(hiddenAppsList) { hidden in
                            Button(hidden.name) {
                                catalog.unhideApp(path: hidden.id)
                            }
                        }
                        Divider()
                        Button(s.showAllHidden) {
                            catalog.unhideAllApps()
                        }
                    }
                }

                Divider()

                Button {
                    catalog.reload()
                } label: {
                    Label(s.refreshApps, systemImage: "arrow.clockwise")
                }

                Button(role: .destructive) {
                    NSApp.terminate(nil)
                } label: {
                    Label(s.quitMoshi, systemImage: "power")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(isDark ? Color.white.opacity(0.68) : Color.black.opacity(0.52))
                    .frame(width: 30, height: 30)
                    .contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
        }
    }

    // MARK: - Category Pills

    private var categoryBar: some View {
        HStack(spacing: 8) {
            ForEach(AppCategory.allCases) { cat in
                let active = (selectedCategory == cat && searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                CategoryPillButton(
                    title: cat.localizedTitle(s),
                    active: active,
                    isDark: isDark
                ) {
                    searchText = ""
                    selectedCategory = cat
                }
            }
        }
    }

    // MARK: - Butter-Smooth 60 FPS Scrollable Grid / List (Zero Selection Frames)

    private var contentArea: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 0) {
                    Color.clear
                        .frame(height: 0)
                        .id("MOSHI_TOP")

                    let all = flattenedOrder
                    if all.isEmpty && !catalog.isLoading {
                        VStack(spacing: 8) {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: 30, weight: .light))
                                .foregroundColor(isDark ? Color.white.opacity(0.35) : Color.black.opacity(0.30))
                            Text(s.noMatches)
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(isDark ? Color.white.opacity(0.55) : Color.black.opacity(0.48))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 130)
                    } else if catalog.isListMode {
                        LazyVStack(spacing: 4) {
                            ForEach(all) { app in
                                AppListRow(
                                    app: app,
                                    icon: catalog.icon(for: app),
                                    strings: s,
                                    isDark: isDark,
                                    isInDock: catalog.isAppInDock(app),
                                    onLaunch: { onLaunch(app) },
                                    onToggleDock: { catalog.toggleDockPin(for: app) },
                                    onReveal: {
                                        onDismiss()
                                        NSWorkspace.shared.activateFileViewerSelecting([app.url])
                                    },
                                    onGetInfo: {
                                        onDismiss()
                                        catalog.openGetInfo(for: app)
                                    },
                                    onHide: { catalog.hideApp(app) }
                                )
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.bottom, 22)
                    } else if searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && selectedCategory == .all {
                        VStack(alignment: .leading, spacing: 16) {
                            if !primaryApps.isEmpty {
                                LazyVGrid(columns: columns, spacing: 16) {
                                    ForEach(primaryApps) { app in
                                        AppGridTile(
                                            app: app,
                                            icon: catalog.icon(for: app),
                                            iconSize: motion.iconSize,
                                            labelFontSize: motion.labelFontSize,
                                            strings: s,
                                            isDark: isDark,
                                            isInDock: catalog.isAppInDock(app),
                                            onLaunch: { onLaunch(app) },
                                            onToggleDock: { catalog.toggleDockPin(for: app) },
                                            onReveal: {
                                                onDismiss()
                                                NSWorkspace.shared.activateFileViewerSelecting([app.url])
                                            },
                                            onGetInfo: {
                                                onDismiss()
                                                catalog.openGetInfo(for: app)
                                            },
                                            onHide: { catalog.hideApp(app) }
                                        )
                                    }
                                }
                            }

                            if !secondaryApps.isEmpty {
                                Text(s.catOther)
                                    .font(.system(size: 13.5, weight: .semibold))
                                    .foregroundColor(isDark ? Color.white.opacity(0.74) : Color.black.opacity(0.68))
                                    .padding(.leading, 8)
                                    .padding(.top, 6)

                                LazyVGrid(columns: columns, spacing: 16) {
                                    ForEach(secondaryApps) { app in
                                        AppGridTile(
                                            app: app,
                                            icon: catalog.icon(for: app),
                                            iconSize: motion.iconSize,
                                            labelFontSize: motion.labelFontSize,
                                            strings: s,
                                            isDark: isDark,
                                            isInDock: catalog.isAppInDock(app),
                                            onLaunch: { onLaunch(app) },
                                            onToggleDock: { catalog.toggleDockPin(for: app) },
                                            onReveal: {
                                                onDismiss()
                                                NSWorkspace.shared.activateFileViewerSelecting([app.url])
                                            },
                                            onGetInfo: {
                                                onDismiss()
                                                catalog.openGetInfo(for: app)
                                            },
                                            onHide: { catalog.hideApp(app) }
                                        )
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, 18)
                        .padding(.top, 4)
                        .padding(.bottom, 24)
                    } else {
                        LazyVGrid(columns: columns, spacing: 16) {
                            ForEach(all) { app in
                                AppGridTile(
                                    app: app,
                                    icon: catalog.icon(for: app),
                                    iconSize: motion.iconSize,
                                    labelFontSize: motion.labelFontSize,
                                    strings: s,
                                    isDark: isDark,
                                    isInDock: catalog.isAppInDock(app),
                                    onLaunch: { onLaunch(app) },
                                    onToggleDock: { catalog.toggleDockPin(for: app) },
                                    onReveal: {
                                        onDismiss()
                                        NSWorkspace.shared.activateFileViewerSelecting([app.url])
                                    },
                                    onGetInfo: {
                                        onDismiss()
                                        catalog.openGetInfo(for: app)
                                    },
                                    onHide: { catalog.hideApp(app) }
                                )
                            }
                        }
                        .padding(.horizontal, 18)
                        .padding(.top, 4)
                        .padding(.bottom, 24)
                    }
                }
            }
            .onAppear {
                motion.resetScrollAndFilters = {
                    if !searchText.isEmpty { searchText = "" }
                    if selectedCategory != .all { selectedCategory = .all }
                    proxy.scrollTo("MOSHI_TOP", anchor: .top)
                }
            }
            .onChange(of: selectedCategory) { _ in
                proxy.scrollTo("MOSHI_TOP", anchor: .top)
            }
            .onChange(of: searchText) { _ in
                proxy.scrollTo("MOSHI_TOP", anchor: .top)
            }
        }
    }

    // MARK: - Keyboard Handling

    private func handleSubmit() {
        guard let first = flattenedOrder.first else { return }
        onLaunch(first)
    }

    private func handleEscape() {
        if !searchText.isEmpty {
            searchText = ""
        } else {
            onDismiss()
        }
    }
}

/// Clean icon tile with zero hover/selection boxes — pure native Launchpad feel & 60 FPS scrolling.
private struct AppGridTile: View, Equatable {
    let app: LaunchAppItem
    let icon: NSImage
    let iconSize: CGFloat
    let labelFontSize: CGFloat
    let strings: MoshiStrings
    let isDark: Bool
    let isInDock: Bool
    let onLaunch: () -> Void
    let onToggleDock: () -> Void
    let onReveal: () -> Void
    let onGetInfo: () -> Void
    let onHide: () -> Void

    static func == (lhs: AppGridTile, rhs: AppGridTile) -> Bool {
        lhs.app == rhs.app &&
        lhs.iconSize == rhs.iconSize &&
        lhs.labelFontSize == rhs.labelFontSize &&
        lhs.isDark == rhs.isDark &&
        lhs.isInDock == rhs.isInDock &&
        lhs.icon === rhs.icon
    }

    var body: some View {
        Button(action: onLaunch) {
            VStack(spacing: 6) {
                Image(nsImage: icon)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .frame(width: iconSize, height: iconSize)

                Text(app.name)
                    .font(.system(size: labelFontSize, weight: .medium))
                    .foregroundColor(isDark ? Color.white.opacity(0.92) : Color.black.opacity(0.86))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 7)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button(strings.ctxOpen, action: onLaunch)
            Divider()
            Button(isInDock ? strings.ctxRemoveFromDock : strings.ctxAddToDock, action: onToggleDock)
            Button(strings.ctxRevealInFinder, action: onReveal)
            Button(strings.ctxGetInfo, action: onGetInfo)
            Divider()
            Button(role: .destructive, action: onHide) {
                Text(strings.ctxHideFromMoshi)
            }
        }
    }
}

private struct AppListRow: View, Equatable {
    let app: LaunchAppItem
    let icon: NSImage
    let strings: MoshiStrings
    let isDark: Bool
    let isInDock: Bool
    let onLaunch: () -> Void
    let onToggleDock: () -> Void
    let onReveal: () -> Void
    let onGetInfo: () -> Void
    let onHide: () -> Void

    static func == (lhs: AppListRow, rhs: AppListRow) -> Bool {
        lhs.app == rhs.app &&
        lhs.isDark == rhs.isDark &&
        lhs.isInDock == rhs.isInDock &&
        lhs.icon === rhs.icon
    }

    var body: some View {
        Button(action: onLaunch) {
            HStack(spacing: 12) {
                Image(nsImage: icon)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 34, height: 34)
                Text(app.name)
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundColor(isDark ? .white : Color.black.opacity(0.88))
                Spacer()
                Text(app.category.localizedTitle(strings))
                    .font(.system(size: 11.5))
                    .foregroundColor(isDark ? Color.white.opacity(0.46) : Color.black.opacity(0.42))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button(strings.ctxOpen, action: onLaunch)
            Divider()
            Button(isInDock ? strings.ctxRemoveFromDock : strings.ctxAddToDock, action: onToggleDock)
            Button(strings.ctxRevealInFinder, action: onReveal)
            Button(strings.ctxGetInfo, action: onGetInfo)
            Divider()
            Button(role: .destructive, action: onHide) {
                Text(strings.ctxHideFromMoshi)
            }
        }
    }
}

private struct CategoryPillButton: View {
    let title: String
    let active: Bool
    let isDark: Bool
    let action: () -> Void

    private var labelColor: Color {
        if active {
            return isDark ? .white : Color.black.opacity(0.88)
        }
        return isDark ? Color.white.opacity(0.72) : Color.black.opacity(0.62)
    }

    private var fillColor: Color {
        if active {
            return isDark ? Color.white.opacity(0.24) : Color.white.opacity(0.90)
        }
        return isDark ? Color.white.opacity(0.09) : Color.white.opacity(0.42)
    }

    private var strokeColor: Color {
        if isDark {
            return Color.white.opacity(active ? 0.26 : 0.10)
        }
        return Color.white.opacity(active ? 0.94 : 0.50)
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12.5, weight: active ? .semibold : .medium))
                .foregroundColor(labelColor)
                .lineLimit(1)
                .padding(.horizontal, 13)
                .padding(.vertical, 6.5)
                .frame(maxWidth: .infinity)
                .background(Capsule(style: .continuous).fill(fillColor))
                .overlay(Capsule(style: .continuous).strokeBorder(strokeColor, lineWidth: 0.75))
                .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(.plain)
        .contentShape(Capsule(style: .continuous))
    }
}
