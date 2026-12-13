import Foundation
import AppKit

enum AppCategory: String, CaseIterable, Identifiable, Codable {
    case all = "All"
    case social = "Social"
    case creativity = "Creativity"
    case productivity = "Productivity & Finance"
    case utilities = "Utilities"
    case other = "Other"

    var id: String { rawValue }

    func localizedTitle(_ s: MoshiStrings) -> String {
        switch self {
        case .all: return s.catAll
        case .social: return s.catSocial
        case .creativity: return s.catCreativity
        case .productivity: return s.catProductivity
        case .utilities: return s.catUtilities
        case .other: return s.catOther
        }
    }
}

struct LaunchAppItem: Identifiable, Hashable, Codable {
    let id: String
    let name: String
    let englishName: String
    let url: URL
    let category: AppCategory
    let isUtility: Bool
    /// Pre-folded lowercase ASCII/diacritic-stripped search key for <0.2 ms instant filtering.
    let searchKey: String

    init(id: String, name: String, englishName: String, url: URL, category: AppCategory, isUtility: Bool) {
        self.id = id
        self.name = name
        self.englishName = englishName
        self.url = url
        self.category = category
        self.isUtility = isUtility
        self.searchKey = Self.normalizeQuery(name + " " + englishName)
    }

    static func normalizeQuery(_ raw: String) -> String {
        raw.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

final class AppCatalog: ObservableObject {
    @Published var apps: [LaunchAppItem] = []
    @Published var isLoading: Bool = false
    @Published var language: MoshiLang {
        didSet { UserDefaults.standard.set(language.rawValue, forKey: "Moshi.language") }
    }
    @Published var hiddenAppPaths: Set<String> = [] {
        didSet { UserDefaults.standard.set(Array(hiddenAppPaths), forKey: "Moshi.hiddenAppPaths") }
    }
    @Published var showUtilities: Bool = true {
        didSet { UserDefaults.standard.set(showUtilities, forKey: "Moshi.showUtilities") }
    }
    @Published var isListMode: Bool = false {
        didSet { UserDefaults.standard.set(isListMode, forKey: "Moshi.isListMode") }
    }
    @Published var hotkeyEnabled: Bool = true {
        didSet { UserDefaults.standard.set(hotkeyEnabled, forKey: "Moshi.hotkeyEnabled") }
    }

    var strings: MoshiStrings { MoshiStrings.forLang(language) }

    /// Pre-rasterized bitmap icons keyed by app.id so scrolling never decodes .icns on the main thread.
    private var iconCache: [String: NSImage] = [:]
    private let cacheLock = NSLock()
    /// In-memory set of normalized app paths currently pinned in the macOS Dock (O(1) lookup, ZERO main-thread Process calls!).
    private var dockAppPaths: Set<String> = []
    private let dockLock = NSLock()
    private var dirWatchers: [DispatchSourceFileSystemObject] = []
    private var dirFDs: [Int32] = []
    private var watchDebounce: DispatchWorkItem?
    private var lastDirFingerprint: String = ""
    private var isReloading: Bool = false
    private let reloadLock = NSLock()

    private static var diskCacheURL: URL {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("io.github.conradzn.moshi/catalog-v2.json")
    }

    deinit {
        stopDirectoryWatchers()
    }

    init() {
        let defaults = UserDefaults.standard
        if let savedLang = defaults.string(forKey: "Moshi.language"),
           let parsed = MoshiLang(rawValue: savedLang) {
            self.language = parsed
        } else {
            self.language = MoshiLang.systemDefault
        }
        if let savedHidden = defaults.stringArray(forKey: "Moshi.hiddenAppPaths") {
            self.hiddenAppPaths = Set(savedHidden)
        }
        if defaults.object(forKey: "Moshi.showUtilities") != nil {
            self.showUtilities = defaults.bool(forKey: "Moshi.showUtilities")
        }
        if defaults.object(forKey: "Moshi.isListMode") != nil {
            self.isListMode = defaults.bool(forKey: "Moshi.isListMode")
        }
        if defaults.object(forKey: "Moshi.hotkeyEnabled") != nil {
            self.hotkeyEnabled = defaults.bool(forKey: "Moshi.hotkeyEnabled")
        }
        // Instant <2 ms warm load from disk cache so the window NEVER opens empty, even on cold launch
        if let cached = Self.loadDiskCache(), !cached.isEmpty {
            self.apps = cached
        }
        refreshDockCacheAsync()
        reload(incremental: !self.apps.isEmpty)
        startDirectoryWatchers()
    }

    private static func loadDiskCache() -> [LaunchAppItem]? {
        guard let data = try? Data(contentsOf: diskCacheURL),
              let items = try? JSONDecoder().decode([LaunchAppItem].self, from: data) else {
            return nil
        }
        return items
    }

    private static func saveDiskCache(_ items: [LaunchAppItem]) {
        let url = diskCacheURL
        let dir = url.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(items) {
            try? data.write(to: url, options: .atomic)
        }
    }

    private static var watchedDirPaths: [String] {
        let homeApps = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications").path
        return [
            "/Applications",
            "/Applications/Utilities",
            homeApps,
            "/System/Applications",
            "/System/Applications/Utilities"
        ]
    }

    private static func computeDirFingerprint() -> String {
        let fm = FileManager.default
        return watchedDirPaths.map { path in
            let mtime = (try? fm.attributesOfItem(atPath: path)[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
            let count = (try? fm.contentsOfDirectory(atPath: path).count) ?? -1
            return "\(path):\(Int(mtime)):\(count)"
        }.joined(separator: "|")
    }

    private func startDirectoryWatchers() {
        stopDirectoryWatchers()
        for path in Self.watchedDirPaths {
            let fd = open(path, O_EVTONLY)
            guard fd >= 0 else { continue }
            dirFDs.append(fd)
            let src = DispatchSource.makeFileSystemObjectSource(
                fileDescriptor: fd,
                eventMask: [.write, .rename, .delete, .extend],
                queue: DispatchQueue.global(qos: .utility)
            )
            src.setEventHandler { [weak self] in
                self?.scheduleDebouncedReload()
            }
            src.setCancelHandler {
                close(fd)
            }
            src.resume()
            dirWatchers.append(src)
        }
    }

    private func stopDirectoryWatchers() {
        watchDebounce?.cancel()
        watchDebounce = nil
        for src in dirWatchers {
            src.cancel()
        }
        dirWatchers.removeAll()
        dirFDs.removeAll()
    }

    private func scheduleDebouncedReload() {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.watchDebounce?.cancel()
            let work = DispatchWorkItem { [weak self] in
                self?.reload(incremental: true)
            }
            self.watchDebounce = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45, execute: work)
        }
    }

    /// Ultra-fast background freshness check called when launcher opens (0 ms UI impact).
    func refreshIfDirectoriesChanged() {
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let self = self else { return }
            let fp = Self.computeDirFingerprint()
            if fp != self.lastDirFingerprint {
                self.reload(incremental: true)
            }
        }
    }

    func hideApp(_ app: LaunchAppItem) {
        hiddenAppPaths.insert(app.id)
    }

    func unhideApp(path: String) {
        hiddenAppPaths.remove(path)
    }

    func unhideAllApps() {
        hiddenAppPaths.removeAll()
    }

    private static func normalizePath(_ path: String) -> String {
        let trimmed = path.hasSuffix("/") && path.count > 1 ? String(path.dropLast()) : path
        return trimmed.lowercased()
    }

    /// Reads pinned Dock apps asynchronously via UserDefaults (0 ms UI impact, zero fork/exec!).
    func refreshDockCacheAsync() {
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let self = self else { return }
            var paths: Set<String> = []
            if let dockDefaults = UserDefaults(suiteName: "com.apple.dock"),
               let persistent = dockDefaults.array(forKey: "persistent-apps") as? [[String: Any]] {
                for item in persistent {
                    if let tileData = item["tile-data"] as? [String: Any],
                       let fileData = tileData["file-data"] as? [String: Any],
                       let urlStr = fileData["_CFURLString"] as? String,
                       let url = URL(string: urlStr) {
                        paths.insert(Self.normalizePath(url.path))
                    }
                }
            }
            self.dockLock.lock()
            self.dockAppPaths = paths
            self.dockLock.unlock()
        }
    }

    /// Instant O(1) in-memory check (never blocks main thread with /usr/bin/defaults!).
    func isAppInDock(_ app: LaunchAppItem) -> Bool {
        let key = Self.normalizePath(app.url.path)
        dockLock.lock()
        let found = dockAppPaths.contains(key)
        dockLock.unlock()
        return found
    }

    func toggleDockPin(for app: LaunchAppItem) {
        let appPath = app.url.path
        let appName = app.name
        let normKey = Self.normalizePath(appPath)
        // Optimistically update in-memory cache immediately
        dockLock.lock()
        if dockAppPaths.contains(normKey) {
            dockAppPaths.remove(normKey)
        } else {
            dockAppPaths.insert(normKey)
        }
        dockLock.unlock()

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let pyScript = """
            import subprocess, plistlib, sys, urllib.parse
            app_path = sys.argv[1]
            app_label = sys.argv[2]
            raw = subprocess.check_output(['defaults', 'export', 'com.apple.dock', '-'])
            dock = plistlib.loads(raw)
            apps = dock.get('persistent-apps', [])
            norm_target = app_path.rstrip('/')
            kept = []
            removed = False
            for item in apps:
                url = item.get('tile-data', {}).get('file-data', {}).get('_CFURLString', '')
                parsed = urllib.parse.unquote(urllib.parse.urlparse(url).path).rstrip('/')
                if parsed == norm_target:
                    removed = True
                    continue
                kept.append(item)
            if not removed:
                file_url = 'file://' + urllib.parse.quote(norm_target) + '/'
                kept.append({
                    'tile-data': {
                        'file-data': {'_CFURLString': file_url, '_CFURLStringType': 15},
                        'file-label': app_label,
                        'file-type': 41
                    },
                    'tile-type': 'file-tile'
                })
            dock['persistent-apps'] = kept
            subprocess.run(['defaults', 'import', 'com.apple.dock', '-'], input=plistlib.dumps(dock, fmt=plistlib.FMT_BINARY), check=True)
            subprocess.run(['killall', 'Dock'], check=False)
            """
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
            proc.arguments = ["-c", pyScript, appPath, appName]
            try? proc.run()
            proc.waitUntilExit()
            self?.refreshDockCacheAsync()
        }
    }

    func openGetInfo(for app: LaunchAppItem) {
        let escaped = app.url.path.replacingOccurrences(of: "\"", with: "\\\"")
        let script = """
        tell application "Finder"
            activate
            open information window of (POSIX file "\(escaped)" as alias)
        end tell
        """
        DispatchQueue.global(qos: .userInitiated).async {
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            proc.arguments = ["-e", script]
            try? proc.run()
        }
    }

    func icon(for app: LaunchAppItem) -> NSImage {
        cacheLock.lock()
        if let cached = iconCache[app.id] {
            cacheLock.unlock()
            return cached
        }
        cacheLock.unlock()

        let rendered = Self.prerenderIcon(forPath: app.url.path, pixelSize: 160)
        cacheLock.lock()
        iconCache[app.id] = rendered
        cacheLock.unlock()
        return rendered
    }

    func reload(incremental: Bool = false) {
        reloadLock.lock()
        if isReloading {
            reloadLock.unlock()
            return
        }
        isReloading = true
        reloadLock.unlock()

        if !incremental && apps.isEmpty {
            DispatchQueue.main.async { self.isLoading = true }
        }
        let scale = NSScreen.main?.backingScaleFactor ?? 1.0
        let targetPx = Int(round(80.0 * max(scale, 2.0))) // crisp 160px bitmap ready for both LoDPI & HiDPI
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            defer {
                self.reloadLock.lock()
                self.isReloading = false
                self.reloadLock.unlock()
            }
            let fp = Self.computeDirFingerprint()
            let discovered = Self.scanInstalledApps()
            Self.saveDiskCache(discovered)

            self.cacheLock.lock()
            let existingCache = incremental ? self.iconCache : [:]
            self.cacheLock.unlock()

            var prebuilt: [String: NSImage] = [:]
            prebuilt.reserveCapacity(discovered.count)
            for app in discovered {
                if let cached = existingCache[app.id] {
                    prebuilt[app.id] = cached
                } else {
                    prebuilt[app.id] = Self.prerenderIcon(forPath: app.url.path, pixelSize: targetPx)
                }
            }
            DispatchQueue.main.async {
                self.lastDirFingerprint = fp
                self.cacheLock.lock()
                self.iconCache = prebuilt
                self.cacheLock.unlock()
                if self.apps != discovered {
                    self.apps = discovered
                }
                self.isLoading = false
            }
        }
    }

    /// Flattens multi-representation .icns into a single fast CGImage-backed NSImage for 60 FPS scrolling.
    private static func prerenderIcon(forPath path: String, pixelSize: Int) -> NSImage {
        let src = NSWorkspace.shared.icon(forFile: path)
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pixelSize,
            pixelsHigh: pixelSize,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            return src
        }
        NSGraphicsContext.saveGraphicsState()
        if let ctx = NSGraphicsContext(bitmapImageRep: rep) {
            NSGraphicsContext.current = ctx
            ctx.imageInterpolation = .high
            src.draw(
                in: NSRect(x: 0, y: 0, width: pixelSize, height: pixelSize),
                from: .zero,
                operation: .copy,
                fraction: 1.0
            )
        }
        NSGraphicsContext.restoreGraphicsState()

        let flat = NSImage(size: NSSize(width: 80, height: 80))
        flat.addRepresentation(rep)
        return flat
    }

    private static func scanInstalledApps() -> [LaunchAppItem] {
        let fm = FileManager.default
        let homeApps = fm.homeDirectoryForCurrentUser.appendingPathComponent("Applications").path
        let dirs: [(String, Bool)] = [
            ("/Applications", false),
            (homeApps, false),
            ("/System/Applications", false),
            ("/System/Applications/Utilities", true)
        ]

        let selfBundlePath = Bundle.main.bundleURL.standardizedFileURL.path
        var seenCanonical: Set<String> = []
        var result: [LaunchAppItem] = []

        for (dirPath, isUtilDir) in dirs {
            let dirURL = URL(fileURLWithPath: dirPath, isDirectory: true)
            guard let items = try? fm.contentsOfDirectory(
                at: dirURL,
                includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
                options: [.skipsHiddenFiles]
            ) else { continue }

            // Collect top-level .app bundles AND 1-level nested .app bundles (e.g. /Applications/Utilities/...)
            var candidates: [(URL, Bool)] = []
            for item in items {
                if item.pathExtension.lowercased() == "app" {
                    candidates.append((item, isUtilDir))
                } else if !dirPath.hasPrefix("/System/Applications") {
                    let isSubdir = (try? item.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
                    if isSubdir, let subItems = try? fm.contentsOfDirectory(
                        at: item,
                        includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
                        options: [.skipsHiddenFiles]
                    ) {
                        let subIsUtil = isUtilDir || item.lastPathComponent.lowercased().contains("utilit")
                        for sub in subItems where sub.pathExtension.lowercased() == "app" {
                            candidates.append((sub, subIsUtil))
                        }
                    }
                }
            }

            for (item, itemIsUtil) in candidates {
                let stdPath = item.standardizedFileURL.path
                if stdPath == selfBundlePath { continue }

                let resolved = item.resolvingSymlinksInPath().path
                if seenCanonical.contains(resolved) { continue }
                seenCanonical.insert(resolved)

                let engName = item.deletingPathExtension().lastPathComponent
                let displayName = Self.localizedAppDisplayName(for: item, fallback: engName)
                let category = classify(url: item, englishName: engName, isUtilDir: itemIsUtil)

                result.append(LaunchAppItem(
                    id: item.path,
                    name: displayName.isEmpty ? engName : displayName,
                    englishName: engName,
                    url: item,
                    category: category,
                    isUtility: itemIsUtil || category == .utilities
                ))
            }
        }

        result.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        return result
    }

    /// Resolves the true macOS localized display name (e.g. "Snímek obrazovky" for Screenshot.app on Czech macOS)
    /// using fast local filesystem lookups first (avoiding slow Spotlight mds IPC stalls under load).
    private static func localizedAppDisplayName(for url: URL, fallback: String) -> String {
        // 1. Direct InfoPlist.strings for the user's preferred macOS language (zero IPC, instant)
        if let pref = Locale.preferredLanguages.first {
            let langCode = String(pref.prefix(2)).lowercased()
            let stringsURL = url
                .appendingPathComponent("Contents/Resources/\(langCode).lproj/InfoPlist.strings")
            if let dict = NSDictionary(contentsOf: stringsURL) {
                if let disp = dict["CFBundleDisplayName"] as? String, !disp.isEmpty { return disp }
                if let name = dict["CFBundleName"] as? String, !name.isEmpty { return name }
            }
        }
        // 2. FileManager.displayName (local CoreServices localized name, handles Apple system apps instantly)
        let fmName = FileManager.default.displayName(atPath: url.path)
            .replacingOccurrences(of: ".app", with: "", options: [.anchored, .backwards])
        if !fmName.isEmpty && fmName != fallback {
            return fmName
        }
        return fmName.isEmpty ? fallback : fmName
    }

    private static func classify(url: URL, englishName: String, isUtilDir: Bool) -> AppCategory {
        let key = englishName.lowercased()

        let socialNames: Set<String> = [
            "messages", "mail", "facetime", "contacts", "discord", "slack", "telegram",
            "whatsapp", "signal", "zoom.us", "microsoft teams", "skype", "messenger", "viber"
        ]
        if socialNames.contains(key) { return .social }

        let creativityNames: Set<String> = [
            "photos", "music", "freeform", "garageband", "imovie", "photo booth",
            "image playground", "podcasts", "tv", "voice memos", "voicememos", "glyph",
            "figma", "blender", "gimp", "inkscape", "pixelmator pro", "final cut pro",
            "logic pro", "spotify", "vlc", "iina", "quicktime player", "preview"
        ]
        if creativityNames.contains(key) { return .creativity }

        let productivityNames: Set<String> = [
            "safari", "google chrome", "firefox", "arc", "brave browser", "microsoft edge",
            "notes", "calendar", "reminders", "books", "stocks", "weather", "maps",
            "news", "passwords", "calculator", "clock", "textedit", "stickies", "tips",
            "app store", "pages", "numbers", "keynote", "notion", "obsidian", "bear",
            "antigravity", "visual studio code", "cursor", "xcode", "github desktop", "siri"
        ]
        if productivityNames.contains(key) { return .productivity }

        if isUtilDir { return .utilities }
        let utilityNames: Set<String> = [
            "system settings", "automator", "font book", "image capture", "launchpad",
            "mission control", "shortcuts", "time machine", "dictionary", "findmy",
            "home", "iphone mirroring", "lensmc", "aera", "sharpscaler", "sheer",
            "betterdisplay", "raycast", "alfred", "iterm", "warp"
        ]
        if utilityNames.contains(key) { return .utilities }

        let plistURL = url.appendingPathComponent("Contents/Info.plist")
        if let dict = NSDictionary(contentsOf: plistURL),
           let cat = (dict["LSApplicationCategoryType"] as? String)?.lowercased() {
            if cat.contains("social") || cat.contains("communication") { return .social }
            if cat.contains("graphics") || cat.contains("design") || cat.contains("photo") ||
               cat.contains("video") || cat.contains("music") || cat.contains("entertainment") {
                return .creativity
            }
            if cat.contains("productivity") || cat.contains("finance") || cat.contains("business") ||
               cat.contains("reference") || cat.contains("news") || cat.contains("weather") ||
               cat.contains("education") || cat.contains("developer") {
                return .productivity
            }
            if cat.contains("utilities") { return .utilities }
        }

        return .other
    }
}
