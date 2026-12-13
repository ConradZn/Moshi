import AppKit
import SwiftUI
import Carbon
import QuartzCore

final class LauncherPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

final class LauncherAppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let catalog = AppCatalog()
    private let motion = LauncherMotionState()
    private var panel: LauncherPanel?
    private var animContainer: NSView?
    private var hostingView: NSHostingView<LauncherView>?
    private var hotKeyRef: EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?
    private var clickOutsideMonitor: Any?
    private var localKeyMonitor: Any?
    private var isShown: Bool = false
    private var lastHideTimestamp: CFAbsoluteTime = 0
    private var lastHideWasDockClick: Bool = false
    private var ignoreAutoDismissUntil: CFAbsoluteTime = 0
    private var animationToken: UInt64 = 0
    private var appNapActivity: NSObjectProtocol?
    private var wakeObserver: NSObjectProtocol?

    static weak var shared: LauncherAppDelegate?

    private var loginAgentURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents/io.github.conradzn.moshi.plist")
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        Self.shared = self
        // Accessory (LSUIElement) mode: NO running dot under the Dock icon & no menu bar icon — behaves just like native Launchpad!
        NSApp.setActivationPolicy(.accessory)

        // Never let macOS quietly terminate or nap Moshi while working in other apps (prevents cold-start empty grid)
        ProcessInfo.processInfo.disableAutomaticTermination("Moshi stays resident for instant Launchpad toggle")
        ProcessInfo.processInfo.disableSuddenTermination()
        appNapActivity = ProcessInfo.processInfo.beginActivity(
            options: [.userInitiatedAllowingIdleSystemSleep, .latencyCritical],
            reason: "Keep Moshi launcher responsive on instant wake"
        )

        motion.updateMetrics(for: NSScreen.main)
        setupPanel()
        if catalog.hotkeyEnabled {
            registerGlobalHotkey()
        }

        // Re-warm panel backing & refresh apps silently after Mac wakes from sleep
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self = self else { return }
            self.motion.updateMetrics(for: NSScreen.main)
            self.catalog.refreshIfDirectoriesChanged()
            if let p = self.panel, !self.isShown {
                // Touch layer off-screen so WindowServer keeps GPU backing warm after sleep
                p.alphaValue = 0.0
                p.orderBack(nil)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                    if !self.isShown {
                        p.orderOut(nil)
                        p.alphaValue = 1.0
                    }
                }
            }
        }

        showLauncher()
    }

    /// Triggered whenever the user clicks Moshi's pinned Dock icon (or opens Moshi.app again) while running in background.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if isShown {
            hideLauncher()
            return false
        }
        // If clicking the Dock icon just dismissed the panel via click-outside/resign on mouseDown,
        // keep it closed instead of immediately bouncing back open on mouseUp.
        let elapsed = CFAbsoluteTimeGetCurrent() - lastHideTimestamp
        let guardWindow: CFAbsoluteTime = lastHideWasDockClick ? 0.65 : 0.25
        if elapsed < guardWindow {
            return false
        }
        showLauncher()
        return false
    }

    func applicationDidResignActive(_ notification: Notification) {
        guard isShown else { return }
        if CFAbsoluteTimeGetCurrent() < ignoreAutoDismissUntil { return }
        hideLauncher()
    }

    func applicationWillTerminate(_ notification: Notification) {
        unregisterGlobalHotkey()
        if let act = appNapActivity {
            ProcessInfo.processInfo.endActivity(act)
            appNapActivity = nil
        }
        if let obs = wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(obs)
            wakeObserver = nil
        }
    }

    // MARK: - Floating Window Setup

    private func setupPanel() {
        let size = NSSize(width: motion.cardWidth + 60, height: motion.cardHeight + 60)
        let p = LauncherPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.hidesOnDeactivate = false
        p.level = .floating
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        p.isMovableByWindowBackground = false
        p.animationBehavior = .none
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

        // Wrap SwiftUI's NSHostingView inside a dedicated AppKit container view so CoreAnimation
        // open/close transforms & opacity NEVER fight with SwiftUI's internal layer updates.
        let container = NSView(frame: NSRect(origin: .zero, size: size))
        container.wantsLayer = true
        container.layer?.backgroundColor = NSColor.clear.cgColor

        let host = NSHostingView(rootView: rootView)
        host.frame = container.bounds
        host.autoresizingMask = [.width, .height]
        container.addSubview(host)
        p.contentView = container

        self.panel = p
        self.animContainer = container
        self.hostingView = host
    }

    private func centeredScaleTransform(scale: CGFloat, dy: CGFloat, size: CGSize) -> CATransform3D {
        var t = CATransform3DIdentity
        t = CATransform3DTranslate(t, size.width * 0.5, size.height * 0.5 + dy, 0)
        t = CATransform3DScale(t, scale, scale, 1.0)
        t = CATransform3DTranslate(t, -size.width * 0.5, -size.height * 0.5, 0)
        return t
    }

    func toggleLauncher() {
        if isShown {
            hideLauncher()
        } else {
            showLauncher()
        }
    }

    func showLauncher() {
        guard let p = panel else { return }
        animationToken &+= 1
        isShown = true
        lastHideWasDockClick = false
        // Brief grace window so a stray resignKey/activation transition when switching from another app never immediately cancels open
        ignoreAutoDismissUntil = CFAbsoluteTimeGetCurrent() + 0.22

        // Adapt dynamically to the active screen's resolution & DPI (no-op if unchanged)
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) ?? NSScreen.main
        motion.updateMetrics(for: screen)

        let winSize = NSSize(width: motion.cardWidth + 60, height: motion.cardHeight + 60)
        if p.frame.size != winSize {
            p.setContentSize(winSize)
            animContainer?.frame = NSRect(origin: .zero, size: winSize)
            hostingView?.frame = NSRect(origin: .zero, size: winSize)
        }

        if let vf = screen?.visibleFrame {
            let x = round(vf.midX - winSize.width / 2)
            let y = round(vf.midY - winSize.height / 2 + 10)
            let targetOrigin = NSPoint(x: x, y: y)
            if p.frame.origin != targetOrigin {
                p.setFrameOrigin(targetOrigin)
            }
        }

        p.ignoresMouseEvents = false
        p.alphaValue = 1.0
        NSApp.unhideWithoutActivation()
        NSApp.activate(ignoringOtherApps: true)
        p.orderFrontRegardless()
        p.makeKeyAndOrderFront(nil)

        // GPU-composited CoreAnimation spring pop + fade on our dedicated container layer (0 ms SwiftUI re-layout!)
        if let layer = animContainer?.layer {
            let startTransform = centeredScaleTransform(scale: 0.90, dy: -14, size: winSize)

            CATransaction.begin()
            CATransaction.setDisableActions(true)
            layer.removeAllAnimations()
            layer.opacity = 1.0
            layer.transform = CATransform3DIdentity
            CATransaction.commit()

            let scaleAnim = CASpringAnimation(keyPath: "transform")
            scaleAnim.fromValue = NSValue(caTransform3D: startTransform)
            scaleAnim.toValue = NSValue(caTransform3D: CATransform3DIdentity)
            scaleAnim.mass = 0.85
            scaleAnim.stiffness = 460
            scaleAnim.damping = 30
            scaleAnim.initialVelocity = 2.0
            scaleAnim.duration = scaleAnim.settlingDuration

            let fadeAnim = CABasicAnimation(keyPath: "opacity")
            fadeAnim.fromValue = 0.0
            fadeAnim.toValue = 1.0
            fadeAnim.duration = 0.13
            fadeAnim.timingFunction = CAMediaTimingFunction(name: .easeOut)

            layer.add(scaleAnim, forKey: "moshiOpenScale")
            layer.add(fadeAnim, forKey: "moshiOpenFade")
        }

        DispatchQueue.main.async { [weak self] in
            guard let self = self, self.isShown else { return }
            self.motion.focusSearchBar()
        }

        installEventMonitors()
        // Run freshness & Dock pin checks AFTER open animation finishes so I/O never delays first frame
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            self?.catalog.refreshIfDirectoriesChanged()
            self?.catalog.refreshDockCacheAsync()
        }
    }

    private func finishOrderOut(panel p: LauncherPanel, token: UInt64) {
        guard self.animationToken == token, !self.isShown else { return }
        p.orderOut(nil)
        p.alphaValue = 1.0
        if let layer = self.animContainer?.layer {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            layer.removeAllAnimations()
            layer.opacity = 1.0
            layer.transform = CATransform3DIdentity
            CATransaction.commit()
        }
        // Reset scroll to top & clear search while hidden so the NEXT open starts at top with 0 ms layout cost
        self.motion.resetForNextOpen()
    }

    func hideLauncher(immediate: Bool = false, fromDockClick: Bool = false) {
        removeEventMonitors()
        guard let p = panel else { return }
        if !isShown && !p.isVisible { return }

        isShown = false
        lastHideTimestamp = CFAbsoluteTimeGetCurrent()
        lastHideWasDockClick = fromDockClick
        animationToken &+= 1
        let token = animationToken
        p.ignoresMouseEvents = true

        guard !immediate, let layer = animContainer?.layer else {
            finishOrderOut(panel: p, token: token)
            return
        }

        let winSize = p.frame.size
        let currentTransform = layer.presentation()?.transform ?? CATransform3DIdentity
        let currentOpacity = layer.presentation()?.opacity ?? 1.0
        let endTransform = centeredScaleTransform(scale: 0.91, dy: -10, size: winSize)

        CATransaction.begin()
        let scaleAnim = CABasicAnimation(keyPath: "transform")
        scaleAnim.fromValue = NSValue(caTransform3D: currentTransform)
        scaleAnim.toValue = NSValue(caTransform3D: endTransform)
        scaleAnim.duration = 0.13
        scaleAnim.timingFunction = CAMediaTimingFunction(name: .easeIn)

        let fadeAnim = CABasicAnimation(keyPath: "opacity")
        fadeAnim.fromValue = currentOpacity
        fadeAnim.toValue = 0.0
        fadeAnim.duration = 0.12
        fadeAnim.timingFunction = CAMediaTimingFunction(name: .easeIn)

        layer.transform = endTransform
        layer.opacity = 0.0
        layer.add(scaleAnim, forKey: "moshiCloseScale")
        layer.add(fadeAnim, forKey: "moshiCloseFade")
        CATransaction.commit()

        // Guaranteed deterministic orderOut timer — never relies solely on CATransaction completion block,
        // so the floating window can NEVER get stuck visible on screen.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            self?.finishOrderOut(panel: p, token: token)
        }
    }

    func windowDidResignKey(_ notification: Notification) {
        guard isShown else { return }
        if CFAbsoluteTimeGetCurrent() < ignoreAutoDismissUntil { return }
        hideLauncher()
    }

    private func launch(_ app: LaunchAppItem) {
        hideLauncher(immediate: true)
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.openApplication(at: app.url, configuration: config, completionHandler: nil)
    }

    private func isMouseInDockArea() -> Bool {
        let pt = NSEvent.mouseLocation
        guard let scr = NSScreen.screens.first(where: { NSMouseInRect(pt, $0.frame, false) }) ?? NSScreen.main else {
            return false
        }
        // Dock sits outside visibleFrame (bottom, left, or right edge)
        return !NSMouseInRect(pt, scr.visibleFrame, false)
    }

    private func installEventMonitors() {
        removeEventMonitors()
        clickOutsideMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            guard let self = self, self.isShown else { return }
            if CFAbsoluteTimeGetCurrent() < self.ignoreAutoDismissUntil { return }
            self.hideLauncher(fromDockClick: self.isMouseInDockArea())
        }
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 { // Escape
                self?.hideLauncher()
                return nil
            }
            return event
        }
    }

    private func removeEventMonitors() {
        if let mon = clickOutsideMonitor {
            NSEvent.removeMonitor(mon)
            clickOutsideMonitor = nil
        }
        if let keyMon = localKeyMonitor {
            NSEvent.removeMonitor(keyMon)
            localKeyMonitor = nil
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
