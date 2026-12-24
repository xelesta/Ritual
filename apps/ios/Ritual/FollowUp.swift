import SwiftUI

extension Store {
  @discardableResult func changeCompanion(_ edit: (inout CompanionData) -> Void) -> Bool {
    guard var j = journal else { return false }
    var data = j.companionData
    edit(&data)
    j.companion = data
    return commit(j)
  }
}

struct MemoriesPage: View {
  let store: Store
  @Environment(\.dismiss) private var dismiss
  @State private var editor: CheckIn?
  var body: some View {
    NavigationStack {
      ScrollView {
        if let j = store.journal {
          let day = j.plan.day(store.now)
          let all = j.companionData.memories.sorted {
            ($0.answered ?? "0", $0.due) < ($1.answered ?? "0", $1.due)
          }
          VStack(alignment: .leading, spacing: 18) {
            Text("¿En qué quedamos?").heading()
            Text(
              "Elige algo que quieras retomar. Cuando llegue el día, te preguntaré en Hoy. Solo tú eliges qué recordar."
            ).foregroundStyle(.secondary)
            Button("Nuevo recuerdo") {
              editor = CheckIn(source: day, due: j.plan.day(j.plan.date(store.now, 1)))
            }.buttonStyle(Primary())
            ForEach(all) { item in
              Button {
                editor = item
              } label: {
                VStack(alignment: .leading, spacing: 9) {
                  Label(
                    item.answered != nil
                      ? "Conversamos · " + (item.answered ?? "")
                      : item.isDue(day) ? "¿Cómo te fue?" : "Volvemos el " + item.due,
                    systemImage: item.answered == nil ? "bubble.left" : "checkmark.circle"
                  ).font(.subheadline.bold()).foregroundStyle(coral)
                  Text(item.text).font(.headline)
                  if !item.response.isEmpty { Text(item.response).foregroundStyle(.secondary) }
                  Text("Origen · " + item.source).font(.caption)
                }.multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                  .panel()
              }.buttonStyle(.plain)
            }
          }.padding(20)
        }
      }.background(Atmosphere()).navigationTitle("Memoria").navigationBarTitleDisplayMode(.inline)
        .toolbar { Button("Cerrar") { dismiss() } }
        .sheet(item: $editor) { MemoryEditor(store: store, item: $0) }
    }
  }
}

struct MemoryEditor: View {
  let store: Store
  @State var item: CheckIn
  @Environment(\.dismiss) private var dismiss
  @State private var confirm = false
  @State private var script: ScriptDraft?
  var body: some View {
    NavigationStack {
      if let j = store.journal {
        let day = j.plan.day(store.now)
        let saved = j.companionData.memories.contains { $0.id == item.id }
        Form {
          Section("Origen · " + item.source) {
            TextField("Quiero volver a esto", text: $item.text, axis: .vertical).lineLimit(2...7)
            Text("Este recuerdo es una copia privada editable. Puedes olvidarlo cuando quieras.")
              .font(.footnote).foregroundStyle(.secondary)
          }
          if item.answered == nil {
            Section("Pregúntame en Hoy") {
              DatePicker(
                "Fecha",
                selection: Binding(
                  get: {
                    let f = DateFormatter()
                    f.locale = Locale(identifier: "en_US_POSIX")
                    f.timeZone = j.plan.calendar.timeZone
                    f.dateFormat = "yyyy-MM-dd"
                    return f.date(from: item.due) ?? store.now
                  }, set: { item.due = j.plan.day($0) }), displayedComponents: .date
              )
              .environment(\.timeZone, j.plan.calendar.timeZone)
              Button("Preguntar hoy") { item.due = day }
              Button("En una semana") { item.due = j.plan.day(j.plan.date(store.now, 7)) }
            }
          }
          if saved {
            Section("¿Qué pasó con esa idea?") {
              TextField("Cuéntame cómo te fue", text: $item.response, axis: .vertical).lineLimit(
                2...8)
              if item.answered == nil {
                Button("Responder y cerrar") {
                  var result = item
                  result.answered = day
                  save(result)
                }.disabled(
                  item.response.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || invalid)
              } else {
                Button("Volver a preguntar mañana") {
                  item.answered = nil
                  item.due = j.plan.day(j.plan.date(store.now, 1))
                }
              }
            }
            Section {
              Button("Usar en un guion") {
                script = ScriptDraft(
                  source: "Memoria · " + item.source,
                  seed: [item.text, item.response].filter { !$0.isEmpty }.joined(separator: "\n"),
                  style: j.companionData.recommended(store.now))
              }
              Button("Olvidar recuerdo", role: .destructive) { confirm = true }
            } footer: {
              Text("Los guiones que guardes por separado se conservan al olvidar este recuerdo.")
            }
          }
        }.navigationTitle("Recuerdo").navigationBarTitleDisplayMode(.inline)
          .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
              Button("Guardar") { save(item) }.disabled(invalid)
            }
          }
          .sheet(item: $script) { ScriptEditor(store: store, draft: $0) }
          .alert("¿Olvidar este recuerdo y su respuesta?", isPresented: $confirm) {
            Button("Olvidar", role: .destructive) {
              if store.changeCompanion({ data in data.memories.removeAll { $0.id == item.id } }) {
                dismiss()
              }
            }
            Button("Cancelar", role: .cancel) {}
          }
      }
    }
  }
  var invalid: Bool { item.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
  private func save(_ value: CheckIn) {
    if store.changeCompanion({ data in
      data.memories.removeAll { $0.id == value.id }
      data.memories.insert(value, at: 0)
    }) {
      dismiss()
    }
  }
}

// A deliberate copy, never an automatic read of diary text by the model.
struct KeepIdea: View {
  let store: Store
  let source: String
  let text: String
  @State private var editor: CheckIn?
  @State private var script: ScriptDraft?
  var body: some View {
    Menu {
      Button("Pregúntame por esto") {
        guard let j = store.journal else { return }
        editor = CheckIn(source: source, text: text, due: j.plan.day(j.plan.date(store.now, 1)))
      }
      Button("Convertir en guion") {
        guard let j = store.journal else { return }
        script = ScriptDraft(
          source: source, seed: text, style: j.companionData.recommended(store.now))
      }
    } label: {
      Label("Retomar esta idea", systemImage: "bookmark").font(.subheadline.bold()).frame(
        minHeight: 44)
    }
    .sheet(item: $editor) { MemoryEditor(store: store, item: $0) }
    .sheet(item: $script) { ScriptEditor(store: store, draft: $0) }
  }
}

struct OneStep: View {
  let tasks: [DayItem]
  let choose: (DayItem) -> Void
  @Environment(\.dismiss) var dismiss
  @State private var reason = 0
  private var options: [DayItem] {
    let pending = tasks.filter { !$0.done && !$0.missed }
    if reason == 1 { return pending.filter(\.ongoing) + pending.filter { !$0.ongoing } }
    if reason == 2 { return pending.sorted { $0.quickAdd && !$1.quickAdd } }
    return pending
  }
  func step(_ item: DayItem) -> String {
    if item.ongoing { return "Retoma aquí · " + item.detail }
    switch item.source {
    case .practice(let p):
      return p.kind == .gratitude
        ? "Empieza por un momento bueno. Al final guardamos los tres."
        : "Abre el libro. Concéntrate solo en el primer párrafo."
    case .goal(let goal): return goal.step
    case .habit(let h):
      switch h.kind {
      case .exercise: return "Deja lista la ropa que vas a usar."
      case .water: return "Pon tu vaso a la vista."
      case .movement: return "Haz espacio para tu pausa."
      case .other: return "Prepara una sola cosa que necesites."
      }
    case .routine: return "Veamos un paso a la vez."
    }
  }
  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 16) {
          Text("Vamos con una cosa.").heading()
          Picker("¿Qué te frena?", selection: $reason) {
            Text("No sé por dónde").tag(0)
            Text("Me distraje").tag(1)
            Text("Poca energía").tag(2)
          }.pickerStyle(.segmented)
          if options.isEmpty {
            Text("Ya no hay pendientes para elegir. Tómate un momento para ti.")
          }
          ForEach(options) { item in
            Button {
              choose(item)
              dismiss()
            } label: {
              HStack {
                Image(systemName: item.icon).foregroundStyle(coral)
                VStack(alignment: .leading, spacing: 6) {
                  Text(item.title).font(.headline)
                  Text(step(item)).font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "arrow.right")
              }.multilineTextAlignment(.leading).panel()
            }.buttonStyle(.plain).accessibilityIdentifier("step-" + item.title)
          }
        }.padding(20)
      }.background(Atmosphere()).navigationTitle("Un paso").navigationBarTitleDisplayMode(.inline)
        .toolbar { Button("Cerrar") { dismiss() } }
    }
  }
}
