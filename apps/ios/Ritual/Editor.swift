import SwiftUI

struct Days: View {
  @Binding var days: [Int]
  var body: some View {
    HStack(spacing: 3) {
      ForEach(week, id: \.self) { d in
        Button {
          if days.contains(d) { days.removeAll { $0 == d } } else { days.append(d) }
        } label: {
          Text(["L", "M", "X", "J", "V", "S", "D"][d - 1]).font(.subheadline.weight(.medium)).frame(
            maxWidth: .infinity, minHeight: 40
          ).foregroundStyle(days.contains(d) ? .white : Color.primary).background(
            days.contains(d) ? ink : Color.secondary.opacity(0.12), in: Capsule())
        }.buttonStyle(.plain)
      }
    }
  }
}
struct RoutineForm: View {
  @Binding var routine: Routine
  var body: some View {
    Form {
      Section("Horario") {
        TextField("Nombre de la rutina", text: $routine.name)
        TextField("Hora · HH:mm", text: $routine.time)
        Days(days: $routine.days)
        Toggle("Foto obligatoria", isOn: $routine.photo)
        Toggle("Pausar", isOn: $routine.paused)
      }
      ForEach(routine.steps.indices, id: \.self) { i in
        Section("Paso \(i+1)") {
          TextField("Producto o acción", text: $routine.steps[i].name)
          if routine.steps[i].card != nil {
            Text(
              "Si cambias el nombre del paso, se desvinculará su ficha y el envase seguirá en Mi neceser."
            ).font(.footnote)
          }
          TextField("Instrucción", text: $routine.steps[i].how)
          Days(days: $routine.steps[i].days)
          if i + 1 < routine.steps.count {
            Stepper(
              "Pausa después · \(routine.steps[i].waitMinutes ?? 0) min",
              value: Binding(
                get: { routine.steps[i].waitMinutes ?? 0 },
                set: { routine.steps[i].waitMinutes = $0 }), in: 0...120)
          }
          HStack {
            if i > 0 { Button("Subir") { routine.steps.swapAt(i, i - 1) } }
            Spacer()
            if routine.steps.count > 1 {
              Button("Eliminar", role: .destructive) { routine.steps.remove(at: i) }
            }
          }.buttonStyle(.borderless)
        }
      }
      Button("Agregar paso") { routine.steps.append(Product()) }
    }.navigationTitle("Rutina").navigationBarTitleDisplayMode(.inline)
  }
}
struct Editor: View {
  @State var plan: Plan
  let store: Store
  let importing: Bool
  @Environment(\.dismiss) var dismiss
  @State var style: GuideStyle?
  @State var preview = false
  @State var invalid = false
  var body: some View {
    NavigationStack {
      Form {
        Section("Perfil local") {
          TextField("Nombre opcional", text: $plan.name)
          VStack(alignment: .leading, spacing: 10) {
            Text("Ilustración de tus pasos").font(.subheadline.weight(.medium))
            StyleChoices(selection: $style)
          }
          TextField("Zona horaria IANA", text: $plan.zone).textInputAutocapitalization(.never)
            .autocorrectionDisabled()
          Picker("Insistencia", selection: $plan.level) {
            ForEach(modes.indices, id: \.self) { Text(modes[$0]).tag($0) }
          }
          Text(
            [
              "Solo el aviso inicial", "Reintentos a los 15, 30 y 45 minutos",
              "Cada 5 minutos hasta 30 minutos. Foto obligatoria.",
              "Ajusta la frecuencia y las horas de silencio.",
            ][plan.level]
          ).font(.footnote)
          if plan.level == 3 {
            Stepper(
              "Intervalo · \(plan.interval ?? 10) min",
              value: Binding(get: { plan.interval ?? 10 }, set: { plan.interval = $0 }), in: 1...120
            )
            Stepper(
              "Reintentos · \(plan.max ?? 3)",
              value: Binding(get: { plan.max ?? 3 }, set: { plan.max = $0 }), in: 0...12)
            TextField(
              "Silencio desde",
              text: Binding(get: { plan.quiet ?? "23:00" }, set: { plan.quiet = $0 }))
            TextField(
              "Silencio hasta",
              text: Binding(get: { plan.wake ?? "06:00" }, set: { plan.wake = $0 }))
          }
        }
        Section("Rutinas") {
          ForEach($plan.plans) { $r in
            NavigationLink {
              RoutineForm(routine: $r)
            } label: {
              VStack(alignment: .leading) {
                Text(r.name.isEmpty ? "Configura tu rutina" : r.name)
                Text("\(r.time) · \(r.steps.count) pasos").font(.caption)
              }
            }
          }.onDelete { plan.plans.remove(atOffsets: $0) }
          Button("Agregar rutina") { plan.plans.append(Routine()) }
        }
        Text(
          "Los datos se guardan en este iPhone. Puedes activar avisos después. Los cambios conservan las sesiones iniciadas."
        )
      }.scrollContentBackground(.hidden).background(Atmosphere()).navigationTitle("Tu plan")
        .toolbar {
          ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
        }
        .safeAreaInset(edge: .bottom) {
          Button("Ver mi semana") {
            do {
              try plan.validate()
              preview = true
            } catch { invalid = true }
          }.buttonStyle(Primary()).padding()
        }
        .navigationDestination(isPresented: $preview) {
          List {
            if importing && store.journal != nil {
              Text(
                "Al guardar se reemplazarán el plan, los pendientes y las notas. Se conserva el historial."
              )
            }
            ForEach(0..<7, id: \.self) { offset in
              let d = plan.date(Date(), offset)
              let rows = plan.sessions(d)
              Section(plan.day(d)) {
                if rows.isEmpty { Text("Descanso") }
                ForEach(rows) { r in
                  VStack(alignment: .leading, spacing: 6) {
                    Text("\(plan.clock(r.start)) · \(r.name)").bold()
                    Text((r.steps.map(\.name) + (r.photo ? ["Foto"] : [])).joined(separator: " → "))
                      .font(.subheadline)
                  }
                }
              }
            }
          }.navigationTitle("Tu semana").safeAreaInset(edge: .bottom) {
            Button("Guardar plan") {
              do {
                try store.configure(plan, style: style)
                dismiss()
              } catch { invalid = true }
            }.buttonStyle(Primary()).padding()
          }
        }
        .alert("Revisa tu plan", isPresented: $invalid) {
          Button("Aceptar") {}
        } message: {
          Text(
            "Verifica la zona, las horas, el nombre y las instrucciones de cada paso. Cada día activo necesita al menos un paso y horarios distintos."
          )
        }
    }
  }
}
