import AVFoundation
import PhotosUI
import SwiftUI

struct PackageImage: View {
  @Environment(Store.self) private var store
  let key: String
  let height: CGFloat
  @State private var image: UIImage?
  @State private var enlarged = false
  @State private var scale: CGFloat = 1
  var body: some View {
    Group {
      if let image {
        Button {
          enlarged = true
        } label: {
          Image(uiImage: image).resizable().scaledToFit()
            .frame(maxWidth: .infinity).frame(height: height)
            .background(.thinMaterial, in: .rect(cornerRadius: 20))
            .overlay(alignment: .bottomTrailing) {
              if height > 100 {
                Image(systemName: "arrow.up.left.and.arrow.down.right").padding(10)
                  .background(.regularMaterial, in: Circle()).padding(10)
              }
            }
        }.buttonStyle(.plain).accessibilityLabel("Ampliar foto del envase")
          .fullScreenCover(isPresented: $enlarged) {
            zoomPhoto(image: (try? store.db?.read(key)).flatMap { UIImage(data: $0) } ?? image)
          }
      } else {
        Image(systemName: "photo").frame(height: height).accessibilityLabel("Foto no disponible")
      }
    }.id(key).task(id: key) {
      image = nil
      if let bytes = try? store.db?.read(key) {
        image = UIImage(data: bytes)?.preparingThumbnail(
          of: CGSize(width: height * 3, height: height * 3))
      }
    }
  }
  @ViewBuilder private func zoomPhoto(image: UIImage) -> some View {
    NavigationStack {
      ZStack {
        Color.black.ignoresSafeArea()
        Image(uiImage: image).resizable().scaledToFit()
          .scaleEffect(scale)
          .gesture(
            MagnifyGesture().onChanged { scale = min(4, max(1, $0.magnification)) }.onEnded { _ in
              scale = 1
            })
      }.toolbar { Button("Cerrar") { enlarged = false } }
    }.preferredColorScheme(.dark)
  }
}

struct ProductShelf: View {
  let store: Store
  var body: some View {
    List {
      Text(
        "Toca un paso para guardar una foto del envase y los datos de la etiqueta. Los verás al llegar a ese paso."
      ).foregroundStyle(.secondary)
      ForEach(store.journal?.plan.plans ?? []) { routine in
        Section("\(routine.name) · \(routine.time)") {
          ForEach(routine.steps.indices, id: \.self) { i in
            ProductButton(step: routine.steps[i], compact: false)
          }
        }
      }
    }.navigationTitle("Mis productos").scrollContentBackground(.hidden).background(Atmosphere())
  }
}

struct ProductButton: View {
  let step: Product
  let compact: Bool
  @State private var editing = false
  var body: some View {
    HStack(spacing: 12) {
      if !compact, let key = step.card?.key {
        PackageImage(key: key, height: 60).frame(width: 60).id(key)
      }
      Button {
        editing = true
      } label: {
        if compact {
          Label(
            step.card == nil ? "Añadir producto" : "Editar producto",
            systemImage: step.card == nil ? "camera" : "pencil"
          )
          .font(.subheadline.bold()).frame(minHeight: 44)
        } else {
          HStack(spacing: 12) {
            if step.card?.key == nil {
              Image(systemName: "camera").font(.title3).foregroundStyle(coral)
                .frame(width: 60, height: 60).background(
                  apricot.opacity(0.24), in: .rect(cornerRadius: 16))
            }
            VStack(alignment: .leading, spacing: 5) {
              Text(step.name).font(.headline)
              Text(
                step.card?.label.nonempty
                  ?? (step.card?.key == nil ? "Añadir foto y datos" : "Editar ficha")
              )
              .font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
          }.contentShape(Rectangle())
        }
      }.buttonStyle(.plain).accessibilityIdentifier("product-" + step.name)
    }.sheet(isPresented: $editing) { ProductEditor(step: step) }
  }
}
extension String {
  fileprivate var nonempty: String? { isEmpty ? nil : self }
}

struct ProductEditor: View {
  @Environment(Store.self) private var store
  @Environment(\.dismiss) private var dismiss
  let step: Product
  @State private var card: ProductCard
  @State private var bytes: Data?
  @State private var loading = false
  @State private var error: String?
  @State private var deleting = false
  @State private var choosing = false
  private var choices: [Journal.SavedProduct] {
    store.journal?.savedProducts(excluding: step.localID) ?? []
  }

  init(step: Product) {
    self.step = step
    _card = State(initialValue: step.card ?? ProductCard())
  }

  func save() {
    guard let id = step.localID else { return }
    var next = card
    next.label = next.label.trimmingCharacters(in: .whitespacesAndNewlines)
    next.detail = next.detail.trimmingCharacters(in: .whitespacesAndNewlines)
    if bytes != nil { next.photoID = UUID() }
    if next.photoID == nil && next.label.isEmpty && next.detail.isEmpty { next.stockID = nil }
    do {
      try store.saveCard(next == ProductCard() ? nil : next, for: id, image: bytes)
      dismiss()
    } catch {
      self.error = "No se pudo guardar. Revisa el espacio disponible e inténtalo de nuevo."
    }
  }

  var body: some View {
    NavigationStack {
      Form {
        Section {
          Text(step.name).font(.title2.bold())
          Text(step.how).foregroundStyle(.secondary)
          TextField("Nombre y marca", text: $card.label)
          if card.stockID != nil {
            Text(
              "El nombre y la foto se actualizan en todo el neceser. Las notas son de este paso."
            ).font(.footnote)
            Button("Desvincular de este paso", role: .destructive) {
              card = ProductCard()
              bytes = nil
            }.disabled(loading)
          }
        }
        Section {
          if !choices.isEmpty {
            Button {
              choosing = true
            } label: {
              Label("Usar producto guardado", systemImage: "square.stack")
            }.disabled(loading)
          }
          if let bytes, let image = UIImage(data: bytes) {
            Image(uiImage: image).resizable().scaledToFit().frame(maxWidth: .infinity).frame(
              height: 210)
          } else if let key = card.key {
            PackageImage(key: key, height: 210).id(key)
          }
          PhotoInput(bytes: $bytes, busy: $loading)
          if bytes != nil || card.key != nil {
            Button("Quitar foto", role: .destructive) { deleting = true }.disabled(loading)
          }
        } header: {
          Text("Envase")
        } footer: {
          Text(
            "Procura que se lea la etiqueta. Esta foto privada es una referencia y no cuenta como evidencia de la sesión."
          )
        }
        Section("Datos opcionales") {
          TextField("Presentación, concentración o notas", text: $card.detail, axis: .vertical)
            .lineLimit(2...5)
        }
      }.navigationTitle("Tu producto").navigationBarTitleDisplayMode(.inline)
        .scrollContentBackground(.hidden).background(Atmosphere())
        .toolbar {
          ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
          ToolbarItem(placement: .confirmationAction) {
            Button("Guardar") { save() }.disabled(
              loading || (card == (step.card ?? ProductCard()) && bytes == nil))
          }
        }
        .sheet(isPresented: $choosing) {
          NavigationStack {
            List {
              Section {
                ForEach(choices) { choice in
                  HStack(spacing: 14) {
                    if let key = choice.card.key {
                      PackageImage(key: key, height: 64).frame(width: 64).id(key)
                    }
                    Button {
                      bytes = nil
                      card.stockID = choice.card.stockID
                      card.photoID = choice.card.photoID
                      card.label = choice.card.label
                      choosing = false
                    } label: {
                      VStack(alignment: .leading, spacing: 5) {
                        Text(choice.card.label.nonempty ?? choice.name).font(.headline)
                        Text(choice.routine + " · " + choice.name).font(.subheadline)
                          .foregroundStyle(.secondary)
                      }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityIdentifier("reuse-" + choice.name)
                  }
                }
              } header: {
                Text(
                  "Se reutilizan la foto y el nombre. Las instrucciones y notas de este paso se conservan."
                )
                .textCase(nil)
              }
            }.navigationTitle("Productos guardados").navigationBarTitleDisplayMode(.inline)
              .scrollContentBackground(.hidden).background(Atmosphere())
              .toolbar { Button("Cancelar") { choosing = false } }
          }
        }
        .confirmationDialog(
          "¿Quitar la foto del envase?", isPresented: $deleting, titleVisibility: .visible
        ) {
          Button("Quitar foto", role: .destructive) {
            bytes = nil
            card.photoID = nil
          }
        }
        .alert("Producto", isPresented: Binding(get: { error != nil }, set: { _ in error = nil })) {
          Button("Aceptar") {}
        } message: {
          Text(error ?? "")
        }
    }
  }
}
