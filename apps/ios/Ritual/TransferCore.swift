import CommonCrypto
import CryptoKit
import Foundation

// Passwords never persist. A distinct salt is generated for each proof or transfer.
enum PrivateKeyMaterial {
  static func salt() -> Data {
    SymmetricKey(size: .bits128).withUnsafeBytes { Data($0) }
  }
  static func key(_ text: String, salt: Data) throws -> SymmetricKey {
    let pass = Array(text.precomposedStringWithCanonicalMapping.utf8)
    guard !pass.isEmpty, pass.count <= 1024, salt.count == 16 else { throw Problem.invalid }
    var output = [UInt8](repeating: 0, count: 32)
    let status = pass.withUnsafeBytes { password in
      salt.withUnsafeBytes { bytes in
        CCKeyDerivationPBKDF(
          CCPBKDFAlgorithm(kCCPBKDF2), password.bindMemory(to: CChar.self).baseAddress, pass.count,
          bytes.bindMemory(to: UInt8.self).baseAddress, salt.count,
          CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), 600000, &output, 32)
      }
    }
    guard status == kCCSuccess else { throw Problem.unavailable }
    return SymmetricKey(data: output)
  }
  static func strong(_ text: String) -> Bool {
    text.trimmingCharacters(in: .whitespacesAndNewlines).count >= 12 && text.utf8.count <= 1024
  }
}

struct Exchange: Codable {
  let schema: Int
  let source: UUID
  let revision: UUID
  let parents: [UUID]
  let created: Date
  let records: Journal
  static let header = Data("RITUAL01".utf8)

  func encrypt(_ pass: String) throws -> Data {
    guard PrivateKeyMaterial.strong(pass) else { throw Problem.invalid }
    let salt = PrivateKeyMaterial.salt()
    let key = try PrivateKeyMaterial.key(pass, salt: salt)
    let payload = try JSONEncoder().encode(self)
    guard payload.count < 19_000_000,
      let box = try AES.GCM.seal(payload, using: key, authenticating: Self.header).combined
    else { throw Problem.invalid }
    return Self.header + salt + box
  }

  static func decrypt(_ data: Data, pass: String) throws -> Self {
    guard data.count < 20_000_000, data.count > 52, data.starts(with: header) else {
      throw Problem.invalid
    }
    let key = try PrivateKeyMaterial.key(pass, salt: Data(data[8..<24]))
    let payload = try AES.GCM.open(
      AES.GCM.SealedBox(combined: Data(data.dropFirst(24))), using: key, authenticating: header)
    let envelope = try JSONDecoder().decode(Self.self, from: payload)
    guard envelope.schema == 1, envelope.parents.count <= 64, envelope.records.canTransfer,
      envelope.records.through.map({ abs($0.timeIntervalSinceNow) < 86400 * 365 * 30 }) ?? true,
      envelope.records.companion?.social == nil
    else { throw Problem.invalid }
    try envelope.records.plan.validate()
    return envelope
  }

  static func make(_ current: Journal, now: Date) throws -> Self {
    guard current.canTransfer else { throw Problem.invalid }
    let previous = current.lineage
    return Self(
      schema: 1, source: previous?.source ?? UUID(), revision: UUID(),
      parents: previous.map { Array(([$0.revision] + $0.parents).prefix(64)) } ?? [],
      created: now, records: current.portable)
  }
  func bound(_ state: Journal) throws -> Journal {
    var j = state
    j.lineage = RecordVersion(
      source: source, revision: revision, parents: parents, digest: try state.fingerprint())
    return j
  }

  func restore(over local: Journal?) throws -> Journal {
    var j = records.portable
    if let local {
      guard let previous = local.lineage, local.canTransfer, previous.source == source,
        parents.contains(previous.revision),
        try previous.digest == local.fingerprint()
      else { throw Problem.duplicate }
      j.alerts = local.alerts
      j.shopping = local.shopping
      j.conversation = local.conversation
      j.timerAlarms = local.timerAlarms
      j.guideStyle = local.guideStyle
      j.companion?.social = local.companion?.social
      if j.companion == nil, let social = local.companion?.social {
        j.companion = CompanionData(social: social)
      }
      // A remote record must never re-create a deleted photo or bind an arbitrary blob key.
      for i in j.rows.indices {
        if let old = local.rows.first(where: { $0.id == j.rows[i].id }) {
          j.rows[i].hash = old.hash
          j.rows[i].deleted = old.deleted
        }
      }
      if let entries = j.skin {
        j.skin = entries.map { entry in
          var updated = entry
          updated.hasImage =
            local.skin?.contains(where: { $0.id == entry.id && $0.hasImage }) == true
          return updated
        }
      }
      let stock = local.inventory ?? []
      if let items = j.inventory {
        j.inventory = items.map { item in
          var next = item
          next.card.photoID = stock.first(where: { $0.id == item.id })?.card.photoID
          return next
        }
      }
      j.mapCards { card in
        card.photoID = stock.first(where: { $0.id == card.stockID })?.card.photoID
      }
      guard local.productKeys.isSubset(of: j.productKeys),
        (local.skin ?? []).filter(\.hasImage).allSatisfy({ old in
          j.skin?.contains(where: { $0.id == old.id }) == true
        }),
        local.rows.filter({ $0.hash != nil && !$0.deleted }).allSatisfy({ old in
          j.rows.contains(where: { $0.id == old.id })
        })
      else { throw Problem.duplicate }
    }
    return try bound(j)
  }
}
extension Journal {
  var canTransfer: Bool {
    pause == nil && coach.focus == nil
      && !(coach.practices ?? []).contains(where: { !$0.archived && $0.until != nil })
      && arrivalSession == nil
  }
  mutating func mapCards(_ change: (inout ProductCard) -> Void) {
    for i in plan.plans.indices {
      for k in plan.plans[i].steps.indices {
        if var card = plan.plans[i].steps[k].card {
          change(&card)
          plan.plans[i].steps[k].card = card
        }
      }
    }
    for i in rows.indices {
      for k in rows[i].steps.indices {
        if var card = rows[i].steps[k].card {
          change(&card)
          rows[i].steps[k].card = card
        }
      }
    }
  }
  var portable: Journal {
    var j = self
    j.companion?.social = nil
    j.lineage = nil
    j.arrivalSession = nil
    j.shopping = nil
    j.conversation = nil
    j.lastPause = nil
    j.timerAlarms = nil
    j.alerts = false
    j.guideStyle = nil
    for i in j.rows.indices {
      j.rows[i].hash = nil
      j.rows[i].deleted = false
    }
    j.mapCards { $0.photoID = nil }
    j.inventory = j.inventory?.map { item in
      var updated = item
      updated.card.photoID = nil
      return updated
    }
    j.skin = j.skin?.map { item in
      var updated = item
      updated.hasImage = false
      return updated
    }
    return j
  }
  func fingerprint() throws -> String {
    var j = portable
    // Ignore automatic creation and expiration of untouched calendar entries.
    j.through = nil
    j.rows.removeAll {
      $0.events.isEmpty && $0.count == 0 && $0.note.isEmpty && $0.beganEarly == nil
        && $0.guided != true && ($0.closed == nil || $0.closed == .expired)
    }
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    return Data(SHA256.hash(data: try encoder.encode(j))).base64EncodedString()
  }
}
