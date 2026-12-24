import SwiftUI

extension Store {
  @discardableResult func changeCoach(_ change: (inout Coaching, Plan) throws -> Void) -> Bool {
    guard var j = journal else { return false }
    var state = j.coach
    do {
      try change(&state, j.plan)
      j.coaching = state
      return commit(j)
    } catch {
      self.error = "Revisa si hay otro paso en curso o si ya lo registraste hoy."
      return false
    }
  }
  func guide(_ s: Session) {
    guard var j = journal, let i = j.rows.firstIndex(where: { $0.id == s.id }),
      j.rows[i].closed == nil
    else { return }
    j.rows[i].guided = true
    if commit(j) { route = s.id }
  }
}

struct CoachHome: View {
  let store: Store
  let j: Journal
  @Environment(\.dismiss) var dismiss
  @State private var chatting = false
  @State private var editing: Goal?
  @State private var reflection = false
  @State private var deleting: Goal?
  @State private var idea = ""
  @State private var parking = false
  @State private var capture = false
  @State private var parked = false
  @State private var add: PracticeKind?
  @State private var created: Practice?
  var body: some View {
    let coach = j.coach
    let activeGoals = coach.goals.filter { !$0.isIdea }
    let goal = coach.priority(store.now, j.plan)
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 20) {
          ChatEntry { chatting = true }.accessibilityIdentifier("coach-chat-open")
          if let goal {
            FocusCard(
              parking: $capture, store: store, goal: goal, focus: coach.focus,
              edit: { editing = goal })
          } else {
            Text(activeGoals.isEmpty ? "¿Qué quieres lograr?" : "A tu ritmo").heading()
            Text("Guarda lo que tienes en mente. Elige una sola cosa para empezar.")
              .foregroundStyle(.secondary)
          }
          VStack(alignment: .leading, spacing: 12) {
            TextField("Una idea o una meta", text: $idea, axis: .vertical).lineLimit(1...5).padding(
              14
            ).background(.thinMaterial, in: .rect(cornerRadius: 16))
            Button {
              editing = Goal(title: idea)
            } label: {
              Label("Definir mi primer paso", systemImage: "sparkles")
            }.buttonStyle(Primary())
            if !idea.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
              Button("Guardar idea para después") {
                if store.changeCoach({ state, _ in try state.park(idea, at: store.now, plan: j.plan)
                }) {
                  idea = ""
                  parked = true
                }
              }.frame(maxWidth: .infinity, minHeight: 44)
            }
          }
          if coach.focus == nil {
            Button {
              parking = true
              parked = false
            } label: {
              Label(
                parked ? "Idea guardada · Ver ideas" : "Estacionamiento de ideas",
                systemImage: "lightbulb"
              )
              .frame(maxWidth: .infinity, minHeight: 44)
            }.buttonStyle(.glass)
          }
          PracticeShelf(j: j, store: store, add: $add)
          if !activeGoals.isEmpty {
            Text("Mis metas").font(.title2.bold())
            ForEach(activeGoals) { g in
              HStack {
                Button {
                  editing = g
                } label: {
                  HStack {
                    Image(
                      systemName: g.done(store.now, j.plan)
                        ? "checkmark.circle.fill"
                        : "arrow.up.right.circle"
                    ).foregroundStyle(coral)
                    VStack(alignment: .leading, spacing: 5) {
                      Text(g.title).font(.headline)
                      Text(g.area + (g.daily ? " · Diario" : "") + " · \(g.wins.count) avances")
                        .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                  }
                }.disabled(coach.focus?.goal == g.id)
                if coach.focus?.goal != g.id {
                  Button {
                    deleting = g
                  } label: {
                    Image(systemName: "trash").frame(width: 44, height: 44)
                  }.accessibilityLabel("Eliminar meta")
                }
              }.panel()
            }
          }
          Button {
            reflection = true
          } label: {
            Label("Cerrar mi día", systemImage: "moon.stars").frame(
              maxWidth: .infinity, minHeight: 44)
          }.buttonStyle(.glass)
        }.padding(20)
      }.modifier(IdeaCapture(store: store, open: $capture, deadline: coach.focus?.until))
        .background(Atmosphere()).navigationTitle("Mi coach").navigationBarTitleDisplayMode(.inline)
        .toolbar { Button("Cerrar") { dismiss() } }
        .sheet(item: Binding(get: { store.practiceOpen }, set: { store.practiceOpen = $0 })) { p in
          PracticePage(store: store, item: p)
        }
        .sheet(
          item: $add,
          onDismiss: {
            if let created {
              store.practiceOpen = created
              self.created = nil
            }
          }
        ) { kind in PracticeSetup(store: store, kind: kind) { created = $0 } }
        .sheet(isPresented: $chatting) { CoachChat(store: store) }
        .sheet(item: $editing) { g in GoalEditor(store: store, goal: g) { idea = "" } }
        .sheet(isPresented: $parking) { IdeaParking(store: store, capture: false) }
        .sheet(isPresented: $reflection) { DayForm(store: store, j: j) }
        .alert(
          "¿Eliminar la meta y sus avances?",
          isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })
        ) {
          Button("Eliminar", role: .destructive) {
            if let deleting {
              store.changeCoach { state, _ in state.goals.removeAll { $0.id == deleting.id } }
            }
          }
          Button("Cancelar", role: .cancel) {}
        }
    }.tint(.primary)
  }
}

struct FocusCard: View {
  @Binding var parking: Bool
  let store: Store
  let goal: Goal
  let focus: FocusBlock?
  let edit: () -> Void
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Label(focus == nil ? "TU PRIORIDAD" : "SOLO ESTE PASO", systemImage: "scope").eyebrow()
        .foregroundStyle(coral)
      Text(goal.step).font(.title.bold())
      Text(goal.title).font(.subheadline).foregroundStyle(.secondary)
      if let focus {
        TimelineView(.periodic(from: .now, by: 1)) { tick in
          if focus.until > tick.date {
            TimeDial(
              start: focus.until.addingTimeInterval(-60 * Double(goal.minutes)), end: focus.until,
              symbol: "scope"
            ).frame(maxWidth: .infinity)
            TimerSoundStatus(store: store, id: goal.id, end: focus.until)
          } else {
            Text("Se acabó el tiempo. ¿Cómo te fue?").font(.headline)
          }
        }
        Button("Lo hice") {
          store.changeCoach { state, plan in try state.finish(at: Date(), plan: plan) }
        }.buttonStyle(Primary())
        ParkDuringSession(open: $parking)
        Button("Retomar después") { store.changeCoach { state, _ in state.focus = nil } }.frame(
          maxWidth: .infinity, minHeight: 44)
      } else {
        Button("Empezar · \(goal.minutes) min") {
          store.changeCoach { state, plan in try state.start(goal.id, at: Date(), plan: plan) }
        }.buttonStyle(Primary())
        Button("Hoy me cuesta empezar", action: edit).frame(maxWidth: .infinity, minHeight: 44)
      }
    }.panel().chapter(focus?.until)
  }
}

struct GoalEditor: View {
  let store: Store
  @State var goal: Goal
  let saved: () -> Void
  @Environment(\.dismiss) var dismiss
  @State private var obstacle = "No sé por dónde empezar"
  @State private var busy = false
  @State private var explanation = ""
  @State private var failure = ""
  @State private var task: Task<Void, Never>?
  @State private var issue = LocalCoach.issue
  @Environment(\.scenePhase) private var phase
  var body: some View {
    NavigationStack {
      Form {
        Section("Lo que quiero lograr") {
          TextField("Mi meta", text: $goal.title, axis: .vertical).lineLimit(1...5)
          Picker("Área", selection: $goal.area) {
            ForEach(["Cuidado personal", "Cuerpo", "Mente", "Crecimiento", "Descanso"], id: \.self)
            { Text($0) }
          }
          Picker("Qué me frena", selection: $obstacle) {
            ForEach(
              [
                "No sé por dónde empezar", "Tengo poca energía", "Me distraigo",
                "Son demasiadas cosas", "Se me olvida", "Perdí el interés",
              ], id: \.self
            ) { Text($0) }
          }
          Stepper("Tengo \(goal.minutes) min", value: $goal.minutes, in: 1...10)
        }.disabled(busy)
        Section {
          if let issue, !busy {
            Text(issue)
            Button("Revisar disponibilidad") { self.issue = LocalCoach.issue }
          }
          if busy {
            HStack {
              ProgressView()
              Text("Buscando un paso pequeño…")
            }
            Button("Detener") {
              task?.cancel()
              busy = false
            }
          } else {
            Button {
              suggest()
            } label: {
              Label(
                issue != nil
                  ? "Buscar un paso similar en el iPhone"
                  : (goal.step.isEmpty ? "Proponer con IA" : "Hacerlo más fácil con IA"),
                systemImage: "sparkles")
            }.disabled(goal.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
          }
          if !failure.isEmpty { Text(failure).foregroundStyle(.secondary) }
        } footer: {
          Text(
            "La IA del iPhone usa esta meta, el paso, el obstáculo, el tiempo, tu energía de hoy y el número de avances. Evita datos médicos. Revisa la propuesta antes de guardar."
          )
        }
        Section("Mi paso concreto") {
          TextField("Escribe o ajusta tu acción", text: $goal.step, axis: .vertical)
          if !explanation.isEmpty {
            Text(explanation).font(.subheadline).foregroundStyle(.secondary)
          }
          Toggle("Repetir cada día", isOn: $goal.daily)
        }.disabled(busy)
        if !goal.wins.isEmpty && !goal.daily {
          Text("Este paso ya se completó. Al guardar un nuevo paso, se conserva tu historial.")
            .font(.footnote)
        }
        let pinned = store.journal?.pinned(store.now)
        if let pinned, pinned.id != goal.id.uuidString {
          Text(
            "Tu prioridad de la semana sigue siendo «" + pinned.title
              + "». Puedes cambiarla en Hoy › Mi semana."
          ).font(.footnote)
        }
        Button(pinned == nil ? "Guardar como prioridad" : "Guardar paso") {
          if !goal.wins.isEmpty && !goal.daily { goal.reopenedAfter = goal.wins.last }
          goal.title = goal.title.trimmingCharacters(in: .whitespacesAndNewlines)
          goal.step = goal.step.trimmingCharacters(in: .whitespacesAndNewlines)
          if store.changeCoach({ state, _ in try state.save(goal) }) {
            saved()
            dismiss()
          } else {
            failure = "No se pudo guardar. Revisa el espacio disponible."
          }
        }.disabled(
          busy
            || [goal.title, goal.step].contains {
              $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            })
      }.navigationTitle("Un paso a la vez").navigationBarTitleDisplayMode(.inline)
        .toolbar {
          ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
        }
        .onDisappear { task?.cancel() }
        .onChange(of: phase) { if phase == .active { issue = LocalCoach.issue } }
    }
  }
  func suggest() {
    guard let j = store.journal else { return }
    busy = true
    failure = ""
    explanation = ""
    task = Task {
      defer { if !Task.isCancelled { busy = false } }
      do {
        if issue != nil {
          let energy = j.coach.days[j.plan.day(Date())]?.energy ?? 0
          let easy =
            goal.minutes == 1 || (1...2).contains(energy) || obstacle == "Tengo poca energía"
            || !goal.step.isEmpty
          guard let match = await StepLibrary.match(goal.title, easy: easy, previous: goal.step)
          else {
            if !Task.isCancelled {
              failure = "No encontré un ejemplo cercano. Puedes escribir tu propio paso."
            }
            return
          }
          guard !Task.isCancelled else { return }
          goal.step = match
          explanation =
            "Ejemplo de la biblioteca seleccionado por similitud con tu meta. Puedes adaptarlo."
          return
        }
        let answer = try await LocalCoach.propose(
          goal: goal.title, obstacle: obstacle,
          energy: j.coach.days[j.plan.day(Date())]?.energy ?? 0, minutes: goal.minutes,
          wins: goal.wins.count, previous: goal.step)
        guard !Task.isCancelled else { return }
        goal.step = answer.action
        explanation = answer.reason
      } catch {
        if !Task.isCancelled {
          failure =
            "No obtuve una propuesta válida. Intenta una meta cotidiana más concreta o escribe tu paso."
        }
      }
    }
  }
}

struct DayForm: View {
  let store: Store
  let day: String
  @State var entry: Reflection
  @Environment(\.dismiss) var dismiss
  init(store: Store, j: Journal) {
    self.store = store
    let key = j.plan.day(store.now)
    day = key
    _entry = State(initialValue: j.coach.days[key] ?? Reflection())
  }
  var body: some View {
    NavigationStack {
      Form {
        Section("¿Qué quieres recordar de hoy?") {
          TextField(
            "Escribe lo que quieras",
            text: Binding(get: { entry.note ?? "" }, set: { entry.note = $0 }), axis: .vertical
          ).lineLimit(3...10)
        }
        Section("¿Cómo estuvo tu energía?") {
          Picker("Energía", selection: $entry.energy) {
            Text("—").tag(0)
            ForEach(1...5, id: \.self) { Text(String($0)).tag($0) }
          }.pickerStyle(.segmented)
          Text("1 · Muy baja                 5 · Muy alta").font(.caption)
        }
        Section("¿Qué lograste hoy?") {
          TextField("Algo que sí hice", text: $entry.win, axis: .vertical)
        }
        Section("¿Qué te costó?") {
          TextField("Lo que me frenó", text: $entry.difficulty, axis: .vertical)
        }
        Text("Todo es opcional. Puedes volver y editarlo hoy.").font(.footnote)
      }.navigationTitle("Cerrar mi día").navigationBarTitleDisplayMode(.inline)
        .toolbar {
          ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
          ToolbarItem(placement: .confirmationAction) {
            Button("Guardar") {
              if store.changeCoach({ state, _ in state.days[day] = entry }) { dismiss() }
            }.disabled(
              entry.energy == 0 && entry.win.isEmpty && entry.difficulty.isEmpty
                && (entry.note ?? "").isEmpty)
          }
        }
    }
  }
}

struct ReviewPage: View {
  let j: Journal
  let store: Store
  @State private var span = 7
  @Environment(\.dismiss) var dismiss
  var body: some View {
    let data = j.review(span, at: store.now)
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 18) {
          Text("Mi transformación").heading()
          Picker("Últimos días", selection: $span) {
            ForEach([7, 30, 60, 90], id: \.self) { Text("\($0) días").tag($0) }
          }.pickerStyle(.segmented)
          VStack(alignment: .leading, spacing: 12) {
            Text("\(data.activeDays) días de cuidado").font(.title.bold())
            Text(
              "\(data.sessions) rutinas completas · \(data.steps) avances en metas · \(data.photos) fotos de evolución"
            )
            Text("Cada día con al menos una rutina completada cuenta una vez.").font(.footnote)
              .foregroundStyle(.secondary)
          }.frame(maxWidth: .infinity, alignment: .leading).panel()
          LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 7)) {
            ForEach((0..<span).reversed(), id: \.self) { offset in
              let day = j.plan.date(store.now, -offset)
              let count = j.today(day).filter { $0.closed == .complete }.count
              Text(String(j.plan.calendar.component(.day, from: day))).font(.caption.bold()).frame(
                width: 34, height: 34
              ).background(count > 0 ? coral : Color.secondary.opacity(0.1), in: Circle())
                .foregroundStyle(count > 0 ? Color.white : .primary).accessibilityLabel(
                  "\(j.plan.day(day)), \(count) completas")
            }
          }
          ForEach(j.plan.plans) { routine in
            if let time = j.suggestedTime(for: routine), !routine.paused {
              VStack(alignment: .leading, spacing: 10) {
                Text("Tu horario de " + routine.name).font(.headline)
                Text(
                  "Por tus últimos inicios registrados, sueles empezar cerca de las \(time). Si te conviene, revisa el aviso de las \(routine.time)."
                )
                Button("Revisar mi plan") {
                  store.tab = 2
                  dismiss()
                }
              }.panel()
            }
          }
          Text("Mis cierres del día").font(.title2.bold())
          if data.entries.isEmpty {
            Text("En Mi coach puedes anotar tu energía y algo que lograste.")
          }
          ForEach(data.entries.indices, id: \.self) { i in
            let item = data.entries[i]
            VStack(alignment: .leading, spacing: 8) {
              Text(item.0).font(.headline)
              if let note = item.1.note, !note.isEmpty { Text(note) }
              if item.1.energy > 0 { Label("Energía \(item.1.energy) de 5", systemImage: "bolt") }
              if !item.1.win.isEmpty { Label(item.1.win, systemImage: "checkmark.circle") }
              if !item.1.difficulty.isEmpty { Label(item.1.difficulty, systemImage: "cloud") }
            }.frame(maxWidth: .infinity, alignment: .leading).panel()
          }
        }.padding(20)
      }.background(Atmosphere()).toolbar { Button("Cerrar") { dismiss() } }
        .navigationBarTitleDisplayMode(.inline)
    }.tint(.primary)
  }
}
