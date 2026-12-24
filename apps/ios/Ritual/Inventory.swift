import AVFoundation
import PhotosUI
import SwiftUI

struct PhotoInput: View {
  @Binding var bytes: Data?
  var reference: UIImage? = nil
  @State private var item: PhotosPickerItem?
  @State private var camera = false
  @State private var problem = false
  @Binding var busy: Bool
  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      Button {
        Task {
          guard UIImagePickerController.isSourceTypeAvailable(.camera),
            await AVCaptureDevice.requestAccess(for: .video)
          else {
            problem = true
            return
          }
          camera = true
        }
      } label: {
        Label("Tomar foto", systemImage: "camera")
      }
      PhotosPicker(selection: $item, matching: .images) {
        Label("Elegir de Fotos", systemImage: "photo.on.rectangle")
      }
      if busy { ProgressView() }
    }.buttonStyle(.borderless).disabled(busy)
      .fullScreenCover(isPresented: $camera) {
        Camera(capture: $bytes, reference: reference).ignoresSafeArea()
      }
      .task(id: item) {
        guard let item else { return }
        busy = true
        defer {
          busy = false
          self.item = nil
        }
        do {
          guard let data = try await item.loadTransferable(type: Data.self),
            let source = CGImageSourceCreateWithData(data as CFData, nil),
            let thumb = CGImageSourceCreateThumbnailAtIndex(
              source, 0,
              [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 1440,
              ] as CFDictionary),
            let jpeg = UIImage(cgImage: thumb).jpegData(compressionQuality: 0.85)
          else { throw Problem.invalid }
          bytes = jpeg
        } catch { problem = true }
      }
      .alert("No se pudo obtener la foto", isPresented: $problem) {
        Button("Aceptar") {}
      } message: {
        Text("Revisa el permiso de cámara o elige otra foto.")
      }
  }
}
struct OptionalDay: View {
  let title: String
  @Binding var date: Date?
  var body: some View {
    Toggle(title, isOn: Binding(get: { date != nil }, set: { date = $0 ? Date() : nil }))
    if let day = date {
      DatePicker(
        title, selection: Binding(get: { date ?? day }, set: { date = $0 }),
        displayedComponents: .date
      ).labelsHidden()
    }
  }
}
struct InventoryView: View {
  let store: Store
  @State private var editing: Stock?
  var body: some View {
    List {
      if let journal = store.journal {
        Section {
          VStack(alignment: .leading, spacing: 6) {
            Text("COMPRAS DEL MES").eyebrow()
            Text(journal.spending(store.now), format: .currency(code: "MXN")).heading()
            Text("Según el precio y la fecha de compra de tus envases guardados.").font(.footnote)
              .foregroundStyle(.secondary)
          }.padding(.vertical, 8)
          Button {
            editing = Stock()
          } label: {
            Label("Agregar producto", systemImage: "plus.circle.fill")
          }
        }
        Section("Tus envases") {
          ForEach(journal.inventory ?? []) { item in
            HStack(spacing: 14) {
              if let key = item.card.key {
                PackageImage(key: key, height: 74).frame(width: 64).id(key)
              } else {
                Image(systemName: "shippingbox").font(.title).foregroundStyle(coral).frame(
                  width: 64)
              }
              Button {
                editing = item
              } label: {
                VStack(alignment: .leading, spacing: 5) {
                  Text(item.card.label.isEmpty ? "Sin nombre" : item.card.label).font(.headline)
                  if !item.presentation.isEmpty { Text(item.presentation) }
                  let routines = journal.uses(item.id)
                  Text(routines.isEmpty ? "Sin rutina" : routines.joined(separator: " · "))
                    .foregroundStyle(.secondary)
                  if let date = item.expires {
                    Text("Caducidad · " + journal.plan.day(date)).foregroundStyle(
                      date < store.now ? Color.red : .secondary)
                  }
                  if let date = item.refill {
                    Text("Reponer · " + journal.plan.day(date)).foregroundStyle(coral)
                  }
                }.font(.subheadline).frame(maxWidth: .infinity, alignment: .leading).contentShape(
                  Rectangle())
              }.buttonStyle(.plain)
              ShoppingButton(
                store: store, item: ShoppingNeed(Product(card: item.card, name: item.card.label)),
                compact: true)
            }
          }
        }
        Section { NavigationLink("Asignar a mis rutinas") { ProductShelf(store: store) } }
      }
    }.navigationTitle("Mi neceser").scrollContentBackground(.hidden).background(Atmosphere())
      .sheet(item: $editing) { item in StockForm(item: item, store: store) }
  }
}
struct StockForm: View {
  @State var item: Stock
  let store: Store
  @Environment(\.dismiss) var dismiss
  @State private var loading = false
  @State private var bytes: Data?
  @State private var failed = false
  @State private var deleting = false
  @State private var badDate = false
  func save() {
    guard var j = store.journal, let db = store.db else {
      failed = true
      return
    }
    var next = item
    if let date = next.refill,
      let alarm = j.plan.calendar.date(bySettingHour: 10, minute: 0, second: 0, of: date),
      alarm <= Date(), j.inventory?.first(where: { $0.id == next.id })?.refill != date
    {
      badDate = true
      return
    }
    do {
      if let bytes {
        next.card.photoID = UUID()
        try db.put(next.card.key!, bytes)
      }
      try j.upsert(next)
      guard store.commit(j) else {
        failed = true
        return
      }
      dismiss()
    } catch {
      db.db.rollback()
      failed = true
    }
  }
  var body: some View {
    NavigationStack {
      Form {
        Section {
          if let bytes, let image = UIImage(data: bytes) {
            Image(uiImage: image).resizable().scaledToFit().frame(height: 165)
          } else if let key = item.card.key {
            PackageImage(key: key, height: 165).id(key)
          }
          TextField("Nombre y marca", text: $item.card.label)
          TextField("Presentación · Ej. 50 ml", text: $item.presentation)
          PhotoInput(bytes: $bytes, busy: $loading)
          if bytes != nil || item.card.key != nil {
            Button("Quitar foto", role: .destructive) {
              bytes = nil
              item.card.photoID = nil
            }
          }
        }
        Section("Fechas") {
          OptionalDay(title: "Apertura", date: $item.opened)
          OptionalDay(title: "Caducidad", date: $item.expires)
          OptionalDay(title: "Recordar reposición", date: $item.refill)
          if item.refill != nil {
            Text(
              store.journal?.alerts == true
                ? "Aviso a las 10:00 del día elegido, sujeto al horario de silencio."
                : "Activa Avisos locales en Ajustes para recibir el recordatorio."
            ).font(.footnote)
          }
        }
        Section("Compra") {
          TextField("Tienda", text: $item.shop)
          TextField("Precio en MXN", value: $item.price, format: .number).keyboardType(.decimalPad)
          OptionalDay(title: "Fecha de compra", date: $item.purchased)
            .onChange(of: item.price) { _, price in
              if price != nil && item.purchased == nil { item.purchased = Date() }
            }
        }
        if let j = store.journal, j.inventory?.contains(where: { $0.id == item.id }) == true {
          let uses = j.uses(item.id)
          if uses.isEmpty {
            Button("Eliminar del neceser", role: .destructive) { deleting = true }
          } else {
            Section("Se actualiza en") {
              Text(uses.joined(separator: " · "))
              Text("Para eliminarlo, desvincúlalo primero de esos pasos.").font(.footnote)
            }
          }
        }
      }.navigationTitle("Producto").navigationBarTitleDisplayMode(.inline)
        .toolbar {
          ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
          ToolbarItem(placement: .confirmationAction) {
            Button("Guardar") { save() }.disabled(loading).disabled(
              item.card.label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || (item.price ?? 0) < 0 || (item.price != nil && item.purchased == nil))
          }
        }.alert("No se pudo guardar", isPresented: $failed) { Button("Aceptar") {} }
        .alert("Elige una fecha futura para el aviso de las 10:00", isPresented: $badDate) {
          Button("Aceptar") {}
        }
        .confirmationDialog(
          "¿Eliminar producto y foto?", isPresented: $deleting, titleVisibility: .visible
        ) {
          Button("Eliminar", role: .destructive) {
            if var j = store.journal, j.uses(item.id).isEmpty {
              j.inventory?.removeAll { $0.id == item.id }
              if store.commit(j) { dismiss() }
            }
          }
        }
    }
  }
}
