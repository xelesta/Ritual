import SwiftUI

extension Store {
  @discardableResult func savePractice(_ item: Practice, previous: Practice?) -> Bool {
    guard var j = journal, !item.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
      (0..<1440).contains(item.hour), (1...180).contains(item.duration)
    else { return false }
    var state = j.coach
    var list = state.practices ?? []
    guard list.first(where: { $0.id == item.id }) == previous else { return false }
    list.removeAll { $0.id == item.id }
    list.insert(item, at: 0)
    state.practices = list
    j.coaching = state
    return commit(j)
  }
  func openPractice(_ key: String, start: Bool) {
    refresh()
    guard let j = journal,
      var p = j.coach.practices?.first(where: { $0.accepts(key, now: now, plan: j.plan) })
    else { return }
    if start && p.until == nil && p.pendingReview(now, j.plan) == nil {
      let original = p
      do {
        try p.begin(at: now, plan: j.plan, minutes: j.proposedMinutes(p, at: now))
        if !savePractice(p, previous: original) { return }
      } catch { return }
    }
    if route == nil {
      tab = 0
      showCoach = true
      practiceOpen = p
    }
  }
}

struct PracticeShelf: View {
  let j: Journal
  let store: Store
  @Binding var add: PracticeKind?
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("Rutinas con registro").font(.headline)
      ForEach((j.coach.practices ?? []).filter { !$0.archived }) { item in
        Button {
          store.practiceOpen = item
        } label: {
          HStack {
            Image(systemName: item.kind.icon).foregroundStyle(coral)
            VStack(alignment: .leading, spacing: 4) {
              Text(item.title).font(.headline)
              Text(item.clock + " · " + item.status(at: store.now, in: j)).font(.subheadline)
                .foregroundStyle(.secondary)
            }
            Spacer()
            Image(
              systemName: item.done(store.now, j.plan) ? "checkmark.circle.fill" : "chevron.right")
          }.multilineTextAlignment(.leading).frame(minHeight: 48).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityIdentifier("practice-" + item.title)
      }
      let archived = (j.coach.practices ?? []).filter(\.archived)
      if !archived.isEmpty {
        DisclosureGroup("Rutinas archivadas") {
          ForEach(archived) { old in
            Button(old.title) { store.practiceOpen = old }.frame(minHeight: 44)
          }
        }
      }
      HStack {
        Button {
          add = .reading
        } label: {
          Label("Lectura", systemImage: "book")
        }
        Spacer()
        Button {
          add = .gratitude
        } label: {
          Label("Gratitud", systemImage: "sun.horizon")
        }
      }.buttonStyle(.glass).controlSize(.large)
    }.panel()

  }
}
extension Practice {
  func status(at now: Date, in j: Journal) -> String {
    let plan = j.plan
    if done(now, plan) { return "Completada" }
    if pendingReview(now, plan) != nil { return "Repasar la última lectura" }
    if let until { return until > now ? "Leyendo" : "Explica lo que leíste" }
    if day == plan.day(now) { return "\(notes.distinct) de 3" }
    return kind == .reading ? "\(j.proposedMinutes(self, at: now)) min" : "Tres cosas buenas"
  }
}
struct PracticeSetup: View {
  let store: Store
  let kind: PracticeKind
  @Environment(\.dismiss) var dismiss
  let created: (Practice) -> Void
  @State private var title = ""
  @State private var duration = 15
  @State private var time: Date
  @State private var failed = false
  init(store: Store, kind: PracticeKind, created: @escaping (Practice) -> Void) {
    self.created = created
    self.store = store
    self.kind = kind
    let calendar = store.journal?.plan.calendar ?? Calendar.current
    _time = State(
      initialValue: calendar.date(
        bySettingHour: kind == .reading ? 20 : 21, minute: 0, second: 0, of: Date()) ?? Date())
  }
  var body: some View {

    NavigationStack {
      Form {
        if kind == .reading {
          Section("¿Qué vas a leer?") {
            TextField("Título del libro", text: $title)
            Stepper("\(duration) min de lectura", value: $duration, in: 1...180)
          }
        }
        Section("Todos los días") {
          DatePicker("Hora del aviso", selection: $time, displayedComponents: .hourAndMinute)
            .environment(\.timeZone, store.journal?.plan.calendar.timeZone ?? .current)
          if store.journal?.alerts != true || store.canAlert == false {
            Text("Activa los avisos en Ajustes de Ritual para recibir el recordatorio.")
          } else if store.journal?.plan.silent(time) == true {
            Text("Este horario está en silencio. Elige otra hora para recibir el aviso.")
          }
        }
        Section {
          Text(
            kind == .reading
              ? "Al terminar el tiempo, explica lo que leíste y contesta una pregunta para registrar la sesión."
              : "Cada día escribe tres cosas buenas distintas. Puedes cerrar la app y recuperar tu borrador durante el día."
          )
          Text("Sin botón de posponer. Solo cuenta cuando terminas el registro.").font(.footnote)
        }
        Button("Crear rutina") {
          guard let plan = store.journal?.plan else { return }
          let name =
            kind == .reading ? title.trimmingCharacters(in: .whitespacesAndNewlines) : kind.name
          let item = Practice(
            kind: kind, title: name,
            hour: plan.calendar.component(.hour, from: time) * 60
              + plan.calendar.component(.minute, from: time), duration: duration)
          if store.savePractice(item, previous: nil) {
            created(item)
            dismiss()
          } else {
            failed = true
          }
        }.disabled(
          kind == .reading && title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        if failed { Text("No se guardó la rutina. Intenta de nuevo.") }
      }.navigationTitle(kind.name).navigationBarTitleDisplayMode(.inline).toolbar {
        ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
      }
    }
  }
}

struct PracticePage: View {
  let store: Store
  @State var item: Practice
  @State private var notes: PracticeNotes
  @State private var draftDay: String
  @State private var review: BookReview
  @State private var minutes: Int
  @State private var working = false
  @State private var failed = false
  @State private var showArchive = false
  @State private var parking = false
  @State private var leave = false
  @State private var marker = ""
  @Environment(\.accessibilityReduceMotion) private var reduced
  @State private var askTask: Task<Void, Never>?
  @Environment(\.dismiss) var dismiss
  @Environment(\.scenePhase) var phase
  init(store: Store, item: Practice) {
    self.store = store
    _item = State(initialValue: item)
    _draftDay = State(initialValue: store.journal?.plan.day(Date()) ?? "")
    let expired = item.kind == .gratitude && item.day != store.journal?.plan.day(Date())
    _notes = State(initialValue: expired ? PracticeNotes() : item.notes)
    _minutes = State(
      initialValue: store.journal?.proposedMinutes(item, at: store.now) ?? item.duration)
    _review = State(
      initialValue: store.journal.flatMap { item.pendingReview(Date(), $0.plan)?.review }
        ?? BookReview())
  }
  @discardableResult private func persist(_ next: Practice) -> Bool {
    if item == next { return true }
    guard store.savePractice(next, previous: item) else {
      failed = true
      return false
    }
    if item.until != next.until {
      withAnimation(RitualMotion(reduced: reduced).change) {
        item = next
        notes = next.notes
      }
    } else {
      item = next
      notes = next.notes
    }
    return true
  }
  func saveDraft() {
    guard let plan = store.journal?.plan, !item.archived, !item.done(Date(), plan) else { return }
    if let log = item.pendingReview(Date(), plan) {
      if review != (log.review ?? BookReview()) { writeReview(review, log: log) }
      return
    }
    var next = item
    if item.kind == .gratitude && draftDay != plan.day(Date()) { return }
    if item.kind == .gratitude && item.day != plan.day(Date()) {
      guard notes != PracticeNotes() else { return }
      try? next.begin(at: Date(), plan: plan, minutes: minutes)
    }
    guard next.day != nil, next.notes != notes || next.day != item.day else { return }
    next.notes = notes
    persist(next)
  }
  func writeReview(_ value: BookReview, log: PracticeLog) {
    guard let plan = store.journal?.plan else { return }
    var next = item
    do {
      try next.updateReview(source: log.id, review: value, now: Date(), plan: plan)
      if persist(next) { review = value }
    } catch { failed = true }
  }
  func begin(short: Bool = false) {
    guard let plan = store.journal?.plan else { return }
    var next = item
    do {
      try next.begin(at: Date(), plan: plan, minutes: short ? 2 : minutes)
      persist(next)
    } catch { failed = true }
  }
  func finish() {
    saveDraft()
    guard let plan = store.journal?.plan else { return }
    var next = item
    next.notes = notes
    do {
      try next.complete(at: Date(), plan: plan)
      if persist(next), next.kind == .reading { store.sounds.acknowledgeTimer(next.id) }
    } catch { failed = true }
  }
  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 18) {
          Text(item.title).heading()
          Label(
            (item.archived ? "Archivada · " : "Todos los días · ") + item.clock, systemImage: "bell"
          ).foregroundStyle(.secondary)
          if item.archived {
            Button("Reactivar rutina") {
              var next = item
              next.archived = false
              if let plan = store.journal?.plan, next.day != plan.day(Date()) {
                next.day = nil
                next.until = nil
                next.notes = PracticeNotes()
              }
              persist(next)
            }.buttonStyle(Primary())
          } else if let j = store.journal {
            if item.done(store.now, j.plan) {
              Label("Registro completo", systemImage: "checkmark.circle.fill").font(.title2.bold())
                .foregroundStyle(coral)
            } else if let log = item.pendingReview(store.now, j.plan) {
              YesterdayCard(log: log, review: $review, save: { writeReview($0, log: log) })
            } else if item.kind == .reading {
              VStack(alignment: .leading, spacing: 18) { reading }.chapter(item.until)
            } else {
              gratitude
            }
            if item.until == nil && (!j.alerts || store.canAlert == false) {
              Text("Los recordatorios diarios están apagados. Puedes activarlos en Ajustes.").font(
                .footnote)
            }
          }
          if let plan = store.journal?.plan, item.pendingReview(store.now, plan) == nil {
            history
          }
          if let until = item.until, until > store.now, !item.archived {
            Button("Dejar un marcador y parar") { leave = true }.frame(minHeight: 44).buttonStyle(
              .glass)
          }
          if !item.archived {
            Button("Archivar rutina", role: .destructive) { showArchive = true }.frame(
              minHeight: 44)
          }
        }.padding(22)
      }.modifier(IdeaCapture(store: store, open: $parking, deadline: item.until))
        .scrollDismissesKeyboard(.interactively).background(Atmosphere()).navigationTitle(
          item.kind == .reading ? "Lectura" : "Gratitud"
        ).navigationBarTitleDisplayMode(.inline)
        .toolbar {
          Button("Volver al coach") {
            saveDraft()
            if !failed { dismiss() }
          }
        }
        .alert("¿Dónde vas a continuar?", isPresented: $leave) {
          TextField("Página o pista opcional", text: $marker)
          Button("Guardar avance parcial") {
            var next = item
            do {
              try next.interrupt(at: Date(), marker: marker)
              if persist(next) {
                minutes = store.journal?.proposedMinutes(next, at: store.now) ?? next.duration
                marker = ""
              }
            } catch { failed = true }
          }
          Button("Continuar leyendo", role: .cancel) {}
        } message: {
          Text("Se detendrá el reloj. Esta sesión aparecerá como parcial en tu diario.")
        }
        .alert("¿Archivar y detener los avisos?", isPresented: $showArchive) {
          Button("Archivar", role: .destructive) {
            var next = item
            if let end = next.until, end > Date() {
              do { try next.interrupt(at: Date(), marker: "") } catch {
                failed = true
                return
              }
            }
            next.archived = true
            next.notes = notes
            if persist(next) { dismiss() }
          }
          Button("Cancelar", role: .cancel) {}
        } message: {
          Text("Tus registros se conservan. Lo pendiente no se contará como completado.")
        }
        .alert("No se pudo guardar", isPresented: $failed) { Button("Aceptar") {} }
    }.tint(.primary)
      .sensoryFeedback(.selection, trigger: minutes)
      .sensoryFeedback(.success, trigger: item.history.count) { $1 > $0 }
      .onChange(of: store.journal?.plan.day(store.now)) { _, day in
        guard let day, day != draftDay else { return }
        if item.kind == .reading {
          draftDay = day
          review =
            store.journal.flatMap { item.pendingReview(store.now, $0.plan)?.review } ?? BookReview()
          return
        }
        draftDay = day
        notes = PracticeNotes()
      }
      .task(id: review.attempt) {
        guard item.kind == .reading else { return }
        do {
          try await Task.sleep(for: .milliseconds(400))
          saveDraft()
        } catch {}
      }
      .task(id: notes) {
        do {
          try await Task.sleep(for: .milliseconds(500))
          saveDraft()
        } catch {}
      }
      .onChange(of: phase) { if phase != .active { saveDraft() } }
      .onDisappear {
        askTask?.cancel()
        saveDraft()
      }
  }
  @ViewBuilder var reading: some View {
    if let until = item.until {
      TimelineView(.periodic(from: .now, by: 1)) { tick in
        VStack(alignment: .leading, spacing: 18) {
          if tick.date < until {
            VStack(spacing: 12) {
              TimeDial(
                start: until.addingTimeInterval(-60 * Double(item.duration)), end: until,
                symbol: "book.fill")
              TimerSoundStatus(store: store, id: item.id, end: until)
              if item.duration > 2 {
                let warmup = until.addingTimeInterval(-Double(item.duration - 2) * 60)
                if tick.date < warmup {
                  HStack {
                    Text("Solo los primeros dos minutos")
                    Text(timerInterval: tick.date...warmup, countsDown: true).monospacedDigit()
                      .fixedSize()
                  }.font(.caption.bold()).foregroundStyle(coral)
                }
              }
              Text("Al terminar, cuéntalo con tus palabras.").multilineTextAlignment(.center)
              ParkDuringSession(open: $parking)
            }.frame(maxWidth: .infinity).panel()
          } else {
            recall
          }
        }.chapter(tick.date < until)
      }
    } else {
      if let j = store.journal,
        item.briefReturn(store.now, j.plan)
          || (1...2).contains(j.coach.days[j.plan.day(store.now)]?.energy ?? 0)
      {
        VStack(alignment: .leading, spacing: 8) {
          Text("Una vuelta corta").font(.headline)
          Text("Puedes empezar con dos minutos y después contar lo que entendiste.")
          Button("Leer 2 minutos") {
            minutes = 2
            begin(short: true)
          }.buttonStyle(.glass)
        }.panel()
      }
      if let marker = item.lastMarker, !marker.isEmpty {
        Label("Te quedaste aquí · " + marker, systemImage: "bookmark.fill").panel()
      }
      HStack {
        ForEach([1, 5, 15, 30], id: \.self) { value in
          Button("\(value) min") { minutes = value }.buttonStyle(.glass).tint(
            minutes == value ? coral : .primary)
        }
      }
      Stepper("Voy a leer \(minutes) min", value: $minutes, in: 1...180).panel()
      Button("Iniciar lectura") { begin() }.buttonStyle(Primary())
    }
  }
  @ViewBuilder var recall: some View {
    Text("¿Qué leíste?").font(.title2.bold())
    Text(
      "Cierra el libro y explica una idea con tus palabras. Usa al menos cinco palabras distintas."
    ).font(.subheadline)
    if notes.question.isEmpty {
      TextField("Lo que entendí", text: $notes.summary, axis: .vertical).lineLimit(3...8).panel()
        .disabled(working)
      Button(working ? "Pensando una pregunta…" : "Pregúntame") { ask() }.buttonStyle(Primary())
        .disabled(working || !notes.readyForQuestion)
      Text(
        "La IA de tu iPhone solo usa tu explicación. Si no está disponible, tendrás una pregunta guía."
      ).font(.footnote)
    } else {
      Text(notes.summary).foregroundStyle(.secondary)
      Text(notes.generated ? "PREGUNTA DEL COACH · IA LOCAL" : "PREGUNTA GUÍA").eyebrow()
        .foregroundStyle(coral)
      Text(notes.question).font(.title3.bold())
      TextField("Mi respuesta", text: $notes.answer, axis: .vertical).lineLimit(3...8).panel()
      Text("Responde con al menos tres palabras distintas, sin repetir tu resumen.").font(.footnote)
      TextField(
        "¿Dónde sigues? Página o idea (opcional)",
        text: Binding(
          get: { notes.bookmark ?? "" }, set: { notes.bookmark = String($0.prefix(140)) })
      ).panel()
      Button("Guardar lectura") { finish() }.buttonStyle(Primary()).disabled(!notes.valid(.reading))
    }
  }
  func ask() {
    saveDraft()
    working = true
    let text = notes.summary
    askTask = Task {
      let q = try? await LocalCoach.askAbout(
        text, previous: item.history.last?.notes.question ?? "")
      guard !Task.isCancelled else { return }
      working = false
      notes.question = q ?? ReadingGrounding.guide(text)
      notes.generated = q != nil
      saveDraft()
    }
  }
  @ViewBuilder var gratitude: some View {
    Text("¿Qué te hizo bien hoy?").font(.title2.bold())
    ProgressView(value: Double(notes.distinct), total: 3).tint(coral)
    Text("\(notes.distinct) de 3 · Escribe tres cosas distintas.").font(.subheadline)
    ForEach(0..<3, id: \.self) { i in
      TextField("Algo bueno \(i+1)", text: $notes.good[i], axis: .vertical).accessibilityIdentifier(
        "Algo bueno \(i+1)"
      ).lineLimit(2...5).panel()
    }
    Button("Guardar las tres") { finish() }.buttonStyle(Primary()).disabled(
      !notes.valid(.gratitude))
  }
  @ViewBuilder var history: some View {
    if !item.history.isEmpty {
      Text("Mis registros").font(.title2.bold())
      ForEach(item.history.reversed()) { log in
        DisclosureGroup(log.id + (log.duration > 0 ? " · \(log.duration) min" : "")) {
          LogNotes(log: log, kind: item.kind).padding(.top, 10)
        }.panel()
      }
    }
  }
}

private struct YesterdayCard: View {
  let log: PracticeLog
  @Binding var review: BookReview
  let save: (BookReview) -> Void
  var hint: String? {
    let source = log.notes.summary
    let quote = log.notes.question.split(separator: "«").dropFirst().first?.split(separator: "»")
      .first.map(String.init)
    let text = quote.flatMap { ReadingGrounding.exact($0, in: source) } ?? source
    let parts: [Substring] = text.split(whereSeparator: { !$0.isLetter })
    return parts.filter { $0.count >= 4 }.max(by: { $0.count < $1.count }).map { String($0) }
  }
  var body: some View {
    if !review.revealed {
      Label("ANTES DE LEER · " + log.id, systemImage: "brain").eyebrow().foregroundStyle(coral)
      Text("¿Qué recuerdas de tu última lectura?").font(.title2.bold())
      Text(
        "Sin abrir el libro, cuéntame una idea o una escena en al menos tres palabras distintas."
      ).foregroundStyle(.secondary)
      TextField("Lo que recuerdo", text: $review.attempt, axis: .vertical).lineLimit(3...8)
        .accessibilityIdentifier("memory-attempt").panel()
      if let hint {
        if review.usedHint {
          Label("Una palabra de tu resumen · " + hint, systemImage: "lightbulb").font(.subheadline)
        } else {
          Button("Dame una pista") {
            var updated = review
            updated.usedHint = true
            save(updated)
          }.frame(minHeight: 44)
        }
      }
      Button("Comparar con mis notas") {
        var updated = review
        updated.revealed = true
        save(updated)
      }.buttonStyle(Primary()).disabled(!review.canCompare)
      Button("No logro recordarlo") {
        var updated = review
        if !updated.canCompare { updated.attempt = "No logro recordarlo" }
        updated.revealed = true
        save(updated)
      }.frame(maxWidth: .infinity, minHeight: 44)
    } else {
      Text("Compara las dos versiones").font(.title2.bold())
      VStack(alignment: .leading, spacing: 10) {
        Text("HOY · DE MEMORIA").eyebrow().foregroundStyle(coral)
        Text(review.attempt)
        Divider()
        Text(log.id + " · TU RESUMEN").eyebrow()
        Text(log.notes.summary)
        DisclosureGroup("Tu respuesta anterior") {
          Text(log.notes.question).font(.headline)
          Text(log.notes.answer)
        }
      }.frame(maxWidth: .infinity, alignment: .leading).panel()
      Text("¿Qué notaste al comparar?").font(.headline)
      ForEach(BookReview.choices, id: \.self) { choice in
        Button(choice) {
          var updated = review
          updated.verdict = choice
          save(updated)
        }.buttonStyle(.glass).controlSize(.large)
      }
    }
  }
}
