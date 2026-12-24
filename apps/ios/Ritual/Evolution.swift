import SwiftUI

let angles = ["Frente", "Izquierda", "Derecha"]
struct Evolution: View {
  let store: Store
  @Environment(\.dismiss) var dismiss
  @State private var adding = false
  @State private var angle = angles[0]
  @State private var deleting: SkinEntry?
  @State private var period = 0
  @State private var film = false
  @State private var first: UUID?
  @State private var last: UUID?
  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 18) {
          Button {
            adding = true
          } label: {
            Label("Nuevo registro", systemImage: "camera.fill")
          }.buttonStyle(Primary())
          Picker("Ángulo", selection: $angle) { ForEach(angles, id: \.self) { Text($0) } }
            .pickerStyle(.segmented)
            .onChange(of: angle) {
              first = nil
              last = nil
            }
          Picker("Periodo", selection: $period) {
            Text("Todo").tag(0)
            ForEach([7, 30, 60, 90], id: \.self) { Text("\($0) días").tag($0) }
          }.onChange(of: period) {
            first = nil
            last = nil
          }
          let cutoff = store.journal?.plan.date(store.now, 1 - period) ?? .distantPast
          let photos = (store.journal?.comparison(angle) ?? []).filter {
            period == 0 || $0.date >= cutoff
          }
          if let a = photos.first(where: { $0.id == first }) ?? photos.first,
            let b = photos.first(where: { $0.id == last }) ?? photos.last, photos.count > 1
          {
            if a.date < b.date {
              PhotoCompare(store: store, a: a, b: b).id(a.key + b.key)
            } else {
              Text("Elige una segunda foto posterior a la primera.")
            }
            HStack {
              dateMenu("Antes", a, photos, $first)
              Spacer()
              dateMenu("Después", b, photos, $last)
            }
            Button {
              film = true
            } label: {
              Label("Crear video del periodo", systemImage: "film").frame(minHeight: 44)
            }
            .sheet(isPresented: $film) { ProgressMovie(photos: photos, store: store) }
          } else {
            VStack(alignment: .leading, spacing: 12) {
              Image(systemName: "rectangle.split.2x1").font(.largeTitle).foregroundStyle(coral)
              Text(
                photos.isEmpty
                  ? (period == 0 ? "Tu primera foto" : "Sin fotos en este periodo")
                  : "Ya tienes un punto de partida"
              ).font(
                .title2.bold())
              Text(
                "Con dos fotos del mismo ángulo podrás deslizar para comparar. Busca la misma luz y distancia cada semana."
              ).foregroundStyle(.secondary)
            }.frame(maxWidth: .infinity, alignment: .leading).panel()
          }
          Text("Diario").font(.title2.bold())
          ForEach((store.journal?.skin ?? []).sorted { $0.date > $1.date }) { entry in
            HStack(alignment: .top, spacing: 14) {
              if entry.hasImage { PackageImage(key: entry.key, height: 104).frame(width: 84) }
              VStack(alignment: .leading, spacing: 5) {
                Text(entry.date, format: .dateTime.day().month().year().hour().minute()).font(
                  .caption)
                Text(entry.feeling).font(.headline)
                if entry.hasImage { Text(entry.angle).foregroundStyle(.secondary) }
                if !entry.note.isEmpty { Text(entry.note) }
              }
              Spacer()
              Button {
                deleting = entry
              } label: {
                Image(systemName: "trash").frame(width: 36, height: 44)
              }.accessibilityLabel("Eliminar registro")
            }.panel()
          }
        }.padding(20)
      }.background(Atmosphere()).navigationTitle("Mi evolución")
        .toolbar { Button("Cerrar") { dismiss() } }
        .sheet(isPresented: $adding) {
          SkinForm(store: store, angle: $angle).onDisappear {
            first = nil
            last = nil
          }
        }
        .alert(
          "¿Eliminar este registro y su foto?",
          isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
          presenting: deleting
        ) { entry in
          Button("Eliminar", role: .destructive) {
            if var j = store.journal {
              j.skin?.removeAll { $0.id == entry.id }
              if store.commit(j, remove: entry.key) {
                first = nil
                last = nil
              }
            }
          }
          Button("Cancelar", role: .cancel) {}
        }
    }
  }
  private func dateMenu(
    _ label: String, _ current: SkinEntry, _ items: [SkinEntry], _ selection: Binding<UUID?>
  ) -> some View {
    Menu {
      ForEach(items) { item in
        Button(item.date.formatted(date: .abbreviated, time: .standard)) {
          selection.wrappedValue = item.id
        }
      }
    } label: {
      VStack(alignment: .leading) {
        Text(label).font(.caption)
        Text(current.date, format: .dateTime.day().month().year()).bold()
      }
    }
  }
}
struct PhotoCompare: View {
  let store: Store
  let a: SkinEntry
  let b: SkinEntry
  @State private var fraction = 0.5
  @State private var before: UIImage?
  @State private var after: UIImage?
  var body: some View {
    VStack(spacing: 10) {
      if let before, let after {
        GeometryReader { geo in
          let width = geo.size.width
          ZStack(alignment: .leading) {
            Image(uiImage: after).resizable().scaledToFill().frame(
              width: width, height: geo.size.height
            ).clipped()
            Image(uiImage: before).resizable().scaledToFill().frame(
              width: width, height: geo.size.height
            ).clipped()
              .mask(alignment: .leading) { Rectangle().frame(width: width * fraction) }
            Rectangle().fill(.white).frame(width: 2).overlay {
              Image(systemName: "arrow.left.and.right").foregroundStyle(ink).padding(10).background(
                .white, in: Circle())
            }.offset(x: width * fraction - 1)
          }.clipShape(.rect(cornerRadius: 28)).contentShape(Rectangle())
            .gesture(
              DragGesture(minimumDistance: 1).onChanged {
                fraction = max(0, min(1, $0.location.x / width))
              })
        }.aspectRatio(0.85, contentMode: .fit)
        Slider(value: $fraction).tint(coral).accessibilityLabel("Comparar antes y después")
      } else {
        Text("No se pudo abrir la comparación.").font(.footnote)
      }
    }.task {
      if let d = try? store.db?.read(a.key) { before = UIImage(data: d) }
      if let d = try? store.db?.read(b.key) { after = UIImage(data: d) }
    }
  }
}
struct SkinForm: View {
  let store: Store
  @Binding var angle: String
  @Environment(\.dismiss) var dismiss
  @State private var entry = SkinEntry()
  @State private var loading = false
  @State private var bytes: Data?
  @State private var reference: UIImage?
  @State private var align = true
  @State private var failed = false
  func save() {
    guard var j = store.journal, let db = store.db else {
      failed = true
      return
    }
    var next = entry
    next.angle = angle
    next.hasImage = bytes != nil
    do {
      if let bytes { try db.put(next.key, bytes) }
      j.skin = (j.skin ?? []) + [next]
      if store.commit(j) { dismiss() } else { failed = true }
    } catch {
      db.db.rollback()
      failed = true
    }
  }
  var body: some View {
    NavigationStack {
      Form {
        Section {
          DatePicker("Fecha", selection: $entry.date, in: ...Date())
          Picker("Vista", selection: $angle) { ForEach(angles, id: \.self) { Text($0) } }
            .pickerStyle(.segmented)
          if let bytes, let image = UIImage(data: bytes) {
            Image(uiImage: image).resizable().scaledToFit().frame(maxWidth: .infinity).frame(
              height: 200)
            Button("Quitar foto", role: .destructive) { self.bytes = nil }
          }
          if reference != nil { Toggle("Guía con la foto anterior", isOn: $align) }
          PhotoInput(bytes: $bytes, reference: align ? reference : nil, busy: $loading)
        } footer: {
          Text(
            "La guía solo aparece en la cámara. Ritual cifra la foto en este iPhone y no la incluye en el archivo de exportación."
          )
        }
        Section("¿Cómo sientes tu piel?") {
          SkinFields(entry: $entry)
        }
      }.navigationTitle("Nuevo registro").navigationBarTitleDisplayMode(.inline)
        .task(id: angle) {
          reference = nil
          if let key = store.journal?.comparison(angle).last?.key,
            let data = try? store.db?.read(key)
          {
            reference = UIImage(data: data)
          }
        }
        .toolbar {
          ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
          ToolbarItem(placement: .confirmationAction) {
            Button("Guardar") { save() }.disabled(loading).disabled(
              bytes == nil && entry.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                && entry.feeling == "Sin especificar")
          }
        }.alert("No se pudo guardar el registro", isPresented: $failed) { Button("Aceptar") {} }
    }
  }
}

struct SkinFields: View {
  @Binding var entry: SkinEntry
  var body: some View {
    Picker("Sensación", selection: $entry.feeling) {
      ForEach(
        ["Sin especificar", "Cómoda", "Seca", "Grasa", "Sensible", "Con irritación", "Otra"],
        id: \.self
      ) { Text($0) }
    }
    TextField("Observaciones", text: $entry.note, axis: .vertical).lineLimit(3...8)

  }
}
