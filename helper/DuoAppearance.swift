// Duo appearance helper.
// Spotify forces its web view to dark, so the theme can't see the macOS appearance itself.
// This agent watches the system appearance and serves it to the theme on 127.0.0.1:47391.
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

let app = NSApplication.shared
app.setActivationPolicy(.prohibited)
let agent = Agent()
agent.start()
app.run()
