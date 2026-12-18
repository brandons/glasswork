// Duo appearance helper.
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
      } else {
        let body = req.hasPrefix("GET /mode") ? self.mode : "duo"
        let resp = "HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\n\(cors)Content-Length: \(body.utf8.count)\r\nConnection: close\r\n\r\n\(body)"
        c.send(content: resp.data(using: .utf8), completion: .contentProcessed { _ in c.cancel() })
      }
    }
  }

  private func send(event: String, to c: NWConnection) {
    c.send(content: "data: \(event)\n\n".data(using: .utf8), completion: .contentProcessed { error in
      if error != nil { c.cancel() }
    })
  }
}

// Spotify updates install a fresh app bundle, dropping the Spicetify patch, Duo's icon, and the
// window patch: Spotify passes Chromium's force-dark-mode switch, which makes macOS draw its window
// chrome (border, traffic lights) dark whatever the system setting is. Renaming the switch in the
// binary turns that off; the app is then re-signed with the user's own certificate.
// On each Spotify launch, check all three and put back what's missing. Reapplying the theme means quitting
// and reopening Spotify; that happens at most once per Spotify version, so a failure can't loop.
final class Repairer: NSObject {
  private let spotify = URL(fileURLWithPath: "/Applications/Spotify.app")
  private let bundleID = "com.spotify.client"
  private let queue = DispatchQueue(label: "duo.repair")
  private var busy = false
  private let log: FileHandle? = {
    let path = NSHomeDirectory() + "/Library/Logs/Duo.log"
    if !FileManager.default.fileExists(atPath: path) { FileManager.default.createFile(atPath: path, contents: nil) }
    let handle = FileHandle(forWritingAtPath: path)
    handle?.seekToEndOfFile()
    return handle
  }()

  func start() {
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
  private var iconMissing: Bool {
    guard let (name, ours) = iconFiles.last, let want = try? Data(contentsOf: ours) else { return false }
    return (try? Data(contentsOf: spotify.appendingPathComponent("Contents/Resources/\(name)"))) != want
  }

  private var binary: URL { spotify.appendingPathComponent("Contents/MacOS/Spotify") }
  private let forceDark = Data("force-dark-mode\0".utf8)

  private var windowUnpatched: Bool {
    (try? Data(contentsOf: binary, options: .mappedIfSafe))?.range(of: forceDark) != nil
  }

  private var spotifyVersion: String {
    Bundle(url: spotify)?.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
  }

  private func repairIfNeeded(running: Bool) {
    guard !busy, FileManager.default.fileExists(atPath: spotify.path) else { return }
    let theme = themeMissing, icon = iconMissing, window = windowUnpatched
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
    if window { patchWindow() }
    if icon { installIcon() }
    sign()
    if restart { NSWorkspace.shared.openApplication(at: spotify, configuration: .init()) }
    note("repair finished; theme ok: \(!themeMissing), icon ok: \(!iconMissing), window ok: \(!windowUnpatched)")
  }

  private func patchWindow() {
    guard var data = try? Data(contentsOf: binary), let range = data.range(of: forceDark) else { return }
    let backup = URL(fileURLWithPath: NSHomeDirectory() + "/Library/Application Support/Duo/original-binary")
    try? FileManager.default.createDirectory(at: backup, withIntermediateDirectories: true)
    try? data.write(to: backup.appendingPathComponent("Spotify-\(spotifyVersion)"))
    data.replaceSubrange(range, with: Data("duo-nodark-mode\0".utf8))
    do { try data.write(to: binary) } catch { note("window patch failed: \(error.localizedDescription)") }
  }

  // Any change to the bundle breaks Spotify's signature; a modified binary won't launch unsigned.
  // A stable identity also keeps Spotify's keychain access from asking again after every update.
  private func sign() {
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

  private func installIcon() {
    let res = spotify.appendingPathComponent("Contents/Resources")
    for (name, ours) in iconFiles {
      let dest = res.appendingPathComponent(name)
      do {
        _ = try FileManager.default.replaceItemAt(dest, withItemAt: copyToTemp(ours))
      } catch { note("icon copy failed: \(error.localizedDescription)"); return }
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
