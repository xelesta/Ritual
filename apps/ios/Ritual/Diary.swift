import SwiftUI

struct DiaryView: View {
  let j: Journal
  let store: Store
  @State private var writing = false
  @State private var practice: Practice?
  private var date: Date { store.diaryDate ?? store.now }
  private var isToday: Bool { j.plan.calendar.isDate(date, inSameDayAs: store.now) }
  private var calendar: some View {
    HStack {
      Button {
        store.diaryDate = j.plan.date(date, -1)
      } label: {
        Image(systemName: "chevron.left").frame(width: 44, height: 44)
      }.accessibilityLabel("Día anterior")
      Spacer()
      DatePicker(
        "Fecha", selection: Binding(get: { date }, set: { store.diaryDate = $0 }),
        in: ...store.now, displayedComponents: .date
      ).labelsHidden().environment(\.timeZone, j.plan.calendar.timeZone)
      Spacer()
      Button {
        store.diaryDate = j.plan.date(date, 1)
      } label: {
        Image(systemName: "chevron.right").frame(width: 44, height: 44)
      }.disabled(isToday).accessibilityLabel("Día siguiente")
    }.buttonStyle(.glass)
  }

  var body: some View {
    let entries = j.entries(on: date, now: store.now)
    let entry = j.coach.days[j.plan.day(date)]
    ZStack {
      Atmosphere()
      ScrollView {
        VStack(alignment: .leading, spacing: 16) {
          HStack {
            Text("Mi diario").heading()
            Spacer()
            if !isToday { Button("Volver a hoy") { store.diaryDate = nil }.buttonStyle(.glass) }
          }
          calendar
          if isToday {
            Button {
              writing = true
            } label: {
              Label(
                entry == nil ? "Escribir sobre hoy" : "Editar mi día",
                systemImage: "square.and.pencil")
            }.buttonStyle(Primary())
          }
          if let entry {
            VStack(alignment: .leading, spacing: 9) {
              if entry.energy > 0 { Label("Energía \(entry.energy) de 5", systemImage: "bolt") }
              if let note = entry.note, !note.isEmpty {
                Text(note).font(.body).lineSpacing(4)
                KeepIdea(store: store, source: "Diario · " + j.plan.day(date), text: note)
              }
              if !entry.win.isEmpty { Label(entry.win, systemImage: "checkmark.circle") }
              if !entry.difficulty.isEmpty { Label(entry.difficulty, systemImage: "cloud") }
            }.frame(maxWidth: .infinity, alignment: .leading).panel()
          }
          if entries.isEmpty && entry == nil {
            Text(
              isToday
                ? "¿Qué te gustaría recordar de hoy? También verás aquí lo que registres en tus rutinas."
                : "Ese día no hay registros."
            ).foregroundStyle(.secondary).padding(.top, 10)
          }
          ForEach(entries) { item in
            VStack(alignment: .leading, spacing: 10) {
              HStack(alignment: .firstTextBaseline) {
                Image(systemName: item.icon).foregroundStyle(coral)
                Text(item.title).font(.headline)
                Spacer()
                Text(j.plan.clock(item.at)).font(.caption).monospacedDigit().foregroundStyle(
                  .secondary)
              }
              Text(item.detail).font(.subheadline).foregroundStyle(.primary.opacity(0.74))
              if let p = item.practice {
                if let log = item.log {
                  Divider()
                  LogNotes(log: log, kind: p.kind)
                  if p.kind == .reading {
                    KeepIdea(store: store, source: "Lectura · " + log.id, text: log.notes.summary)
                  }
                } else {
                  Button(
                    item.hiddenForRecall ? "Recordar antes de ver mis notas" : "Volver a mi lectura"
                  ) { practice = p }
                  .buttonStyle(.glass)
                }
              }
            }.frame(maxWidth: .infinity, alignment: .leading).panel()
          }
        }.padding(20).chapter(j.plan.day(date))
      }
    }.sensoryFeedback(.selection, trigger: j.plan.day(date)).sheet(isPresented: $writing) {
      DayForm(store: store, j: j)
    }
    .sheet(item: $practice) { PracticePage(store: store, item: $0) }
  }
}

struct LogNotes: View {
  let log: PracticeLog
  let kind: PracticeKind
  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      if kind == .reading {
        Text(log.notes.summary)
        Text(log.notes.question).bold()
        Text(log.notes.answer)
        if let marker = log.notes.bookmark, !marker.isEmpty {
          Label(marker, systemImage: "bookmark")
        }
        if let memory = log.review, let verdict = memory.verdict {
          Divider()
          Text("Repaso").font(.headline)
          Text(memory.attempt)
          Text(verdict + (memory.usedHint ? " · Con pista" : "")).font(.footnote)
            .foregroundStyle(.secondary)
        }
      } else {
        ForEach(log.notes.good, id: \.self) { Text("• " + $0) }
      }
    }.frame(maxWidth: .infinity, alignment: .leading)
  }
}
