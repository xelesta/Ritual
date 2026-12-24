import SwiftUI
import UniformTypeIdentifiers

@main struct RitualApp: App {
  @State private var profiles = ProfileRouter.shared
  private var store: Store { profiles.active }
  @Environment(\.scenePhase) var phase
  init() {
    Notifications.shared.start()
    let tmp = FileManager.default.temporaryDirectory
    for file
      in (try? FileManager.default.contentsOfDirectory(at: tmp, includingPropertiesForKeys: nil))
      ?? [] where file.lastPathComponent.hasPrefix("ritual-film-") && file.pathExtension == "mp4"
    {
      try? FileManager.default.removeItem(at: file)
    }
  }
  var body: some Scene {
    WindowGroup {
      Root(store: store).id(ObjectIdentifier(store)).environment(store).environment(
        \.locale, Locale(identifier: "es_MX")
      )
      .onOpenURL { url in
        if url.scheme == "ritual-local", url.pathComponents.count == 3 {
          store.openTimer(url)
        } else if url.absoluteString == "ritual-local://pause" {
          store.open("pause", false)
        } else if url.absoluteString == "ritual-local://today" {
          store.tab = 0
        }
      }
      .onChange(of: phase, initial: true) { _, new in
        guard new == .active else { return }
        store.refresh()
        store.resumeRingingTimer()
      }
      .task {
        if Notifications.testing { await store.testNotice() }
        Task { await LocalCoach.verifyIfRequested() }
        while !Task.isCancelled {
          try? await Task.sleep(for: .seconds(15))
          if phase == .active { store.refresh() }
        }
      }
    }
  }
}
struct Draft: Identifiable {
  let id = UUID()
  let plan: Plan
  let importing: Bool
}
struct Root: View {
  @Bindable var store: Store
  @State var draft: Draft?
  @State var picking = false
  @State private var switching = false
  @State private var transfer = false

  func create(_ plan: Plan, importing: Bool = false) {
    draft = Draft(plan: plan, importing: importing)
  }
  var body: some View {
    Group {
      if let j = store.journal {
        TabView(selection: $store.tab) {
          Tab("Hoy", systemImage: "sun.max", value: 0) { Home(j: j, store: store) }
          Tab("Diario", systemImage: "book.pages", value: 4) { DiaryView(j: j, store: store) }
          Tab("Progreso", systemImage: "chart.bar", value: 1) { History(j: j, store: store) }
          Tab("Mi plan", systemImage: "square.stack", value: 2) {
            MyPlan(j: j, store: store, edit: { create(j.plan) }, load: { picking = true })
          }
          Tab("Ajustes", systemImage: "slider.horizontal.3", value: 3) {
            Settings(j: j, store: store)
          }
        }.tint(.primary)
      } else {
        ZStack {
          Atmosphere()
          VStack(spacing: 0) {
            Art().frame(maxHeight: .infinity).clipShape(.rect(cornerRadius: 36)).overlay(
              alignment: .topLeading
            ) {
              Label("Ritual", systemImage: "sun.max.fill").font(.title2.bold()).foregroundStyle(ink)
                .padding(24)
            }
            VStack(alignment: .leading, spacing: 16) {
              Text("Un momento\npara ti.").font(.system(size: 46, weight: .medium)).tracking(
                -2
              ).fixedSize(horizontal: false, vertical: true)
              Text(
                "Elige una prioridad, retoma tu lectura y guarda tus rutinas en privado."
              ).foregroundStyle(.secondary)
              Button("Crear mi rutina") { create(Plan()) }.buttonStyle(Primary())
              Button("Importar mi plan") { picking = true }.font(.headline).frame(
                maxWidth: .infinity, minHeight: 44)
              HStack {
                Button("Cambiar perfil") { switching = true }
                Spacer()
                Button("Restaurar copia") { transfer = true }
              }.font(.subheadline).frame(minHeight: 44)
            }.padding(.horizontal, 10).padding(.top, 26)
          }.padding(16)
        }
      }
    }
    .environment(store).tint(.primary)
    .sheet(isPresented: $switching) { ProfilePanel(store: store) }
    .sheet(isPresented: $transfer) { TransferPanel(store: store) }
    .fileImporter(isPresented: $picking, allowedContentTypes: [.json]) { result in
      do {
        let url = try result.get()
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let data = try Data(contentsOf: url)
        guard data.count < 2_000_000 else { throw Problem.invalid }
        var p = try JSONDecoder().decode(Plan.self, from: data)
        for r in p.plans.indices {
          for i in p.plans[r].steps.indices {
            p.plans[r].steps[i].localID = nil
            p.plans[r].steps[i].card = nil
          }
        }
        try p.validate()
        create(p, importing: true)
      } catch {
        store.error = "Elige un plan de Ritual válido en formato JSON. Tu plan actual sigue igual."
      }
    }
    .sheet(item: $draft) { item in
      Editor(
        plan: item.plan, store: store, importing: item.importing,
        style: store.journal?.guideStyle ?? (store.portrait == nil ? nil : .personal))
    }
    .fullScreenCover(
      isPresented: Binding(get: { store.route != nil }, set: { if !$0 { store.route = nil } })
    ) {
      if let s = store.journal?.rows.first(where: { $0.id == store.route }) {
        Guide(s: s, store: store)
      } else {
        Button("Volver") { store.route = nil }
      }
    }
    .alert(
      "Ritual",
      isPresented: Binding(
        get: { store.error != nil && store.route == nil }, set: { if !$0 { store.error = nil } })
    ) {
      Button("Aceptar") { store.error = nil }
    } message: {
      Text(store.error ?? "")
    }
  }
}
struct Countdown: View {
  let date: Date
  var body: some View {
    HStack(spacing: 4) {
      Text("En")
      Text(timerInterval: min(Date(), date)...date, countsDown: true).monospacedDigit().fixedSize()
    }.font(.subheadline.weight(.medium))
  }
}
struct NextAlert: View {
  let j: Journal
  let store: Store
  let session: Session
  var body: some View {
    Button {
      if j.alerts { store.tab = 3 } else { Task { await store.permission(false) } }
    } label: {
      HStack(spacing: 10) {
        Image(systemName: "bell").foregroundStyle(coral)
        if !j.alerts {
          Text("Activar avisos de rutina")
        } else if store.canAlert == false {
          Text("Revisar permisos de avisos")
        } else if store.canAlert == nil {
          Text("Comprobando avisos…")
        } else if let alarm = store.scheduled.first(where: {
          $0.key == session.id && $0.time > store.now
        }) {
          Text("Aviso programado · " + j.plan.clock(alarm.time))
        } else if j.plan.silent(session.start) {
          Text("Sin aviso · Horario de silencio")
        } else {
          Text("Sin aviso programado · Revisar")
        }
        Spacer()
        Image(systemName: "chevron.right").font(.caption)
      }.font(.subheadline.weight(.medium)).frame(minHeight: 44)
    }.buttonStyle(.plain)
  }
}
