import ActivityKit
import SwiftUI
import WidgetKit

extension Store {
  func publish() {
    guard let j = journal else {
      guard published != [] else { return }
      published = []
      _ = Glance.write([])
      WidgetCenter.shared.reloadAllTimelines()
      return
    }
    let today = j.today(now)
    let latestEarly = today.last { $0.beganEarly != nil && $0.start > now }
    let items =
      today.filter { $0.start >= (latestEarly?.start ?? .distantPast) }
      + (1...7).flatMap { j.plan.sessions(j.plan.date(now, $0)) }
    let streak = j.streak.0
    let entries = items.filter { $0.closed == nil && $0.end > now }.enumerated().map { index, s in
      let latest = max(s.events.last?.at ?? s.start, s.snooze ?? s.start)
      let limit = max(s.start.addingTimeInterval(3600), latest.addingTimeInterval(900))
      let hasNext = items.contains {
        $0.start > s.start && j.plan.calendar.isDate($0.start, inSameDayAs: s.start)
          && $0.closed == nil
      }
      return Glance(
        start: s.availableFrom, until: hasNext ? min(limit, s.end) : s.end, count: s.steps.count,
        completed: s.count, streak: streak)
    }.filter { $0.until > now }.prefix(24)
    let snapshot = Array(entries)
    if snapshot != published {
      if Glance.write(snapshot) {
        published = snapshot
        WidgetCenter.shared.reloadTimelines(ofKind: "RitualToday")
      }
    }
  }
  func resumeRingingTimer() {
    guard !retired, let journal, route == nil, !showCoach, !showBag, habitOpen == nil,
      let link = sounds.ringingTimer(in: journal)?.resumeLink, lastRingingLink != link
    else { return }
    // Keep a draft, picker or consent sheet intact when the app comes back.
    let activeWindows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
      .flatMap(\.windows).filter(\.isKeyWindow)
    guard !activeWindows.contains(where: { $0.rootViewController?.presentedViewController != nil })
    else { return }
    lastRingingLink = link
    openTimer(link)
  }
  func openTimer(_ url: URL, fromAlarm: Bool = false) {
    let parts = url.pathComponents
    guard parts.count == 3, let id = UUID(uuidString: parts[1]), let seconds = Int(parts[2]),
      let mode = PauseAttributes.Kind(rawValue: url.host ?? "")
    else { return }
    refresh()
    guard let j = journal else { return }
    func matches(_ date: Date?) -> Bool {
      date.map { Int($0.timeIntervalSince1970) == seconds } == true
    }
    func acknowledge(_ deadline: Date?) {
      if fromAlarm, let deadline { sounds.acknowledgeTimer(id, deadline: deadline) }
    }
    switch mode {
    case .reading:
      guard
        let p = j.coach.practices?.first(where: {
          $0.id == id && $0.kind == .reading && !$0.archived && matches($0.until)
        })
      else { return }
      acknowledge(p.until)
      route = nil
      tab = 0
      showCoach = true
      practiceOpen = p
    case .focus:
      guard let focus = j.coach.focus, focus.goal == id, matches(focus.until) else { return }
      acknowledge(focus.until)
      route = nil
      practiceOpen = nil
      open("focus-" + id.uuidString, false)
    case .pause:
      if let pause = j.pause, pause.id == id, matches(pause.end) {
        acknowledge(pause.end)
        open(pause.session, false)
      } else if let ended = j.lastPause, ended.id == id, matches(ended.end), j.pause == nil,
        j.rows.contains(where: { $0.id == ended.session && $0.closed == nil })
      {
        acknowledge(ended.end)
        open(ended.session, false)
      }
    }
  }
}

@MainActor @Observable final class LiveTimers {
  private typealias Live = Activity<PauseAttributes>
  private var requested = Set<TimerEnd>()
  private var deadline: Date?
  private var wake: Task<Void, Never>?
  private(set) var problems = [UUID: String]()
  private(set) var running = Set<UUID>()
  private(set) var disabled = false

  func retry(_ id: UUID, store: Store) {
    requested = requested.filter { $0.id != id }
    reconcile(store)
  }

  func reconcile(_ store: Store) {
    let timers = store.journal?.timerEnds(Date()) ?? []
    if deadline != timers.first?.time {
      wake?.cancel()
      deadline = timers.first?.time
      if let deadline {
        wake = Task { [weak store] in
          do { try await Task.sleep(for: .seconds(max(0, deadline.timeIntervalSinceNow))) } catch {
            return
          }
          store?.refresh()
        }
      }
    }

    requested.formIntersection(timers)
    var active = Set<TimerEnd>()
    for activity in Live.activities {
      guard
        let timer = timers.first(where: {
          $0.id == activity.attributes.token && $0.time == activity.content.state.end
        }), active.insert(timer).inserted
      else {
        Task { await activity.end(nil, dismissalPolicy: .immediate) }
        continue
      }
      requested.insert(timer)
    }
    running = Set(active.map(\.id))
    // A notification can start a reading before the app becomes active.
    guard UIApplication.shared.applicationState == .active else { return }
    disabled = !ActivityAuthorizationInfo().areActivitiesEnabled
    var errors = [UUID: String]()
    for timer in timers where !active.contains(timer) {
      if disabled {
        requested.remove(timer)
        errors[timer.id] =
          "Activa las actividades en vivo de Ritual para ver el tiempo con la pantalla bloqueada."
        continue
      }
      // Respect manual dismissal instead of recreating the card on every refresh.
      guard requested.insert(timer).inserted else {
        errors[timer.id] = problems[timer.id] ?? "El temporizador sigue en Ritual."
        continue
      }
      let kind: PauseAttributes.Kind =
        timer.key == "pause" ? .pause : timer.key.hasPrefix("focus-") ? .focus : .reading
      let state = PauseAttributes.ContentState(start: min(timer.start, timer.time), end: timer.time)
      do {
        _ = try Live.request(
          attributes: PauseAttributes(token: timer.id, kind: kind),
          content: ActivityContent(state: state, staleDate: timer.time), pushType: nil)
        active.insert(timer)
      } catch {
        errors[timer.id] = "No se pudo mostrar la cuenta atrás fuera de Ritual."
      }
    }
    running = Set(active.map(\.id))
    if problems != errors { problems = errors }
  }
}

struct PausePanel: View {
  let pause: Pause
  let store: Store
  var body: some View {
    VStack(spacing: 14) {
      Image(systemName: "timer").font(.largeTitle).foregroundStyle(coral)
      Text("Pausa entre pasos").font(.title2.bold())
      TimeDial(start: pause.start, end: pause.end, symbol: "timer")
      TimerSoundStatus(store: store, id: pause.id, end: pause.end)
      Button("Finalizar pausa") {
        if var j = store.journal {
          j.pause = nil
          store.commit(j)
        }
      }
    }.frame(maxWidth: .infinity).panel()
  }
}
