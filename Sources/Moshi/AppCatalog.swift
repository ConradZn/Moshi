import Foundation
import AppKit

enum AppCategory: String, CaseIterable, Identifiable {
    case all = "All"
    case social = "Social"
    case creativity = "Creativity"
    case productivity = "Productivity & Finance"
    case utilities = "Utilities"
    case other = "Other"

    var id: String { rawValue }

    var localizedTitle: String {
        let isCzech = (Locale.preferredLanguages.first?.lowercased().hasPrefix("cs") == true)
        if !isCzech { return rawValue }
        switch self {
        case .all: return "Vše"
        case .social: return "Sociální"
        case .creativity: return "Kreativita"
        case .productivity: return "Produktivita"
        case .utilities: return "Utility"
        case .other: return "Ostatní"
        }
    }
}

struct LaunchAppItem: Identifiable, Hashable {
    let id: String
    let name: String
    let englishName: String
    let url: URL
    let category: AppCategory
    let isUtility: Bool
}

final class AppCatalog: ObservableObject {
    @Published var apps: [LaunchAppItem] = []
    @Published var isLoading: Bool = false
    @Published var showUtilities: Bool = true {
        didSet { UserDefaults.standard.set(showUtilities, forKey: "Moshi.showUtilities") }
    }
    @Published var isListMode: Bool = false {
        didSet { UserDefaults.standard.set(isListMode, forKey: "Moshi.isListMode") }
    }
    @Published var hotkeyEnabled: Bool = true {
        didSet { UserDefaults.standard.set(hotkeyEnabled, forKey: "Moshi.hotkeyEnabled") }
    }

    /// Pre-rasterized bitmap icons keyed by app.id so scrolling never decodes .icns on the main thread.
    private var iconCache: [String: NSImage] = [:]
    private let cacheLock = NSLock()

    init() {
        let defaults = UserDefaults.standard
        if defaults.object(forKey: "Moshi.showUtilities") != nil {
            self.showUtilities = defaults.bool(forKey: "Moshi.showUtilities")
        }
        if defaults.object(forKey: "Moshi.isListMode") != nil {
            self.isListMode = defaults.bool(forKey: "Moshi.isListMode")
        }
        if defaults.object(forKey: "Moshi.hotkeyEnabled") != nil {
            self.hotkeyEnabled = defaults.bool(forKey: "Moshi.hotkeyEnabled")
        }
        reload()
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

    func reload() {
        isLoading = true
        let scale = NSScreen.main?.backingScaleFactor ?? 1.0
        let targetPx = Int(round(80.0 * max(scale, 2.0))) // crisp 160px bitmap ready for both LoDPI & HiDPI
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let discovered = Self.scanInstalledApps()
            var prebuilt: [String: NSImage] = [:]
            prebuilt.reserveCapacity(discovered.count)
            for app in discovered {
                prebuilt[app.id] = Self.prerenderIcon(forPath: app.url.path, pixelSize: targetPx)
            }
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.cacheLock.lock()
                self.iconCache = prebuilt
                self.cacheLock.unlock()
                self.apps = discovered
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

            for item in items {
                guard item.pathExtension.lowercased() == "app" else { continue }
                let stdPath = item.standardizedFileURL.path
                if stdPath == selfBundlePath { continue }

                let resolved = item.resolvingSymlinksInPath().path
                if seenCanonical.contains(resolved) { continue }
                seenCanonical.insert(resolved)

                let engName = item.deletingPathExtension().lastPathComponent
                let displayName = fm.displayName(atPath: item.path)
                    .replacingOccurrences(of: ".app", with: "", options: [.anchored, .backwards])
                let category = classify(url: item, englishName: engName, isUtilDir: isUtilDir)

                result.append(LaunchAppItem(
                    id: item.path,
                    name: displayName.isEmpty ? engName : displayName,
                    englishName: engName,
                    url: item,
                    category: category,
                    isUtility: isUtilDir || category == .utilities
                ))
            }
        }

        result.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        return result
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
