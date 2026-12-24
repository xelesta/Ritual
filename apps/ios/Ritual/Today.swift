import SwiftUI

struct Home: View {
  let j: Journal
  let store: Store
  @State private var steps = false
  @State private var nextStep: DayItem?
  @State private var memories = false
  @State private var parking = false
  @State private var focusIdea = false
  @State private var review = false
  @Environment(\.dynamicTypeSize) var typeSize
  @State private var checkIn: CheckIn?
  @State private var create = false
  @State private var entry: Practice?
  @State private var recording = false
  @State private var angle = "Frente"
  @State private var setup: PracticeKind?
  @State private var created: Practice?
  @State private var goal: Goal?
  @State private var editingGoal: Goal?
  @State private var adjusting: Goal?
  @State private var writing = false

  private func open(_ item: DayItem) {
    if let offer = j.readingOffer(store.now), item.id == offer.1.id.uuidString,
      store.journal?.coach.weekChoice?.handled != offer.0
    {
      guard store.changeCoach({ c, _ in c.weekChoice?.handled = offer.0 }) else { return }
    }
    switch item.source {
    case .practice(let p):
      if item.done {
        entry = p
      } else {
        store.practiceOpen = p
        store.showCoach = true
      }
    case .routine(let s): store.route = s.id
    case .habit(let h): store.habitOpen = h
    case .goal(let g):
      if item.done {
        store.diaryDate = nil
        store.tab = 4
      } else if j.coach.focus != nil || j.coach.priority(store.now, j.plan)?.id == g.id {
        store.showCoach = true
      } else {
        goal = g
      }
    }
  }

  private var add: some View {
    Menu {
      Button {
        setup = .reading
      } label: {
        Label("Lectura", systemImage: "book")
      }
      Button {
        setup = .gratitude
      } label: {
        Label("Tres cosas buenas", systemImage: "sun.horizon")
      }
      ForEach(HabitKind.allCases) { kind in
        Button {
          store.habitOpen = Habit(
            kind: kind, title: kind == .other ? "" : kind.name,
            hour: kind == .exercise ? 420 : 540)
        } label: {
          Label(kind.name, systemImage: kind.icon)
        }
      }
      Divider()
      Button {
        editingGoal = Goal(title: "")
      } label: {
        Label("Meta con el coach", systemImage: "scope")
      }
      Button {
        store.tab = 2
      } label: {
        Label("Rutina por pasos", systemImage: "list.bullet")
      }
    } label: {
      Label("Añadir", systemImage: "plus").font(.subheadline.bold())
        .padding(.horizontal, 15).frame(minHeight: 44).background(ink, in: Capsule())
        .foregroundStyle(.white)
    }.accessibilityLabel("Añadir rutina")
  }

  @ViewBuilder private var shortcuts: some View {
    LazyVGrid(
      columns: Array(
        repeating: GridItem(.flexible(), spacing: 6), count: typeSize.isAccessibilitySize ? 2 : 4),
      spacing: 8
    ) {
      shortcut("Un paso", "leaf") { steps = true }
      shortcut("Ideas", "lightbulb") { parking = true }
      shortcut("Memoria", "bubble.left.and.bubble.right") { memories = true }
      shortcut("Crear", "video") { create = true }
    }
    if !j.coach.dueIdeas(j.plan.day(store.now)).isEmpty {
      Button {
        review = true
      } label: {
        HStack {
          Image(systemName: "lightbulb.fill").foregroundStyle(coral)
          Text("¿Revisamos tus ideas?").font(.headline)
          Spacer()
          Image(systemName: "chevron.right")
        }.panel()
      }.buttonStyle(.plain).accessibilityLabel("Revisar ideas")
    }
    if let due = j.companionData.next(j.plan.day(store.now)) {
      Button {
        checkIn = due
      } label: {
        HStack {
          Image(systemName: "bubble.left.fill").foregroundStyle(coral)
          VStack(alignment: .leading, spacing: 4) {
            Text("¿Cómo te fue con esto?").font(.headline)
            Text(due.text).lineLimit(2).font(.subheadline)
          }
          Spacer()
          Image(systemName: "chevron.right")
        }.multilineTextAlignment(.leading).panel()
      }.buttonStyle(.plain).accessibilityIdentifier("follow-up")
    }
  }
  private func shortcut(_ title: String, _ icon: String, perform: @escaping () -> Void) -> some View
  {
    Button(action: perform) {
      VStack(spacing: 5) {
        Image(systemName: icon).font(.body).foregroundStyle(coral)
        Text(title).font(.footnote.bold())
      }.frame(maxWidth: .infinity, minHeight: 54)
    }.buttonStyle(.glass).accessibilityLabel(title)
  }
  private var greeting: some View {
    let hour = j.plan.calendar.component(.hour, from: store.now)
    let text = hour < 12 ? "Buenos días" : hour < 19 ? "Buenas tardes" : "Buenas noches"
    return HStack(spacing: 10) {
      VStack(alignment: .leading, spacing: 2) {
        Text(text).font(.subheadline).foregroundStyle(.secondary)
        Text(j.plan.name.isEmpty ? "Mi día" : j.plan.name).heading().lineLimit(1)
          .minimumScaleFactor(0.6)
      }
      Spacer()
      Button {
        store.showCoach = true
      } label: {
        Label("Coach", systemImage: "sparkles").font(.subheadline.bold()).frame(minHeight: 36)
      }.buttonStyle(.glass).accessibilityLabel("Mi coach")
      Button {
        store.tab = 3
      } label: {
        Image(systemName: j.alerts ? "bell.badge" : "bell").frame(width: 44, height: 44)
      }.buttonStyle(.glass).accessibilityLabel("Avisos")
    }
  }

  var body: some View {
    let list = j.agenda(store.now)
    ZStack {
      Atmosphere()
      ScrollView {
        VStack(alignment: .leading, spacing: 16) {
          greeting
          ChatEntry { store.showChat = true }.accessibilityIdentifier("chat-open")
          Companion(j: j, now: store.now, list: list) { item in
            if let item {
              open(item)
            } else {
              store.diaryDate = nil
              store.tab = 4
            }
          }
          if !j.purchases.isEmpty {
            Button {
              store.showShopping = true
            } label: {
              HStack(spacing: 14) {
                Image(systemName: "basket.fill").foregroundStyle(coral).font(.title3)
                VStack(alignment: .leading, spacing: 3) {
                  Text("Por comprar").font(.headline)
                  Text(j.purchases.map(\.name).joined(separator: " · ")).lineLimit(1)
                    .font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                Text(j.purchases.count, format: .number).bold().contentTransition(.numericText())
                Image(systemName: "chevron.right").font(.caption)
              }.panel()
            }.buttonStyle(Touch()).accessibilityIdentifier("shopping-list")
          }
          shortcuts
          WeekStrip(store: store, journal: j, open: open)
          HStack {
            Text("Mi día").font(.title2.bold())
            Spacer()
            add
          }
          if list.isEmpty {
            Text("¿Qué te gustaría hacer hoy? Toca Añadir para elegir algo que quieras repetir.")
              .panel()
          } else {
            VStack(spacing: 0) {
              ForEach(list) { item in
                if item.id != list.first?.id { Divider().padding(.leading, 50) }
                AgendaRow(item: item, plan: j.plan, now: store.now, open: { open(item) }) {
                  if case .habit(let h) = item.source { store.mark(h.id) }
                }
              }
            }.padding(.vertical, 4).padding(.horizontal, 14)
              .background(.ultraThinMaterial, in: .rect(cornerRadius: 26))
              .overlay(RoundedRectangle(cornerRadius: 26).stroke(.white.opacity(0.44)))
          }
          Button {
            writing = true
          } label: {
            Label("Escribir en mi diario", systemImage: "square.and.pencil").frame(
              maxWidth: .infinity, minHeight: 44)
          }.buttonStyle(.glass)
          if !j.today(store.now).isEmpty {
            Text("Cuidado de la piel").font(.headline).padding(.top, 8)
            HStack {
              Button {
                recording = true
              } label: {
                Label("Registrar mi piel", systemImage: "camera")
              }
              Spacer()
              Button {
                store.tab = 2
                store.showBag = true
              } label: {
                Label("Mi neceser", systemImage: "bag")
              }
            }.buttonStyle(.glass).font(.subheadline.weight(.medium)).controlSize(.large)
            if let s = j.featured(store.now), s.closed == nil {
              Button {
                store.guide(s)
              } label: {
                Label(
                  s.count > 0 ? "Necesito retomar" : "Hoy me cuesta empezar", systemImage: "leaf"
                )
                .frame(maxWidth: .infinity, minHeight: 44)
              }.buttonStyle(.glass)
            }
            if let next = j.nextToday(store.now) { NextAlert(j: j, store: store, session: next) }
            if j.plan.reapply == true {
              Button {
                var updated = j
                updated.extras.append(Date())
                store.commit(updated)
              } label: {
                Label("Registrar reaplicación", systemImage: "sun.max")
              }.buttonStyle(.glass).controlSize(.large)
            }
          }
        }.padding(.horizontal, 20).padding(.vertical, 15)
      }
    }
    .sheet(isPresented: Binding(get: { store.showChat }, set: { store.showChat = $0 })) {
      CoachChat(store: store)
    }
    .sheet(isPresented: Binding(get: { store.showCoach }, set: { store.showCoach = $0 })) {
      if let journal = store.journal { CoachHome(store: store, j: journal) }
    }
    .sheet(
      isPresented: $steps,
      onDismiss: {
        if let id = nextStep?.id,
          let task = j.agenda(store.now).first(where: { $0.id == id && !$0.done && !$0.missed })
        {
          if case .routine(let s) = task.source, s.start <= store.now {
            store.guide(s)
          } else {
            open(task)
          }
        }
        nextStep = nil
      }
    ) { OneStep(tasks: list) { nextStep = $0 } }
    .modifier(IdeaCapture(store: store, open: $parking))
    .sheet(isPresented: Binding(get: { store.showShopping }, set: { store.showShopping = $0 })) {
      ShoppingList(store: store)
    }
    .sheet(isPresented: $review) { IdeaParking(store: store, capture: false) }
    .sheet(isPresented: $memories) { MemoriesPage(store: store) }
    .sheet(isPresented: $create) { Studio(store: store) }
    .sheet(item: $checkIn) { MemoryEditor(store: store, item: $0) }
    .sheet(item: $entry) { p in
      NavigationStack {
        ScrollView {
          if let log = p.history.last {
            VStack(alignment: .leading, spacing: 14) {
              Text(p.title).heading()
              Text(log.id).font(.caption)
              LogNotes(log: log, kind: p.kind).panel()
              if p.kind == .reading {
                KeepIdea(store: store, source: "Lectura · " + log.id, text: log.notes.summary)
              }
            }.padding(20)
          }
        }.background(Atmosphere()).navigationTitle("Mi diario").navigationBarTitleDisplayMode(
          .inline
        ).toolbar { Button("Cerrar") { entry = nil } }
      }
    }
    .sensoryFeedback(.selection, trigger: (j.habits ?? []).map { $0.stamps.count })
    .sheet(isPresented: $writing) { DayForm(store: store, j: j) }
    .sheet(isPresented: $recording) { SkinForm(store: store, angle: $angle) }
    .sheet(item: Binding(get: { store.habitOpen }, set: { store.habitOpen = $0 })) { habit in
      HabitSheet(store: store, habit: habit)
    }
    .sheet(
      item: $setup,
      onDismiss: {
        if let created {
          store.practiceOpen = created
          self.created = nil
          store.showCoach = true
        }
      }
    ) { kind in PracticeSetup(store: store, kind: kind) { created = $0 } }
    .sheet(item: $editingGoal) { g in GoalEditor(store: store, goal: g) {} }
    .sheet(item: $goal) { g in
      NavigationStack {
        ScrollView {
          if let state = store.journal?.coach,
            let current = state.goals.first(where: { $0.id == g.id })
          {
            if current.done(store.now, j.plan) {
              Label("Paso logrado", systemImage: "checkmark.circle.fill").font(.title2.bold())
            } else {
              FocusCard(
                parking: $focusIdea, store: store, goal: current, focus: state.focus,
                edit: { adjusting = current }
              )
              .sheet(item: $adjusting) { item in GoalEditor(store: store, goal: item) {} }
            }
          }
        }.modifier(
          IdeaCapture(store: store, open: $focusIdea, deadline: store.journal?.coach.focus?.until)
        )
        .padding().background(Atmosphere()).toolbar { Button("Cerrar") { goal = nil } }
      }
    }
  }
}

private struct AgendaRow: View {
  let item: DayItem
  let plan: Plan
  let now: Date
  let open: () -> Void
  let mark: () -> Void
  @Environment(\.accessibilityReduceMotion) private var reduced
  var body: some View {
    HStack(spacing: 4) {
      Button(action: open) {
        HStack(spacing: 11) {
          Image(systemName: item.icon).frame(width: 38, height: 38)
            .foregroundStyle(item.done ? Color.green : coral)
            .background((item.done ? Color.green : coral).opacity(0.10), in: Circle())
          VStack(alignment: .leading, spacing: 3) {
            Text(item.title).font(.body.weight(.semibold)).lineLimit(2)
            Text(item.detail).contentTransition(reduced ? .identity : .numericText()).font(
              .footnote
            ).foregroundStyle(.primary.opacity(0.74)).lineLimit(3)
          }.multilineTextAlignment(.leading)
          Spacer(minLength: 0)
          if let end = item.end, end > now {
            Text(timerInterval: now...end, countsDown: true).font(.caption.bold()).monospacedDigit()
              .frame(width: 58)
          } else if let time = item.time {
            Text(plan.clock(time)).font(.footnote.weight(.medium)).monospacedDigit()
              .foregroundStyle(.secondary)
          }
          if !item.quickAdd {
            Image(systemName: item.done ? "checkmark.circle.fill" : "chevron.right")
              .font(item.done ? .title3 : .caption).foregroundStyle(
                item.done ? Color.green : Color.secondary
              )
              .frame(width: 20)
          }
        }.padding(.vertical, 14).contentShape(Rectangle())
      }.buttonStyle(Touch()).accessibilityIdentifier("day-" + item.title)
      if item.quickAdd {
        Button(action: mark) {
          Image(systemName: "plus.circle.fill").font(.title).frame(width: 44, height: 44)
            .foregroundStyle(coral)
        }.buttonStyle(Touch(size: 0.87)).accessibilityLabel("Registrar " + item.title)
      }
    }.animation(RitualMotion(reduced: reduced).change, value: item.detail)
      .sensoryFeedback(.success, trigger: item.done) { !$0 && $1 }
  }
}

private struct Companion: View {
  let j: Journal
  let now: Date
  let list: [DayItem]
  let open: (DayItem?) -> Void
  private var prompt: (String, String, DayItem?) {
    if let item = list.first(where: { item in
      if case .practice(let p) = item.source { return p.kind == .reading && item.ongoing }
      return false
    }) {
      if let end = item.end, end <= now {
        return ("¿Qué te llevas de tu lectura?", "Escribir mi reflexión", item)
      }
      return ("Aquí seguimos con tu libro.", "Volver a la lectura", item)
    }
    if let timed = list.first(where: { $0.ongoing && $0.end != nil }) {
      return (timed.detail, timed.title, timed)
    }
    let pending = list.filter { !$0.done && !$0.missed }
    let due = pending.last { ($0.time ?? .distantFuture) <= now }
    if let due, case .practice(let practice) = due.source {
      if practice.pendingReview(now, j.plan) != nil {
        return ("¿Qué recuerdas de tu última lectura?", "Repasar " + due.title, due)
      }
      if practice.kind == .gratitude {
        return ("¿Qué te hizo sonreír hoy?", "Mis tres momentos", due)
      }
      return ("¿Le hacemos un espacio a tu libro?", due.detail, due)
    }
    let minutes = (j.coach.practices ?? []).filter { $0.kind == .reading }.flatMap(\.history)
      .filter { $0.id == j.plan.day(now) }.reduce(0) { $0 + $1.duration }
    if minutes > 0, let due, let time = due.time, now.timeIntervalSince(time) < 3600 {
      return ("Hoy leíste \(minutes) min. ¿Seguimos?", due.title, due)
    }
    if minutes > 0 {
      return ("Hoy leíste \(minutes) min. ¿Qué idea se te quedó?", "Ver mi diario", nil)
    }
    if let active = pending.first(where: { $0.ongoing }) {
      return ("¿Retomamos donde te quedaste?", active.title, active)
    }
    if let item = due ?? pending.first {
      if let time = item.time, time > now {
        return ("Lo siguiente es a las " + j.plan.clock(time) + ".", item.title, item)
      }
      return ("Vamos con una sola cosa.", item.title, item)
    }
    return ("¿Qué quieres recordar de hoy?", "Abrir mi diario", nil)
  }
  var body: some View {
    let (title, action, target) = prompt
    let format = Date.FormatStyle(
      date: .omitted, time: .omitted, locale: Locale(identifier: "es_MX"),
      timeZone: j.plan.calendar.timeZone
    ).weekday(.wide).day().month(.wide)
    let hour = j.plan.calendar.component(.hour, from: now)
    let evening = hour >= 18 || hour < 6
    Button {
      open(target)
    } label: {
      VStack(alignment: .leading, spacing: 12) {
        Text(
          now.formatted(format).uppercased()
        )
        .eyebrow()
        Text(title).font(.system(.title2, design: .rounded, weight: .semibold))
          .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading).padding(
            .trailing, 65)
        HStack(spacing: 8) {
          Text(action).lineLimit(1).font(.subheadline.bold())
          Image(systemName: "arrow.right").font(.footnote.bold())
        }.padding(.horizontal, 15).frame(minHeight: 40).background(
          .white.opacity(0.9), in: Capsule()
        ).foregroundStyle(ink)
      }.foregroundStyle(evening ? Color.white : ink).padding(20)
        .background { Horizon(evening: evening) }.clipShape(.rect(cornerRadius: 28))
    }.buttonStyle(Touch()).chapter(title + action)
  }
}

private struct Horizon: View {
  let evening: Bool
  var body: some View {
    Canvas { context, size in
      let w = size.width
      let h = size.height
      let center = CGPoint(x: w * 0.84, y: h * 0.42)
      context.fill(
        Path(CGRect(origin: .zero, size: size)),
        with: .linearGradient(
          Gradient(
            colors: evening
              ? [
                Color(red: 0.18, green: 0.14, blue: 0.30),
                Color(red: 0.42, green: 0.29, blue: 0.46), Color(red: 1, green: 0.65, blue: 0.48),
              ] : [Color(red: 1, green: 0.96, blue: 0.85), apricot, .orange]),
          startPoint: .zero, endPoint: CGPoint(x: w, y: h * 0.5)))
      for radius: CGFloat in [54, 39, 24] {
        context.fill(
          Path(
            ellipseIn: CGRect(
              x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius)),
          with: .color(Color(red: 1, green: 0.94, blue: 0.77).opacity(radius == 24 ? 1 : 0.13)))
      }
      for i in 0..<3 {
        let k = CGFloat(i)
        var hill = Path()
        hill.move(to: CGPoint(x: 0, y: h))
        hill.addCurve(
          to: CGPoint(x: w, y: h * (0.4 + k * 0.18)),
          control1: CGPoint(x: w * 0.32, y: h * (0.35 + k * 0.45)),
          control2: CGPoint(x: w * 0.63, y: h * (1.24 - k * 0.3)))
        hill.addLine(to: CGPoint(x: w, y: h))
        hill.closeSubpath()
        context.fill(
          hill,
          with: .color(
            (evening ? Color(red: 0.14, green: 0.10, blue: 0.26) : coral).opacity(0.26 + k * 0.13)))
      }
    }.accessibilityHidden(true)
  }
}
