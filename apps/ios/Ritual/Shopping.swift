import SwiftUI

struct ShoppingButton: View {
  let store: Store
  let item: ShoppingNeed
  var compact = false
  @State private var showing = false
  var body: some View {
    let pending = store.journal?.pendingPurchase(item)
    let title = pending == nil ? "Me falta este producto" : "En mi lista de compras"
    Button {
      showing = true
    } label: {
      HStack {
        Image(systemName: pending == nil ? "basket" : "basket.fill")
          .contentTransition(.symbolEffect(.replace))
        if !compact { Text(title).font(.subheadline.bold()) }
      }.frame(minWidth: 44, minHeight: 44)
    }
    .foregroundStyle(pending == nil ? Color.primary : coral)
    .buttonStyle(.borderless)
    .accessibilityLabel(compact ? title + ", " + item.name : title)
    .accessibilityIdentifier("shopping-step")
    .sheet(isPresented: $showing) {
      NavigationStack { ShoppingDetail(store: store, item: pending ?? item, modal: true) }
    }
  }
}

private struct ShoppingReminder: View {
  let store: Store
  @Environment(\.openURL) private var openURL
  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      if store.canAlert == false, store.journal?.alerts == true {
        Button("Revisar permisos de avisos") {
          if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
        }.buttonStyle(.glass)
      } else if let time = store.journal?.shoppingTime {
        let hour = String(format: "%02d:%02d", time.hour ?? 11, time.minute ?? 0)
        Label(
          store.shoppingScheduled && store.canAlert == true
            ? "Aviso diario a las " + hour + " hasta vaciar la lista."
            : "Aviso diario sin confirmar. Revisa tus avisos.", systemImage: "bell")
      } else {
        Text("Sin avisos. Tu lista queda en Hoy.")
        Button("Activar avisos de Ritual") { Task { await store.permission(false) } }.buttonStyle(
          .glass)
      }
    }.font(.subheadline)
  }
}

struct ShoppingList: View {
  let store: Store
  @Environment(\.dismiss) private var dismiss
  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 16) {
          let items = store.journal?.purchases ?? []
          if items.isEmpty {
            ContentUnavailableView(
              "Lista al día", systemImage: "checkmark.circle",
              description: Text("Ya no quedan compras pendientes."))
          } else {
            ShoppingReminder(store: store)
            ForEach(items) { item in
              NavigationLink {
                ShoppingDetail(store: store, item: item, modal: false)
              } label: {
                HStack(spacing: 14) {
                  Image(systemName: "basket").foregroundStyle(coral)
                  VStack(alignment: .leading, spacing: 5) {
                    Text(item.name).font(.headline)
                    Text(item.reason.rawValue).font(.subheadline).foregroundStyle(.secondary)
                  }
                  Spacer()
                  Image(systemName: "chevron.right").font(.caption)
                }.panel()
              }.buttonStyle(Touch()).accessibilityIdentifier("shopping-item")
            }
          }
        }.padding(20)
      }.background(Atmosphere()).navigationTitle("Por comprar")
        .toolbar { Button("Cerrar") { dismiss() } }
    }
  }
}

private struct ShoppingDetail: View {
  let store: Store
  let item: ShoppingNeed
  let modal: Bool
  @Environment(\.dismiss) private var dismiss
  @Environment(\.accessibilityReduceMotion) private var reduced
  @State private var name: String
  @State private var reason = ShoppingNeed.Reason.empty
  @State private var request: UUID?
  @State private var result: ShopSearch?
  @State private var failed = false
  @State private var saved = false
  @State private var problem = false
  @FocusState private var editing: Bool

  init(store: Store, item: ShoppingNeed, modal: Bool) {
    self.store = store
    self.item = item
    self.modal = modal
    _name = State(initialValue: item.lastSearch?.input ?? String(item.name.prefix(120)))
    _result = State(initialValue: item.lastSearch)
  }
  private var pending: ShoppingNeed? { store.journal?.pendingPurchase(item) }
  private var query: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
  private var valid: Bool {
    (2...120).contains(query.count) && !ProductCatalog.words(query).isEmpty
  }
  private func save(search: Bool) {
    editing = false
    if pending == nil {
      guard var j = store.journal else { return }
      var addition = item
      addition.reason = reason
      j.remember(addition)
      guard store.commit(j) else {
        problem = true
        return
      }
      saved = true
    }
    if search {
      failed = false
      result = nil
      request = UUID()
    }
  }
  private var resolveButton: some View {
    Button {
      finish(obtained: true)
    } label: {
      Label("Ya lo tengo", systemImage: "checkmark.circle").font(.subheadline.bold())
    }.buttonStyle(.glass).controlSize(.large).accessibilityIdentifier("shopping-resolve")
  }
  private func finish(obtained: Bool) {
    guard let pending, var j = store.journal else { return }
    j.resolve(pending.id, obtained: obtained)
    if store.commit(j) { dismiss() } else { problem = true }
  }
  var body: some View {
    let motion = RitualMotion(reduced: reduced)
    ScrollView {
      VStack(alignment: .leading, spacing: 18) {
        Label(
          pending == nil ? "POR COMPRAR" : "GUARDADO EN HOY",
          systemImage: pending == nil ? "basket" : "checkmark.circle.fill"
        )
        .eyebrow().foregroundStyle(coral)
        Text(item.name).heading()
        if let pending {
          ViewThatFits(in: .horizontal) {
            HStack {
              Text(pending.reason.rawValue).foregroundStyle(.secondary)
              Spacer()
              resolveButton
            }
            VStack(alignment: .leading) {
              Text(pending.reason.rawValue)
              resolveButton
            }
          }
          ShoppingReminder(store: store)
        } else {
          Picker("Motivo", selection: $reason) {
            ForEach(ShoppingNeed.Reason.allCases, id: \.self) { r in Text(r.rawValue).tag(r) }
          }.pickerStyle(.segmented)
          Text("Quedará en Hoy hasta que lo tengas. Guardarlo no cambia tu avance.").font(
            .subheadline)
        }
        if request != nil {
          ProgressView("Buscando en DermaPharma…").padding(.vertical, 12)
        } else {
          if failed {
            Text("No pude actualizar la búsqueda. Tu lista está guardada.").font(.headline)
          }
          if let result { results(result).transition(motion.slide) }
        }
        VStack(alignment: .leading, spacing: 12) {
          Text("Buscar en DermaPharma México").font(.headline)
          TextField("Marca y línea", text: $name, axis: .vertical).focused($editing)
            .lineLimit(1...4).textFieldStyle(.roundedBorder).disabled(request != nil)
            .autocorrectionDisabled().accessibilityIdentifier("shop-query")
          Text(
            "Solo se enviarán palabras de este campo a la tienda. Puedes editarlas antes de buscar."
          )
          .font(.footnote).foregroundStyle(.secondary)
          if query.count > 120 { Text("Usa hasta 120 caracteres.").font(.caption) }
          Button(pending == nil ? "Guardar y buscar" : "Buscar en tienda") { save(search: true) }
            .buttonStyle(Primary()).disabled(!valid || request != nil)
          if pending == nil {
            Button("Solo guardar en mi lista") { save(search: false) }
              .frame(maxWidth: .infinity, minHeight: 44)
          } else if request == nil, valid, let url = ProductCatalog.url(query, manual: true) {
            Link("Buscar el texto completo en la web de la tienda", destination: url)
              .font(.subheadline).frame(minHeight: 44)
          }
        }.panel()
        if pending != nil {
          Button("Quitar de la lista") { finish(obtained: false) }
            .frame(maxWidth: .infinity, minHeight: 44)
        }
      }.padding(20).animation(motion.change, value: saved)
        .animation(motion.change, value: result != nil)
    }.background(Atmosphere()).scrollDismissesKeyboard(.interactively)
      .navigationBarTitleDisplayMode(.inline)
      .toolbar { if modal { Button("Cerrar") { dismiss() } } }
      .sensoryFeedback(.success, trigger: saved)
      .sensoryFeedback(.selection, trigger: reason)
      .alert("No se pudo guardar el cambio", isPresented: $problem) { Button("Aceptar") {} }
      .task(id: request) {
        guard let current = request else { return }
        do {
          let response = try await ShopSearch.find(query)
          guard !Task.isCancelled, current == request else { return }
          if let pending, var j = store.journal, j.saveResults(response, for: pending.id),
            !store.commit(j)
          {
            problem = true
          }
          result = response
        } catch {
          guard !Task.isCancelled, current == request else { return }
          failed = true
          result = pending?.lastSearch
        }
        request = nil
      }
  }

  private func results(_ response: ShopSearch) -> some View {
    VStack(alignment: .leading, spacing: 12) {
      Text(
        response.matches.isEmpty
          ? "Sin coincidencias. Revisa el nombre o usa menos palabras." : "Posibles coincidencias"
      )
      .font(.headline)
      Text((response.assisted ? "Apple Intelligence" : "Búsqueda directa") + " · " + response.query)
        .font(.caption).foregroundStyle(.secondary)
      Text("DermaPharma · " + response.date.formatted(date: .abbreviated, time: .shortened))
        .font(.caption)
      ForEach(response.matches) { match in
        Link(destination: match.url) {
          HStack {
            VStack(alignment: .leading, spacing: 5) {
              Text(match.title).font(.subheadline.bold()).multilineTextAlignment(.leading)
              if let available = match.available {
                Text(available ? "Disponible al consultar" : "Agotado al consultar").font(.caption)
              }
            }
            Spacer()
            Image(systemName: "arrow.up.right")
          }.padding(.vertical, 6)
        }
        Divider()
      }
      if !response.matches.isEmpty {
        Text("Confirma la presentación y las existencias en DermaPharma antes de comprar.")
          .font(.footnote).foregroundStyle(.secondary)
      }
    }.panel().accessibilityIdentifier("shop-results")
  }
}
