import SwiftUI

struct ParkDuringSession: View {
  @Binding var open: Bool
  var body: some View {
    Button {
      open = true
    } label: {
      Label("Estacionar una idea", systemImage: "lightbulb").frame(minHeight: 44)
    }.buttonStyle(.glass)
  }
}

// Keep the presenter outside the countdown. Its content is replaced at the deadline.
struct IdeaCapture: ViewModifier {
  let store: Store
  @Binding var open: Bool
  var deadline: Date?
  @State private var saved = false
  @State private var receipt = false
  @Environment(\.accessibilityReduceMotion) private var reduced

  func body(content: Content) -> some View {
    let motion = RitualMotion(reduced: reduced)
    content.sheet(
      isPresented: $open,
      onDismiss: {
        guard saved else { return }
        saved = false
        receipt = true
        AccessibilityNotification.Announcement("Idea guardada").post()
      }
    ) {
      IdeaParking(store: store, capture: true, deadline: deadline) { saved = true }
    }
    .onChange(of: open) { if open { receipt = false } }
    .safeAreaInset(edge: .top, spacing: 0) {
      if receipt {
        Label("Idea guardada", systemImage: "checkmark.circle.fill")
          .font(.subheadline.weight(.semibold)).foregroundStyle(.white)
          .padding(.horizontal, 17).padding(.vertical, 10).background(ink, in: Capsule())
          .padding(.top, 8).allowsHitTesting(false).accessibilityHidden(true)
          .transition(motion.slide)
          .task {
            do {
              try await Task.sleep(for: .seconds(2))
              receipt = false
            } catch {}
          }
      }
    }
    .animation(reduced ? nil : motion.change, value: receipt)
    .sensoryFeedback(.success, trigger: receipt) { !$0 && $1 }
  }
}

struct IdeaParking: View {
  let store: Store
  let capture: Bool
  var deadline: Date?
  var didSave: (() -> Void)? = nil
  private var duringSession: Bool { deadline != nil }
  @Environment(\.dismiss) private var dismiss
  @FocusState private var typing: Bool
  @State private var draft = ""
  @State private var promote: Goal?
  @State private var editing: Goal?
  @State private var revision = ""
  @State private var deleting: Goal?
  @State private var failed = false
  @Environment(\.accessibilityReduceMotion) var reduced
  @State private var archive = false
  @State private var discard = false
  @State private var saved = false
  @State private var writing = false

  private func change(_ action: (inout Coaching, Plan) throws -> Void) -> Bool {
    let ok = store.changeCoach(action)
    failed = !ok
    return ok
  }

  private func decide(_ idea: Goal, _ action: Coaching.IdeaChange) {
    _ = change { state, plan in
      try state.changeIdea(idea.id, action, at: store.now, plan: plan)
    }
  }

  private var input: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text(duringSession ? "Guárdala y sigue." : "Para después").heading()
      Group {
        if let deadline {
          TimelineView(.explicit([Date(), deadline])) { tick in
            Text(
              tick.date >= deadline
                ? "El tiempo terminó. Guarda tu idea para volver."
                : "El temporizador sigue corriendo.")
          }
        } else {
          Text("Anótala ahora. El domingo decides si vale la pena retomarla.")
        }
      }.font(.subheadline).foregroundStyle(.secondary)
      TextField("Se me ocurrió…", text: $draft, axis: .vertical)
        .lineLimit(2...6).focused($typing)
        .padding(16).background(.regularMaterial, in: .rect(cornerRadius: 18))
      Button(duringSession ? "Guardar y retomar" : "Guardar y volver") {
        guard !saved else { return }
        if change({ state, plan in try state.park(draft, at: store.now, plan: plan) }) {
          saved = true
          didSave?()
          dismiss()
        }
      }.buttonStyle(Primary()).disabled(
        saved || draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      )
    }
  }

  private func options(_ idea: Goal) -> some View {
    Menu {
      if idea.ideaArchived == true {
        Button("Recuperar idea", systemImage: "arrow.uturn.backward") { decide(idea, .revisit) }
      } else {
        Button("Definir primer paso", systemImage: "scope") { promote = idea }
        Button("Archivar", systemImage: "archivebox") { decide(idea, .archive) }
      }
      Button("Editar", systemImage: "pencil") {
        revision = idea.title
        editing = idea
      }
      Button("Eliminar", systemImage: "trash", role: .destructive) { deleting = idea }
    } label: {
      Image(systemName: "ellipsis").frame(width: 44, height: 44).background(
        .thinMaterial, in: Circle())
    }.accessibilityLabel("Opciones de " + idea.title)
  }

  private func row(_ idea: Goal) -> some View {
    HStack {
      Text(idea.title).frame(maxWidth: .infinity, alignment: .leading)
      options(idea)
    }.panel()
  }

  private func weekly(_ idea: Goal, count: Int, priority: Goal?) -> some View {
    VStack(alignment: .leading, spacing: 14) {
      Label("REVISIÓN SEMANAL", systemImage: "lightbulb.fill").eyebrow().foregroundStyle(coral)
      Text("¿Todavía te interesa?").font(.title2.bold())
      HStack {
        Text(idea.title).font(.title3)
        Spacer()
        options(idea)
      }
      if let priority {
        Text("Tu paso actual es «" + priority.step + "». ¿Esta idea puede esperar?").font(
          .subheadline)
      }
      Button("Definir primer paso") { promote = idea }.buttonStyle(Primary())
      ViewThatFits(in: .horizontal) {
        HStack { decisions(idea) }.fixedSize(horizontal: true, vertical: false)
        VStack { decisions(idea) }
      }.frame(maxWidth: .infinity)
      if count > 1 {
        Text("Quedan \(count) ideas. Puedes parar cuando quieras.").font(.footnote).foregroundStyle(
          .secondary)
      }
    }.panel()
  }

  @ViewBuilder private func decisions(_ idea: Goal) -> some View {
    Button("Próximo domingo") { decide(idea, .revisit) }.frame(minHeight: 44).buttonStyle(.glass)
    Button("Archivar") { decide(idea, .archive) }.frame(minHeight: 44).buttonStyle(.glass)
  }

  @ViewBuilder private func ideas(_ j: Journal) -> some View {
    let coach = j.coach
    let due = coach.dueIdeas(j.plan.day(store.now))
    if let first = due.first {
      if !capture {
        WeekRecap(j: j, now: store.now) { writing = true }
          .sheet(isPresented: $writing) { DayForm(store: store, j: j) }
      }
      weekly(first, count: due.count, priority: coach.priority(store.now, j.plan)).chapter(first.id)
      if due.count > 1 {
        DisclosureGroup("Otras por revisar") {
          ForEach(due.dropFirst()) { idea in row(idea) }
        }
      }
    }
    let future = coach.parked.filter { ($0.reviewDay ?? "") > j.plan.day(store.now) }
    if !future.isEmpty {
      Text("Guardadas · \(future.count)").font(.title2.bold())
      ForEach(future) { idea in row(idea) }
    } else if due.isEmpty && !capture {
      Label("Todo revisado. Vuelve a lo tuyo.", systemImage: "checkmark.circle").font(.headline)
        .panel()
    }
    if !coach.archivedIdeas.isEmpty {
      DisclosureGroup("Archivadas · \(coach.archivedIdeas.count)", isExpanded: $archive) {
        ForEach(coach.archivedIdeas) { idea in row(idea) }
      }.font(.headline).padding(.vertical, 8)
    }
  }

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 18) {
          if capture { input }
          if !duringSession, let j = store.journal {
            ideas(j)
            if !capture { input }
          }
        }.padding(20)
      }.animation(
        RitualMotion(reduced: reduced).change, value: store.journal?.coach.parked.map(\.id)
      )
      .sensoryFeedback(.selection, trigger: store.journal?.coach.parked.map(\.id)) { _, _ in !saved
      }
      .background(Atmosphere()).scrollDismissesKeyboard(.interactively)
      .navigationTitle("Estacionamiento de ideas").navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .confirmationAction) {
          Button("Cerrar") { if draft.isEmpty { dismiss() } else { discard = true } }
        }
      }
      .interactiveDismissDisabled(!draft.isEmpty)
      .alert("¿Descartar lo que escribiste?", isPresented: $discard) {
        Button("Descartar", role: .destructive) { dismiss() }
        Button("Seguir escribiendo", role: .cancel) {}
      }
      .onAppear { typing = capture }
      .sheet(item: $promote) { goal in
        GoalEditor(store: store, goal: goal) {}
      }
      .alert(
        "Editar idea",
        isPresented: Binding(get: { editing != nil }, set: { if !$0 { editing = nil } })
      ) {
        TextField("Idea", text: $revision)
        Button("Guardar") {
          if let editing { decide(editing, .rename(revision)) }
        }.disabled(revision.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        Button("Cancelar", role: .cancel) {}
      }
      .alert(
        "¿Eliminar esta idea?",
        isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })
      ) {
        Button("Eliminar", role: .destructive) { if let deleting { decide(deleting, .delete) } }
        Button("Cancelar", role: .cancel) {}
      }
      .alert("No se guardó el cambio. Inténtalo de nuevo.", isPresented: $failed) {
        Button("Aceptar") {}
      }
    }
  }
}
