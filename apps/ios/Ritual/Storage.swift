import CryptoKit
import Foundation
import Security
import SwiftData

@Model final class Blob {
  @Attribute(.unique) var key: String
  var bytes: Data
  init(_ key: String, _ bytes: Data) {
    self.key = key
    self.bytes = bytes
  }
}
@MainActor final class Storage {
  let portraitImport: URL
  let db: ModelContext
  let secret: SymmetricKey
  init(second: Bool = false) throws {
    var folder = "Ritual"
    #if targetEnvironment(simulator)
      if let mode = ProcessInfo.processInfo.environment["TEST_PROFILE"],
        UUID(uuidString: mode) != nil
      {
        folder = mode
      }
    #endif
    if second { folder += "-second" }
    var dir = URL.applicationSupportDirectory.appending(path: folder, directoryHint: .isDirectory)
    try FileManager.default.createDirectory(
      at: dir, withIntermediateDirectories: true,
      attributes: [.protectionKey: FileProtectionType.complete])
    var flags = URLResourceValues()
    flags.isExcludedFromBackup = true
    try dir.setResourceValues(flags)
    portraitImport = dir.appending(path: "guide-import.png")
    let config = ModelConfiguration(
      url: dir.appending(path: "journal.store"), cloudKitDatabase: .none)
    let container = try ModelContainer(for: Blob.self, configurations: config)
    db = ModelContext(container)
    db.autosaveEnabled = false
    var q =
      [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "mx.xelesta.ritual.native",
        kSecAttrAccount as String: second ? "storage-v1-second" : "storage-v1",
        kSecReturnData as String: true,
      ] as [String: Any]
    var value: CFTypeRef?
    let result = SecItemCopyMatching(q as CFDictionary, &value)
    if result == errSecSuccess, let bytes = value as? Data {
      secret = SymmetricKey(data: bytes)
    } else if result == errSecItemNotFound, try db.fetchCount(FetchDescriptor<Blob>()) == 0 {
      let key = SymmetricKey(size: .bits256)
      q.removeValue(forKey: kSecReturnData as String)
      q[kSecValueData as String] = key.withUnsafeBytes { Data($0) }
      q[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
      guard SecItemAdd(q as CFDictionary, nil) == errSecSuccess else { throw Problem.unavailable }
      secret = key
    } else {
      throw Problem.unavailable
    }
  }
  func find(_ id: String) throws -> Blob? {
    try db.fetch(FetchDescriptor<Blob>(predicate: #Predicate { $0.key == id })).first
  }
  func read(_ id: String) throws -> Data? {
    guard let row = try find(id) else { return nil }
    return try AES.GCM.open(
      AES.GCM.SealedBox(combined: row.bytes), using: secret, authenticating: Data(id.utf8))
  }
  func put(_ id: String, _ data: Data) throws {
    guard let bytes = try AES.GCM.seal(data, using: secret, authenticating: Data(id.utf8)).combined
    else { throw Problem.unavailable }
    if let row = try find(id) { row.bytes = bytes } else { db.insert(Blob(id, bytes)) }
  }
  func save(
    _ journal: Journal?, photo: Data? = nil, skinKey: String? = nil, remove: String? = nil,
    previousProducts: Set<String> = []
  ) throws {
    do {
      if let journal {
        for key in previousProducts.subtracting(journal.productKeys) {
          if let blob = try find(key) { db.delete(blob) }
        }
        if let photo {
          try put(Self.digest(photo), photo)
          if let skinKey { try put(skinKey, photo) }
        }
        if let remove, let blob = try find(remove) { db.delete(blob) }
        try put("state", JSONEncoder().encode(journal))
      } else {
        for obj in try db.fetch(FetchDescriptor<Blob>()) { db.delete(obj) }
      }
      try db.save()
    } catch {
      db.rollback()
      throw error
    }
  }
  static func digest(_ bytes: Data) -> String {
    SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
  }
}
