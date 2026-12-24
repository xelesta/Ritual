import ActivityKit
import Foundation
import Security

struct PauseAttributes: ActivityAttributes {
  struct ContentState: Codable, Hashable {
    let start: Date
    let end: Date
  }
  let token: UUID
  // Keep the original ActivityKit type and decode pauses from build 15.
  enum Kind: String, Codable { case pause, reading, focus }
  var kind: Kind?
  var mode: Kind { kind ?? .pause }
  var symbol: String {
    switch mode {
    case .reading: "book.fill"
    case .focus: "scope"
    case .pause: "timer"
    }
  }
  var title: String {
    switch mode {
    case .reading: "Lectura"
    case .focus: "Enfoque"
    case .pause: "Pausa"
    }
  }
  var finished: String {
    switch mode {
    case .reading: "¿Qué leíste?"
    case .focus: "¿Cómo te fue?"
    case .pause: "Pausa terminada"
    }
  }
  func link(end: Date) -> URL? {
    URL(
      string:
        "ritual-local://\(mode.rawValue)/\(token.uuidString)/\(Int(end.timeIntervalSince1970))")
  }
}

struct Glance: Codable, Equatable {
  let start: Date
  let until: Date
  let count: Int
  let completed: Int
  let streak: Int
  static var query: [String: Any] {
    [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: "ritual-glance-v1",
      kSecAttrAccount as String: "timeline",
      kSecAttrAccessGroup as String: Bundle.main.object(forInfoDictionaryKey: "GlanceGroup")
        as? String ?? "",
    ]
  }
  static func read() -> [Glance] {
    var q = query
    q[kSecReturnData as String] = true
    var result: CFTypeRef?
    guard SecItemCopyMatching(q as CFDictionary, &result) == errSecSuccess,
      let bytes = result as? Data
    else { return [] }
    return (try? JSONDecoder().decode([Glance].self, from: bytes)) ?? []
  }
  static func write(_ entries: [Glance]) -> Bool {
    if entries.isEmpty {
      let status = SecItemDelete(query as CFDictionary)
      return status == errSecSuccess || status == errSecItemNotFound
    }
    guard let data = try? JSONEncoder().encode(entries) else { return false }
    let values: [String: Any] = [
      kSecValueData as String: data,
      kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
    ]
    let status = SecItemUpdate(query as CFDictionary, values as CFDictionary)
    if status == errSecItemNotFound {
      return SecItemAdd(query.merging(values) { _, b in b } as CFDictionary, nil) == errSecSuccess
    }
    return status == errSecSuccess
  }
}
