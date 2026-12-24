import ActivityKit
import SwiftUI
import WidgetKit

struct Entry: TimelineEntry {
  let date: Date
  let info: Glance?
}
struct Schedule: TimelineProvider {
  func placeholder(in context: Context) -> Entry { Entry(date: Date(), info: nil) }
  func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
    completion(entries()[0])
  }
  func entries() -> [Entry] {
    let now = Date()
    let items = Glance.read().filter { $0.until > now }
    let dates = Set([now] + items.flatMap { [$0.start, $0.until] }.filter { $0 > now })
    return dates.sorted().map { t in Entry(date: t, info: items.first { $0.until > t }) }
  }
  func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
    completion(Timeline(entries: entries(), policy: .after(Date().addingTimeInterval(3600))))
  }
}
struct Daily: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "RitualToday", provider: Schedule()) { entry in
      VStack(alignment: .leading, spacing: 6) {
        Label("Ritual", systemImage: "sun.max.fill").font(.headline)
        Spacer()
        if let info = entry.info {
          Text(info.start > entry.date ? "Siguiente rutina" : "En horario").font(.caption)
          Text(info.start, style: .time).font(.title.bold()).minimumScaleFactor(0.7)
          Text("\(info.completed)/\(info.count) pasos · 🔥 \(info.streak)").font(.caption.bold())
            .minimumScaleFactor(0.75)
        } else {
          Text("Abrir mi día").font(.headline)
        }
      }.frame(maxWidth: .infinity, alignment: .leading).foregroundStyle(
        Color(red: 0.2, green: 0.11, blue: 0.1)
      )
      .widgetURL(URL(string: "ritual-local://today")).privacySensitive().containerBackground(
        for: .widget
      ) {
        LinearGradient(
          colors: [Color(red: 1, green: 0.97, blue: 0.88), Color(red: 1, green: 0.74, blue: 0.61)],
          startPoint: .topLeading, endPoint: .bottomTrailing)
      }
    }.configurationDisplayName("Mi día").description("Horario, avance y racha de Ritual.")
      .supportedFamilies([.systemSmall, .systemMedium])
  }
}
struct CountdownWidget: Widget {
  private let accent = Color(red: 1, green: 0.65, blue: 0.41)

  private func clock(_ state: PauseAttributes.ContentState) -> some View {
    Text(timerInterval: state.start...state.end, countsDown: true)
      .monospacedDigit().lineLimit(1).minimumScaleFactor(0.68)
      .multilineTextAlignment(.trailing)
  }

  var body: some WidgetConfiguration {
    ActivityConfiguration(for: PauseAttributes.self) { c in
      VStack(spacing: 12) {
        HStack(spacing: 12) {
          Image(systemName: c.attributes.symbol).font(.title3)
            .foregroundStyle(accent).frame(width: 42, height: 42)
            .background(accent.opacity(0.15), in: Circle())
          VStack(alignment: .leading, spacing: 2) {
            Text("Ritual").font(.caption.weight(.medium)).foregroundStyle(accent)
            Text(c.isStale ? c.attributes.finished : c.attributes.title)
              .font(.headline).minimumScaleFactor(0.75)
          }
          Spacer(minLength: 0)
          if c.isStale {
            Image(systemName: "chevron.right").foregroundStyle(accent)
          } else {
            clock(c.state).font(.system(.largeTitle, design: .rounded, weight: .semibold))
              .frame(width: c.state.end.timeIntervalSince(c.state.start) >= 3600 ? 122 : 100)
          }
        }
        if !c.isStale {
          ProgressView(timerInterval: c.state.start...c.state.end, countsDown: true)
            .labelsHidden().tint(accent)
        }
      }.padding().foregroundStyle(.white)
        .widgetURL(c.attributes.link(end: c.state.end))
        .activityBackgroundTint(Color(red: 0.16, green: 0.12, blue: 0.11))
    } dynamicIsland: { c in
      DynamicIsland {
        DynamicIslandExpandedRegion(.leading) {
          Label(
            c.isStale ? c.attributes.finished : c.attributes.title, systemImage: c.attributes.symbol
          )
          .font(.headline).foregroundStyle(accent)
        }
        DynamicIslandExpandedRegion(.trailing) {
          clock(c.state).font(.title2.weight(.medium)).frame(width: 98)
        }
        DynamicIslandExpandedRegion(.bottom) {
          ProgressView(timerInterval: c.state.start...c.state.end, countsDown: true)
            .labelsHidden().tint(accent).padding(.horizontal, 6)
        }
      } compactLeading: {
        Image(systemName: c.attributes.symbol).foregroundStyle(accent)
      } compactTrailing: {
        clock(c.state).font(.subheadline.weight(.semibold)).foregroundStyle(accent)
          .frame(width: c.state.end.timeIntervalSince(c.state.start) >= 3600 ? 64 : 48)
      } minimal: {
        Image(systemName: c.attributes.symbol).foregroundStyle(accent)
      }.widgetURL(c.attributes.link(end: c.state.end)).keylineTint(accent)
    }
  }
}
@main struct Widgets: WidgetBundle {
  var body: some Widget {
    Daily()
    CountdownWidget()
  }
}
