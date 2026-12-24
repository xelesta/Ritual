import Charts
import SwiftUI
import UniformTypeIdentifiers

struct History: View {
  let j: Journal
  let store: Store
  @State var date: Date?
  @State private var evolution = false
  @State private var review = false
  var body: some View {
    ZStack {
      Atmosphere()
      ScrollView {
        VStack(alignment: .leading, spacing: 20) {
          Text("Tu progreso").heading()
          Button {
            review = true
          } label: {
            HStack {
              Label("Mi transformación", systemImage: "calendar").font(.headline)
              Spacer()
              Text("Resumen").font(.caption)
              Image(systemName: "chevron.right")
            }.panel()
          }.accessibilityLabel("Mi transformación").buttonStyle(.plain).sheet(isPresented: $review)
          { ReviewPage(j: j, store: store) }
          Button {
            evolution = true
          } label: {
            HStack {
              Label("Mi evolución", systemImage: "photo.stack").font(.headline)
              Spacer()
              Image(systemName: "chevron.right")
            }.panel()
          }.buttonStyle(.plain).sheet(isPresented: $evolution) { Evolution(store: store) }
          HStack {
            Metric(icon: "flame", title: "Mejor racha", value: "\(j.streak.1) días")
            Metric(icon: "chart.bar", title: "30 días", value: j.rate(30, store.now))
          }
          VStack(alignment: .leading) {
            Text("Sesiones completas").font(.headline)
            Chart {
              ForEach(-6...0, id: \.self) { offset in
                let d = j.plan.date(store.now, offset)
                let count = j.rows.filter {
                  j.plan.day($0.start) == j.plan.day(d) && $0.closed == .complete
                }.count
                BarMark(
                  x: .value("Fecha", String(j.plan.day(d).suffix(2))), y: .value("Total", count)
                ).foregroundStyle(coral.gradient).cornerRadius(6)
              }
            }.chartYScale(domain: 0...max(1, j.plan.plans.count)).frame(height: 130)
          }.panel()
          HStack {
            Text("Historial").font(.title2.bold())
            Spacer()
            if date != nil { Button("Todo") { date = nil } }
            DatePicker(
              "Día", selection: Binding(get: { date ?? store.now }, set: { date = $0 }),
              displayedComponents: .date
            ).labelsHidden()
          }
          ForEach(
            j.rows.reversed().filter { r in
              date.map { j.plan.day($0) == j.plan.day(r.start) } ?? true
            }
          ) { r in
            Button {
              store.route = r.id
            } label: {
              HStack {
                Image(systemName: r.closed == .complete ? "checkmark.circle.fill" : "circle")
                  .foregroundStyle(coral)
                VStack(alignment: .leading) {
                  Text(r.name).bold()
                  Text("\(j.plan.day(r.start)) · \(j.plan.clock(r.start))").font(.caption)
                }
                Spacer()
                Text(r.label(store.now)).font(.subheadline)
                Image(systemName: "chevron.right").font(.caption)
              }.panel()
            }.buttonStyle(.plain)
          }
          ForEach(
            j.extras.reversed().filter { x in date.map { j.plan.day($0) == j.plan.day(x) } ?? true
            }, id: \.self
          ) { x in
            Label("Reaplicación · \(j.plan.day(x)) · \(j.plan.clock(x))", systemImage: "sun.max")
          }
        }.padding(21)
      }
    }
  }
}
struct MyPlan: View {
  let j: Journal
  let store: Store
  let edit: () -> Void
  let load: () -> Void
  @State var taskName = ""
  @State var taskIndex: Int?
  @State var showTask = false
  @State var due = false
  @State var taskDate = Date()
  @State var consultation = Date()
  @State var showConsult = false
  @State var cancel: Session?
  var body: some View {
    NavigationStack {
      List {
        Section {
          NavigationLink {
            InventoryView(store: store)
          } label: {
            Label("Mi neceser", systemImage: "bag").font(.headline)
          }
          NavigationLink {
            ProductShelf(store: store)
          } label: {
            Label("Mis productos", systemImage: "camera.macro").font(.headline)
          }
          ForEach(j.plan.plans) { r in
            DisclosureGroup("\(r.name) · \(r.paused ? "Pausada":r.time)") {
              ForEach(r.steps.indices, id: \.self) { i in Text(r.steps[i].name) }
            }
          }
          Button("Editar rutinas", action: edit)
          Button("Importar plan", action: load)
          ForEach(j.rows.filter { $0.active(store.now) }) { s in
            Button("Cancelar sesión de \(s.name)", role: .destructive) { cancel = s }
          }
        }
        let archived = (j.habits ?? []).filter(\.archived)
        if !archived.isEmpty {
          Section("Hábitos archivados") {
            ForEach(archived) { habit in
              Button {
                var value = habit
                value.archived = false
                store.saveHabit(value)
              } label: {
                HStack {
                  Label(habit.title, systemImage: habit.kind.icon)
                  Spacer()
                  Text("Reactivar")
                }
              }
            }
          }
        }
        Section("Pendientes") {
          ForEach((j.plan.tasks ?? []).indices, id: \.self) { i in
            let t = j.plan.tasks![i]
            HStack {
              Button {
                var next = j
                next.plan.tasks?[i].done.toggle()
                store.commit(next)
              } label: {
                Image(systemName: t.done ? "checkmark.circle.fill" : "circle").font(.title2)
              }.buttonStyle(.borderless)
              Button {
                taskName = t.name
                taskIndex = i
                due = t.date != nil
                taskDate = t.date.flatMap { parseDay($0) } ?? Date()
                showTask = true
              } label: {
                VStack(alignment: .leading) {
                  Text(t.name)
                  if let d = t.date { Text(d).font(.caption) }
                }
              }.buttonStyle(.borderless)
            }
          }
          Button("Agregar pendiente") {
            taskName = ""
            taskIndex = nil
            due = false
            showTask = true
          }
          if (j.plan.tasks ?? []).contains(where: { $0.months != nil }) {
            Button("Indicar fecha de consulta") { showConsult = true }
          }
        }
        if let notes = j.plan.notes, !notes.isEmpty {
          Section("Notas privadas") { ForEach(notes.indices, id: \.self) { Text(notes[$0]) } }
        }
      }.navigationDestination(
        isPresented: Binding(get: { store.showBag }, set: { store.showBag = $0 })
      ) { InventoryView(store: store) }
      .navigationTitle("Mi plan").scrollContentBackground(.hidden).background(Atmosphere())
      .sheet(isPresented: $showTask) {
        NavigationStack {
          Form {
            TextField("Título", text: $taskName)
            Toggle("Con fecha", isOn: $due)
            if due { DatePicker("Fecha", selection: $taskDate, displayedComponents: .date) }
            Button("Guardar") {
              var next = j
              var tasks = next.plan.tasks ?? []
              var t = taskIndex.map { tasks[$0] } ?? Todo(name: taskName)
              t.name = taskName
              t.date = due ? j.plan.day(taskDate) : nil
              if let taskIndex { tasks[taskIndex] = t } else { tasks.append(t) }
              next.plan.tasks = tasks
              store.commit(next)
              showTask = false
            }.disabled(taskName.trimmingCharacters(in: .whitespaces).isEmpty)
          }.navigationTitle("Pendiente")
        }.presentationDetents([.medium])
      }
      .sheet(isPresented: $showConsult) {
        VStack {
          DatePicker(
            "Consulta", selection: $consultation, in: ...Date(), displayedComponents: .date
          ).datePickerStyle(.graphical)
          Button("Usar esta fecha") {
            var next = j
            for (i, t) in (j.plan.tasks ?? []).enumerated() {
              if let n = t.months,
                let d = j.plan.calendar.date(byAdding: .month, value: n, to: consultation)
              {
                next.plan.tasks?[i].date = j.plan.day(d)
              }
            }
            store.commit(next)
            showConsult = false
          }.buttonStyle(Primary())
        }.padding()
      }
      .alert(
        "¿Cancelar esta sesión?",
        isPresented: Binding(get: { cancel != nil }, set: { if !$0 { cancel = nil } }),
        presenting: cancel
      ) { s in
        Button("Cancelar sesión", role: .destructive) { store.act(s, "cancel") }
        Button("Conservar", role: .cancel) {}
      }
    }
  }
  func parseDay(_ value: String) -> Date? {
    let f = DateFormatter()
    f.dateFormat = "yyyy-MM-dd"
    f.timeZone = j.plan.calendar.timeZone
    return f.date(from: value)
  }
}
struct Settings: View {
  let j: Journal
  let store: Store
  @State var wipe = false
  @State private var switching = false
  @State private var transfer = false
  @State var hours = 0
  @State var end = ""
  @State var export = false
  var body: some View {
    NavigationStack {
      Form {
        Section {
          StyleChoices(selection: store.styleBinding)
        } header: {
          Text("Ilustración de tus pasos")
        } footer: {
          Text("Solo cambia la imagen que ves en cada paso. Puedes elegir otra cuando quieras.")
        }
        TimerSoundSettings(store: store)
        Section("Recordatorios") {
          Toggle(
            "Avisos locales",
            isOn: Binding(
              get: { j.alerts },
              set: { v in
                if v {
                  Task { await store.permission(false) }
                } else {
                  var next = j
                  next.alerts = false
                  next.arrivalSession = nil
                  store.commit(next)
                }
              }))
          Text(store.status)
          if j.alerts, let next = store.scheduled.first {
            Text("Próximo · \(j.plan.day(next.time)) a las \(j.plan.clock(next.time))")
          }
          Button("Probar aviso") { Task { await store.permission(true) } }
          if !store.testStatus.isEmpty { Text(store.testStatus) }
          Link(
            "Configuración del iPhone",
            destination: URL(string: UIApplication.openSettingsURLString)!)
          Text(
            "Los avisos de otras apps son independientes. Desactiva los de la versión anterior para evitar duplicados. Concentración y silencio pueden afectar cómo los recibes."
          ).font(.footnote)
        }
        if j.plan.reapply == true {
          Section("Reaplicación") {
            Picker("Intervalo", selection: $hours) {
              Text("Sin avisos").tag(0)
              Text("3 horas").tag(3)
              Text("4 horas").tag(4)
            }
            if hours > 0 { TextField("Fin del día · HH:mm", text: $end) }
            Button("Guardar intervalo") {
              var next = j
              next.repeatHours = hours == 0 ? nil : hours
              next.repeatEnd = end
              store.commit(next)
            }.disabled(hours > 0 && minutes(end) == nil)
          }.onAppear {
            hours = j.repeatHours ?? 0
            end = j.repeatEnd ?? ""
          }
        }
        ArrivalSettings(store: store)
        Section("Mis datos") {
          Button("Cambiar perfil") { switching = true }
          Button("Copias y sincronización") { transfer = true }
        }
        Section("Privacidad") {
          Text(
            "Los datos y las fotos se guardan cifrados en este teléfono. El archivo exportado contiene datos privados sin cifrar y excluye las imágenes, los seguimientos y el estudio de contenido."
          )
          Button("Exportar registros") { export = true }
          Button("Borrar datos de este perfil", role: .destructive) { wipe = true }
        }
      }.scrollContentBackground(.hidden).background(Atmosphere()).navigationTitle("Ajustes")
        .sheet(isPresented: $switching) { ProfilePanel(store: store) }
        .sheet(isPresented: $transfer) { TransferPanel(store: store) }
        .fileExporter(
          isPresented: $export, document: Export(j: j), contentType: .json,
          defaultFilename: "ritual.private.json"
        ) { result in if case .failure = result { store.error = "No se pudo exportar." } }
        .alert("¿Borrar registros y fotos de este perfil?", isPresented: $wipe) {
          Button("Borrar", role: .destructive) { if store.commit(nil) { store.tab = 0 } }
          Button("Cancelar", role: .cancel) {}
        } message: {
          Text("El otro perfil y las copias que guardaste en Archivos se conservan.")
        }
    }
  }
}
struct Export: FileDocument {
  static var readableContentTypes: [UTType] { [.json] }
  let j: Journal
  init(j: Journal) {
    self.j = j.exportCopy
  }
  init(configuration: ReadConfiguration) throws { throw Problem.invalid }
  func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
    FileWrapper(regularFileWithContents: try JSONEncoder().encode(j))
  }
}
