// Link Opener — set as the default browser; every link shows a profile picker,
// then opens in that Chrome profile.
import AppKit
import SwiftUI

struct Profile: Identifiable {
    let id: String      // Chrome folder name, e.g. "Profile 3"
    let name: String
    let email: String
    let color: Color        // Chrome's theme color for the profile
    let tint: Color         // lighter highlight color
    let picture: NSImage?   // Google account photo
}

let chromeDir = NSHomeDirectory() + "/Library/Application Support/Google/Chrome"

func chromeColor(_ v: Any?, fallback: Color) -> Color {
    guard let n = v as? NSNumber else { return fallback }
    let argb = UInt32(truncatingIfNeeded: n.int64Value)
    return Color(red: Double((argb >> 16) & 0xFF) / 255,
                 green: Double((argb >> 8) & 0xFF) / 255,
                 blue: Double(argb & 0xFF) / 255)
}

func loadProfiles() -> [Profile] {
    let path = chromeDir + "/Local State"
    guard let data = FileManager.default.contents(atPath: path),
          let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let profile = json["profile"] as? [String: Any],
          let cache = profile["info_cache"] as? [String: [String: Any]] else { return [] }
    return cache.map { id, info in
        let pic = (info["gaia_picture_file_name"] as? String).flatMap {
            NSImage(contentsOfFile: "\(chromeDir)/\(id)/\($0)")
        }
        return Profile(id: id,
                       name: info["name"] as? String ?? id,
                       email: info["user_name"] as? String ?? "",
                       color: chromeColor(info["profile_color_seed"], fallback: .gray),
                       tint: chromeColor(info["profile_highlight_color"], fallback: .gray.opacity(0.2)),
                       picture: pic)
    }
    .sorted { ($0.name.lowercased(), $0.email) < ($1.name.lowercased(), $1.email) }
}

let chromeID = "com.google.Chrome"

func log(_ msg: String) {
    let line = "\(Date()) \(msg)\n"
    let path = NSHomeDirectory() + "/Library/Logs/LinkOpener.log"
    if let h = FileHandle(forWritingAtPath: path) {
        h.seekToEndOfFile(); h.write(line.data(using: .utf8)!); try? h.close()
    } else {
        try? line.write(toFile: path, atomically: true, encoding: .utf8)
    }
}

// The app a link was clicked in (Slack, Mail, WhatsApp…).
struct SourceApp {
    let name: String
    let bundleID: String
}

// Who sent us the link: the Apple event's sender if it's a normal app,
// otherwise the app in front (the one you clicked in).
func currentSourceApp() -> SourceApp? {
    var app: NSRunningApplication?
    if let event = NSAppleEventManager.shared().currentAppleEvent,
       let pid = event.attributeDescriptor(forKeyword: keySenderPIDAttr)?.int32Value, pid > 0,
       let sender = NSRunningApplication(processIdentifier: pid),
       sender.activationPolicy == .regular {
        app = sender
    } else if let front = NSWorkspace.shared.frontmostApplication,
              front.bundleIdentifier != Bundle.main.bundleIdentifier {
        app = front
    }
    guard let app else { return nil }
    return SourceApp(name: app.localizedName ?? "", bundleID: app.bundleIdentifier ?? "")
}

// Rules: links that always open in a given profile, skipping the picker.
// Edit ~/Library/Application Support/Link Opener/rules.json — no rebuild needed.
// Keys are a profile name, email, or Chrome folder. Values are:
//   "github.com"   a domain (also matches its subdomains)
//   "app:Slack"    links clicked in that app (app name or bundle ID)
// Domain rules win over app rules.
let rulesPath = NSHomeDirectory() + "/Library/Application Support/Link Opener/rules.json"
// A fresh install starts with no rules (always show the picker).
// See rules.example.json for the format.
let defaultRules = "{}\n"

func loadRules() -> [String: [String]] {
    let fm = FileManager.default
    if !fm.fileExists(atPath: rulesPath) {
        try? fm.createDirectory(atPath: (rulesPath as NSString).deletingLastPathComponent,
                                withIntermediateDirectories: true)
        try? defaultRules.write(toFile: rulesPath, atomically: true, encoding: .utf8)
    }
    guard let data = fm.contents(atPath: rulesPath),
          let rules = try? JSONSerialization.jsonObject(with: data) as? [String: [String]] else {
        log("rules.json missing or invalid"); return [:]
    }
    return rules
}

func ruleProfile(for url: URL, from source: SourceApp?, in profiles: [Profile]) -> Profile? {
    var host = url.host?.lowercased() ?? ""
    if host.hasPrefix("www.") { host = String(host.dropFirst(4)) }
    let rules = loadRules()

    func profile(_ key: String) -> Profile? {
        let k = key.lowercased()
        return profiles.first { $0.name.lowercased() == k || $0.email.lowercased() == k || $0.id.lowercased() == k }
    }

    // 1. Site rules: "github.com" (and subdomains), or "google.com/maps" (path prefix too)
    let path = url.path.lowercased()
    func matches(_ entry: String) -> Bool {
        let parts = entry.split(separator: "/", maxSplits: 1).map(String.init)
        guard let domain = parts.first, host == domain || host.hasSuffix("." + domain) else { return false }
        guard parts.count == 2 else { return true }
        let prefix = "/" + parts[1]
        return path == prefix || path.hasPrefix(prefix.hasSuffix("/") ? prefix : prefix + "/")
    }
    for (key, entries) in rules {
        let sites = entries.map { $0.lowercased() }.filter { !$0.hasPrefix("app:") }
        if !host.isEmpty, sites.contains(where: matches),
           let p = profile(key) {
            log("rule: \(host) → \(p.name)")
            return p
        }
    }
    // 2. Source-app rules
    if let source = source {
        let name = source.name.lowercased(), id = source.bundleID.lowercased()
        for (key, entries) in rules {
            let apps = entries.map { $0.lowercased() }.filter { $0.hasPrefix("app:") }
                .map { String($0.dropFirst(4)).trimmingCharacters(in: .whitespaces) }
            if apps.contains(where: { $0 == name || $0 == id }), let p = profile(key) {
                log("rule: from \(source.name) → \(p.name)")
                return p
            }
        }
    }
    return nil
}

func activateChrome() {
    // Going through the launcher works even when Link Opener isn't the active app
    // (e.g. rule matches, where no picker was shown).
    guard let chromeApp = NSWorkspace.shared.urlForApplication(withBundleIdentifier: chromeID) else { return }
    let cfg = NSWorkspace.OpenConfiguration()
    cfg.activates = true
    NSWorkspace.shared.openApplication(at: chromeApp, configuration: cfg) { _, _ in }
}

func openInChrome(_ url: URL, profile: Profile?) {
    guard let chromeApp = NSWorkspace.shared.urlForApplication(withBundleIdentifier: chromeID) else {
        log("Chrome not found"); return
    }
    var args: [String] = []
    if let p = profile { args.append("--profile-directory=\(p.id)") }
    args.append(url.absoluteString)
    log("open \(url.absoluteString) in \(profile?.id ?? "default")")

    // Let Chrome take focus (macOS 14+ blocks apps from stealing it otherwise).
    NSApp.yieldActivation(toApplicationWithBundleIdentifier: chromeID)

    if NSRunningApplication.runningApplications(withBundleIdentifier: chromeID).isEmpty {
        // Chrome is closed: launch it with the profile.
        let cfg = NSWorkspace.OpenConfiguration()
        cfg.arguments = args
        cfg.activates = true
        NSWorkspace.shared.openApplication(at: chromeApp, configuration: cfg) { _, err in
            if let err { log("launch failed: \(err.localizedDescription)") }
        }
        return
    }

    // Chrome is running: its binary hands the URL to the running Chrome,
    // which puts it in that profile's window, then exits.
    let task = Process()
    task.executableURL = chromeApp.appendingPathComponent("Contents/MacOS/Google Chrome")
    task.arguments = args
    task.terminationHandler = { _ in
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { activateChrome() }
    }
    do { try task.run() } catch { log("run failed: \(error.localizedDescription)") }
}

struct PickerView: View {
    let url: URL
    let profiles: [Profile]
    let lastID: String?
    let source: SourceApp?
    let choose: (Profile?) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(url.host ?? url.absoluteString)
                    .font(.headline).lineLimit(1)
                Spacer()
                if let source, !source.name.isEmpty {
                    Text("from \(source.name)")
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Text(url.absoluteString)
                .font(.caption).foregroundStyle(.secondary)
                .lineLimit(1).truncationMode(.middle)
                .padding(.bottom, 6)
            ForEach(profiles.prefix(9)) { p in
                ProfileRow(profile: p, isLast: p.id == lastID) { choose(p) }
            }
            Text("Click a profile  ·  Return = last used  ·  Esc = cancel")
                .font(.caption2).foregroundStyle(.secondary)
                .padding(.top, 6)
        }
        .padding(14)
        .frame(width: 340)
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

struct ProfileRow: View {
    let profile: Profile
    let isLast: Bool
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                avatar
                VStack(alignment: .leading, spacing: 1) {
                    Text(profile.name).font(.body.weight(.semibold))
                    if !profile.email.isEmpty {
                        Text(profile.email).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if isLast { Text("↩").foregroundStyle(.secondary) }
            }
            .padding(.horizontal, 8).padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 9)
                    .fill(profile.tint.opacity(hover ? 0.75 : (isLast ? 0.5 : 0.28)))
            )
            .overlay(alignment: .leading) {
                RoundedRectangle(cornerRadius: 2).fill(profile.color)
                    .frame(width: 4).padding(.vertical, 8)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .onHover { hover = $0 }
    }

    @ViewBuilder var avatar: some View {
        Group {
            if let img = profile.picture {
                Image(nsImage: img).resizable().scaledToFill()
            } else {
                ZStack {
                    profile.color
                    Text(String(profile.name.prefix(1)).uppercased())
                        .font(.headline).foregroundStyle(.white)
                }
            }
        }
        .frame(width: 34, height: 34)
        .clipShape(Circle())
        .overlay(Circle().stroke(profile.color, lineWidth: 3))
        .padding(.leading, 6)
    }
}

final class KeyPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    var panel: KeyPanel?
    var queue: [(URL, SourceApp?)] = []
    var current: URL?
    var profiles: [Profile] = []
    var keyMonitor: Any?
    let lastKey = "lastProfileID"

    func application(_ application: NSApplication, open urls: [URL]) {
        let source = currentSourceApp()
        log("link from \(source.map { "\($0.name) (\($0.bundleID))" } ?? "unknown app")")
        queue.append(contentsOf: urls.map { ($0, source) })
        if current == nil { showNext() }
    }

    // Demo mode (`LinkOpener --demo`): made-up profiles, nothing is opened.
    // Used to take the README screenshot without showing real accounts.
    var demo = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard demo else { return }
        queue = [(URL(string: "https://www.figma.com/design/roadmap-q3")!,
                  SourceApp(name: "Slack", bundleID: "com.tinyspeck.slackmacgap"))]
        showNext()
    }

    static let demoProfiles: [Profile] = [
        ("Personal", "me@gmail.com", Color(red: 0.85, green: 0.20, blue: 0.55)),
        ("Work", "me@company.com", Color(red: 0.15, green: 0.45, blue: 0.90)),
        ("Side Project", "hello@sideproject.io", Color(red: 0.10, green: 0.62, blue: 0.45)),
        ("Client", "me@client.com", Color(red: 0.95, green: 0.55, blue: 0.10)),
        ("Family", "family@gmail.com", Color(red: 0.50, green: 0.35, blue: 0.85)),
    ].enumerated().map { i, p in
        Profile(id: "Profile \(i)", name: p.0, email: p.1, color: p.2,
                tint: p.2.opacity(0.35), picture: nil)
    }

    func showNext() {
        guard !queue.isEmpty else { current = nil; return }
        let (url, source) = queue.removeFirst()
        current = url
        profiles = demo ? Self.demoProfiles : loadProfiles()
        if profiles.isEmpty { openInChrome(url, profile: nil); showNext(); return }
        if !demo, let p = ruleProfile(for: url, from: source, in: profiles) {
            NSApp.activate()   // become active so we can hand focus to Chrome
            openInChrome(url, profile: p)
            current = nil
            showNext()
            return
        }

        let lastID = demo ? "Profile 1" : UserDefaults.standard.string(forKey: lastKey)
        let view = PickerView(url: url, profiles: profiles, lastID: lastID, source: source) { [weak self] p in
            self?.finish(with: p)
        }
        let host = NSHostingView(rootView: view)
        host.frame.size = host.fittingSize

        let panel = KeyPanel(contentRect: host.frame, styleMask: [.borderless],
                             backing: .buffered, defer: false)
        panel.contentView = host
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .floating
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]

        // Place near the mouse, kept on screen.
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main!
        let vf = screen.visibleFrame
        var origin = NSPoint(x: mouse.x - 40, y: mouse.y - host.frame.height + 20)
        origin.x = max(vf.minX + 8, min(origin.x, vf.maxX - host.frame.width - 8))
        origin.y = max(vf.minY + 8, min(origin.y, vf.maxY - host.frame.height - 8))
        panel.setFrameOrigin(origin)

        self.panel = panel
        NSApp.activate()
        panel.makeKeyAndOrderFront(nil)
        if demo { print("window \(panel.windowNumber)"); fflush(stdout); return }

        NotificationCenter.default.addObserver(self, selector: #selector(panelLostFocus),
                                               name: NSWindow.didResignKeyNotification, object: panel)
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            guard let self else { return e }
            switch e.keyCode {
            case 53: self.finish(with: nil); return nil                       // Esc
            case 36, 76:                                                     // Return / Enter
                let last = UserDefaults.standard.string(forKey: self.lastKey)
                self.finish(with: self.profiles.first { $0.id == last } ?? self.profiles.first)
                return nil
            default:
                if let c = e.charactersIgnoringModifiers, let n = Int(c),
                   n >= 1, n <= min(self.profiles.count, 9) {
                    self.finish(with: self.profiles[n - 1]); return nil
                }
                return e
            }
        }
    }

    @objc func panelLostFocus() { finish(with: nil) }

    func finish(with profile: Profile?) {
        guard let url = current else { return }
        current = nil
        if let m = keyMonitor { NSEvent.removeMonitor(m); keyMonitor = nil }
        if let panel {
            NotificationCenter.default.removeObserver(self, name: NSWindow.didResignKeyNotification, object: panel)
        }
        // Open while we're still the active app, so we can hand focus to Chrome.
        if let profile {
            UserDefaults.standard.set(profile.id, forKey: lastKey)
            openInChrome(url, profile: profile)
        } else {
            log("cancelled \(url.absoluteString)")
        }
        panel?.orderOut(nil)
        panel = nil
        if !queue.isEmpty { showNext() }
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
delegate.demo = CommandLine.arguments.contains("--demo")
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
