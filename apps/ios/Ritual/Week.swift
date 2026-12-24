import SwiftUI

struct WeekStrip: View {
  let store: Store
  let journal: Journal
  let open: (DayItem) -> Void
  @State private var sheet = false
  @Environment(\.accessibilityReduceMotion) var reduced
  var body: some View {
    let item = journal.pinned(store.now)
    let choice = journal.coach.weekChoice
    let offer = journal.readingOffer(store.now)
    let review =
      journal.plan.calendar.component(.weekday, from: store.now) == 1
      || journal.coach.trial.map { $0.until <= store.now } == true
    HStack(spacing: 8) {
      if let item {
        Button {
          open(item)
        } label: {
          HStack(spacing: 12) {
            Image(systemName: item.done ? "checkmark.circle.fill" : item.icon)
              .font(.title3).foregroundStyle(item.done ? .green : coral)
              .contentTransition(reduced ? .identity : .symbolEffect(.replace))
            VStack(alignment: .leading, spacing: 3) {
              Text(offer == nil ? "MI PRIORIDAD" : "RUTINA LISTA · ¿LEEMOS?").eyebrow()
                .foregroundStyle(coral)
              Text(item.title).font(.headline).lineLimit(1)
              Text(item.detail).font(.footnote).lineLimit(2)
              if !item.done, let cue = choice?.cue, !cue.isEmpty {
                Text(cue).font(.caption).foregroundStyle(.secondary)
              }
            }.multilineTextAlignment(.leading)
            Spacer(minLength: 0)
          }.contentShape(Rectangle())
        }.buttonStyle(Touch()).accessibilityIdentifier("week-open")
        if let offer {
          Button("Ahora no") { _ = handle(offer.0) }.font(.footnote).frame(minHeight: 44)
        }
      }
      Button {
        sheet = true
      } label: {
        HStack {
          Image(systemName: "calendar.badge.clock").foregroundStyle(coral)
          if item == nil {
            Text(review ? "Revisar mi semana" : "Mi semana").font(.headline)
            Spacer()
            Text("Elegir prioridad").font(.subheadline).foregroundStyle(.secondary)
            Image(systemName: "chevron.right").font(.caption)
          } else if review {
            Text("Revisar").font(.footnote.bold())
          }
        }.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
      }.buttonStyle(Touch()).accessibilityLabel("Mi semana")
    }.padding(.horizontal, 15).padding(.vertical, item == nil ? 4 : 13)
      .background(.thinMaterial, in: .rect(cornerRadius: 22))
      .overlay(RoundedRectangle(cornerRadius: 22).stroke(.white.opacity(0.46)))
      .animation(RitualMotion(reduced: reduced).change, value: item?.id)
      .sensoryFeedback(.success, trigger: choice?.target)
      .sheet(isPresented: $sheet) { WeekPage(store: store) }
  }
  func handle(_ id: String) -> Bool {
    store.changeCoach { coach, _ in coach.weekChoice?.handled = id }
  }
}

struct WeekPage: View {
  let store: Store
  @Environment(\.dismiss) var dismiss
  @Environment(\.accessibilityReduceMotion) var reduced
  @State private var target: String?
  @State private var cue = ""
  @State private var routine: String?
  @State private var confirm = false
  @State private var failed = false
  @State private var ideas = false
  @State private var writing = false
  var body: some View {
    NavigationStack {
      ScrollView {
        if let j = store.journal {
          let current = j.pinned(store.now)
          let choices = j.agenda(store.now).filter(\.canPin)
          VStack(alignment: .leading, spacing: 18) {
            Text("Una cosa a la vez").heading()
            if choices.isEmpty {
              Text(
                "En Hoy, toca Añadir para crear una lectura, un hábito o una meta. Después podrás elegirla aquí."
              ).panel()
            } else {
              Text(
                "Elige tu prioridad hasta el domingo. Tus otros planes y sus avisos se conservan."
              ).foregroundStyle(.secondary)
              VStack(spacing: 6) {
                ForEach(choices) { item in
                  Button {
                    if target != item.id {
                      target = item.id
                      cue = ""
                      routine = nil
                    }
                  } label: {
                    HStack {
                      Image(systemName: item.icon).frame(width: 30).foregroundStyle(coral)
                      Text(item.title).font(.headline)
                      Spacer()
                      Image(systemName: target == item.id ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(target == item.id ? coral : .secondary)
                        .contentTransition(reduced ? .identity : .symbolEffect(.replace))
                    }.padding(.horizontal, 10).frame(minHeight: 50).contentShape(Rectangle())
                      .background(
                        coral.opacity(target == item.id ? 0.11 : 0), in: .rect(cornerRadius: 14))
                  }.buttonStyle(Touch()).accessibilityLabel("Elegir " + item.title)
                }
                if let selected = choices.first(where: { $0.id == target }) {
                  VStack(alignment: .leading, spacing: 12) {
                    if case .practice(let p) = selected.source, p.kind == .reading {
                      Picker("Invitarme a leer", selection: $routine) {
                        Text("Sin señal").tag(String?.none)
                        ForEach(j.plan.plans.filter { !$0.paused }) { r in
                          Text("Al terminar " + r.name).tag(Optional(r.id))
                        }
                      }.pickerStyle(.menu)
                    }
                    TextField("Mi señal, por ejemplo después del café", text: $cue, axis: .vertical)
                      .lineLimit(1...3).padding(12).background(
                        .thinMaterial, in: .rect(cornerRadius: 12))
                    Text(
                      "La frase es una pista para ti. Solo una rutina vinculada genera una invitación en Hoy."
                    ).font(.caption).foregroundStyle(.secondary)
                    Button(current == nil ? "Elegir esta semana" : "Guardar prioridad") {
                      if current != nil && current?.id != target { confirm = true } else { save() }
                    }.buttonStyle(Primary())
                  }.transition(RitualMotion(reduced: reduced).slide)
                }
                if j.coach.weekChoice != nil {
                  Button("Quitar prioridad") {
                    if store.changeCoach({ c, _ in c.weekChoice = nil }) { dismiss() }
                  }.frame(minHeight: 44)
                }
              }.panel().animation(RitualMotion(reduced: reduced).change, value: target)
                .sensoryFeedback(.selection, trigger: target)
            }
            WeekRecap(j: j, now: store.now) { writing = true }
            ReadingExperiment(j: j, store: store)
              .chapter(j.coach.trial?.start)
              .sensoryFeedback(.success, trigger: j.coach.trial?.start) { _, new in new != nil }
            Button {
              ideas = true
            } label: {
              Label("Revisar ideas", systemImage: "lightbulb").frame(
                maxWidth: .infinity, minHeight: 44)
            }.buttonStyle(.glass)
          }.padding(20)
        }
      }.scrollDismissesKeyboard(.interactively).background(Atmosphere()).navigationTitle(
        "Mi semana"
      ).navigationBarTitleDisplayMode(.inline)
        .toolbar { Button("Cerrar") { dismiss() } }
        .onAppear {
          if let j = store.journal, target == nil, let current = j.pinned(store.now) {
            target = current.id
            cue = j.coach.weekChoice?.cue ?? ""
            routine = j.coach.weekChoice?.routine
          }
        }
        .sheet(isPresented: $ideas) { IdeaParking(store: store, capture: false) }
        .sheet(isPresented: $writing) { if let j = store.journal { DayForm(store: store, j: j) } }
        .alert("¿Cambiar tu prioridad?", isPresented: $confirm) {
          Button("Cambiar prioridad") { save() }
          Button("Cancelar", role: .cancel) {}
        } message: {
          Text("Tu prioridad anterior seguirá en Mi día y conservará sus avances.")
        }
        .alert("No se pudo actualizar la prioridad", isPresented: $failed) { Button("Aceptar") {} }
    }
  }
  func save() {
    guard var j = store.journal, let target else { return }
    do {
      try j.pin(target, cue: cue, routine: routine, at: store.now)
      if store.commit(j) { dismiss() } else { failed = true }
    } catch { failed = true }
  }
}
struct WeekRecap: View {
  let j: Journal
  let now: Date
  let write: () -> Void
  var body: some View {
    let days = (0...6).map { j.plan.day(j.plan.date(now, -$0)) }
    let win = days.first { !(j.coach.days[$0]?.win ?? "").isEmpty }
    let obstacle = days.first { !(j.coach.days[$0]?.difficulty ?? "").isEmpty }
    return VStack(alignment: .leading, spacing: 12) {
      Label("ÚLTIMOS 7 DÍAS", systemImage: "book.pages").eyebrow().foregroundStyle(coral)
      if let win, let entry = j.coach.days[win] {
        Text(entry.win).font(.headline)
        Text("Logro · Diario · " + win).font(.caption).foregroundStyle(.secondary)
      } else {
        Text("¿Qué te salió bien?").font(.headline)
      }
      if let obstacle, let entry = j.coach.days[obstacle] {
        Text(entry.difficulty)
        Text("Obstáculo · Diario · " + obstacle).font(.caption).foregroundStyle(.secondary)
      } else {
        Text("¿Qué se te hizo difícil?")
      }
      Button("Escribir sobre hoy", action: write).buttonStyle(.glass)
    }.frame(maxWidth: .infinity, alignment: .leading).panel()
  }
}

private struct ReadingExperiment: View {
  let j: Journal
  let store: Store
  @State private var choice: UUID?
  @State private var minutes = 2
  @State private var adjust = false
  @State private var failed = false
  private var books: [Practice] {
    (j.coach.practices ?? []).filter { $0.kind == .reading && !$0.archived }
  }
  var body: some View {
    if let trial = j.coach.trial {
      VStack(alignment: .leading, spacing: 12) {
        Label("TU PRUEBA DE LECTURA", systemImage: "books.vertical").eyebrow().foregroundStyle(
          coral)
        if let book = j.coach.practices?.first(where: { $0.id == trial.book }) {
          Text(book.title + " · " + String(trial.minutes) + " min").font(.title3.bold())
          Text(j.plan.day(trial.start) + " → " + j.plan.day(trial.until))
          let before = book.score(
            from: j.plan.calendar.date(byAdding: .day, value: -7, to: trial.start)!,
            to: trial.start, plan: j.plan)
          let after = book.score(from: trial.start, to: min(trial.until, store.now), plan: j.plan)
          let matching = book.score(
            from: trial.start, to: min(trial.until, store.now),
            plan: j.plan, minutes: trial.minutes)
          Text("Lecturas con reflexión").font(.headline)
          ReadingMeter(title: "7 días previos", score: before, tint: .secondary)
          ReadingMeter(
            title: store.now >= trial.until ? "7 días de prueba" : "Prueba hasta hoy",
            score: after, tint: coral)
          if after.total > 0 {
            Divider()
            Text("Con el reloj de \(trial.minutes) min").font(.subheadline.bold())
            Text(
              matching.total > 0 ? matching.label : "Sin inicios confirmados para esta duración."
            )
            .font(.subheadline)
            if matching.unknownDuration > 0 {
              Text(
                "Algunas pausas antiguas no indican la duración elegida. Solo se incluyen en el total."
              )
              .font(.footnote).foregroundStyle(.secondary)
            }
          }
          Text(
            "Cada intento cuenta en la fecha de inicio. Para registros antiguos sin esa hora uso la fecha de cierre."
          ).font(.caption).foregroundStyle(.secondary)
          if store.now >= trial.until {
            Text(
              matching.total == 0
                ? "Faltan lecturas con este reloj. ¿Qué duración te gustaría usar?"
                : "¿Te ayudó esta duración? Las cifras por sí solas no explican el cambio."
            ).font(.headline)
            if !book.archived && book.duration != trial.minutes {
              Button("Conservar \(trial.minutes) min para este libro") {
                var next = j
                do {
                  try next.adoptTrial(at: store.now)
                  failed = !store.commit(next)
                } catch { failed = true }
              }.buttonStyle(Primary()).disabled(book.until != nil)
            }
          } else {
            Text(
              "Al abrir este libro te propondré esa duración durante siete días. Siempre puedes cambiarla."
            ).font(.subheadline)
            if adjust {
              Stepper("Probar \(minutes) min", value: $minutes, in: 1...180)
              Button("Reiniciar prueba con el ajuste") {
                var next = j
                next.coaching?.trial = nil
                do {
                  try next.startTrial(book.id, minutes: minutes, at: store.now)
                  failed = !store.commit(next)
                  adjust = false
                } catch { failed = true }
              }.disabled(book.until != nil)
            } else {
              Button("Corregir duración") {
                minutes = trial.minutes
                adjust = true
              }
            }
          }
        }
        Button("Olvidar ajuste", role: .destructive) {
          store.changeCoach { c, _ in
            c.trial = nil
            c.declinedDay = j.plan.day(store.now)
          }
        }
        if failed { Text("No se pudo cambiar la prueba.") }
      }.panel()
    } else if !books.isEmpty {
      let pinnedBook = books.first { $0.id.uuidString == j.pinned(store.now)?.id }
      if let book = books.first(where: { $0.id == choice }) ?? pinnedBook ?? books.first {
        let score = book.score(
          from: j.plan.date(store.now, -6), to: j.plan.date(store.now, 1), plan: j.plan)
        VStack(alignment: .leading, spacing: 12) {
          Label("LECTURA · 7 DÍAS", systemImage: "book").eyebrow().foregroundStyle(coral)
          if books.count > 1 {
            Picker("Libro", selection: Binding(get: { book.id }, set: { choice = $0 })) {
              ForEach(books) { Text($0.title).tag($0.id) }
            }
          } else {
            Text(book.title).font(.headline)
          }
          Text(score.label).font(.headline)
          Text("\(score.partial) parciales · \(score.pending) en curso o sin reflexión").font(
            .footnote)
          if book.until != nil {
            Text("Termina o interrumpe tu lectura antes de probar un cambio.")
          } else if let day = j.coach.declinedDay, day >= j.plan.day(j.plan.date(store.now, -6)) {
            Button("Volver a ver la propuesta") {
              store.changeCoach { c, _ in c.declinedDay = nil }
            }
          } else {
            Text(
              score.total < 2
                ? "Tengo pocos datos. ¿Cuánto tiempo te resultaría cómodo?"
                : score.partial > 0
                  ? "Hay lecturas interrumpidas. ¿Probamos un tramo más corto?"
                  : "¿Te sirve la duración actual o prefieres probar otra?")
            Text("Es una prueba, desconozco qué influyó en cada sesión.").font(.footnote)
              .foregroundStyle(.secondary)
            Stepper("Probar \(minutes) min", value: $minutes, in: 1...180)
            Button("Probar durante 7 días") {
              var next = j
              do {
                try next.startTrial(book.id, minutes: minutes, at: store.now)
                failed = !store.commit(next)
              } catch { failed = true }
            }.buttonStyle(Primary())
            Button("No esta semana") {
              store.changeCoach { c, _ in c.declinedDay = j.plan.day(store.now) }
            }.frame(minHeight: 44)
            if failed { Text("No se pudo iniciar la prueba.") }
          }
        }.frame(maxWidth: .infinity, alignment: .leading).panel()
      }
    }
  }
}

private struct ReadingMeter: View {
  let title: String
  let score: ReadingScore
  let tint: Color
  @Environment(\.accessibilityReduceMotion) private var reduced
  @State private var appeared = false

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      let count = score.total > 0 ? "\(score.closed) de \(score.total)" : "Sin inicios"
      ViewThatFits(in: .horizontal) {
        HStack {
          Text(title).fixedSize()
          Spacer()
          Text(count).fixedSize().bold()
        }
        VStack(alignment: .leading) {
          Text(title)
          Text(count).bold()
        }
      }.font(.subheadline).monospacedDigit()
      if score.total > 0 {
        Capsule().fill(.secondary.opacity(0.14)).frame(height: 7)
          .overlay(alignment: .leading) {
            GeometryReader { geo in
              Capsule().fill(tint)
                .frame(width: geo.size.width * CGFloat(score.closed) / CGFloat(score.total))
                .scaleEffect(x: appeared || reduced ? 1 : 0, y: 1, anchor: .leading)
                .animation(reduced ? nil : RitualMotion(reduced: false).change, value: appeared)
            }
          }
      }
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(title + ", " + score.label)
    .onAppear { appeared = true }
  }
}
