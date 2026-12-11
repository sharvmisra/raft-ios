import Foundation

@MainActor
final class PairStream {
  private var work: Task<Void, Never>?
  private var socket: URLSessionWebSocketTask?
  private var current: String?
  func stop() {
    work?.cancel()
    socket?.cancel(with: .goingAway, reason: nil)
    work = nil
    socket = nil
    current = nil
  }
  func follow(_ id: String, api: API, changed: @escaping @MainActor () async -> Void) {
    guard current != id else { return }
    stop()
    current = id
    work = Task {
      while !Task.isCancelled {
        if SettingsKey.local {
          try? await Task.sleep(for: .seconds(3))
          if !Task.isCancelled { await changed() }
          continue
        }
        do {
          let s = try await api.authorized()
          var u = URLComponents(string: SettingsKey.base)!
          u.scheme = u.scheme == "https" ? "wss" : "ws"
          u.path = "/realtime/v1/websocket"
          u.queryItems = [
            URLQueryItem(name: "apikey", value: SettingsKey.anon),
            URLQueryItem(name: "vsn", value: "1.0.0"),
          ]
          let ws = URLSession.shared.webSocketTask(with: u.url!)
          socket = ws
          ws.resume()
          let payload: [String: Any] = [
            "config": [
              "broadcast": ["self": false], "presence": ["key": ""],
              "postgres_changes": [
                [
                  "event": "UPDATE", "schema": "public", "table": "raft_pairs",
                  "filter": "id=eq." + id,
                ]
              ],
            ], "access_token": s.access_token,
          ]
          func send(_ topic: String, _ event: String, _ params: [String: Any], _ ref: String)
            async throws
          {
            let data = try JSONSerialization.data(withJSONObject: [
              "topic": topic, "event": event, "payload": params, "ref": ref,
            ])
            try await ws.send(.string(String(decoding: data, as: UTF8.self)))
          }
          try await send("realtime:raft-" + id, "phx_join", payload, "1")
          let beat = Task {
            while !Task.isCancelled {
              try await Task.sleep(for: .seconds(25))
              try await send("phoenix", "heartbeat", [:], UUID().uuidString)
              let latest = try await api.authorized()
              try await send(
                "realtime:raft-" + id, "access_token", ["access_token": latest.access_token],
                UUID().uuidString)
            }
          }
          defer {
            beat.cancel()
            ws.cancel(with: .goingAway, reason: nil)
          }
          while !Task.isCancelled {
            let message = try await ws.receive()
            if case .string(let text) = message,
              let obj = (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any]
            {
              if obj["event"] as? String == "postgres_changes" || obj["ref"] as? String == "1" {
                await changed()
              }
              if ["phx_error", "phx_close"].contains(obj["event"] as? String ?? "") { break }
            }
          }
        } catch {}
        if !Task.isCancelled {
          try? await Task.sleep(for: .seconds(4))
          await changed()
        }
      }
    }
  }
}
