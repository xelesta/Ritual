import AlarmKit
import AppIntents
import SwiftUI

private struct TimerMetadata: AlarmMetadata {}

@MainActor @Observable final class TimerSounds {
  private let manager = AlarmManager.shared
  private let testID = UUID(uuidString: "75866C5F-C1B4-4A54-B6AB-BEC6BDBF3A89")!
  private(set) var permission = AlarmManager.shared.authorizationState
  private(set) var busy = false
  private(set) var scheduled = Set<TimerEnd>()
  private(set) var issue: String?
  private(set) var testUntil: Date?
  var allowed: Bool { permission == .authorized }

  func authorize() async -> Bool {
    guard !busy else { return false }
    busy = true
    defer { busy = false }
    do {
      permission = try await manager.requestAuthorization()
      return allowed
    } catch {
      issue = "No se pudo pedir permiso para las alarmas."
      return false
    }
  }

  private func schedule(_ timer: TimerEnd) async throws {
    let title: LocalizedStringResource
    switch timer.key {
    case "test": title = "Prueba de sonido de Ritual"
    case "pause": title = "Terminó tu pausa."
    default:
      if timer.key.hasPrefix("focus-") {
        title = "Terminó tu tiempo de enfoque. ¿Cómo te fue?"
      } else {
        title = "Terminó tu lectura. ¿Qué entendiste?"
      }
    }
    let intent =
      timer.key == "test" ? nil : timer.resumeLink.map { ResumeAlarmIntent($0.absoluteString) }
    let button: AlarmButton? =
      intent == nil
      ? nil
      : AlarmButton(
        text: "Volver a Ritual", textColor: .white, systemImageName: "arrow.right.circle")
    let alert: AlarmPresentation.Alert
    if #available(iOS 26.1, *) {
      alert = .init(
        title: title, secondaryButton: button,
        secondaryButtonBehavior: button == nil ? nil : .custom)
    } else {
      alert = .init(
        title: title,
        stopButton: AlarmButton(text: "Detener", textColor: .white, systemImageName: "stop.fill"),
        secondaryButton: button, secondaryButtonBehavior: button == nil ? nil : .custom)
    }
    let attributes = AlarmAttributes<TimerMetadata>(
      presentation: .init(alert: alert), tintColor: coral)
    // A fixed alarm leaves the existing countdown in ActivityKit untouched.
    _ = try await manager.schedule(
      id: timer.id,
      configuration: .alarm(
        schedule: .fixed(timer.time), attributes: attributes, secondaryIntent: intent,
        sound: .default))
  }

  func test() async {
    guard allowed, !busy, (testUntil ?? .distantPast) <= Date() else { return }
    busy = true
    defer { busy = false }
    let date = Date().addingTimeInterval(10)
    do {
      try await schedule(TimerEnd(id: testID, start: Date(), key: "test", time: date))
      testUntil = date
    } catch {
      testUntil = nil
      issue = "iOS no registró la alarma de prueba."
    }
  }

  // On the compact island, tapping the body launches the app without
  // invoking the secondary intent. Never guess from the last open tab.
  func ringingTimer(in journal: Journal) -> TimerEnd? {
    guard manager.authorizationState == .authorized, let alarms = try? manager.alarms else {
      return nil
    }
    let sounding = alarms.filter { $0.state == .alerting && $0.id != testID }
    guard sounding.count == 1, let alarm = sounding.first,
      case .fixed(let end) = alarm.schedule
    else { return nil }
    return journal.ringingTimer(id: alarm.id, deadline: end)
  }

  func acknowledgeTimer(_ id: UUID, deadline: Date? = nil) {
    guard allowed, let alarms = try? manager.alarms,
      alarms.contains(where: { alarm in
        guard alarm.id == id, alarm.state == .alerting else { return false }
        guard let deadline else { return true }
        guard case .fixed(let scheduled) = alarm.schedule else { return false }
        return abs(scheduled.timeIntervalSince(deadline)) < 1
      })
    else { return }
    do { try manager.stop(id: id) } catch { issue = "Detén la alarma desde el aviso." }
  }

  func reconcile(_ journal: Journal?) async {
    permission = manager.authorizationState
    guard allowed else {
      scheduled = []
      testUntil = nil
      return
    }
    let enabled = journal != nil && journal?.timerAlarms != false
    let timers = enabled ? journal?.timerEnds(Date()) ?? [] : []
    var confirmed = Set<TimerEnd>()
    var failed = false
    do {
      for alarm in try manager.alarms {
        if alarm.id == testID && enabled { continue }
        if !enabled && alarm.state == .alerting {
          do { try manager.stop(id: alarm.id) } catch { failed = true }
          continue
        }
        // Never cut off an alarm just because refresh() reached the deadline.
        guard alarm.state == .scheduled, case .fixed(let date) = alarm.schedule,
          date > Date()
        else { continue }
        if let timer = timers.first(where: {
          $0.id == alarm.id && abs($0.time.timeIntervalSince(date)) < 1
        }) {
          confirmed.insert(timer)
        } else {
          do { try manager.cancel(id: alarm.id) } catch { failed = true }
        }
      }
      for timer in timers where !confirmed.contains(timer) && timer.time > Date() {
        do {
          try await schedule(timer)
          confirmed.insert(timer)
        } catch { failed = true }
      }
    } catch { failed = true }
    if !enabled { testUntil = nil }
    scheduled = confirmed
    issue = failed ? "No se pudieron actualizar todas las alarmas. Revisa el temporizador." : nil
  }
}

extension Store {
  func enableTimerSounds() async {
    guard await sounds.authorize(), var j = journal else { return }
    j.timerAlarms = true
    commit(j)
  }
}

struct TimerSoundStatus: View {
  let store: Store
  let id: UUID
  let end: Date
  var body: some View {
    VStack(spacing: 6) {
      Text("Termina a las " + end.formatted(date: .omitted, time: .shortened)).font(
        .subheadline.bold()
      ).monospacedDigit()
      if store.live.running.contains(id) {
        Label("Actividad en vivo iniciada", systemImage: "iphone")
      }
      if store.sounds.scheduled.contains(where: { $0.id == id && $0.time == end }) {
        Label("Alarma programada", systemImage: "alarm.fill")
      } else {
        let timer = store.journal?.timerEnds(store.now).first { $0.id == id && $0.time == end }
        if store.scheduled.contains(where: { $0.key == timer?.key && $0.time == end })
          && store.canHearNotice
        {
          Label("Aviso normal · Puede quedar en silencio", systemImage: "bell")
        } else {
          Label("Sin sonido programado", systemImage: "bell.slash")
        }
        if store.sounds.permission == .denied {
          Link(
            "Permitir alarmas en el iPhone",
            destination: URL(string: UIApplication.openSettingsURLString)!)
        } else if !store.sounds.busy {
          Button(
            store.sounds.allowed && store.journal?.timerAlarms != false
              ? "Reintentar alarma" : "Activar alarma"
          ) { Task { await store.enableTimerSounds() } }
        }
      }
      if let problem = store.live.problems[id] {
        Text(problem)
        if store.live.disabled {
          Link("Ajustes del iPhone", destination: URL(string: UIApplication.openSettingsURLString)!)
        } else {
          Button("Mostrar temporizador") { store.live.retry(id, store: store) }
        }
      }
    }.font(.footnote).multilineTextAlignment(.center)
  }
}

struct TimerSoundSettings: View {
  let store: Store
  var body: some View {
    let sounds = store.sounds
    let enabled = sounds.allowed && store.journal?.timerAlarms != false
    Section {
      Toggle(
        "Sonar al terminar",
        isOn: Binding(
          get: { enabled },
          set: { value in
            if value {
              Task { await store.enableTimerSounds() }
            } else if var j = store.journal {
              j.timerAlarms = false
              store.commit(j)
            }
          })
      ).disabled(sounds.busy || sounds.permission == .denied)
      if sounds.permission == .denied {
        Link(
          "Permitir alarmas en el iPhone",
          destination: URL(string: UIApplication.openSettingsURLString)!)
      } else if enabled {
        TimelineView(.periodic(from: .now, by: 1)) { tick in
          if let end = sounds.testUntil, end > tick.date {
            Text(
              "Prueba en \(Int(ceil(end.timeIntervalSince(tick.date)))) s · Puedes bloquear el iPhone"
            )
          } else {
            Button("Probar alarma en 10 segundos") { Task { await sounds.test() } }
              .disabled(sounds.busy)
          }
        }
      }
      if let issue = sounds.issue { Text(issue).font(.footnote) }
    } header: {
      Text("Temporizadores")
    } footer: {
      Text(
        "Las alarmas de pausas, lectura y enfoque pueden sonar incluso en silencio, con Concentración o durante el horario de descanso. Si las desactivas, solo se usarán los avisos normales que tengas permitidos."
      )
    }
  }
}

public struct ResumeAlarmIntent: LiveActivityIntent {
  public static let title: LocalizedStringResource = "Volver a Ritual"
  public static var isDiscoverable: Bool { false }
  public static var supportedModes: IntentModes { .foreground }
  @Parameter(title: "Sesión") public var link: String
  public init() {}
  init(_ value: String) { link = value }
  @MainActor public func perform() async throws -> some IntentResult {
    if let url = URL(string: link), url.scheme == "ritual-local" {
      Store.shared.openTimer(url, fromAlarm: true)
    }
    return .result()
  }
}

extension TimerEnd {
  var resumeLink: URL? {
    let mode: PauseAttributes.Kind =
      key == "pause" ? .pause : key.hasPrefix("focus-") ? .focus : .reading
    return PauseAttributes(token: id, kind: mode).link(end: time)
  }
}
