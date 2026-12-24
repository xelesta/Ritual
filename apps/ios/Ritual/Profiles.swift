import CommonCrypto
import CryptoKit
import SwiftUI
import WidgetKit

@MainActor @Observable final class ProfileRouter {
  static let shared = ProfileRouter()
  static var preference: String {
    #if targetEnvironment(simulator)
      if let id = ProcessInfo.processInfo.environment["TEST_PROFILE"], UUID(uuidString: id) != nil {
        return "second." + id
      }
    #endif
    return "ritual.second"
  }
  private(set) var active: Store
  private init() { active = Store(second: UserDefaults.standard.bool(forKey: Self.preference)) }

  func switchTo(_ next: Storage, from previous: Store) async throws {
    guard previous === active, previous.canLeave else { throw Problem.invalid }
    let incoming = try next.read("state").map { try JSONDecoder().decode(Journal.self, from: $0) }
    try incoming?.plan.validate()
    previous.retired = true
    await previous.syncTask?.value
    let center = previous.alerts.center
    center.removeAllPendingNotificationRequests()
    center.removeAllDeliveredNotifications()
    _ = Glance.write([])
    WidgetCenter.shared.reloadAllTimelines()
    await previous.sounds.reconcile(nil)
    let other = !previous.second
    UserDefaults.standard.set(other, forKey: Self.preference)
    let replacement = Store(second: other, storage: next)
    active = replacement
    replacement.sync()
  }
}
extension Store {
  var canLeave: Bool {
    if retired || sounds.busy || (sounds.testUntil ?? .distantPast) > Date() { return false }
    return journal?.canTransfer ?? true
  }
}

struct ProfilePanel: View {
  let store: Store
  @State private var other: Storage?
  @State private var create = false
  @State private var unlock = false
  @State private var password = ""
  @State private var repeatPass = ""
  @State private var destination = ""
  @State private var busy = false
  @State private var issue = ""
  @Environment(\.dismiss) private var dismiss
  var body: some View {
    NavigationStack {
      Form {
        Section {
          Label(store.second ? "Perfil 2" : "Perfil 1", systemImage: "person.crop.circle.fill")
          Text(
            "Cada perfil conserva su plan y sus archivos. Solo el perfil abierto recibe avisos. Al reiniciar, Ritual abre el último perfil activo."
          )
        }
        if !store.canLeave {
          Text("Antes de cambiar, termina la sesión en curso o desactiva el aviso de llegada.")
        } else {
          if create {
            Section {
              SecureField("Clave para volver a este perfil", text: $password)
              SecureField("Repite tu clave", text: $repeatPass)
            } header: {
              Text("Protege tu perfil actual")
            } footer: {
              Text(
                "Usa al menos 12 caracteres. Guarda la clave en un lugar seguro. No podemos recuperarla."
              )
            }
          }
          if unlock {
            Section("Abrir el otro perfil") {
              SecureField("Clave del otro perfil", text: $destination)
            }
          }
          if !issue.isEmpty { Text(issue).foregroundStyle(.red) }
          if busy { ProgressView("Cambiando de perfil…") }
          Button(store.second ? "Abrir perfil 1" : "Abrir perfil 2") { change() }
            .disabled(
              other == nil
                || (create && (!PrivateKeyMaterial.strong(password) || repeatPass != password))
                || (unlock && destination.isEmpty))
        }
      }.disabled(busy).interactiveDismissDisabled(busy)
        .navigationTitle("Cambiar perfil").navigationBarTitleDisplayMode(.inline)
        .toolbar { Button("Cancelar") { dismiss() }.disabled(busy) }
        .task {
          do {
            guard let db = store.db else { throw Problem.unavailable }
            let next = try Storage(second: !store.second)
            create = try db.read("gate") == nil && store.journal != nil
            unlock = try next.read("gate") != nil
            if !unlock, try next.read("state") != nil { throw Problem.invalid }
            other = next
          } catch { issue = "No se pudo abrir el almacenamiento privado." }
        }
    }
  }
  func change() {
    guard !busy, let next = other, let db = store.db else { return }
    busy = true
    Task {
      defer { busy = false }
      do {
        if let gate = try next.read("gate") {
          let key = try PrivateKeyMaterial.key(destination, salt: gate.prefix(16))
          guard
            HMAC<SHA256>.isValidAuthenticationCode(
              Data(gate.dropFirst(16)), authenticating: Data("switch".utf8), using: key)
          else {
            issue = "La clave no coincide."
            return
          }
        }
        if create {
          let salt = PrivateKeyMaterial.salt()
          let key = try PrivateKeyMaterial.key(password, salt: salt)
          try db.put(
            "gate",
            salt + Data(HMAC<SHA256>.authenticationCode(for: Data("switch".utf8), using: key)))
          try db.db.save()
        }
        try await ProfileRouter.shared.switchTo(next, from: store)
      } catch {
        db.db.rollback()
        issue = "No se pudo cambiar de perfil. Revisa la sesión y el almacenamiento."
      }
    }
  }
}
