import SwiftUI

extension Store {
  @discardableResult func saveHabit(_ draft: Habit) -> Bool {
    guard var j = journal, draft.valid else { return false }
    var list = j.habits ?? []
    var value = draft
    if let i = list.firstIndex(where: { $0.id == value.id }) {
      value.stamps = list[i].stamps
      list[i] = value
    } else {
      list.append(value)
    }
    j.habits = list
    return commit(j)
  }

  @discardableResult func mark(_ id: UUID, undo: Bool = false) -> Bool {
    guard var j = journal, let i = j.habits?.firstIndex(where: { $0.id == id }) else {
      return false
    }
    do {
      try j.habits?[i].record(Date(), j.plan, undo: undo)
      return commit(j)
    } catch {
      refresh()
      return false
    }
  }
}

struct HabitSheet: View {
  let store: Store
  @State private var draft: Habit
  @State private var editing: Bool
  @State private var confirm = false
  @Environment(\.dismiss) private var dismiss
  init(store: Store, habit: Habit) {
    self.store = store
    _draft = State(initialValue: habit)
    _editing = State(
      initialValue: store.journal?.habits?.contains(where: { $0.id == habit.id }) != true)
  }
  var body: some View {
    NavigationStack {
      if let j = store.journal {
        let current = j.habits?.first { $0.id == draft.id }
        Form {
          if editing {
            Section("Hábito diario") {
              TextField("Nombre del hábito", text: $draft.title)
              DatePicker(
                draft.count > 1 ? "Primera vez" : "Hora",
                selection: Binding(
                  get: {
                    j.plan.calendar.date(
                      bySettingHour: draft.hour / 60, minute: draft.hour % 60, second: 0,
                      of: store.now) ?? store.now
                  },
                  set: {
                    draft.hour =
                      j.plan.calendar.component(.hour, from: $0) * 60
                      + j.plan.calendar.component(.minute, from: $0)
                  }
                ), displayedComponents: .hourAndMinute
              ).environment(\.timeZone, j.plan.calendar.timeZone)
              Stepper(
                draft.count == 1 ? "1 vez al día" : "\(draft.count) veces al día",
                value: $draft.count, in: 1...12
              )
              .accessibilityIdentifier("habit-frequency")
              if draft.count > 1 {
                Stepper(
                  "Cada \(draft.interval) min", value: $draft.interval, in: 15...720, step: 15)
                if draft.hour + (draft.count - 1) * draft.interval >= 1440 {
                  Text(
                    "El último horario cae mañana. Adelanta la primera hora o acorta el intervalo."
                  ).foregroundStyle(.red)
                } else {
                  Text(draft.times(store.now, j.plan).map(j.plan.clock).joined(separator: "  ·  "))
                    .font(.footnote)
                }
              }
            }
            Section {
              Toggle("Recordarme a esa hora", isOn: $draft.notify)
              if draft.notify {
                if !j.alerts || store.canAlert == false {
                  Text("Para recibir estos avisos, activa los avisos locales en Ajustes de Ritual.")
                    .font(.footnote)
                } else if draft.times(store.now, j.plan).contains(where: j.plan.silent) {
                  Text("Se omitirán los avisos en horario de silencio.").font(.footnote)
                }
              }
            }
            Button(current == nil ? "Crear hábito" : "Guardar cambios") {
              draft.title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
              if store.saveHabit(draft) { dismiss() }
            }.disabled(!draft.valid)
          } else if let h = current {
            let marks = h.marks(store.now, j.plan)
            Section("Hoy") {
              Label("\(marks.count) de \(h.count)", systemImage: h.kind.icon).font(.title2.bold())
              if !marks.isEmpty {
                Text(marks.map(j.plan.clock).joined(separator: "  ·  ")).font(.subheadline)
              }
              if marks.count < h.count {
                Button("Registrar ahora") { if store.mark(h.id) { dismiss() } }
              }
              if !marks.isEmpty {
                Button("Deshacer último registro") { store.mark(h.id, undo: true) }
              }
            }
            Section("Todos los días") {
              Text(h.times(store.now, j.plan).map(j.plan.clock).joined(separator: "  ·  "))
              if let next = store.scheduled.first(where: {
                $0.key.hasPrefix("habit:\(h.id.uuidString):") && $0.time > store.now
              }), store.canAlert == true {
                Text("Próximo aviso · " + j.plan.day(next.time) + " · " + j.plan.clock(next.time))
              } else {
                Text("Sin avisos programados").foregroundStyle(.secondary)
              }
              Button("Editar hábito") {
                draft = h
                editing = true
              }
            }
            Button("Archivar hábito", role: .destructive) { confirm = true }
              .confirmationDialog(
                "El historial se conservará en Diario.", isPresented: $confirm,
                titleVisibility: .visible
              ) {
                Button("Archivar", role: .destructive) {
                  var old = h
                  old.archived = true
                  if store.saveHabit(old) { dismiss() }
                }
              }
          }
        }.navigationTitle(editing ? "Tu hábito" : draft.title)
          .navigationBarTitleDisplayMode(.inline)
          .toolbar { Button(editing ? "Cancelar" : "Cerrar") { dismiss() } }
          .scrollContentBackground(.hidden).background(Atmosphere())
      }
    }.tint(.primary)
  }
}
