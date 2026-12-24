import SwiftUI

struct Studio: View {
  let store: Store
  @Environment(\.dismiss) var dismiss
  @State private var editor: ScriptDraft?
  @State private var social = false
  @State private var reset = false
  var body: some View {
    NavigationStack {
      ScrollView {
        if let j = store.journal {
          let data = j.companionData
          let count = data.publications(store.now, j.plan)
          VStack(alignment: .leading, spacing: 18) {
            Text("Tu próxima historia").heading()
            Button {
              social = true
            } label: {
              HStack {
                Image(systemName: "chart.line.uptrend.xyaxis").foregroundStyle(coral)
                Text("Mis redes").font(.headline)
                Spacer()
                Text("Instagram y TikTok").font(.subheadline).foregroundStyle(.secondary)
                Image(systemName: "chevron.right")
              }.padding(.horizontal, 14).frame(minHeight: 48)
            }.buttonStyle(.glass).accessibilityLabel("Mis redes")
            VStack(alignment: .leading, spacing: 12) {
              Label("ÚLTIMOS 7 DÍAS", systemImage: "film.stack").eyebrow().foregroundStyle(coral)
              Stepper(
                "\(count) de \(data.weeklyTarget) publicaciones",
                value: Binding(
                  get: { data.weeklyTarget },
                  set: { n in store.changeCompanion { $0.weeklyTarget = n } }), in: 1...7
              )
              .font(.headline)
              ProgressView(
                value: Double(min(count, data.weeklyTarget)), total: Double(data.weeklyTarget)
              ).tint(coral)
              if count >= data.weeklyTarget {
                Text("Meta alcanzada. ¿Qué le sirvió a tu audiencia?")
              } else if let unfinished = data.drafts.first(where: { $0.published == nil }) {
                Button("Retomar mi último borrador") { editor = unfinished }.buttonStyle(.glass)
              } else {
                Text("Piensa en un problema que resolviste. ¿Qué podría probar alguien más?")
              }
              Button("Nuevo guion") {
                editor = ScriptDraft(
                  source: j.plan.day(store.now), style: data.recommended(store.now))
              }.buttonStyle(Primary())
            }.panel()
            VStack(alignment: .leading, spacing: 10) {
              Text("Lo que voy aprendiendo").font(.headline)
              if data.signals.isEmpty && data.evidence(store.now).experiment == nil {
                Text(
                  "Prueba un formato y dime si te sirvió. Con cada valoración ajustaré la siguiente sugerencia."
                ).font(.subheadline)
              } else {
                Text("Sugerencia · " + data.recommended(store.now).rawValue).font(.title3.bold())
                  .foregroundStyle(coral)
                Text(data.recommended(store.now).guide).font(.subheadline)
              }
              if let edit = data.adjustment {
                Text("Ajuste aprendido · " + edit.rawValue).font(.subheadline.bold())
                Text("Tomo en cuenta tus últimas diez correcciones. Las más recientes pesan más.")
                  .font(.footnote)
              }
              if let source = data.social, data.evidence(store.now).experiment != nil {
                Text(
                  "Experimento según " + source.measure.rawValue + " en " + source.network.name
                    + ". Ver comparación en Mis redes."
                ).font(.footnote)
              }
              DisclosureGroup("Cómo elijo el formato") {
                VStack(alignment: .leading, spacing: 10) {
                  Text(
                    "Uso hasta 20 guiones con señales. Lo más reciente pesa más. Tu valoración suma o resta un punto, publicar suma medio y la utilidad para tu audiencia suma o resta dos. Un formato sin datos también puede ser una opción."
                  )
                  ForEach(ScriptStyle.allCases, id: \.self) { style in
                    let votes = data.signals.filter { $0.style == style }
                    Text(
                      "\(style.rawValue) · \(votes.count) guiones · \(votes.filter{$0.helped == true}.count) con impacto positivo"
                    )
                  }
                  Text(
                    "Si hay una diferencia entre formatos en Mis redes, te propongo probar el que obtuvo más compartidos o guardados por mil vistas. Reiniciar conserva los guiones y las publicaciones."
                  )
                  if !data.signals.isEmpty || data.adjustment != nil
                    || !data.evidence(store.now).isEmpty
                  {
                    Button("Reiniciar aprendizaje", role: .destructive) { reset = true }
                  }
                }.padding(.top, 8).font(.footnote)
              }
              Divider()
              Toggle(
                "Ideas según mi actividad",
                isOn: Binding(
                  get: { data.useActivity },
                  set: { v in store.changeCompanion { $0.useActivity = v } }))
              Text(
                "Solo se cuentan lecturas, hábitos y avances de metas de los últimos 7 días. Elige qué contar."
              ).font(.footnote).foregroundStyle(.secondary)
              if data.useActivity {
                let prompts = j.creativePrompts(store.now)
                if prompts.isEmpty {
                  Text("Cuando registres actividad aparecerán ideas aquí.").font(.footnote)
                }
                ForEach(prompts, id: \.self) { topic in
                  Button {
                    editor = ScriptDraft(source: topic, style: data.recommended(store.now))
                  } label: {
                    Label(topic, systemImage: "lightbulb").multilineTextAlignment(.leading).font(
                      .subheadline.bold()
                    ).frame(minHeight: 48)
                  }
                }
              }
            }.panel()
            if !data.drafts.isEmpty { Text("Mis guiones").font(.title2.bold()) }
            ForEach(data.drafts) { draft in
              Button {
                editor = draft
              } label: {
                VStack(alignment: .leading, spacing: 8) {
                  Label(
                    draft.style.rawValue + " · "
                      + (draft.published.map { "Publicado " + j.plan.day($0) } ?? "Borrador"),
                    systemImage: draft.published == nil ? "pencil" : "checkmark.circle"
                  ).font(.subheadline.bold()).foregroundStyle(coral)
                  Text(draft.seed).font(.headline).lineLimit(3)
                }.frame(maxWidth: .infinity, alignment: .leading).multilineTextAlignment(.leading)
                  .panel()
              }.buttonStyle(.plain).accessibilityIdentifier("saved-script")
            }
          }.padding(20)
        }
      }.background(Atmosphere()).navigationTitle("Crear contenido").navigationBarTitleDisplayMode(
        .inline
      )
      .toolbar { Button("Cerrar") { dismiss() } }
      .sheet(isPresented: $social) { SocialPage(store: store) }
      .sheet(item: $editor) { ScriptEditor(store: store, draft: $0) }
      .alert("¿Dejar de usar las valoraciones anteriores?", isPresented: $reset) {
        Button("Reiniciar", role: .destructive) {
          store.changeCompanion { $0.learningSince = Date() }
        }
        Button("Cancelar", role: .cancel) {}
      }
    }
  }
}

struct ScriptEditor: View {
  let store: Store
  @State var draft: ScriptDraft
  @State private var working = false
  @State private var warning = ""
  @State private var deleting = false
  @State private var replace = false
  @State private var generateTask: Task<Void, Never>?
  @Environment(\.dismiss) var dismiss
  private var valid: Bool { !draft.seed.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
  private var ready: Bool { !draft.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
  private var locked: Bool {
    draft.published != nil || draft.useful != nil || draft.improvement != nil
  }
  func generate(_ ai: Bool) {
    warning = ""
    let edit = store.journal?.companionData.adjustment
    if !ai {
      draft.body =
        edit?.apply(to: draft.seed, style: draft.style) ?? draft.style.outline(draft.seed)
      draft.generated = false
      return
    }
    working = true
    generateTask = Task {
      defer { working = false }
      do {
        let text = try await LocalCoach.script(
          seed: draft.seed, audience: draft.audience, style: draft.style, adjustment: edit)
        try Task.checkCancellation()
        draft.body = text
        draft.generated = true
      } catch {
        warning =
          "No pude generar un guion relacionado. Prueba con una idea más concreta o usa la plantilla editable."
      }
    }
  }
  @State private var useAI = true
  func request(_ ai: Bool) {
    if ready {
      useAI = ai
      replace = true
    } else {
      generate(ai)
    }
  }
  var body: some View {
    NavigationStack {
      Form {
        Section {
          Text(draft.source).font(.footnote).foregroundStyle(.secondary)
          TextField("Una idea útil y un ejemplo", text: $draft.seed, axis: .vertical).lineLimit(
            2...8)
          TextField("¿A quién le hablas?", text: $draft.audience)
          Picker("Formato", selection: $draft.style) {
            ForEach(ScriptStyle.allCases, id: \.self) { style in Text(style.rawValue).tag(style) }
          }.pickerStyle(.segmented).disabled(locked)
          Text(draft.style.guide).font(.subheadline)
          if let edit = store.journal?.companionData.adjustment, !locked {
            Text("Siguiente generación · " + edit.rawValue).font(.footnote.bold())
          }
        } header: {
          Text("Tu idea")
        } footer: {
          Text(
            "La IA local usa la idea, la audiencia, el formato y el ajuste aprendido. Revisa que no haya datos privados antes de usarlos."
          )
        }
        .disabled(working)
        if !locked {
          Section {
            if let issue = LocalCoach.issue {
              Text(issue).font(.footnote)
            } else {
              Button(working ? "Escribiendo…" : "Crear con IA local") { request(true) }
                .disabled(
                  PracticeNotes.words(draft.seed).count < 4 || draft.seed.count > 900
                    || draft.audience.count > 140)
              if PracticeNotes.words(draft.seed).count < 4 {
                Text("Escribe al menos cuatro palabras.").font(.footnote)
              }
              if draft.seed.count > 900 || draft.audience.count > 140 {
                Text("Acorta la idea a 900 caracteres y la audiencia a 140.").font(.footnote)
              }
            }
            Button("Usar plantilla") { request(false) }.disabled(!valid)
            if !warning.isEmpty { Text(warning).font(.footnote).foregroundStyle(.secondary) }
          }.disabled(working)
        }
        Section(draft.generated ? "Guion editable · Con IA local" : "Guion editable") {
          TextField("Escribe tu guion", text: $draft.body, axis: .vertical).lineLimit(3...16)
            .disabled(working)
          if ready {
            Text("Verifica el contenido antes de grabar. Ritual no publica por ti.").font(.footnote)

            Button("Copiar guion") {
              UIPasteboard.general.setItems(
                [["public.utf8-plain-text": draft.body]],
                options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(300)])
            }
          }
        }
        if ready {
          Section("Ayúdame a mejorar") {
            rating("¿Te sirvió el guion?", value: $draft.useful)
            Toggle(
              "Ya lo publiqué",
              isOn: Binding(
                get: { draft.published != nil },
                set: { v in
                  draft.published = v ? Date() : nil
                  if !v { draft.helped = nil }
                }))
            Picker("Próximo guion", selection: $draft.improvement) {
              Text("Sin ajuste").tag(ScriptEdit?.none)
              ForEach(ScriptEdit.allCases, id: \.self) { Text($0.rawValue).tag(Optional($0)) }
            }
            if draft.published != nil {
              DatePicker(
                "Publicación",
                selection: Binding(
                  get: { draft.published ?? Date() }, set: { draft.published = min($0, Date()) }),
                in: ...Date(), displayedComponents: .date)
              rating("¿Alguien lo aplicó o te dijo que le ayudó?", value: $draft.helped)
              Text("Si todavía no lo sabes, déjalo sin valorar.").font(.footnote)
            }
          }
        }
        if store.journal?.companionData.drafts.contains(where: { $0.id == draft.id }) == true {
          Button("Eliminar guion", role: .destructive) { deleting = true }
        }
      }.navigationTitle("Guion para video").navigationBarTitleDisplayMode(.inline)
        .toolbar {
          ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
          ToolbarItem(placement: .confirmationAction) {
            Button("Guardar") {
              if store.changeCompanion({ $0.save(draft, at: Date()) }) { dismiss() }
            }.disabled(working || !valid || (!ready && locked))
          }
        }
        .alert("¿Reemplazar el texto del guion?", isPresented: $replace) {
          Button("Reemplazar") { generate(useAI) }
          Button("Cancelar", role: .cancel) {}
        }
        .alert("¿Eliminar el guion y su aprendizaje?", isPresented: $deleting) {
          Button("Eliminar", role: .destructive) {
            if store.changeCompanion({ data in data.drafts.removeAll { $0.id == draft.id } }) {
              dismiss()
            }
          }
          Button("Cancelar", role: .cancel) {}
        }.onDisappear { generateTask?.cancel() }
    }
  }
  func rating(_ title: String, value: Binding<Bool?>) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(title)
      Picker(title, selection: value) {
        Text("Sin valorar").tag(Bool?.none)
        Text("Sí").tag(Bool?.some(true))
        Text("No").tag(Bool?.some(false))
      }.pickerStyle(.segmented)
    }
  }
}
