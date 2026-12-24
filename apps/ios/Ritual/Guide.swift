import AVFoundation
import SwiftUI

struct Camera: UIViewControllerRepresentable {
  @Binding var capture: Data?
  var reference: UIImage? = nil
  var selfie = false
  @Environment(\.dismiss) var dismiss
  class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
    let parent: Camera
    init(_ parent: Camera) { self.parent = parent }
    func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.dismiss() }
    func imagePickerController(
      _ picker: UIImagePickerController,
      didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
    ) {
      defer { parent.dismiss() }
      guard let image = info[.originalImage] as? UIImage else { return }
      let factor = min(1, 1440 / max(image.size.width, image.size.height))
      let size = CGSize(width: image.size.width * factor, height: image.size.height * factor)
      let format = UIGraphicsImageRendererFormat()
      format.scale = 1
      format.opaque = true
      parent.capture = UIGraphicsImageRenderer(size: size, format: format).jpegData(
        withCompressionQuality: 0.85
      ) { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
    }
  }
  func makeCoordinator() -> Coordinator { Coordinator(self) }
  func makeUIViewController(context: Context) -> UIImagePickerController {
    let c = UIImagePickerController()
    c.sourceType = .camera
    if selfie && UIImagePickerController.isCameraDeviceAvailable(.front) { c.cameraDevice = .front }
    if let reference {
      let overlay = UIImageView(frame: c.view.bounds)
      overlay.image = reference
      overlay.contentMode = .scaleAspectFit
      overlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
      overlay.alpha = 0.22
      overlay.isUserInteractionEnabled = false
      c.cameraOverlayView = overlay
    }
    c.delegate = context.coordinator
    return c
  }
  func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}
}
struct Guide: View {
  let s: Session
  @Bindable var store: Store
  @State var capturing = false
  @State var capture: Data?
  @State var confirm = false
  @State var remove = false
  @State var note = ""
  @State var editingNote = false
  @State var image: UIImage?
  @State private var early = false
  @State private var selfie = false
  @State private var sharePhoto = false
  @State private var skin = SkinEntry()
  func camera() {
    #if targetEnvironment(simulator)
      if ProcessInfo.processInfo.arguments.contains("-samplePhoto") {
        capture = UIImage(named: "Dawn")?.jpegData(compressionQuality: 0.85)
        return
      }
    #endif
    Task {
      guard UIImagePickerController.isSourceTypeAvailable(.camera),
        await AVCaptureDevice.requestAccess(for: .video)
      else {
        store.error =
          "La cámara no está disponible. Revisa el permiso en Configuración. Tu avance está guardado."
        return
      }
      capturing = true
    }
  }
  @Environment(\.accessibilityReduceMotion) private var reduced
  private func controls(active: Bool, paused: Bool, isNext: Bool) -> some View {
    VStack {
      if active {
        if paused {
          Button("Volver a Hoy") { store.route = nil }.buttonStyle(Primary())
        } else if !s.ready {
          Button("Listo, siguiente paso") { store.act(s, "step") }.buttonStyle(Primary())
        } else if let capture {
          Button("Repetir foto") { camera() }.frame(height: 44)
          Button("Guardar y terminar") {
            store.act(s, "finish", photo: capture, skin: sharePhoto ? skin : nil)
            if store.error == nil { self.capture = nil }
          }.buttonStyle(Primary())
        } else {
          if !s.photo {
            Button("Terminar sin foto") { store.act(s, "finish") }.frame(height: 44)
          }
          Button("Fotografiar envases") {
            selfie = false
            camera()
          }.frame(minHeight: 44)
          Button("Tomar selfie") {
            selfie = true
            camera()
          }.buttonStyle(Primary())
        }
      } else if isNext {
        Button("Iniciar ahora") { early = true }.buttonStyle(Primary())
      } else {
        Button("Volver a Hoy") {
          store.route = nil
          store.tab = 0
        }.buttonStyle(Primary())
      }
    }.padding(.horizontal, 22).padding(.vertical, 8).background(.thinMaterial)
  }
  @ViewBuilder private var finishPanel: some View {
    Text("Pasos terminados").heading()
    Text("Elige una selfie o una foto de tus envases. Se guarda cifrada en este iPhone.")
    if let capture, let pic = UIImage(data: capture) {
      VStack(alignment: .leading, spacing: 12) {
        Toggle("Guardar también en Mi evolución", isOn: $sharePhoto).tint(coral)
        if sharePhoto {
          Text("¿Cómo sientes tu piel?").font(.headline)
          Picker("Vista", selection: $skin.angle) {
            ForEach(angles, id: \.self) { Text($0) }
          }.pickerStyle(.segmented)
          SkinFields(entry: $skin)
          Text("Cada registro conserva su foto aunque borres la otra.").font(.footnote)
            .foregroundStyle(.secondary)
        }
      }.panel()
      Image(uiImage: pic).resizable().scaledToFit().frame(maxHeight: 240).clipShape(
        .rect(cornerRadius: 26))
    }

  }
  @ViewBuilder private var stepPanel: some View {
    let step = s.steps[s.count]
    if let key = step.card?.key {
      PackageImage(key: key, height: 235).id(key)
    } else if s.guided == true {
      Image(systemName: "leaf").font(.largeTitle).foregroundStyle(coral)
    } else if let style = store.journal?.guideStyle {
      GuideArt(style: style).frame(height: 235).clipShape(.rect(cornerRadius: 32))
        .accessibilityHidden(false).accessibilityElement(children: .ignore)
        .accessibilityLabel("Ilustración: " + style.title).accessibilityIdentifier(
          "guide-" + style.rawValue)
    } else {
      VStack(alignment: .leading, spacing: 14) {
        Text("¿Qué imagen prefieres?").font(.headline)
        StyleChoices(selection: store.styleBinding)
        Text("Es opcional. Puedes cambiarla en Ajustes.").font(.footnote).foregroundStyle(
          .secondary)
      }.panel()
    }
    if s.guided == true {
      Text(s.count > 0 ? "Retoma desde aquí" : "Solo este paso").eyebrow().foregroundStyle(coral)
    } else {
      Text("PASO \(s.count+1) DE \(s.steps.count)").eyebrow().foregroundStyle(.secondary)
    }
    Text(s.steps[s.count].name).heading()
    if let card = step.card {
      if !card.label.isEmpty { Text(card.label).font(.headline) }
      if !card.detail.isEmpty { Text(card.detail).foregroundStyle(.secondary) }
    }
    Text(step.how).font(.title3).lineSpacing(4)
    if s.guided != true && s.count + 1 < s.steps.count {
      if let minutes = step.waitMinutes, minutes > 0 {
        Label("Después de este paso · \(minutes) min de pausa", systemImage: "timer").font(
          .subheadline)
      } else {
        Menu {
          ForEach([1, 2, 3, 5, 10, 15, 20, 30], id: \.self) { minutes in
            Button("\(minutes) min") {
              if var j = store.journal, let i = j.rows.firstIndex(where: { $0.id == s.id }) {
                j.rows[i].steps[s.count].waitMinutes = minutes
                store.commit(j)
              }
            }
          }
        } label: {
          Label("Añadir pausa solo hoy", systemImage: "timer").font(.subheadline)
        }
      }
    }
    if s.guided != true, let id = step.localID,
      store.journal?.plan.plans.contains(where: { $0.steps.contains { $0.localID == id } })
        == true
    {
      ProductButton(step: step, compact: true)
    }
    ShoppingButton(store: store, item: ShoppingNeed(step))

  }
  @ViewBuilder private func summary(isNext: Bool) -> some View {
    Text(s.label(store.now)).heading()
    if isNext {
      Text("Hoy a las " + (store.journal?.plan.clock(s.start) ?? "")).font(.title2.bold())
      Countdown(date: s.start)
    } else {
      Text(s.start, style: .date)
    }
    if s.deleted {
      Text("Evidencia eliminada")
    } else if let image {
      Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 300).clipShape(
        .rect(cornerRadius: 24))
      Button("Eliminar foto", role: .destructive) { remove = true }
    }
    if let end = s.closed {
      if !s.note.isEmpty { Text(s.note) }
      Button("Editar nota") {
        note = s.note
        editingNote = true
      }.disabled(end == .cancel)
    }

  }
  var body: some View {
    captureView
      .task(id: store.skipPrompt) {
        if store.skipPrompt == s.id {
          store.skipPrompt = nil
          confirm = true
        }
      }
      .alert(
        "Al llegar a casa",
        isPresented: Binding(
          get: { store.arrivalPrompt == s.id }, set: { if !$0 { store.arrivalPrompt = nil } })
      ) {
        if store.homePoint != nil {
          Button("Avisarme al llegar") { Task { await store.remindOnArrival(s.id) } }
        } else {
          Button("Ir a Ajustes") {
            store.route = nil
            store.tab = 3
          }
        }
        Button("Cancelar", role: .cancel) {}
      } message: {
        Text(
          store.homePoint == nil
            ? "Guarda tu ubicación cuando estés en casa. Conservamos los avisos anteriores."
            : "Reemplaza los reintentos por un aviso al regresar. Puede llegar fuera de horario si Ritual sigue cerrada. Al abrir, revisaremos qué sigue vigente."
        )
      }
      .alert("¿Omitir esta sesión?", isPresented: $confirm) {
        TextField("Motivo opcional", text: $note)
        Button("Omitir", role: .destructive) { store.act(s, "skip", note: note) }
        Button("Volver", role: .cancel) {}
      }
      .alert("Nota", isPresented: $editingNote) {
        TextField("Escribe una nota", text: $note)
        Button("Guardar") {
          if var j = store.journal, let i = j.rows.firstIndex(where: { $0.id == s.id }) {
            j.rows[i].note = note
            store.commit(j)
          }
        }
        Button("Cancelar", role: .cancel) {}
      }
      .alert("¿Eliminar la evidencia?", isPresented: $remove) {
        Button("Eliminar", role: .destructive) {
          if var j = store.journal, let i = j.rows.firstIndex(where: { $0.id == s.id }) {
            j.rows[i].deleted = true
            store.commit(j, remove: s.hash)
          }
        }
        Button("Conservar", role: .cancel) {}
      }
      .alert(
        "Ritual",
        isPresented: Binding(get: { store.error != nil }, set: { if !$0 { store.error = nil } })
      ) {
        Button("Aceptar") { store.error = nil }
      } message: {
        Text(store.error ?? "")
      }
  }

  private var captureView: some View {
    content
      .tint(.primary).sensoryFeedback(.success, trigger: s.count)
      .task(id: s.hash) {
        if let hash = s.hash, !s.deleted, let data = try? store.db?.read(hash) {
          image = UIImage(data: data)
        }
      }
      .fullScreenCover(isPresented: $capturing) {
        Camera(capture: $capture, selfie: selfie).ignoresSafeArea()
      }
      .alert("¿Adelantar " + s.name + "?", isPresented: $early) {
        Button("Iniciar ahora") { store.beginEarly(s) }
        Button("Cancelar", role: .cancel) {}
      } message: {
        Text(
          "Se cancelarán los avisos programados para esta sesión de hoy. Tus demás registros y horarios se conservan."
        )
      }
  }
  private var content: some View {
    let active = s.active(store.now)
    let isNext = store.journal?.nextToday(store.now)?.id == s.id
    let pause = store.journal?.pause.flatMap { $0.session == s.id && $0.end > store.now ? $0 : nil }
    return ZStack {
      Atmosphere()
      ScrollView {
        VStack(alignment: .leading, spacing: 20) {
          HStack {
            Button {
              store.route = nil
            } label: {
              Image(systemName: "chevron.left").frame(width: 42, height: 42)
            }.buttonStyle(.glass).accessibilityLabel("Volver")
            Spacer()
            Text(s.name).font(.headline)
            Spacer()
            if s.closed == nil {
              Button {
                if var j = store.journal, let i = j.rows.firstIndex(where: { $0.id == s.id }) {
                  j.rows[i].guided = s.guided != true
                  store.commit(j)
                }
              } label: {
                Image(systemName: s.guided == true ? "list.bullet" : "leaf").frame(
                  width: 44, height: 44)
              }.accessibilityLabel(s.guided == true ? "Ver todos los pasos" : "Un paso a la vez")
            }
          }
          if s.guided == true && active {
            Text(
              s.count == 0
                ? "Vamos a tu ritmo. Tu avance se guarda en cada paso."
                : "Ya registraste \(s.count) pasos. Seguimos donde te quedaste."
            ).foregroundStyle(.secondary)
          } else {
            HStack {
              ForEach(s.steps.indices, id: \.self) { i in
                Capsule().fill(Color.secondary.opacity(0.15)).frame(height: 5)
                  .overlay {
                    Capsule().fill(coral).scaleEffect(x: i < s.count ? 1 : 0, anchor: .leading)
                  }
                  .animation(reduced ? nil : RitualMotion(reduced: false).change, value: s.count)
              }
            }
          }
          if active, let pause {
            PausePanel(pause: pause, store: store)
          } else if active && !s.ready {
            VStack(alignment: .leading, spacing: 16) { stepPanel }.chapter(s.count)
          } else if active {
            finishPanel
          } else {
            summary(isNext: isNext)
          }
          if !active || (s.count > 0 && s.guided != true) {
            VStack(alignment: .leading, spacing: 12) {
              ForEach(s.steps.indices, id: \.self) { i in
                if !active || i < s.count {
                  Label(
                    s.steps[i].name, systemImage: i < s.count ? "checkmark.circle.fill" : "circle"
                  ).frame(maxWidth: .infinity, alignment: .leading)
                  if !active { Text(s.steps[i].how).font(.subheadline).foregroundStyle(.secondary) }
                }
              }
            }.panel()
          }
          if active && store.journal?.alerts == true && store.homePoint != nil {
            if store.journal?.arrivalSession == s.id {
              Button("Cancelar llegada y volver al horario") {
                if var j = store.journal {
                  j.arrivalSession = nil
                  store.commit(j)
                }
              }
            } else {
              Button("Al llegar a casa") { store.arrivalPrompt = s.id }
            }
          }
          if active {
            HStack {
              if s.count > 0 {
                Button("Deshacer") {
                  capture = nil
                  store.act(s, "undo")
                }
              }
              Spacer()
              if store.journal?.alerts == true && store.now.addingTimeInterval(600) < s.end {
                Button("Posponer") { store.act(s, "later") }
              }
              Spacer()
              Button("Omitir") {
                note = ""
                confirm = true
              }
            }.font(.subheadline).frame(minHeight: 44)
          }
        }.padding(22)
      }
      .sensoryFeedback(.selection, trigger: s.count)
      .sensoryFeedback(.success, trigger: s.closed == .complete) { !$0 && $1 }
      .safeAreaInset(edge: .bottom) {
        controls(active: active, paused: pause != nil, isNext: isNext)
      }
    }

  }
}
