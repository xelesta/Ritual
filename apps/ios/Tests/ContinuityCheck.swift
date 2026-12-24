import Foundation

@main enum ContinuityCheck {
  static func reject(_ action: () throws -> Void) {
    do {
      try action()
      fatalError("expected failure")
    } catch {}
  }
  static func main() throws {
    let now = ISO8601DateFormatter().date(from: "2026-12-15T21:00:00-07:00")!
    let plan = Plan(
      zone: "America/Hermosillo",
      plans: [
        Routine(
          id: "evening", name: "Rutina", time: "20:00", steps: [Product(name: "Uno", how: "Dos")])
      ])
    var j = Journal(plan: plan)
    j.refresh(now)
    var p = Practice(kind: .reading, title: "Libro", hour: 1230)
    let g = Goal(title: "Aprender", step: "Empezar")
    j.coaching = Coaching(practices: [p], goals: [g])
    var timers = j
    try timers.coaching?.practices?[0].begin(at: now, plan: plan, minutes: 1)
    try timers.coaching?.start(g.id, at: now, plan: plan)
    let alarmEnd = now.addingTimeInterval(60)
    let paused = Pause(session: j.rows[0].id, start: now, end: alarmEnd)
    timers.pause = paused
    for timer in timers.timerEnds(now) {
      precondition(timers.ringingTimer(id: timer.id, deadline: timer.time) == timer)
      precondition(
        timers.ringingTimer(id: timer.id, deadline: timer.time.addingTimeInterval(65)) == nil)
    }
    precondition(timers.timerEnds(now).count == 3)
    timers.lastPause = paused
    timers.pause = nil
    precondition(timers.ringingTimer(id: paused.id, deadline: alarmEnd)?.key == "pause")
    timers.rows[0].closed = .complete
    precondition(timers.ringingTimer(id: paused.id, deadline: alarmEnd) == nil)
    timers.timerAlarms = false
    precondition(timers.ringingTimer(id: p.id, deadline: alarmEnd) == nil)
    print("OK · matching alarm routes, finished pause, disabled alarms and stale deadlines")
    let book = p.id.uuidString
    try j.pin(book, cue: "Tras mi rutina", routine: "evening", at: now)
    precondition(
      j.pinned(now)?.id == book && j.pinned(plan.date(now, 6)) == nil && j.readingOffer(now) == nil)
    let finish = now.addingTimeInterval(50)
    try j.rows[0].apply("step", index: 0, now: now, digest: nil)
    try j.rows[0].apply("finish", index: 1, now: finish, digest: nil)
    precondition(j.readingOffer(finish)?.1.id == p.id && j.coach.practices?.first?.until == nil)
    j.coaching?.weekChoice?.handled = j.rows[0].id
    let later = try JSONDecoder().decode(Journal.self, from: JSONEncoder().encode(j))
    precondition(later.readingOffer(finish) == nil && later.pinned(finish)?.id == book)
    try j.pin(g.id.uuidString, cue: "Mesa", routine: nil, at: now)
    precondition(j.pinned(now)?.id == g.id.uuidString && j.agenda(now).contains { $0.id == book })
    reject { try j.pin(g.id.uuidString, cue: "Mesa", routine: "evening", at: now) }
    try j.startTrial(p.id, minutes: 2, at: now)
    precondition(
      j.proposedMinutes(p, at: now) == 2 && j.proposedMinutes(p, at: plan.date(now, 8)) == 15)
    reject { try j.startTrial(p.id, minutes: 1, at: now) }
    try j.coaching?.save(Goal(title: "Otro", step: "Preparar"))
    precondition(j.coach.priority(now, plan)?.id == g.id)
    precondition(j.agenda(now).first(where: { $0.id == book })?.detail == "Leer 2 min")
    var accepted = j
    reject { try accepted.adoptTrial(at: now) }
    try accepted.adoptTrial(at: plan.date(now, 8))
    precondition(accepted.coach.trial == nil && accepted.coach.practices?.first?.duration == 2)
    try p.begin(at: now, plan: plan, minutes: 2)
    try p.interrupt(at: finish, marker: "Capítulo 4")
    precondition(p.duration == 15 && p.history.isEmpty && p.lastMarker == "Capítulo 4")
    precondition(p.briefReturn(plan.date(now, 3), plan))
    try p.begin(at: finish, plan: plan, minutes: 2)
    reject { try p.complete(at: finish, plan: plan) }
    p.notes.summary = "Un ejemplo vale más que mil palabras"
    p.notes.question = "¿Cómo?"
    p.notes.answer = "Lo usaré al explicar"
    let end = finish.addingTimeInterval(120)
    try p.complete(at: end, plan: plan)
    let count = p.score(from: now, to: plan.date(now, 1), plan: plan)
    precondition(
      p.duration == 15 && p.history.last?.duration == 2 && count.closed == 1 && count.total == 2
        && count.partial == 1)
    let cutoff = plan.date(now, 1)
    let exact = p.score(from: now, to: cutoff, plan: plan, minutes: 2)
    precondition(exact.closed == 1 && exact.partial == 1 && exact.total == 2)
    precondition(p.score(from: now, to: cutoff, plan: plan, minutes: 15).total == 0)
    precondition(p.score(from: now, to: finish, plan: plan, minutes: 2).total == 1)
    precondition(p.score(from: finish, to: cutoff, plan: plan, minutes: 2).closed == 1)
    var mixed = p
    mixed.history[0] = PracticeLog(
      id: plan.day(now), completed: end, duration: 5, notes: p.history[0].notes)
    precondition(mixed.score(from: now, to: cutoff, plan: plan).total == 2)
    precondition(mixed.score(from: now, to: cutoff, plan: plan, minutes: 2).closed == 0)
    let encoded = try JSONEncoder().encode(mixed)
    var legacy = try JSONSerialization.jsonObject(with: encoded) as! [String: Any]
    var partials = legacy["partials"] as! [[String: Any]]
    partials[0].removeValue(forKey: "plannedMinutes")
    legacy["partials"] = partials
    let old = try JSONDecoder().decode(
      Practice.self, from: JSONSerialization.data(withJSONObject: legacy))
    let filtered = old.score(from: now, to: cutoff, plan: plan, minutes: 2)
    precondition(filtered.total == 0 && filtered.unknownDuration == 1)
    precondition(old.score(from: now, to: cutoff, plan: plan).partial == 1)
    var unfinished = Practice(kind: .reading, title: "Costa", hour: 900)
    try unfinished.begin(at: now, plan: plan, minutes: 7)
    precondition(unfinished.score(from: now, to: cutoff, plan: plan, minutes: 7).pending == 1)
    precondition(unfinished.score(from: now, to: cutoff, plan: plan, minutes: 2).total == 0)
    print("OK · trial duration overrides, partial, legacy, in progress and exact boundaries")
    j.coaching?.practices = [p]
    precondition(j.entries(on: now, now: end).contains { $0.detail.contains("50 s") })
    precondition(p.pendingReview(plan.date(now, 3), plan)?.id == plan.day(now))
    print("OK · priority, single offer, interruption, review, consent and trial expiry")

    var inactive = j
    inactive.coaching?.practices?[0].until = finish
    precondition(!inactive.canTransfer)
    inactive.coaching?.practices?[0].archived = true
    precondition(inactive.canTransfer)
    let pass = "archivo-sintetico"
    j.alerts = true
    j.rows[0].hash = "synthetic"
    j.skin = [SkinEntry(date: now, hasImage: true)]
    j.companion = CompanionData(
      social: SocialData(connections: [
        SocialConnection(network: .instagram, session: "demo", account: "demo")
      ]))
    j.remember(ShoppingNeed(Product(name: "Ejemplo")))
    j.appendTurn(CoachTurn(question: "Demo", answer: "Una respuesta"))
    let a = try Exchange.make(j, now: now)
    let bytes = try a.encrypt(pass)
    reject { _ = try Exchange.decrypt(bytes, pass: "no-valida") }
    var tampered = bytes
    tampered[tampered.count - 1] ^= 1
    reject { _ = try Exchange.decrypt(tampered, pass: pass) }
    let received = try Exchange.decrypt(bytes, pass: pass)
    var first = try a.bound(j)
    var second = try received.restore(over: nil)
    precondition(second.shopping == nil)
    precondition(second.chat.isEmpty)
    precondition(
      !second.alerts && second.skin?.first?.hasImage == false && second.rows[0].hash == nil
        && second.companion?.social == nil)
    try second.coaching?.park("Prueba", at: finish, plan: plan)
    let b = try Exchange.make(second, now: finish)
    second = try b.bound(second)
    var conflict = first
    try conflict.coaching?.park("Cambios locales", at: finish, plan: plan)
    reject { _ = try b.restore(over: conflict) }
    reject { _ = try b.restore(over: j) }
    first = try b.restore(over: first)
    precondition(first.purchases.count == 1)
    precondition(first.chat.count == 1)
    precondition(
      first.coach.parked.count == 1 && first.rows[0].hash == "synthetic" && first.alerts
        && first.skin?.first?.hasImage == true && first.companion?.social?.connections.count == 1)
    reject { _ = try a.restore(over: first) }
    try first.coaching?.park("Vuelta", at: finish, plan: plan)
    let c = try Exchange.make(first, now: end)
    second = try c.restore(over: second)
    precondition(second.coach.parked.count == 2 && second.rows.first?.hash == nil)
    second.lineage = nil
    reject { _ = try c.restore(over: second) }
    print(
      "OK · authenticated copy, wrong key, tamper, bidirectional update, media isolation, conflict, revocation"
    )
  }
}
