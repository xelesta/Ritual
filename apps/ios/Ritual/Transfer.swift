import CryptoKit
import SwiftUI
import UniformTypeIdentifiers

struct RecordArchive: FileDocument {
  static let readableContentTypes: [UTType] = [.data]
  let data: Data
  init(_ data: Data) { self.data = data }
  init(configuration: ReadConfiguration) throws { throw Problem.invalid }
  func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
    FileWrapper(regularFileWithContents: data)
  }
}

struct TransferPanel: View {
  let store: Store
  @State private var password = ""
  @State private var check = ""
  @State private var outbound: Exchange?
  @State private var inbound: Exchange?
  @State private var archive: RecordArchive?
  @State private var consent = false
  @State private var importing = false
  @State private var exporting = false
  @State private var message = ""
  @State private var revoke = false
  @State private var busy = false
  @Environment(\.dismiss) var dismiss

  var body: some View {
    NavigationStack {
      Form {
        Section("Archivos · transferencia manual") {
          Text(
            "Incluye tu plan, historial, diario, ideas y guiones. Las fotos, la ubicación, los avisos y las conexiones sociales permanecen en este iPhone."
          )
          Text(
            "Para sincronizar, crea una copia aquí, restáurala en un perfil vacío y después intercambia las nuevas versiones entre dispositivos. Edita en uno a la vez. Los cambios simultáneos se bloquean."
          )
          Toggle("Autorizo transferir mis registros", isOn: $consent)
        }
        if consent {
          Section {
            SecureField("Clave de la copia", text: $password)
            if store.journal != nil { SecureField("Repetir clave", text: $check) }
          } footer: {
            Text(
              "Usa 12 caracteres o más. La clave no se guarda. Si la pierdes, no podrás abrir la copia. Elige en Archivos dónde guardarla y bórrala allí cuando ya no la necesites."
            )
          }
          if store.journal?.canTransfer == false {
            Text("Termina los temporizadores y el aviso de llegada antes de transferir.")
          } else {
            Section {
              if store.journal != nil {
                Button("Crear copia cifrada") { write() }.disabled(password != check)
              }
              if store.journal == nil || store.journal?.lineage != nil {
                Button(
                  store.journal == nil ? "Elegir copia para restaurar" : "Recibir versión nueva"
                ) { importing = true }
              }
            }.disabled(!PrivateKeyMaterial.strong(password))
          }
        }
        if let version = store.journal?.lineage {
          Section("Vínculo · " + String(version.source.uuidString.prefix(8))) {
            Button("Desvincular copias", role: .destructive) { revoke = true }
          }
        }
      }.disabled(busy).interactiveDismissDisabled(busy)
        .overlay {
          if busy {
            ProgressView("Preparando registros…").padding().background(
              .regularMaterial, in: .rect(cornerRadius: 20))
          }
        }
        .safeAreaInset(edge: .bottom) {
          if !message.isEmpty {
            Text(message).font(.subheadline.weight(.medium))
              .frame(maxWidth: .infinity, alignment: .leading).padding()
              .background(.regularMaterial)
          }
        }
        .navigationTitle("Copias y sincronización").navigationBarTitleDisplayMode(.inline)
        .toolbar { Button("Cerrar") { dismiss() }.disabled(busy) }
        .alert("¿Desvincular este perfil?", isPresented: $revoke) {
          Button("Desvincular", role: .destructive) {
            if var j = store.journal {
              j.lineage = nil
              if store.commit(j) {
                message = "Vínculo eliminado. Los archivos guardados siguen en Archivos."
              }
            }
          }
          Button("Cancelar", role: .cancel) {}
        } message: {
          Text(
            "Conservarás tus registros. Las copias anteriores ya no podrán actualizar este perfil.")
        }
        .fileExporter(
          isPresented: $exporting, document: archive, contentType: .data,
          defaultFilename: "Ritual-" + String(outbound?.revision.uuidString.prefix(8) ?? "")
            + ".ritual"
        ) { result in
          guard case .success = result, let outbound, var j = store.journal else {
            message = "No se confirmó la copia."
            return
          }
          do {
            guard try j.fingerprint() == outbound.records.fingerprint() else {
              throw Problem.duplicate
            }
            j = try outbound.bound(j)
            message =
              store.commit(j) ? "Copia guardada y vinculada." : "Archivo guardado sin vincular."
          } catch {
            message = "Archivo guardado sin vincular. Hubo cambios durante la exportación."
          }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.data]) { result in
          guard case .success(let url) = result, consent else { return }
          busy = true
          message = ""
          let pass = password
          Task {
            defer { busy = false }
            do {
              let file = try await Task.detached(priority: .userInitiated) {
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                guard let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
                  size < 20_000_000
                else { throw Problem.invalid }
                return try Exchange.decrypt(Data(contentsOf: url), pass: pass)
              }.value
              _ = try file.restore(over: store.journal)
              inbound = file
            } catch { report(error) }
          }
        }
        .alert(
          "¿Aplicar esta copia?",
          isPresented: Binding(get: { inbound != nil }, set: { if !$0 { inbound = nil } })
        ) {
          Button("Aplicar") { apply() }
          Button("Cancelar", role: .cancel) {}
        } message: {
          if let inbound {
            Text(
              inbound.created.formatted() + " · " + String(inbound.records.plan.plans.count)
                + " rutinas. Solo acepta copias que hayas creado tú.")
          }
        }
    }
  }
  func write() {
    guard let j = store.journal, consent else { return }
    busy = true
    message = ""
    let pass = password
    Task {
      defer { busy = false }
      do {
        let (file, data) = try await Task.detached(priority: .userInitiated) {
          let file = try Exchange.make(j, now: Date())
          return (file, try file.encrypt(pass))
        }.value
        archive = RecordArchive(data)
        outbound = file
        exporting = true
      } catch {
        message = "No se pudo crear el archivo. Revisa la clave y el tamaño de tus registros."
      }
    }
  }
  func apply() {
    guard let inbound, consent else { return }
    do {
      let next = try inbound.restore(over: store.journal)
      if store.commit(next) {
        store.refresh()
        dismiss()
      } else {
        message = "No se guardaron los cambios."
      }
    } catch { report(error) }
  }
  func report(_ error: Error) {
    if case Problem.duplicate = error {
      message =
        "Otra rama, perfil o versión. Para proteger tus cambios se rechazó la copia. Conserva ambos archivos."
    } else {
      message = "No se pudo abrir la copia. Revisa el archivo y la clave."
    }
  }
}
