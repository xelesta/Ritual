import SwiftUI

struct SocialPage: View {
  let store: Store
  @State private var client = SocialClient()
  @State private var domain = ""
  @State private var message = ""
  @State private var busy = false
  @State private var refreshing: SocialNetwork?
  @State private var disconnect = false
  @State private var manual = false
  @State private var editing: VideoRow?
  @Environment(\.dismiss) var dismiss
  var data: CompanionData { store.journal?.companionData ?? CompanionData() }
  var social: SocialData { data.social ?? SocialData() }
  var network: SocialNetwork { social.network }
  func update(_ edit: (inout SocialData) -> Void) {
    if !store.changeCompanion({ state in
      var value = state.social ?? SocialData()
      edit(&value)
      state.social = value
    }) {
      message = "No se guardaron los cambios."
    }
  }
  func run(_ operation: @escaping @MainActor () async throws -> Void) {
    guard !busy else { return }
    busy = true
    message = ""
    Task {
      defer { busy = false }
      do { try await operation() } catch {
        message =
          (error as? SocialError)?.localizedDescription
          ?? "No se pudo conectar. Comprueba el servicio y vuelve a intentar."
      }
    }
  }
  func sync(_ c: SocialConnection, _ base: String) async throws {
    let batch = try await client.videos(c, base: base)
    try Task.checkCancellation()
    var latest = social
    let skipped = try batch.merge(c, into: &latest)
    message =
      c.network.name + " · Videos actualizados · \(batch.videos.count - (skipped-batch.skipped))"
    if skipped > 0 { message += " · Sin métricas disponibles para \(skipped)" }
    update { $0 = latest }
  }
  private func refreshAccounts() async {
    guard let base = social.origin, !busy else { return }
    var results = [String]()
    defer { refreshing = nil }
    for c in social.connections where Date().timeIntervalSince(c.refreshed ?? .distantPast) >= 21600
    {
      refreshing = c.network
      do {
        try await sync(c, base)
        results.append(message)
      } catch {
        if Task.isCancelled { return }
        results.append(
          c.network.name + " · "
            + ((error as? SocialError)?.localizedDescription ?? "No se pudo actualizar."))
      }
    }
    if !results.isEmpty { message = results.joined(separator: "\n") }
  }
  var body: some View {
    NavigationStack {
      List {
        Section {
          Picker(
            "Red",
            selection: Binding(
              get: { network },
              set: { n in
                message = ""
                update {
                  $0.network = n
                  $0.measure = .shares
                }
              })
          ) {
            ForEach(SocialNetwork.allCases, id: \.self) { n in Text(n.name).tag(n) }
          }.pickerStyle(.segmented)
          connection
          if busy { ProgressView("Consultando…") }
          if let refreshing { ProgressView("Actualizando " + refreshing.name + "…") }
          if !message.isEmpty { Text(message).font(.footnote) }
        } footer: {
          Text(
            "Solo lectura. Al abrir Mis redes se actualizan las cuentas autorizadas si han pasado 6 horas. Tu diario y tus guiones se quedan en el iPhone."
          )
        }
        evidence
        Section("Videos y guiones") {
          if social.visible.isEmpty {
            Text(
              "Vincula cada video con el guion que utilizaste. Puedes marcar un guion como publicado en Crear."
            ).foregroundStyle(.secondary)
          }
          if social.connection(network) == nil {
            Button("Registrar métricas manualmente") { manual = true }
          }
          ForEach(social.visible) { row in
            Button {
              editing = row
            } label: {
              VStack(alignment: .leading, spacing: 6) {
                Text(data.drafts.first { $0.id == row.script }?.seed ?? "Elegir guion").lineLimit(2)
                  .font(.headline)
                Text(
                  row.current.published.formatted(date: .abbreviated, time: .shortened)
                    + (row.isManual ? " · Manual" : " · " + network.name)
                ).font(.caption)
                Text(
                  "\(row.current.views) vistas · \(row.current.shares.map(String.init) ?? "—") compartidos"
                ).font(.subheadline)
                if row.week != nil {
                  Label("Muestra de 7 días", systemImage: "clock.badge.checkmark").font(.caption)
                    .foregroundStyle(coral)
                }
              }.padding(.vertical, 5)
            }
          }
        }
        if social.connections.isEmpty {
          Section {
            TextField("Dominio HTTPS de Ritual", text: $domain).keyboardType(.URL)
              .autocorrectionDisabled().textInputAutocapitalization(.never)
            Button("Verificar servicio") {
              run {
                let url = try SocialClient.origin(domain)
                let ready = try await client.available(url)
                guard !ready.isEmpty else { throw SocialError.setup }
                message = "Servicio disponible para " + ready.map(\.name).joined(separator: " y ")
                update { $0.origin = url }
              }
            }.disabled(domain.isEmpty)
          } header: {
            Text("Servicio de autorización")
          } footer: {
            Text(
              "Solo para configuración de Xelesta. Utiliza exclusivamente un dominio de confianza. No ingreses contraseñas ni claves aquí."
            )
          }
        }
      }.disabled(busy || refreshing != nil).scrollContentBackground(.hidden).background(
        Atmosphere()
      )
      .navigationTitle("Mis redes").navigationBarTitleDisplayMode(.inline)
      .toolbar { Button("Cerrar") { dismiss() }.disabled(busy) }
      .interactiveDismissDisabled(busy)
      .onAppear { domain = social.origin ?? "" }
      .task { await refreshAccounts() }
      .sheet(isPresented: $manual) { VideoEditor(store: store, network: network, row: nil) }
      .sheet(item: $editing) { row in VideoEditor(store: store, network: network, row: row) }
      .alert("¿Desconectar " + network.name + "?", isPresented: $disconnect) {
        Button("Desconectar", role: .destructive) {
          if let c = social.connection(network), let base = social.origin {
            run {
              try await client.disconnect(c, base: base)
              message = "Desconectada de Ritual."
              update { $0.disconnect(c.network) }
            }
          }
        }
        Button("Cancelar", role: .cancel) {}
      } message: {
        Text(
          "Se eliminarán la conexión del servicio y las métricas importadas. Tus guiones se conservan. Puedes retirar el permiso también desde la red."
        )
      }
    }
  }
  @ViewBuilder var connection: some View {
    if let c = social.connection(network), let base = social.origin {
      Label("Autorizada · " + network.name, systemImage: "checkmark.circle").font(.headline)
      if let refreshed = c.refreshed {
        Text("Actualización · " + refreshed.formatted(date: .abbreviated, time: .shortened)).font(
          .footnote)
      }
      Button("Actualizar videos") { run { try await sync(c, base) } }
      Button("Desconectar", role: .destructive) { disconnect = true }
    } else if let base = social.origin {
      Text(base).font(.footnote)
      Button("Conectar " + network.name) {
        run {
          let c = try await client.connect(network, base: base)
          guard
            store.changeCompanion({ state in
              var value = state.social ?? SocialData()
              value.connections.append(c)
              state.social = value
            })
          else {
            try? await client.disconnect(c, base: base)
            throw SocialError.read
          }
          try await sync(c, base)
        }
      }
    } else {
      Label("Conexión pendiente", systemImage: "link.badge.plus").font(.headline)
      Text(
        "Falta configurar el servicio de Ritual para autorizar " + network.name
          + ". Mientras tanto puedes registrar cifras de tus videos."
      ).font(.subheadline)
    }
  }
  @ViewBuilder var evidence: some View {
    let stats = data.evidence(store.now)
    Section("Experimento para el próximo guion") {
      if network == .instagram {
        Picker(
          "Comparar por",
          selection: Binding(get: { social.measure }, set: { m in update { $0.measure = m } })
        ) {
          Text("Compartidos").tag(SocialMeasure.shares)
          Text("Guardados").tag(SocialMeasure.saves)
        }
      }
      if let style = stats.experiment {
        Text("Prueba el formato " + style.rawValue).font(.headline).foregroundStyle(coral)
        Text("Lo sugeriré en tu próximo guion. Mantén el tema y la duración para comparar mejor.")
          .font(.subheadline)
      } else {
        Text("Para sugerir un formato necesito comparar al menos 3 guiones de cada estilo.").font(
          .subheadline)
      }
      ForEach(stats, id: \.style) { result in
        Text(
          "\(result.style.rawValue) · \(result.videos) videos · \(result.medianPerThousand.formatted(.number.precision(.fractionLength(1)))) \(social.measure.rawValue) por mil vistas"
        )
      }
      DisclosureGroup("Cómo se comparan los videos") {
        Text(
          "Abre Mis redes cuando se cumplan 7 días de la publicación, antes de que pasen 8. Comparo la mediana por mil vistas de al menos dos formatos, cada uno con 3 guiones distintos y sin empate en primer lugar. Solo cuentan videos de los últimos 90 días con al menos 100 vistas en esta cuenta. Las cifras manuales se usan por separado cuando no hay conexión."
        ).font(.footnote)
      }
    }
  }
}

struct VideoEditor: View {
  let store: Store
  let network: SocialNetwork
  let row: VideoRow?
  @State private var selected: UUID?
  @State private var views = ""
  @State private var shares = ""
  @State private var saves = ""
  @State private var published = Date()
  @State private var measured = Date()
  @State private var failed = false
  @State private var remove = false
  @Environment(\.dismiss) var dismiss
  private var drafts: [ScriptDraft] {
    store.journal?.companionData.drafts.filter { $0.published != nil } ?? []
  }
  private var manual: Bool { row?.isManual ?? true }
  var valid: Bool {
    if !manual { return true }
    return selected != nil && published <= measured && (Int(views) ?? -1) >= 0
      && (shares.isEmpty || (Int(shares) ?? -1) >= 0) && (saves.isEmpty || (Int(saves) ?? -1) >= 0)
      && (!shares.isEmpty || !saves.isEmpty)
  }
  var body: some View {
    NavigationStack {
      Form {
        if let url = row?.url { Link("Ver video en " + network.name, destination: url) }
        Section("Guion publicado") {
          if drafts.isEmpty {
            Text("En Crear, abre un guion, activa «Ya lo publiqué» y guarda para vincularlo.")
          }
          Picker("Guion", selection: $selected) {
            Text("Sin vincular").tag(UUID?.none)
            ForEach(drafts) { draft in Text(String(draft.seed.prefix(65))).tag(Optional(draft.id)) }
          }
        }
        if manual {
          Section("Datos de " + network.name) {
            DatePicker("Publicación", selection: $published, in: ...Date())
            DatePicker("Medición", selection: $measured, in: ...Date())
            TextField("Vistas", text: $views).keyboardType(.numberPad)
            TextField("Compartidos", text: $shares).keyboardType(.numberPad)
            if network == .instagram {
              TextField("Guardados", text: $saves).keyboardType(.numberPad)
            }
            Text(
              "Deja vacías las cifras desconocidas. Solo se comparan registros medidos entre los días 7 y 8."
            ).font(.footnote)
          }
        } else if let sample = row?.current {
          Section("Última medición") {
            Text(sample.captured.formatted())
            Text("Vistas · \(sample.views)")
            if let shares = sample.shares { Text("Compartidos · \(shares)") }
            if let saves = sample.saves { Text("Guardados · \(saves)") }
          }
        }
        if let row, row.isManual {
          Button("Eliminar registro", role: .destructive) { remove = true }
        }
      }.navigationTitle(manual ? "Métricas manuales" : "Vincular video")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
          ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
          ToolbarItem(placement: .confirmationAction) {
            Button("Guardar") { save() }.disabled(!valid)
          }
        }.onAppear {
          if let row {
            selected = row.script
            published = row.current.published
            measured = row.current.captured
            views = String(row.current.views)
            shares = row.current.shares.map(String.init) ?? ""
            saves = row.current.saves.map(String.init) ?? ""
          }
        }.alert("No se pudo guardar", isPresented: $failed) { Button("Aceptar") {} }
        .alert("¿Eliminar este registro manual?", isPresented: $remove) {
          Button("Eliminar", role: .destructive) {
            if store.changeCompanion({ $0.social?.rows.removeAll { $0.id == row?.id } }) {
              dismiss()
            }
          }
          Button("Cancelar", role: .cancel) {}
        }
    }
  }
  private func save() {
    var state = store.journal?.companionData.social ?? SocialData()
    state.network = network
    if manual {
      guard let selected, drafts.contains(where: { $0.id == selected }),
        let total = Int(views)
      else { return }
      let post =
        row?.id ?? SocialPost(network: network, account: "manual", video: UUID().uuidString)
      if let row, row.current.published != published || measured < row.current.captured {
        state.rows.removeAll { $0.id == post }
      }
      do {
        try state.record(
          SocialSample(
            post: post, published: published, captured: measured, views: total, shares: Int(shares),
            saves: Int(saves)), script: selected)
      } catch {
        failed = true
        return
      }
    } else if let index = state.rows.firstIndex(where: { $0.id == row?.id }) {
      state.rows[index].script = selected
    }
    if store.changeCompanion({ $0.social = state }) { dismiss() } else { failed = true }
  }
}
