// Glasswork appearance helper.
// Spotify forces its web view to dark, so the theme can't see the macOS appearance itself.
// This agent watches the system appearance and serves it to the theme on 127.0.0.1:47391.
// It also puts the theme and icon back after a Spotify update replaces the app.
import AppKit
import Network

let port: NWEndpoint.Port = 47391

final class Agent: NSObject {
  private var listener: NWListener?
  private var streams: [NWConnection] = []
  private var observation: NSKeyValueObservation?
  private(set) var mode = ""

  func start() {
    observation = NSApp.observe(\.effectiveAppearance, options: [.initial, .new]) { [weak self] _, _ in
      DispatchQueue.main.async { self?.refresh() }
    }
    startServer()
  }

  private func refresh() {
    let dark = NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
    let next = dark ? "dark" : "light"
    guard next != mode else { return }
    mode = next
    for c in streams { send(event: next, to: c) }
  }

  // Minimal HTTP: GET /mode -> "light"|"dark"; GET /events -> server-sent events.
  private func startServer() {
    let params = NWParameters.tcp
    params.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: port)
    params.allowLocalEndpointReuse = true
    guard let l = try? NWListener(using: params) else { exit(1) }
    l.newConnectionHandler = { [weak self] c in self?.accept(c) }
    l.stateUpdateHandler = { if case .failed = $0 { exit(1) } }
    l.start(queue: .main)
    listener = l
  }

  private func accept(_ c: NWConnection) {
    c.start(queue: .main)
    c.receive(minimumIncompleteLength: 1, maximumLength: 8192) { [weak self] data, _, _, _ in
      guard let self, let data, let req = String(data: data, encoding: .utf8) else { c.cancel(); return }
      let cors = "Access-Control-Allow-Origin: *\r\nCache-Control: no-cache\r\n"
      if req.hasPrefix("GET /events") {
        let head = "HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\n\(cors)Connection: keep-alive\r\n\r\nretry: 2000\n\n"
        c.send(content: head.data(using: .utf8), completion: .idempotent)
        self.streams.append(c)
        c.stateUpdateHandler = { [weak self] state in
          switch state {
          case .failed, .cancelled: self?.streams.removeAll { $0 === c }
          default: break
          }
        }
        self.send(event: self.mode, to: c)
      } else if req.hasPrefix("GET /window") {
        self.reply(c, type: "application/json", body: repairer.windowStatus)
      } else if req.hasPrefix("GET /icon") {
        self.reply(c, type: "application/json", body: repairer.iconStatus)
      } else if req.hasPrefix("POST /") {
        // Only Spotify's own page may ask for changes to the app, not any website open in a browser.
        guard req.contains("\r\nOrigin: https://xpui.app.spotify.com\r\n") else {
          c.send(content: "HTTP/1.1 403 Forbidden\r\nContent-Length: 0\r\nConnection: close\r\n\r\n".data(using: .utf8),
                 completion: .contentProcessed { _ in c.cancel() })
          return
        }
        if req.hasPrefix("POST /window/on ") { repairer.setLightWindow(true) }
        else if req.hasPrefix("POST /window/off ") { repairer.setLightWindow(false) }
        else if req.hasPrefix("POST /window/dismiss ") { repairer.dismissWindowError() }
        else if req.hasPrefix("POST /icon/on ") { repairer.setIcon(true) }
        else if req.hasPrefix("POST /icon/off ") { repairer.setIcon(false) }
        else if req.hasPrefix("POST /open-app-management ") {
          NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_AppBundles")!)
        }
        self.reply(c, type: "text/plain", body: "ok")
      } else {
        let body = req.hasPrefix("GET /mode") ? self.mode : "glasswork"
        let resp = "HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\n\(cors)Content-Length: \(body.utf8.count)\r\nConnection: close\r\n\r\n\(body)"
        c.send(content: resp.data(using: .utf8), completion: .contentProcessed { _ in c.cancel() })
      }
    }
  }

  private func reply(_ c: NWConnection, type: String, body: String) {
    let resp = "HTTP/1.1 200 OK\r\nContent-Type: \(type)\r\nAccess-Control-Allow-Origin: *\r\nCache-Control: no-cache\r\n"
      + "Content-Length: \(body.utf8.count)\r\nConnection: close\r\n\r\n\(body)"
    c.send(content: resp.data(using: .utf8), completion: .contentProcessed { _ in c.cancel() })
  }

  private func send(event: String, to c: NWConnection) {
    c.send(content: "data: \(event)\n\n".data(using: .utf8), completion: .contentProcessed { error in
      if error != nil { c.cancel() }
    })
  }
}

// Spotify updates install a fresh app bundle, dropping the Spicetify patch, Glasswork's icon, and the
// window patch: Spotify passes Chromium's force-dark-mode switch, which makes macOS draw its window
// chrome (border, traffic lights) dark whatever the system setting is. Renaming the switch in the
// binary turns that off; macOS won't run an edited binary, so the app is then signed again on this Mac.
// The window patch and the icon are opt-in (Settings > Theme > Window frame follows light and dark mode, App icon); the theme and icon only touch
// resources, which Spotify runs with unsigned, as it does under Spicetify.
// On each Spotify launch, check all three and put back what's missing. Reapplying the theme means quitting
// and reopening Spotify; that happens at most once per Spotify version, so a failure can't loop.
final class Repairer: NSObject {
  private let spotify = URL(fileURLWithPath: "/Applications/Spotify.app")
  private let bundleID = "com.spotify.client"
  private let queue = DispatchQueue(label: "glasswork.repair")
  private var busy = false
  private let lightWindowKey = "lightWindow"
  private var lightWindow: Bool {
    get { UserDefaults.standard.bool(forKey: lightWindowKey) }
    set { UserDefaults.standard.set(newValue, forKey: lightWindowKey) }
  }
  private let iconKey = "gwIcon"
  private var gwIcon: Bool {
    get { UserDefaults.standard.bool(forKey: iconKey) }
    set { UserDefaults.standard.set(newValue, forKey: iconKey) }
  }
  private var iconError = ""
  // Read by the server on the main thread while the repair queue may be busy for seconds.
  private var status = (working: false, error: "")
  private let statusLock = NSLock()
  private let log: FileHandle? = {
    let path = NSHomeDirectory() + "/Library/Logs/Glasswork.log"
    if !FileManager.default.fileExists(atPath: path) { FileManager.default.createFile(atPath: path, contents: nil) }
    let handle = FileHandle(forWritingAtPath: path)
    handle?.seekToEndOfFile()
    return handle
  }()

  func start() {
    // Installs from before the setting existed already have the patched window; they keep it.
    if UserDefaults.standard.object(forKey: lightWindowKey) == nil { lightWindow = windowPatched }
    // Likewise, an icon installed before the setting existed stays on.
    if UserDefaults.standard.object(forKey: iconKey) == nil { gwIcon = iconInstalled }
    NSWorkspace.shared.notificationCenter.addObserver(
      self, selector: #selector(launched(_:)), name: NSWorkspace.didLaunchApplicationNotification, object: nil)
    queue.async { self.repairIfNeeded(running: self.isRunning) }
  }

  private var isRunning: Bool { !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty }

  @objc private func launched(_ note: Notification) {
    guard (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier == bundleID
    else { return }
    queue.async { self.repairIfNeeded(running: true) }
  }

  private var themeMissing: Bool {
    let index = spotify.appendingPathComponent("Contents/Resources/Apps/xpui/index.html")
    guard let html = try? String(contentsOf: index, encoding: .utf8) else { return true }
    return !html.contains("spicetify")
  }

  private var iconFiles: [(String, URL)] {
    guard let res = Bundle.main.resourceURL else { return [] }
    return [("Assets.car", res.appendingPathComponent("SpotifyAssets.car")),
            ("AppIcon.icns", res.appendingPathComponent("SpotifyIcon.icns"))]
  }

  // Assets.car embeds its build time, so only the .icns can be compared byte for byte.
  private var iconInstalled: Bool {
    guard let (name, ours) = iconFiles.last, let want = try? Data(contentsOf: ours) else { return false }
    return (try? Data(contentsOf: spotify.appendingPathComponent("Contents/Resources/\(name)"))) == want
  }
  private var iconAvailable: Bool { iconFiles.allSatisfy { FileManager.default.fileExists(atPath: $0.1.path) } }
  private var iconMissing: Bool { gwIcon && iconAvailable && !iconInstalled }
  // Spotify's own icon files, saved before Glasswork's replace them, so turning the setting off can put them back.
  private let originalIcon = URL(fileURLWithPath: NSHomeDirectory() + "/Library/Application Support/Glasswork/original-icon")

  private var binary: URL { spotify.appendingPathComponent("Contents/MacOS/Spotify") }
  private let forceDark = Data("force-dark-mode\0".utf8)

  // The project's first name; it must match force-dark-mode's length, and patched installs already carry it.
  private let noDark = Data("duo-nodark-mode\0".utf8)

  private var windowUnpatched: Bool {
    (try? Data(contentsOf: binary, options: .mappedIfSafe))?.range(of: forceDark) != nil
  }

  private var windowPatched: Bool {
    (try? Data(contentsOf: binary, options: .mappedIfSafe))?.range(of: noDark) != nil
  }

  var windowStatus: String {
    statusLock.lock(); defer { statusLock.unlock() }
    let error = status.error.replacingOccurrences(of: "\"", with: "'")
    return "{\"enabled\":\(lightWindow),\"working\":\(status.working),\"error\":\"\(error)\"}"
  }

  private func setStatus(working: Bool, error: String) {
    statusLock.lock(); status = (working, error); statusLock.unlock()
  }

  func dismissWindowError() { setStatus(working: false, error: "") }

  var iconStatus: String {
    statusLock.lock(); defer { statusLock.unlock() }
    return "{\"enabled\":\(gwIcon),\"available\":\(iconAvailable),\"error\":\"\(iconError)\"}"
  }

  // Only resources change, so Spotify keeps running; the Dock picks the new icon up at once.
  func setIcon(_ on: Bool) {
    gwIcon = on
    queue.async {
      let error = on ? self.installIcon() : self.restoreIcon()
      if !error.isEmpty { self.gwIcon = !on }
      self.statusLock.lock(); self.iconError = error; self.statusLock.unlock()
      self.note("app icon \(on ? "on" : "off"): \(error.isEmpty ? "done" : error)")
    }
  }

  // Turning the setting on or off edits the binary right away; Spotify quits first and reopens after.
  func setLightWindow(_ on: Bool) {
    lightWindow = on
    queue.async {
      guard !self.busy, on ? self.windowUnpatched : self.windowPatched else { return }
      self.busy = true
      defer { self.busy = false }
      self.setStatus(working: true, error: "")
      let running = self.isRunning
      if running { self.quitSpotify() }
      let (from, to) = on ? (self.forceDark, self.noDark) : (self.noDark, self.forceDark)
      var error = self.swapWindowSwitch(from: from, to: to)
      // An edited binary that isn't signed again won't launch; put it back as it was.
      if error.isEmpty && !self.sign() {
        _ = self.swapWindowSwitch(from: to, to: from)
        error = "signing failed"
      }
      if !error.isEmpty { self.lightWindow = !on }
      self.setStatus(working: false, error: error)
      self.note("light window \(on ? "on" : "off"): \(error.isEmpty ? "done" : error)")
      if running { NSWorkspace.shared.openApplication(at: self.spotify, configuration: .init()) }
    }
  }

  private var spotifyVersion: String {
    Bundle(url: spotify)?.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
  }

  private func repairIfNeeded(running: Bool) {
    guard !busy, FileManager.default.fileExists(atPath: spotify.path) else { return }
    let theme = themeMissing, icon = iconMissing, window = lightWindow && windowUnpatched
    guard theme || icon || window else { return }
    let version = spotifyVersion, key = "repairedVersion"
    guard UserDefaults.standard.string(forKey: key) != version else { return }
    UserDefaults.standard.set(version, forKey: key)
    busy = true
    defer { busy = false }
    note("Spotify \(version) needs repair (theme: \(theme), icon: \(icon), window: \(window))")
    let restart = running && (theme || window)
    if restart { quitSpotify() }
    if theme {
      let status = spicetify(["-n", "backup", "apply"])
      if status != 0 { note("spicetify backup apply failed (\(status))") }
    }
    let patched = window && swapWindowSwitch(from: forceDark, to: noDark).isEmpty
    if icon { installIcon() }
    if patched && !sign() { _ = swapWindowSwitch(from: noDark, to: forceDark) }
    if restart { NSWorkspace.shared.openApplication(at: spotify, configuration: .init()) }
    note("repair finished; theme ok: \(!themeMissing), icon ok: \(!iconMissing), window ok: \(!lightWindow || !windowUnpatched)")
  }

  // The two names are the same length, so the swap changes no offsets in the binary. Returns an error, or "".
  private func swapWindowSwitch(from: Data, to: Data) -> String {
    guard var data = try? Data(contentsOf: binary), let range = data.range(of: from) else { return "Spotify's app has changed" }
    data.replaceSubrange(range, with: to)
    do {
      try data.write(to: binary, options: .atomic)
      return ""
    } catch let error as CocoaError where error.code == .fileWriteNoPermission {
      return "permission"
    } catch {
      return error.localizedDescription
    }
  }

  // Editing the binary breaks Spotify's signature, and macOS won't launch a binary that doesn't match it.
  // A stable identity also keeps Spotify's keychain access from asking again after every update.
  @discardableResult
  private func sign() -> Bool {
    let pipe = Pipe()
    let find = Process()
    find.executableURL = URL(fileURLWithPath: "/usr/bin/security")
    find.arguments = ["find-identity", "-v", "-p", "codesigning"]
    find.standardOutput = pipe
    try? find.run()
    find.waitUntilExit()
    let out = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
    let identity = out.split(separator: "\n")
      .first { $0.contains("Developer ID Application") || $0.contains("Apple Development") }
      .flatMap { $0.split(separator: "\"").dropFirst().first.map(String.init) } ?? "-"
    let status = run("/usr/bin/codesign", ["--force", "--sign", identity, spotify.path])
    if status != 0 { note("codesign failed (\(status))") }
    return status == 0
  }

  private func quitSpotify() {
    for app in NSRunningApplication.runningApplications(withBundleIdentifier: bundleID) { app.terminate() }
    for _ in 0..<40 where isRunning { Thread.sleep(forTimeInterval: 0.25) }
    for app in NSRunningApplication.runningApplications(withBundleIdentifier: bundleID) { app.forceTerminate() }
    Thread.sleep(forTimeInterval: 0.5)
  }

  private func spicetify(_ args: [String]) -> Int32 {
    let dirs = ["/opt/homebrew/bin", "/usr/local/bin", NSHomeDirectory() + "/.spicetify"]
    guard let dir = dirs.first(where: { FileManager.default.isExecutableFile(atPath: $0 + "/spicetify") }) else {
      note("spicetify not found"); return -1
    }
    return run(dir + "/spicetify", args, path: (dirs + ["/usr/bin", "/bin", "/usr/sbin", "/sbin"]).joined(separator: ":"))
  }

  // Returns an error ("permission" when macOS's App Management blocks the change), or "".
  @discardableResult
  private func installIcon() -> String {
    let res = spotify.appendingPathComponent("Contents/Resources")
    // Spotify's icon is saved first, also after an update brings a new one.
    if !iconInstalled {
      try? FileManager.default.createDirectory(at: originalIcon, withIntermediateDirectories: true)
      for (name, _) in iconFiles {
        let saved = originalIcon.appendingPathComponent(name)
        try? FileManager.default.removeItem(at: saved)
        try? FileManager.default.copyItem(at: res.appendingPathComponent(name), to: saved)
      }
    }
    return replaceIcon(with: iconFiles.map { ($0.0, $0.1) })
  }

  private func restoreIcon() -> String {
    let saved = iconFiles.map { ($0.0, originalIcon.appendingPathComponent($0.0)) }
    guard saved.allSatisfy({ FileManager.default.fileExists(atPath: $0.1.path) }) else { return "" }
    let error = replaceIcon(with: saved)
    if error.isEmpty { try? FileManager.default.removeItem(at: originalIcon) }
    return error
  }

  private func replaceIcon(with files: [(String, URL)]) -> String {
    let res = spotify.appendingPathComponent("Contents/Resources")
    for (name, source) in files {
      do {
        _ = try FileManager.default.replaceItemAt(res.appendingPathComponent(name), withItemAt: copyToTemp(source))
      } catch let error as CocoaError where error.code == .fileWriteNoPermission {
        return "permission"
      } catch {
        note("icon copy failed: \(error.localizedDescription)"); return error.localizedDescription
      }
    }
    try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: spotify.path)
    _ = run("/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister",
            ["-f", spotify.path])
    // The Dock keeps its own icon cache in the per-user cache folder; without clearing it, the old icon stays.
    var buffer = [CChar](repeating: 0, count: Int(PATH_MAX))
    if confstr(_CS_DARWIN_USER_CACHE_DIR, &buffer, buffer.count) > 0 {
      try? FileManager.default.removeItem(atPath: String(cString: buffer) + "com.apple.dock.iconcache")
    }
    _ = run("/usr/bin/killall", ["Dock"])
    return ""
  }

  private func copyToTemp(_ url: URL) throws -> URL {
    let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.copyItem(at: url, to: tmp)
    return tmp
  }

  @discardableResult
  private func run(_ tool: String, _ args: [String], path: String? = nil) -> Int32 {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: tool)
    p.arguments = args
    var env = ProcessInfo.processInfo.environment
    if let path { env["PATH"] = path }
    p.environment = env
    p.standardOutput = log ?? FileHandle.nullDevice
    p.standardError = log ?? FileHandle.nullDevice
    do { try p.run() } catch { note("could not run \(tool): \(error.localizedDescription)"); return -1 }
    p.waitUntilExit()
    return p.terminationStatus
  }

  private func note(_ message: String) {
    log?.write("\(Date()) \(message)\n".data(using: .utf8)!)
  }
}

let app = NSApplication.shared
app.setActivationPolicy(.prohibited)
let agent = Agent()
agent.start()
let repairer = Repairer()
repairer.start()
app.run()
