import AppKit
import SwiftUI
import Carbon

final class LauncherPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

final class LauncherAppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let catalog = AppCatalog()
    private let motion = LauncherMotionState()
    private var panel: LauncherPanel?
    private var hostingView: NSHostingView<LauncherView>?
    private var hotKeyRef: EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?
    private var clickOutsideMonitor: Any?
    private var hideWorkItem: DispatchWorkItem?
    private var lastHideTimestamp: CFAbsoluteTime = 0

    static weak var shared: LauncherAppDelegate?

    private var loginAgentURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents/io.github.conradzn.moshi.plist")
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        Self.shared = self
        // Accessory (LSUIElement) mode: NO running dot under the Dock icon & no menu bar icon — behaves just like native Launchpad!
        NSApp.setActivationPolicy(.accessory)

        motion.updateMetrics(for: NSScreen.main)
        setupPanel()
        if catalog.hotkeyEnabled {
            registerGlobalHotkey()
        }

        showLauncher()
    }

    /// Triggered whenever the user clicks Moshi's pinned Dock icon (or opens Moshi.app again) while running in background.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if let p = panel, p.isVisible && motion.isVisible {
            hideLauncher()
            return false
        }
        // If clicking the Dock icon just dismissed the panel via click-outside/resignKey on mouseDown,
        // keep it closed instead of immediately reopening on mouseUp.
        if CFAbsoluteTimeGetCurrent() - lastHideTimestamp < 0.45 {
            return false
        }
        showLauncher()
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        unregisterGlobalHotkey()
    }

    // MARK: - Floating Window Setup

    private func setupPanel() {
        let size = NSSize(width: motion.cardWidth + 60, height: motion.cardHeight + 60)
        let p = LauncherPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.level = .floating
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        p.isMovableByWindowBackground = true
        p.delegate = self

        let rootView = LauncherView(
            catalog: catalog,
            motion: motion,
            onLaunch: { [weak self] app in
                self?.launch(app)
            },
            onDismiss: { [weak self] in
                self?.hideLauncher()
            },
            onToggleHotkey: { [weak self] enabled in
                if enabled {
                    self?.registerGlobalHotkey()
                } else {
                    self?.unregisterGlobalHotkey()
                }
            },
            onToggleLoginItem: { [weak self] enabled in
                self?.setLoginItem(enabled: enabled)
            },
            isLoginItemEnabled: { [weak self] in
                self?.isLoginItemEnabled() ?? false
            }
        )

        let host = NSHostingView(rootView: rootView)
        host.frame = NSRect(origin: .zero, size: size)
        p.contentView = host

        self.panel = p
        self.hostingView = host
    }

    func toggleLauncher() {
        guard let p = panel else { return }
        if p.isVisible && motion.isVisible {
            hideLauncher()
        } else {
            showLauncher()
        }
    }

    func showLauncher() {
        guard let p = panel else { return }
        hideWorkItem?.cancel()
        hideWorkItem = nil

        // Adapt dynamically to the active screen's resolution & DPI
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) ?? NSScreen.main
        motion.updateMetrics(for: screen)

        let winSize = NSSize(width: motion.cardWidth + 60, height: motion.cardHeight + 60)
        if p.frame.size != winSize {
            p.setContentSize(winSize)
            hostingView?.frame = NSRect(origin: .zero, size: winSize)
        }

        if let vf = screen?.visibleFrame {
            let x = vf.midX - winSize.width / 2
            let y = vf.midY - winSize.height / 2 + 10
            p.setFrameOrigin(NSPoint(x: round(x), y: round(y)))
        }

        motion.isVisible = false
        motion.focusTrigger += 1
        NSApp.activate(ignoringOtherApps: true)
        p.makeKeyAndOrderFront(nil)

        DispatchQueue.main.async { [weak self] in
            self?.motion.isVisible = true
        }

        installClickOutsideMonitor()
    }

    func hideLauncher() {
        removeClickOutsideMonitor()
        guard let p = panel, p.isVisible else { return }
        lastHideTimestamp = CFAbsoluteTimeGetCurrent()
        hideWorkItem?.cancel()
        motion.isVisible = false

        let work = DispatchWorkItem { [weak self] in
            guard let self = self, !self.motion.isVisible else { return }
            p.orderOut(nil)
        }
        hideWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16, execute: work)
    }

    func windowDidResignKey(_ notification: Notification) {
        hideLauncher()
    }

    private func launch(_ app: LaunchAppItem) {
        hideLauncher()
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.openApplication(at: app.url, configuration: config, completionHandler: nil)
    }

    private func installClickOutsideMonitor() {
        removeClickOutsideMonitor()
        clickOutsideMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            self?.hideLauncher()
        }
    }

    private func removeClickOutsideMonitor() {
        if let mon = clickOutsideMonitor {
            NSEvent.removeMonitor(mon)
            clickOutsideMonitor = nil
        }
    }

    // MARK: - Global Hotkey (Option + Space, works without Accessibility permissions)

    private func registerGlobalHotkey() {
        unregisterGlobalHotkey()
        var eventSpec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, _, _ -> OSStatus in
                DispatchQueue.main.async {
                    LauncherAppDelegate.shared?.toggleLauncher()
                }
                return noErr
            },
            1,
            &eventSpec,
            nil,
            &eventHandlerRef
        )
        guard status == noErr else { return }

        let hotKeyID = EventHotKeyID(signature: OSType(0x4D4F5348), id: 1) // 'MOSH'
        RegisterEventHotKey(
            UInt32(kVK_Space),
            UInt32(optionKey),
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )
    }

    private func unregisterGlobalHotkey() {
        if let hk = hotKeyRef {
            UnregisterEventHotKey(hk)
            hotKeyRef = nil
        }
        if let eh = eventHandlerRef {
            RemoveEventHandler(eh)
            eventHandlerRef = nil
        }
    }

    // MARK: - Launch at Login (SIP-safe LaunchAgent)

    private func isLoginItemEnabled() -> Bool {
        FileManager.default.fileExists(atPath: loginAgentURL.path)
    }

    private func setLoginItem(enabled: Bool) {
        let fm = FileManager.default
        if enabled {
            let dir = loginAgentURL.deletingLastPathComponent()
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
            let appPath = Bundle.main.bundleURL.path
            let plist = """
            <?xml version="1.0" encoding="UTF-8"?>
            <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
            <plist version="1.0">
            <dict>
                <key>Label</key>
                <string>io.github.conradzn.moshi</string>
                <key>ProgramArguments</key>
                <array>
                    <string>/usr/bin/open</string>
                    <string>-g</string>
                    <string>\(appPath)</string>
                </array>
                <key>RunAtLoad</key>
                <true/>
            </dict>
            </plist>
            """
            try? plist.write(to: loginAgentURL, atomically: true, encoding: .utf8)
        } else {
            try? fm.removeItem(at: loginAgentURL)
        }
    }
}

// MARK: - Entry Point

if CommandLine.arguments.count >= 3 && CommandLine.arguments[1] == "--render-icons" {
    let outDir = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
    let iconset = outDir.appendingPathComponent("AppIcon.iconset", isDirectory: true)
    try? FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

    func save(_ px: Int, padded: Bool, to url: URL) {
        let img = AppIconRenderer.renderIcon(size: CGFloat(px), padded: padded)
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ) else { return }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        img.draw(in: NSRect(x: 0, y: 0, width: px, height: px), from: .zero, operation: .copy, fraction: 1.0)
        NSGraphicsContext.restoreGraphicsState()
        if let data = rep.representation(using: .png, properties: [:]) {
            try? data.write(to: url)
        }
    }

    let specs: [(String, Int)] = [
        ("icon_16x16.png", 16), ("icon_16x16@2x.png", 32),
        ("icon_32x32.png", 32), ("icon_32x32@2x.png", 64),
        ("icon_128x128.png", 128), ("icon_128x128@2x.png", 256),
        ("icon_256x256.png", 256), ("icon_256x256@2x.png", 512),
        ("icon_512x512.png", 512), ("icon_512x512@2x.png", 1024)
    ]
    for (name, px) in specs {
        save(px, padded: true, to: iconset.appendingPathComponent(name))
    }
    save(1024, padded: false, to: outDir.appendingPathComponent("icon-1024.png"))
    save(180, padded: false, to: outDir.appendingPathComponent("apple-touch-icon.png"))
    exit(0)
}

if CommandLine.arguments.count >= 3 && CommandLine.arguments[1] == "--render-screenshots" {
    let outDir = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
    try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

    let app = NSApplication.shared
    app.setActivationPolicy(.prohibited)

    let catalog = AppCatalog()
    let prevLang = catalog.language
    catalog.language = .en
    let deadline = Date().addingTimeInterval(10.0)
    while (catalog.isLoading || catalog.apps.isEmpty) && Date() < deadline {
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
    }
    // Use English app names for marketing screenshots so default showcase is 100% English
    catalog.apps = catalog.apps.map {
        LaunchAppItem(id: $0.id, name: $0.englishName, englishName: $0.englishName, url: $0.url, category: $0.category, isUtility: $0.isUtility)
    }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    RunLoop.main.run(until: Date().addingTimeInterval(0.25))

    let motion = LauncherMotionState()
    motion.cardWidth = 920
    motion.cardHeight = 580
    motion.iconSize = 72
    motion.labelFontSize = 12.5
    motion.columnCount = 7
    motion.isVisible = true

    func capture(dark: Bool, listMode: Bool, filename: String) {
        catalog.isListMode = listMode
        let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        app.appearance = appearance

        let bgColors: [Color] = dark
            ? [Color(red: 0.05, green: 0.06, blue: 0.09), Color(red: 0.08, green: 0.13, blue: 0.20), Color(red: 0.16, green: 0.11, blue: 0.08)]
            : [Color(red: 0.78, green: 0.86, blue: 0.95), Color(red: 0.92, green: 0.89, blue: 0.86), Color(red: 0.86, green: 0.80, blue: 0.74)]

        let launcher = LauncherView(
            catalog: catalog,
            motion: motion,
            forceDark: dark,
            onLaunch: { _ in },
            onDismiss: {},
            onToggleHotkey: { _ in },
            onToggleLoginItem: { _ in },
            isLoginItemEnabled: { false }
        )
        let backdrop = ZStack {
            LinearGradient(colors: bgColors, startPoint: .topLeading, endPoint: .bottomTrailing)
            launcher
        }
        .frame(width: 1020, height: 670)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))

        let size = NSSize(width: 1020, height: 670)
        let host = NSHostingView(rootView: backdrop)
        host.appearance = appearance
        host.frame = NSRect(origin: .zero, size: size)
        let win = NSWindow(contentRect: NSRect(origin: NSPoint(x: -4000, y: -4000), size: size), styleMask: [.borderless], backing: .buffered, defer: false)
        win.isOpaque = false
        win.backgroundColor = .clear
        win.appearance = appearance
        win.contentView = host
        win.orderBack(nil)
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.35))

        if let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(size.width * 2),
            pixelsHigh: Int(size.height * 2),
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ) {
            rep.size = size
            host.cacheDisplay(in: host.bounds, to: rep)
            if let data = rep.representation(using: .png, properties: [:]) {
                try? data.write(to: outDir.appendingPathComponent(filename))
            }
        }
        win.orderOut(nil)
    }

    capture(dark: true, listMode: false, filename: "dark.png")
    capture(dark: false, listMode: false, filename: "light.png")
    capture(dark: true, listMode: true, filename: "list.png")
    catalog.language = prevLang
    exit(0)
}

let app = NSApplication.shared
let delegate = LauncherAppDelegate()
app.delegate = delegate
app.run()
