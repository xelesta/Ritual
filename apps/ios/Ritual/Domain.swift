import Foundation

let week = Array(1...7)
let modes = ["Relajado", "Disciplinado", "Exigente", "Personalizado"]
struct ProductCard: Codable, Equatable {
  var label = ""
  var detail = ""
  var stockID: UUID?
  var photoID: UUID?
  var key: String? { photoID.map { "product-" + $0.uuidString } }
}

struct Product: Codable, Equatable {
  var waitMinutes: Int?
  var card: ProductCard?
  var localID: UUID?
  var name = ""
  var how = ""
  var days = week
}
struct Routine: Codable, Identifiable {
  var id = UUID().uuidString
  var name = ""
  var time = "08:00"
  var days = week
  var photo = false
  var paused = false
  var steps = [Product()]
}
struct Todo: Codable {
  var name: String
  var done = false
  var date: String?
  var months: Int?
}
enum Problem: Error { case invalid, unavailable, duplicate }
func minutes(_ value: String) -> Int? {
  guard value.range(of: "^([01][0-9]|2[0-3]):[0-5][0-9]$", options: .regularExpression) != nil,
    value.count == 5, let h = Int(value.prefix(2)), let m = Int(value.suffix(2))
  else { return nil }
  return h * 60 + m
}
struct Plan: Codable {
  var version = 1
  var name = ""
  var zone = TimeZone.current.identifier
  var level = 1
  var plans = [Routine()]
  var tasks: [Todo]?
  var notes: [String]?
  var reapply: Bool?
  var quiet: String?
  var wake: String?
  var interval: Int?
  var max: Int?
  var calendar: Calendar {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: zone) ?? .current
    return c
  }
  func validate() throws {
    func valid(_ s: String) -> Bool {
      !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && s.count <= 2000
    }
    func days(_ d: [Int]) -> Bool {
      !d.isEmpty && Set(d).count == d.count && Set(d).isSubset(of: week)
    }
    guard version == 1, TimeZone(identifier: zone) != nil, modes.indices.contains(level),
      plans.count <= 30, Set(plans.map(\.id)).count == plans.count,
      (1...120).contains(interval ?? 10), (0...12).contains(max ?? 3),
      minutes(quiet ?? "23:00") != nil, minutes(wake ?? "06:00") != nil
    else { throw Problem.invalid }
    var slots = Set<String>()
    for r in plans {
      guard r.id.range(of: "^[a-zA-Z0-9_-]{1,64}$", options: .regularExpression) != nil,
        valid(r.name), days(r.days), minutes(r.time) != nil,
        r.steps.allSatisfy({
          valid($0.name) && valid($0.how) && days($0.days)
            && (0...120).contains($0.waitMinutes ?? 0)
        })
      else { throw Problem.invalid }
      for d in r.days {
        guard r.steps.contains(where: { $0.days.contains(d) }),
          r.paused || slots.insert("\(d)-\(r.time)").inserted
        else { throw Problem.invalid }
      }
    }
    for task in tasks ?? [] {
      guard valid(task.name), (1...60).contains(task.months ?? 1) else { throw Problem.invalid }
    }
  }
  func nextIdeaReview(_ now: Date) -> String {
    day(date(now, 8 - calendar.component(.weekday, from: now)))
  }
  func day(_ date: Date) -> String {
    let d = calendar.dateComponents([.year, .month, .day], from: date)
    return String(format: "%04d-%02d-%02d", d.year!, d.month!, d.day!)
  }
  func date(_ date: Date, _ n: Int) -> Date {
    calendar.date(byAdding: .day, value: n, to: calendar.startOfDay(for: date))!
  }
  func clock(_ date: Date) -> String {
    String(
      format: "%02d:%02d", calendar.component(.hour, from: date),
      calendar.component(.minute, from: date))
  }
  func sessions(_ date: Date) -> [Session] {
    let d = (calendar.component(.weekday, from: date) + 5) % 7 + 1
    var list = plans.compactMap { r -> Session? in
      guard !r.paused, r.days.contains(d), let t = minutes(r.time),
        let start = calendar.date(bySettingHour: t / 60, minute: t % 60, second: 0, of: date)
      else { return nil }
      return Session(
        id: r.id + "/" + day(date), name: r.name, start: start, end: self.date(date, 1),
        steps: r.steps.filter { $0.days.contains(d) }, photo: r.photo || level == 2)
    }.sorted { $0.start < $1.start }
    for i in list.indices.dropFirst() { list[i - 1].end = list[i].start }
    return list
  }
  func silent(_ date: Date) -> Bool {
    guard level == 3 else { return false }
    let t = clock(date)
    let a = quiet ?? "23:00"
    let b = wake ?? "06:00"
    return a < b ? t >= a && t < b : a != b && (t >= a || t < b)
  }
}
enum End: String, Codable {
  case complete = "Completada"
  case skip = "Omitida"
  case expired = "Vencida"
  case cancel = "Cancelada"
}
struct Event: Codable {
  let at: Date
  let action: String
}
struct Session: Codable, Identifiable {
  let id: String
  let name: String
  let start: Date
  var end: Date
  var steps: [Product]
  let photo: Bool
  var count = 0
  var closed: End?
  var hash: String?
  var deleted = false
  var note = ""
  var events = [Event]()
  var snooze: Date?
  var guided: Bool?
  var beganEarly: Date?
  var availableFrom: Date { beganEarly ?? start }
  var ready: Bool { count == steps.count }
  var fraction: Double { Double(count) / Double(Swift.max(steps.count, 1)) }
  func active(_ now: Date) -> Bool { closed == nil && availableFrom <= now && now < end }
  func label(_ now: Date) -> String {
    if closed == .expired { return count > 0 ? "Parcial" : "Sin registro" }
    if let closed { return closed.rawValue }
    if now < availableFrom { return "Próxima" }
    if ready { return "Evidencia" }
    return count == 0 ? "Pendiente" : "En curso"
  }
  mutating func apply(_ action: String, index: Int, now: Date, digest: String? = nil) throws {
    guard active(now), count == index else { throw Problem.invalid }
    switch action {
    case "step" where !ready: count += 1
    case "undo" where count > 0: count -= 1
    case "finish" where ready && (!photo || digest != nil):
      hash = digest
      closed = .complete
    case "skip": closed = .skip
    case "cancel": closed = .cancel
    case "later"
    where now.addingTimeInterval(600) < end && events.filter({ $0.action == "later" }).count < 3:
      snooze = now.addingTimeInterval(600)
    default: throw Problem.invalid
    }
    events.append(Event(at: now, action: action))
  }
}
struct TimerEnd: Hashable {
  let id: UUID
  let start: Date
  let key: String
  let time: Date
  var reminder: Reminder { Reminder(key: key, time: time, evidence: false) }
}
struct Reminder {
  let key: String
  let time: Date
  let evidence: Bool
}
enum GuideStyle: String, Codable, CaseIterable { case personal, masculine, feminine, neutral }
struct RecordVersion: Codable {
  let source: UUID
  let revision: UUID
  let parents: [UUID]
  let digest: String
}
struct Journal: Codable {
  var lineage: RecordVersion?
  var companion: CompanionData?
  var coaching: Coaching?
  var arrivalSession: String?

  var inventory: [Stock]?
  var shopping: [ShoppingNeed]?
  var conversation: [CoachTurn]?
  var skin: [SkinEntry]?
  var lastPause: Pause?
  var pause: Pause?
  var guideStyle: GuideStyle?
  var plan: Plan
  var rows = [Session]()
  var through: Date?
  var alerts = false
  var timerAlarms: Bool?
  var habits: [Habit]?
  var extras = [Date]()
  var repeatHours: Int?
  var repeatEnd: String?
  // Match legacy sessions only when the entire ordered list for that day agrees.
  mutating func linkSteps() {
    for r in plan.plans.indices {
      for i in plan.plans[r].steps.indices where plan.plans[r].steps[i].localID == nil {
        plan.plans[r].steps[i].localID = UUID()
      }
    }
    for i in rows.indices
    where rows[i].closed == nil && rows[i].steps.allSatisfy({ $0.localID == nil }) {
      let row = rows[i]
      guard let expected = plan.sessions(row.start).first(where: { $0.id == row.id }),
        expected.steps.map({ step in
          var copy = step
          copy.localID = nil
          copy.card = nil
          return copy
        }) == row.steps
      else { continue }
      rows[i].steps = expected.steps
    }
  }
  struct SavedProduct: Identifiable {
    let id: UUID
    let routine: String
    let name: String
    let card: ProductCard
  }
  func savedProducts(excluding stepID: UUID?) -> [SavedProduct] {
    if let inventory {
      return inventory.compactMap { item in
        let steps = plan.plans.flatMap(\.steps).filter { $0.card?.stockID == item.id }
        if steps.count == 1 && steps[0].localID == stepID { return nil }
        return SavedProduct(
          id: item.id, routine: uses(item.id).joined(separator: ", ").nonEmptyOrBag,
          name: steps.first?.name ?? item.card.label, card: item.card)
      }
    }
    var result = [SavedProduct]()
    var seen = Set<UUID>()
    for routine in plan.plans {
      for step in routine.steps {
        guard let id = step.localID, id != stepID, let card = step.card,
          card.photoID != nil || !card.label.isEmpty
        else { continue }
        if let photo = card.photoID, !seen.insert(photo).inserted { continue }
        result.append(SavedProduct(id: id, routine: routine.name, name: step.name, card: card))
      }
    }
    return result
  }
  var productKeys: Set<String> {
    Set(
      plan.plans.flatMap(\.steps).compactMap { $0.card?.key }
        + (inventory ?? []).compactMap { $0.card.key })
  }
  mutating func setCard(_ card: ProductCard?, for id: UUID) throws {
    guard let r = plan.plans.firstIndex(where: { $0.steps.contains { $0.localID == id } }),
      let i = plan.plans[r].steps.firstIndex(where: { $0.localID == id })
    else { throw Problem.invalid }
    plan.plans[r].steps[i].card = card
    for s in rows.indices where rows[s].closed == nil {
      for k in rows[s].steps.indices where rows[s].steps[k].localID == id {
        rows[s].steps[k].card = card
      }
    }
  }
  mutating func refresh(_ now: Date) {
    var day = through.map { plan.date($0, 1) } ?? plan.date(now, 0)
    while day <= now {
      for s in plan.sessions(day)
      where (through != nil || s.end > now) && !rows.contains(where: { $0.id == s.id }) {
        rows.append(s)
      }
      through = day
      day = plan.date(day, 1)
    }
    for i in rows.indices where rows[i].closed == nil && rows[i].end <= now {
      rows[i].closed = .expired
    }
  }
  mutating func update(_ p: Plan, now: Date) throws {
    try p.validate()
    refresh(now)
    rows.removeAll { $0.availableFrom > now && $0.closed == nil }
    plan = p
    through = p.date(now, 0)
    for s in p.sessions(now) where s.start > now && !rows.contains(where: { $0.id == s.id }) {
      for i in rows.indices where rows[i].active(now) && rows[i].end > s.start {
        rows[i].end = s.start
      }
      rows.append(s)
    }
  }
  func today(_ now: Date) -> [Session] {
    rows.filter { plan.calendar.isDate($0.start, inSameDayAs: now) }.sorted { $0.start < $1.start }
  }

  // Presentation only. Recording stays available until the real session boundary.
  func earlier(_ s: Session, at now: Date) -> Bool {
    guard s.active(now) else { return false }
    let lastActivity = s.events.last?.at ?? s.start
    let priorityEnd = max(
      s.start.addingTimeInterval(3600),
      lastActivity.addingTimeInterval(900),
      (s.snooze ?? s.start).addingTimeInterval(900))
    return now >= priorityEnd && !upcoming(now).contains { $0.key == s.id }
  }

  func nextToday(_ now: Date) -> Session? {
    today(now).first { $0.availableFrom > now && $0.closed == nil }
  }
  mutating func beginEarly(_ id: String, at now: Date) throws {
    guard nextToday(now)?.id == id, let i = rows.firstIndex(where: { $0.id == id }),
      !rows.contains(where: { $0.beganEarly != nil && $0.active(now) && $0.start > now }),
      (pause?.end ?? now) <= now
    else { throw Problem.invalid }
    rows[i].beganEarly = now
  }
  func featured(_ now: Date) -> Session? {
    let list = today(now)
    if let early = list.last(where: { $0.beganEarly != nil && $0.start > now }) {
      if early.active(now) { return early }
      return nextToday(now) ?? early
    }
    let current = list.first { $0.active(now) }
    if let current, !earlier(current, at: now) { return current }
    return list.first { $0.availableFrom > now && $0.closed == nil } ?? current ?? list.last
  }

  func pendingPause(_ now: Date) -> Pause? {
    // The timer can outlast its session, e.g. a pause started just before midnight.
    guard let pause, pause.end > now,
      rows.contains(where: {
        $0.id == pause.session && ($0.active(now) || $0.closed == .expired)
      })
    else { return nil }
    return pause
  }
  func ringingTimer(id: UUID, deadline: Date) -> TimerEnd? {
    // AlarmKit may round a fixed schedule to the nearest second.
    guard timerAlarms != false else { return nil }
    if let p = (coach.practices ?? []).first(where: {
      $0.id == id && $0.kind == .reading && !$0.archived
    }),
      let until = p.until, let stamp = p.day, abs(until.timeIntervalSince(deadline)) < 1
    {
      return TimerEnd(
        id: id, start: until.addingTimeInterval(-60 * Double(p.duration)), key: p.key("end", stamp),
        time: until)
    }
    if let focus = coach.focus, focus.goal == id, abs(focus.until.timeIntervalSince(deadline)) < 1,
      let goal = coach.goals.first(where: { $0.id == id })
    {
      return TimerEnd(
        id: id, start: focus.until.addingTimeInterval(-60 * Double(goal.minutes)),
        key: "focus-" + id.uuidString, time: focus.until)
    }
    if let pause = pause ?? lastPause, pause.id == id,
      abs(pause.end.timeIntervalSince(deadline)) < 1,
      rows.contains(where: { $0.id == pause.session && $0.closed == nil })
    {
      return TimerEnd(id: id, start: pause.start, key: "pause", time: pause.end)
    }
    return nil
  }
  func timerEnds(_ now: Date) -> [TimerEnd] {
    var ends = (coach.practices ?? []).compactMap { $0.readingEnd(now) }
    if let pause = pendingPause(now) {
      ends.append(TimerEnd(id: pause.id, start: pause.start, key: "pause", time: pause.end))
    }
    if let focus = coach.focus, focus.until > now {
      let minutes = coach.goals.first { $0.id == focus.goal }?.minutes ?? 1
      let start = focus.until.addingTimeInterval(-60 * Double(minutes))
      ends.append(
        TimerEnd(
          id: focus.goal, start: start, key: "focus-" + focus.goal.uuidString, time: focus.until))
    }
    return ends.sorted { $0.time < $1.time }
  }
  func upcoming(_ now: Date, alarmed: Set<TimerEnd> = []) -> [Reminder] {
    guard alerts else { return [] }
    let timers = timerEnds(now).filter { !alarmed.contains($0) && !plan.silent($0.time) }.map(
      \.reminder)
    var first = (coach.practices ?? []).flatMap { $0.dailyReminders(now, plan) }
    first += (habits ?? []).flatMap { $0.reminders(now, plan) }
    var later = [Reminder]()
    let future = (1...7).flatMap { plan.sessions(plan.date(now, $0)) }
    let n = [0, 3, 6, plan.max ?? 3][plan.level]
    let delta = [0, 15, 5, plan.interval ?? 10][plan.level]
    for s in rows + future where s.closed == nil && s.end > now {
      var times: [Date] =
        s.beganEarly != nil
        ? [] : (0...n).map { s.start.addingTimeInterval(Double($0 * delta * 60)) }
      if arrivalSession == s.id { times = [] }
      if let delay = s.snooze, arrivalSession != s.id {
        times.removeAll { $0 <= delay }
        times.insert(delay, at: 0)
        times = Array(times.prefix(Swift.max(1, n)))
      }
      for t in times where t > now && t < s.end && !plan.silent(t) {
        if let pause, pause.session == s.id, t <= pause.end { continue }
        let item = Reminder(key: s.id, time: t, evidence: s.ready)
        if t == s.start || t == s.snooze { first.append(item) } else { later.append(item) }
      }
    }
    for item in inventory ?? [] {
      if let date = item.refill, !purchases.contains(where: { $0.stockID == item.id }),
        let alarm = plan.calendar.date(bySettingHour: 10, minute: 0, second: 0, of: date),
        alarm > now, !plan.silent(alarm)
      {
        first.append(Reminder(key: "refill-" + item.id.uuidString, time: alarm, evidence: false))
      }
    }
    if plan.reapply == true, let x = extras.last, let h = repeatHours, let limit = repeatEnd {
      let t = x.addingTimeInterval(Double(h * 3600))
      if t > now && plan.day(x) == plan.day(t) && plan.clock(t) <= limit && !plan.silent(t) {
        first.append(Reminder(key: "repeat", time: t, evidence: false))
      }
    }
    return Array(
      (timers + first.sorted { $0.time < $1.time } + later.sorted { $0.time < $1.time }).prefix(60)
    ).sorted { $0.time < $1.time }
  }
  func rate(_ days: Int, _ now: Date) -> String {
    let eligible = rows.filter {
      $0.start >= plan.date(now, 1 - days) && $0.closed != nil && $0.closed != .cancel
    }
    guard !eligible.isEmpty else { return "Sin datos" }
    return
      "\(Int((100*Double(eligible.filter{$0.closed == .complete}.count)/Double(eligible.count)).rounded()))%"
  }
  var streak: (Int, Int) {
    var run = 0
    var best = 0
    let groups = Dictionary(
      grouping: rows.filter { $0.closed != .cancel }, by: { String($0.id.suffix(10)) })
    for key in groups.keys.sorted() {
      let day = groups[key]!
      if day.allSatisfy({ $0.closed == .complete }) {
        run += 1
        best = Swift.max(run, best)
      } else if day.contains(where: { $0.closed == .skip || $0.closed == .expired }) {
        run = 0
      }
    }
    return (run, best)
  }
}

struct Stock: Codable, Identifiable, Equatable {
  var id = UUID()
  var card = ProductCard()
  var presentation = ""
  var opened: Date?
  var expires: Date?
  var refill: Date?
  var purchased: Date?
  var price: Decimal?
  var shop = ""
}
struct SkinEntry: Codable, Identifiable {
  var id = UUID()
  var date = Date()
  var angle = "Frente"
  var feeling = "Sin especificar"
  var note = ""
  var hasImage = false
  var key: String { "skin-" + id.uuidString }
}
struct Pause: Codable, Equatable {
  var id = UUID()
  let session: String
  let start: Date
  let end: Date
}
extension String {
  fileprivate var nonEmptyOrBag: String { isEmpty ? "Mi neceser" : self }
}
extension Journal {
  func uses(_ id: UUID) -> [String] {
    plan.plans.filter { r in r.steps.contains { $0.card?.stockID == id } }.map(\.name)
  }
  mutating func migrateInventory() {
    if inventory == nil { inventory = [] }
    for step in plan.plans.flatMap(\.steps) {
      guard var card = step.card, card.stockID == nil, let id = step.localID else { continue }
      let existing = inventory?.first { card.photoID != nil && $0.card.photoID == card.photoID }
      if let existing {
        card.stockID = existing.id
      } else {
        var item = Stock()
        card.stockID = item.id
        item.card = card
        item.card.detail = ""
        if item.card.label.isEmpty { item.card.label = step.name }
        inventory?.append(item)
      }
      try? setCard(card, for: id)
    }
  }
  mutating func upsert(_ stock: Stock) throws {
    var item = stock
    item.card.stockID = item.id
    item.card.detail = ""
    var all = inventory ?? []
    if let i = all.firstIndex(where: { $0.id == item.id }) {
      all[i] = item
    } else {
      all.append(item)
    }
    inventory = all
    for step in plan.plans.flatMap(\.steps) where step.card?.stockID == item.id {
      guard let id = step.localID else { continue }
      var linked = item.card
      linked.detail = step.card?.detail ?? ""
      try setCard(linked, for: id)
    }
  }
  func spending(_ date: Date) -> Decimal {
    (inventory ?? []).reduce(Decimal.zero) { sum, item in
      guard let d = item.purchased, plan.calendar.isDate(d, equalTo: date, toGranularity: .month)
      else { return sum }
      return sum + (item.price ?? 0)
    }
  }
  func comparison(_ angle: String) -> [SkinEntry] {
    (skin ?? []).filter { $0.hasImage && $0.angle == angle }.sorted { $0.date < $1.date }
  }
}

extension Journal {
  mutating func beginPause(after index: Int, in session: Session, at now: Date) {
    pause = nil
    guard !session.ready, session.steps.indices.contains(index),
      let minutes = session.steps[index].waitMinutes, minutes > 0
    else { return }
    pause = Pause(
      session: session.id, start: now, end: now.addingTimeInterval(Double(minutes) * 60))
  }
}

struct Goal: Codable, Identifiable, Equatable {
  var id = UUID()
  var title: String
  var area = "Crecimiento"
  var step = ""
  var minutes = 2
  var daily = false
  var wins: [Date] = []
  var reopenedAfter: Date?
  // Older versions saved ideas as goals without an action.
  var reviewDay: String?
  var ideaArchived: Bool?
  var isIdea: Bool { step.isEmpty }
  func done(_ now: Date, _ plan: Plan) -> Bool {
    guard let last = wins.last else { return false }
    return daily ? plan.day(last) == plan.day(now) : last != reopenedAfter
  }
}
struct FocusBlock: Codable {
  let goal: UUID
  let until: Date
}
struct Reflection: Codable {
  var note: String?
  var energy = 0
  var win = ""
  var difficulty = ""
}
struct Coaching: Codable {
  var weekChoice: WeekChoice?
  var trial: ReadingTrial?
  var declinedDay: String?
  var practices: [Practice]?
  var goals = [Goal]()
  var focus: FocusBlock?
  var days = [String: Reflection]()
  var parked: [Goal] { goals.filter { $0.isIdea && $0.ideaArchived != true } }
  var archivedIdeas: [Goal] { goals.filter { $0.isIdea && $0.ideaArchived == true } }
  func dueIdeas(_ day: String) -> [Goal] {
    parked.reversed().filter { ($0.reviewDay ?? "") <= day }
  }
  mutating func park(_ title: String, at now: Date, plan: Plan) throws {
    try save(
      Goal(
        title: title.trimmingCharacters(in: .whitespacesAndNewlines),
        reviewDay: plan.nextIdeaReview(now)))
  }
  enum IdeaChange {
    case archive, revisit, delete
    case rename(String)
  }
  mutating func changeIdea(_ id: UUID, _ change: IdeaChange, at now: Date, plan: Plan) throws {
    guard let index = goals.firstIndex(where: { $0.id == id && $0.isIdea }) else {
      throw Problem.invalid
    }
    switch change {
    case .archive: goals[index].ideaArchived = true
    case .revisit:
      goals[index].ideaArchived = nil
      goals[index].reviewDay = plan.nextIdeaReview(now)
    case .delete: goals.remove(at: index)
    case .rename(let text):
      let title = text.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !title.isEmpty else { throw Problem.invalid }
      goals[index].title = title
    }
  }
  mutating func save(_ goal: Goal) throws {
    guard !goal.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
      (1...10).contains(goal.minutes), focus?.goal != goal.id
    else { throw Problem.invalid }
    var next = goal
    if !next.isIdea {
      next.reviewDay = nil
      next.ideaArchived = nil
    }
    goals.removeAll { $0.id == goal.id }
    goals.insert(next, at: 0)
  }
  mutating func start(_ id: UUID, at now: Date, plan: Plan) throws {
    guard focus == nil, let goal = goals.first(where: { $0.id == id }),
      !goal.step.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
      !goal.done(now, plan)
    else { throw Problem.invalid }
    focus = FocusBlock(goal: id, until: now.addingTimeInterval(Double(goal.minutes * 60)))
  }
  mutating func finish(at now: Date, plan: Plan) throws {
    guard let i = goals.firstIndex(where: { $0.id == focus?.goal }), !goals[i].done(now, plan)
    else { throw Problem.invalid }
    goals[i].reopenedAfter = nil
    goals[i].wins.append(now)
    focus = nil
  }
  func priority(_ now: Date, _ plan: Plan) -> Goal? {
    if let active = goals.first(where: { $0.id == focus?.goal }) { return active }
    if let choice = weekChoice, choice.week == plan.monday(now),
      let selected = goals.first(where: {
        $0.id.uuidString == choice.target && !$0.isIdea && !$0.done(now, plan)
      })
    {
      return selected
    }
    return goals.first { !$0.step.isEmpty && !$0.done(now, plan) }
  }
}
struct Review {
  let sessions: Int
  let activeDays: Int
  let steps: Int
  let photos: Int
  let entries: [(String, Reflection)]
}
extension Journal {
  var coach: Coaching { coaching ?? Coaching() }
  var exportCopy: Journal {
    var copy = self
    copy.lineage = nil
    copy.shopping = nil
    copy.conversation = nil
    copy.companion = nil
    copy.coaching?.trial = nil
    copy.coaching?.weekChoice = nil
    copy.coaching?.declinedDay = nil
    copy.coaching?.goals.removeAll { $0.isIdea }
    return copy
  }
  func review(_ span: Int, at now: Date) -> Review {
    let start = plan.date(now, 1 - span)
    let complete = rows.filter {
      $0.closed == .complete && $0.start >= start && $0.start < plan.date(now, 1)
    }
    let entries = (0..<span).compactMap { offset -> (String, Reflection)? in
      let day = plan.day(plan.date(now, -offset))
      return coach.days[day].map { (day, $0) }
    }
    return Review(
      sessions: complete.count, activeDays: Set(complete.map { plan.day($0.start) }).count,
      steps: coach.goals.flatMap(\.wins).filter { $0 >= start && $0 <= now }.count
        + (coach.practices ?? []).flatMap(\.history).filter {
          $0.completed >= start && $0.completed <= now
        }.count,
      photos: (skin ?? []).filter { $0.hasImage && $0.date >= start && $0.date <= now }.count,
      entries: entries)
  }
  // Require repeated observations. An early opening or an omitted session is not a start sample.
  func suggestedTime(for routine: Routine) -> String? {
    let delays = rows.reversed().compactMap { row -> Int? in
      guard row.id.hasPrefix(routine.id + "/"), row.closed == .complete,
        plan.clock(row.start) == routine.time, row.beganEarly == nil,
        let action = row.events.first(where: { $0.action == "step" })
      else { return nil }
      return Int(action.at.timeIntervalSince(row.start) / 60)
    }.prefix(7).sorted()
    guard delays.count >= 3, let base = minutes(routine.time) else { return nil }
    let median = delays[delays.count / 2]
    let value = base + median / 5 * 5
    guard median >= 15, value < 1440,
      delays.filter({ abs($0 - median) <= 15 }).count * 3 >= delays.count * 2
    else { return nil }
    return String(format: "%02d:%02d", value / 60, value % 60)
  }
}

enum PracticeKind: String, Codable, Identifiable {
  case reading, gratitude
  var id: String { rawValue }
  var name: String { self == .reading ? "Lectura" : "Tres cosas buenas" }
  var icon: String { self == .reading ? "book" : "sun.horizon" }
}
struct PracticeNotes: Codable, Equatable {
  var bookmark: String?
  var summary = ""
  var question = ""
  var generated = false
  var answer = ""
  var good = ["", "", ""]
  static func words(_ text: String) -> [String] {
    text.folding(
      options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es_MX")
    )
    .split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
  }
  var readyForQuestion: Bool { Set(Self.words(summary)).count >= 5 }
  var distinct: Int {
    Set(good.map { Self.words($0).joined(separator: " ") }.filter { !$0.isEmpty }).count
  }
  func valid(_ kind: PracticeKind) -> Bool {
    if kind == .gratitude { return good.count == 3 && distinct == 3 }
    return readyForQuestion && !question.isEmpty && Set(Self.words(answer)).count >= 3
      && Self.words(answer) != Self.words(summary)
  }
}
struct PracticeLog: Codable, Identifiable, Equatable {
  let id: String
  let completed: Date
  let duration: Int
  let notes: PracticeNotes
  var review: BookReview?
  var started: Date?
}
struct Practice: Codable, Identifiable, Equatable {
  var id = UUID()
  let kind: PracticeKind
  var title: String
  var hour: Int
  var duration = 15
  var day: String?
  var until: Date?
  var notes = PracticeNotes()
  var history = [PracticeLog]()
  var partials: [PartialReading]?
  var regularMinutes: Int?
  var archived = false
  var clock: String { String(format: "%02d:%02d", hour / 60, hour % 60) }
  func done(_ now: Date, _ plan: Plan) -> Bool { history.last?.id == plan.day(now) }
  func key(_ type: String, _ date: String) -> String { "practice:\(type):\(id.uuidString):\(date)" }
  func readingEnd(_ now: Date) -> TimerEnd? {
    guard !archived, kind == .reading, let until, let day, until > now else { return nil }
    let start = until.addingTimeInterval(-60 * Double(duration))
    return TimerEnd(id: id, start: start, key: key("end", day), time: until)
  }
  func dailyReminders(_ now: Date, _ plan: Plan) -> [Reminder] {
    guard !archived else { return [] }
    var list = [Reminder]()
    for n in 0...7 {
      let d = plan.date(now, n)
      let stamp = plan.day(d)
      guard
        let time = plan.calendar.date(
          bySettingHour: hour / 60, minute: hour % 60, second: 0, of: d),
        time > now, time > (until ?? .distantPast), !plan.silent(time),
        day != stamp, history.last?.id != stamp
      else { continue }
      let action = pendingReview(d, plan) != nil ? "review" : kind.rawValue
      list.append(Reminder(key: key(action, stamp), time: time, evidence: false))
    }
    return list
  }
  mutating func begin(at now: Date, plan: Plan, minutes: Int) throws {
    guard pendingReview(now, plan) == nil, !archived, !done(now, plan), until == nil,
      (1...180).contains(minutes),
      day != plan.day(now)
    else { throw Problem.invalid }
    day = plan.day(now)
    notes = PracticeNotes()
    if kind == .reading {
      regularMinutes = duration
      duration = minutes
      until = now.addingTimeInterval(Double(minutes * 60))
    }
  }
  mutating func complete(at now: Date, plan: Plan) throws {
    guard !archived, let day, history.last?.id != day, notes.valid(kind) else {
      throw Problem.invalid
    }
    switch kind {
    case .reading: guard let until, now >= until else { throw Problem.invalid }
    case .gratitude: guard day == plan.day(now) else { throw Problem.invalid }
    }
    history.append(
      PracticeLog(
        id: day, completed: now, duration: kind == .reading ? duration : 0, notes: notes,
        started: until?.addingTimeInterval(-60 * Double(duration))))
    duration = regularMinutes ?? duration
    regularMinutes = nil
    self.day = nil
    until = nil
    notes = PracticeNotes()
  }
  func accepts(_ key: String, now: Date, plan: Plan) -> Bool {
    guard !archived else { return false }
    if let day, let until, now >= until, key == self.key("end", day) { return true }
    let action = pendingReview(now, plan) != nil ? "review" : kind.rawValue
    return key == self.key(action, plan.day(now)) && !done(now, plan) && day != plan.day(now)
  }
}

// Model output never enters the UI as a claim. Only whole words copied from the user's text can be quoted.
enum ReadingGrounding {
  static func uncertain(_ text: String) -> Bool {
    let normalized = " " + PracticeNotes.words(text).joined(separator: " ") + " "
    return [
      "no entendi", "no entiendo", "no me quedo claro", "me perdi", "no comprendi", "no recuerdo",
      "no se que",
    ].contains { normalized.contains(" " + $0 + " ") }
  }
  static func usable(_ text: String) -> Bool {
    let words = PracticeNotes.words(text)
    return !uncertain(text) && Set(words).count >= 5
      && words.filter { $0.count > 3 && $0.contains(where: { $0.isLetter }) }.count >= 2
  }
  static func exact(_ proposed: String, in text: String) -> String? {
    let phrase = proposed.trimmingCharacters(in: .whitespacesAndNewlines)
    let words = PracticeNotes.words(phrase)
    guard (2...7).contains(words.count), phrase.count <= 80,
      phrase.allSatisfy({ $0.isLetter || $0.isNumber || $0 == " " }),
      words.contains(where: { $0.count > 3 && $0.contains(where: { $0.isLetter }) }),
      words.count < PracticeNotes.words(text).count,
      let range = text.range(of: phrase, options: .caseInsensitive)
    else { return nil }
    let left = text[..<range.lowerBound]
    let right = text[range.upperBound...]
    if let c = left.last, c.isLetter || c.isNumber { return nil }
    if let c = right.first, c.isLetter || c.isNumber { return nil }
    if let w = PracticeNotes.words(String(left)).last,
      ["no", "nunca", "tampoco", "sin", "jamas", "ni"].contains(w)
    {
      return nil
    }
    return String(text[range])
  }
  static func guide(_ text: String) -> String {
    if uncertain(text) { return "¿Qué parte sí recuerdas y en qué punto te perdiste?" }
    return usable(text)
      ? "¿Qué detalle de lo que leíste te ayuda a explicar la idea principal?"
      : "¿Qué idea o escena concreta recuerdas? Cuéntala con tus propias palabras."
  }
}

struct BookReview: Codable, Equatable {
  var attempt = ""
  var usedHint = false
  var revealed = false
  var verdict: String?
  var canCompare: Bool { Set(PracticeNotes.words(attempt)).count >= 3 }
  static let choices = ["Lo recordé", "Me faltó un detalle", "Necesité repasar"]
}
extension Practice {
  func pendingReview(_ now: Date, _ plan: Plan) -> PracticeLog? {
    guard kind == .reading, !archived, until == nil, !done(now, plan),
      let log = history.last, log.id < plan.day(now),
      log.review?.verdict == nil
    else { return nil }
    return log
  }
  mutating func updateReview(source: String, review: BookReview, now: Date, plan: Plan) throws {
    guard let log = pendingReview(now, plan), log.id == source,
      !review.revealed || review.canCompare,
      review.verdict == nil
        || (log.review?.revealed == true && BookReview.choices.contains(review.verdict ?? "")),
      log.review?.revealed != true || (review.revealed && review.attempt == log.review?.attempt)
    else { throw Problem.invalid }
    history[history.count - 1].review = review
  }
}

// A habit is a daily target with optional reminders. Only actual taps are logged.
enum HabitKind: String, Codable, CaseIterable, Identifiable {
  case exercise, water, movement, other
  var id: String { rawValue }
  var name: String {
    switch self {
    case .exercise: "Ejercicio"
    case .water: "Tomar agua"
    case .movement: "Pausa activa"
    case .other: "Otro hábito"
    }
  }
  var icon: String {
    switch self {
    case .exercise: "figure.run"
    case .water: "drop.fill"
    case .movement: "figure.walk"
    case .other: "leaf.fill"
    }
  }
}

struct Habit: Codable, Identifiable {
  var id = UUID()
  let kind: HabitKind
  var title: String
  var hour: Int
  var count = 1
  var interval = 120
  var notify = false
  var archived = false
  var stamps: [Date] = []

  var valid: Bool {
    !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && (1...12).contains(count)
      && (0..<1440).contains(hour) && (15...720).contains(interval)
      && hour + (count - 1) * interval < 1440
  }
  func times(_ day: Date, _ plan: Plan) -> [Date] {
    guard valid else { return [] }
    return (0..<count).compactMap { i in
      let m = hour + i * interval
      guard
        let date = plan.calendar.date(bySettingHour: m / 60, minute: m % 60, second: 0, of: day),
        plan.calendar.isDate(day, inSameDayAs: date)
      else { return nil }
      return date
    }
  }
  func marks(_ day: Date, _ plan: Plan) -> [Date] {
    let start = plan.date(day, 0)
    let end = plan.date(day, 1)
    return stamps.filter { $0 >= start && $0 < end }
  }
  func key(_ day: Date, _ plan: Plan) -> String { "habit:\(id.uuidString):\(plan.day(day))" }
  func reminders(_ now: Date, _ plan: Plan) -> [Reminder] {
    guard notify && !archived else { return [] }
    let done = marks(now, plan).count
    return (0...7).flatMap { n -> [Reminder] in
      let d = plan.date(now, n)
      return times(d, plan).dropFirst(n == 0 ? done : 0).compactMap { t in
        guard t > now, !plan.silent(t) else { return nil }
        return Reminder(key: key(d, plan), time: t, evidence: false)
      }
    }
  }
  mutating func record(_ now: Date, _ plan: Plan, undo: Bool = false) throws {
    guard !archived && valid else { throw Problem.invalid }
    let today = marks(now, plan)
    if undo {
      guard let last = today.last, let index = stamps.lastIndex(of: last) else {
        throw Problem.invalid
      }
      stamps.remove(at: index)
    } else {
      guard today.count < count, today.last.map({ now.timeIntervalSince($0) >= 0.6 }) ?? true else {
        throw Problem.invalid
      }
      stamps.append(now)
    }
  }
}

enum DaySource {
  case practice(Practice)
  case routine(Session)
  case habit(Habit)
  case goal(Goal)
}
struct DayItem: Identifiable {
  let id: String
  let source: DaySource
  let time: Date?
  let title: String
  let detail: String
  let icon: String
  var done = false
  var ongoing = false
  var missed = false
  var end: Date?
  var quickAdd = false
}

extension Journal {
  func agenda(_ now: Date) -> [DayItem] {
    var list = [DayItem]()
    for p in coach.practices ?? [] where !p.archived {
      let done = p.done(now, plan)
      let time = plan.calendar.date(
        bySettingHour: p.hour / 60, minute: p.hour % 60, second: 0, of: now)
      var detail: String
      if done {
        detail =
          p.kind == .reading
          ? "Leíste \(p.history.last?.duration ?? p.duration) min · Ver registro"
          : "Guardaste tus tres momentos"
      } else if let end = p.until {
        detail = end > now ? "Leyendo" : "Terminó el tiempo · Cuéntame qué leíste"
      } else if p.pendingReview(now, plan) != nil {
        detail = "Repasar mi última lectura"
      } else if p.kind == .reading {
        detail = "Leer \(proposedMinutes(p, at: now)) min"
      } else {
        detail = "\(p.day == plan.day(now) ? p.notes.distinct : 0) de 3 momentos"
      }
      list.append(
        DayItem(
          id: p.id.uuidString, source: .practice(p), time: time, title: p.title,
          detail: detail, icon: p.kind.icon, done: done,
          ongoing: p.until != nil || p.day == plan.day(now), end: p.until))
    }
    for r in today(now) {
      let started = r.closed == nil && (r.count > 0 || r.beganEarly != nil)
      let missed =
        r.closed != nil && r.closed != .complete || (pause?.session != r.id && earlier(r, at: now))
      let detail = missed && r.closed == nil ? (started ? "Parcial" : "Sin registro") : r.label(now)
      list.append(
        DayItem(
          id: r.id, source: .routine(r), time: r.start, title: r.name,
          detail: "\(detail) · \(r.count)/\(r.steps.count) pasos",
          icon: plan.calendar.component(.hour, from: r.start) < 15 ? "sun.max" : "moon.stars",
          done: r.closed == .complete, ongoing: started, missed: missed,
          end: pause?.session == r.id ? pause?.end : nil))
    }
    for h in habits ?? [] where !h.archived {
      let stamps = h.marks(now, plan)
      let n = stamps.count
      let done = n >= h.count
      let times = h.times(now, plan)
      let time = done ? stamps.last : times.dropFirst(n).first
      let detail =
        h.count == 1 ? (done ? "Lo hiciste" : "Todos los días") : "\(n) de \(h.count) hoy"
      list.append(
        DayItem(
          id: h.id.uuidString, source: .habit(h), time: time, title: h.title,
          detail: detail, icon: h.kind.icon, done: done, quickAdd: !done))
    }
    for g in coach.goals where !g.step.isEmpty {
      let done = g.done(now, plan)
      if done && g.wins.last.map({ plan.day($0) }) != plan.day(now) { continue }
      let active = coach.focus?.goal == g.id
      list.append(
        DayItem(
          id: g.id.uuidString, source: .goal(g), time: nil, title: g.title,
          detail: done ? "Paso logrado" : g.step, icon: "scope", done: done, ongoing: active,
          end: active ? coach.focus?.until : nil))
    }
    return list.sorted { ($0.time ?? .distantFuture) < ($1.time ?? .distantFuture) }
  }

  func currentHabit(_ key: String, _ now: Date) -> Habit? {
    (habits ?? []).first {
      !$0.archived && $0.notify && $0.key(now, plan) == key && $0.marks(now, plan).count < $0.count
    }
  }
}

struct DiaryEntry: Identifiable {
  let id: String
  let at: Date
  let icon: String
  let title: String
  let detail: String
  var log: PracticeLog?
  var practice: Practice?
  var hiddenForRecall = false
}

extension Journal {
  func entries(on date: Date, now: Date) -> [DiaryEntry] {
    let stamp = plan.day(date)
    var items = [DiaryEntry]()
    for p in coach.practices ?? [] {
      for part in p.partials ?? [] where plan.day(part.started) == stamp {
        let seconds = max(0, Int(part.stopped.timeIntervalSince(part.started)))
        let suffix = part.marker.isEmpty ? "" : " · " + part.marker
        items.append(
          DiaryEntry(
            id: part.id.uuidString, at: part.stopped, icon: "bookmark", title: p.title,
            detail: "Parcial · \(seconds/60) min \(seconds%60) s" + suffix,
            practice: p.archived ? nil : p))
      }
      for log in p.history where log.id == stamp {
        let hidden = p.pendingReview(now, plan)?.id == log.id && log.review?.revealed != true
        items.append(
          DiaryEntry(
            id: p.id.uuidString, at: log.completed, icon: p.kind.icon,
            title: p.title,
            detail: p.kind == .reading ? "Lectura · \(log.duration) min" : "Tres cosas buenas",
            log: hidden ? nil : log, practice: p, hiddenForRecall: hidden))
      }
      if !p.archived, p.day == stamp, !p.done(date, plan), let end = p.until {
        items.append(
          DiaryEntry(
            id: p.id.uuidString, at: end.addingTimeInterval(-Double(p.duration) * 60),
            icon: p.kind.icon, title: p.title,
            detail: end > now ? "Lectura en curso" : "Tiempo terminado · Falta tu reflexión",
            practice: p))
      }
    }
    for h in habits ?? [] {
      let times = h.marks(date, plan)
      if let last = times.last {
        items.append(
          DiaryEntry(
            id: h.id.uuidString, at: last, icon: h.kind.icon, title: h.title,
            detail: times.count == 1
              ? "1 registro"
              : "\(times.count) registros · " + times.map(plan.clock).joined(separator: ", ")))
      }
    }
    for r in today(date) where r.closed == .complete || r.count > 0 {
      items.append(
        DiaryEntry(
          id: r.id, at: r.events.last?.at ?? r.start, icon: "checklist", title: r.name,
          detail: r.closed == .complete
            ? "Rutina completada" : "\(r.count) de \(r.steps.count) pasos"))
    }
    for g in coach.goals {
      for win in g.wins where plan.calendar.isDate(win, inSameDayAs: date) {
        items.append(
          DiaryEntry(
            id: g.id.uuidString + String(win.timeIntervalSince1970), at: win, icon: "scope",
            title: g.title, detail: "Paso logrado"))
      }
    }
    return items.sorted { $0.at > $1.at }
  }
}

// MARK: - Private follow-ups and creator preferences
struct CheckIn: Codable, Identifiable {
  var id = UUID()
  var source: String
  var text = ""
  var due: String
  var response = ""
  var answered: String?
  func isDue(_ day: String) -> Bool { answered == nil && due <= day }
}

enum ScriptStyle: String, Codable, CaseIterable {
  case tutorial = "Tutorial"
  case story = "Historia"
  case question = "Pregunta"
  var guide: String {
    switch self {
    case .tutorial: return "Enseña una acción que alguien pueda probar hoy."
    case .story: return "Cuenta un obstáculo, una decisión y una lección."
    case .question: return "Abre con una duda y explica una forma de resolverla."
    }
  }
  func outline(_ text: String) -> String {
    switch self {
    case .tutorial:
      return
        "¿Quieres probar algo distinto hoy?\n\n\(text)\n\nElige un paso de esta idea y pruébalo una vez. ¿Qué cambiarías para hacerlo más fácil?"
    case .story:
      return
        "Hay una idea que quiero compartir contigo.\n\n\(text)\n\nPiensa en la última vez que te pasó algo parecido. ¿Qué harías hoy?"
    case .question:
      return
        "¿Qué harías en esta situación?\n\n\(text)\n\n¿Qué paso pequeño podrías probar ahora mismo? Cuéntame tu ejemplo."
    }
  }
}
enum ScriptEdit: String, Codable, CaseIterable {
  case shorter = "Más breve"
  case example = "Con ejemplo"
  case action = "Cierre práctico"
  var instruction: String {
    switch self {
    case .shorter: return "Ve al punto. Máximo ocho palabras por frase."
    case .example:
      return "Cierra con un ejemplo hipotético cotidiano y concreto en segunda persona."
    case .action: return "Termina con una instrucción concreta que se pueda probar en un minuto."
    }
  }
  func apply(to seed: String, style: ScriptStyle) -> String {
    switch self {
    case .shorter: return seed + "\n\n¿Lo probarías hoy?"
    case .example:
      return style.outline(
        seed + "\n\nPor ejemplo, imagina que [describe una situación real y un paso sencillo].")
    case .action: return seed + "\n\nDedícale un minuto hoy. Elige el primer paso y anota qué pasó."
    }
  }
}
struct ScriptDraft: Codable, Identifiable {
  var improvement: ScriptEdit?
  var id = UUID()
  var source: String
  var seed = ""
  var audience = ""
  var style: ScriptStyle
  var body = ""
  var generated = false
  var useful: Bool?
  var published: Date?
  var helped: Bool?
  var editAt: Date?
  var feedbackAt: Date?
  var signal: Double? {
    guard useful != nil || published != nil else { return nil }
    let author: Double = useful.map { $0 ? 1 : -1 } ?? 0
    let reception: Double = published == nil ? 0 : (helped.map { $0 ? 2 : -2 } ?? 0)
    return author + reception + (published == nil ? 0 : 0.5)
  }
}
struct CompanionData: Codable {
  var social: SocialData?
  var memories = [CheckIn]()
  var drafts = [ScriptDraft]()
  var weeklyTarget = 2
  var learningSince: Date?
  var useActivity = false
  func next(_ day: String) -> CheckIn? {
    memories.filter { $0.isDue(day) }.min { $0.due < $1.due }
  }
  var signals: [ScriptDraft] {
    Array(
      drafts.filter {
        ($0.feedbackAt ?? .distantPast) > (learningSince ?? .distantPast) && $0.signal != nil
      }.sorted { ($0.feedbackAt ?? .distantPast) > ($1.feedbackAt ?? .distantPast) }.prefix(20))
  }
  // Smooth sparse results and discount older observations. Each draft votes once.
  func score(_ style: ScriptStyle) -> Double {
    var total = 0.0
    var weight = 2.0
    for (rank, draft) in signals.enumerated() where draft.style == style {
      let w = 1.0 / (1 + Double(rank) / 6)
      total += w * (draft.signal ?? 0)
      weight += w
    }
    return total / weight
  }
  var adjustment: ScriptEdit? {
    let edits = drafts.filter {
      $0.improvement != nil && ($0.editAt ?? .distantPast) > (learningSince ?? .distantPast)
    }
    .sorted { ($0.editAt ?? .distantPast) > ($1.editAt ?? .distantPast) }.prefix(10)
    let values = edits.compactMap(\.improvement)
    var scores = [ScriptEdit: Double]()
    for (i, value) in values.enumerated() { scores[value, default: 0] += 1 / (1 + Double(i) / 3) }
    return values.max { scores[$0, default: 0] < scores[$1, default: 0] }
  }
  var preferred: ScriptStyle {
    ScriptStyle.allCases.max { score($0) < score($1) } ?? .tutorial
  }
  func publications(_ now: Date, _ plan: Plan) -> Int {
    drafts.compactMap(\.published).filter { $0 >= plan.date(now, -6) && $0 <= now }.count
  }
  mutating func save(_ draft: ScriptDraft, at now: Date) {
    var next = draft
    if next.published == nil { next.helped = nil }
    let old = drafts.first { $0.id == next.id }
    let changed =
      old?.useful != next.useful || old?.published != next.published || old?.helped != next.helped
      || old?.style != next.style
    next.feedbackAt =
      changed && next.signal != nil ? now : old?.feedbackAt
    next.editAt = old?.improvement != next.improvement ? now : old?.editAt
    drafts.removeAll { $0.id == draft.id }
    drafts.insert(next, at: 0)
  }
}

extension Journal {
  var companionData: CompanionData { companion ?? CompanionData() }
  // Only aggregate counts. Never read a diary, treatment, photo or activity title here.
  func creativePrompts(_ now: Date) -> [String] {
    guard companionData.useActivity else { return [] }
    let start = plan.date(now, -6)
    let books = (coach.practices ?? []).filter { $0.kind == .reading }
    let reads = books.flatMap(\.history).filter { $0.completed >= start && $0.completed <= now }
      .count
    let habitsDone = (habits ?? []).flatMap(\.stamps).filter { $0 >= start && $0 <= now }.count
    let steps = coach.goals.flatMap(\.wins).filter { $0 >= start && $0 <= now }.count
    var topics = [String]()
    if reads > 0 {
      topics.append(
        "¿Qué idea de tus lecturas podrías enseñar con un ejemplo? · \(reads) "
          + (reads == 1 ? "sesión" : "sesiones"))
    }
    if steps > 0 {
      topics.append(
        "¿Qué primer paso ayudó a destrabar una meta? · \(steps) "
          + (steps == 1 ? "avance" : "avances"))
    }
    if habitsDone > 0 {
      topics.append(
        "¿Qué te ayuda a repetir un hábito en días difíciles? · \(habitsDone) "
          + (habitsDone == 1 ? "registro" : "registros"))
    }
    return topics
  }
}

// MARK: - Social feedback
// Links must be confirmed by the author. No names, captions or comments.
enum SocialNetwork: String, Codable, CaseIterable { case instagram, tiktok }
struct SocialPost: Hashable, Codable {
  let network: SocialNetwork
  let account: String
  let video: String
}
struct SocialSample: Codable {
  let post: SocialPost
  let published: Date
  let captured: Date
  let views: Int
  let shares: Int?
  let saves: Int?
}
enum SocialMeasure: String, Codable {
  case shares = "compartidos"
  case saves = "guardados"
}
struct StyleResult {
  let style: ScriptStyle
  let videos: Int
  let medianPerThousand: Double
}

extension CompanionData {
  // Compare one account and a single metric at a similar publication age.
  func socialEvidence(
    network: SocialNetwork, account: String, measure: SocialMeasure,
    links: [SocialPost: UUID], samples: [SocialSample], now: Date
  ) -> [StyleResult] {
    let scripts = drafts.filter { $0.published != nil }
    var chosen = [SocialPost: SocialSample]()
    let day: TimeInterval = 86400
    for row in samples {
      let post = row.post
      guard post.network == network, post.account == account, !account.isEmpty, !post.video.isEmpty,
        links[post] != nil, row.captured <= now, row.published > (learningSince ?? .distantPast),
        now.timeIntervalSince(row.published) <= 90 * day,
        (7 * day...8 * day).contains(row.captured.timeIntervalSince(row.published)),
        row.captured > (chosen[post]?.captured ?? .distantPast)
      else { continue }
      chosen[post] = row
    }
    var rates = [ScriptStyle: [Double]]()
    // One vote per script even when the same clip was published twice.
    var seen = Set<UUID>()
    for row in chosen.values.sorted(by: {
      $0.captured == $1.captured ? $0.post.video < $1.post.video : $0.captured > $1.captured
    }) {
      guard row.views >= 100,
        let actions = measure == .shares ? row.shares : row.saves, actions >= 0,
        let id = links[row.post], let draft = scripts.first(where: { $0.id == id }),
        seen.insert(id).inserted
      else { continue }
      rates[draft.style, default: []].append(1000 * Double(actions) / Double(row.views))
    }
    return ScriptStyle.allCases.compactMap { style in
      guard let values = rates[style]?.sorted(), values.count >= 3 else { return nil }
      let mid = (values[(values.count - 1) / 2] + values[values.count / 2]) / 2
      return StyleResult(style: style, videos: values.count, medianPerThousand: mid)
    }.sorted { $0.medianPerThousand > $1.medianPerThousand }
  }
}

extension Array where Element == StyleResult {
  var experiment: ScriptStyle? {
    guard count > 1, self[0].medianPerThousand > self[1].medianPerThousand else { return nil }
    return self[0].style
  }
}

extension SocialNetwork {
  var name: String { self == .instagram ? "Instagram" : "TikTok" }
}
struct SocialConnection: Codable {
  let network: SocialNetwork
  let session: String
  let account: String
  var refreshed: Date?
}
struct VideoRow: Codable, Identifiable {
  var id: SocialPost { current.post }
  var current: SocialSample
  var week: SocialSample?
  var url: URL?
  var script: UUID?
  var isManual: Bool { id.account == "manual" }
}
struct SocialData: Codable {
  var origin: String?
  var connections = [SocialConnection]()
  var rows = [VideoRow]()
  var network: SocialNetwork = .instagram
  var measure: SocialMeasure = .shares
  func connection(_ n: SocialNetwork) -> SocialConnection? { connections.first { $0.network == n } }
  func account(_ n: SocialNetwork) -> String { connection(n)?.account ?? "manual" }
  var visible: [VideoRow] {
    rows.filter { $0.id.network == network && $0.id.account == account(network) }.sorted {
      $0.current.published > $1.current.published
    }
  }
  mutating func disconnect(_ n: SocialNetwork) {
    connections.removeAll { $0.network == n }
    rows.removeAll { $0.id.network == n && !$0.isManual }
  }
  mutating func record(_ sample: SocialSample, url: URL? = nil, script: UUID? = nil) throws {
    let post = sample.post
    guard !post.video.isEmpty, post.account == account(post.network),
      sample.published <= sample.captured,
      sample.views >= 0, (sample.shares ?? 0) >= 0, (sample.saves ?? 0) >= 0
    else { throw Problem.invalid }
    var row = rows.first { $0.id == post } ?? VideoRow(current: sample)
    guard row.current.captured <= sample.captured else { return }
    row.current = sample
    if let url { row.url = url }
    if let script { row.script = script }
    if (604800...691200).contains(sample.captured.timeIntervalSince(sample.published)) {
      row.week = sample
    }
    rows.removeAll { $0.id == post }
    rows.append(row)
  }
}
extension CompanionData {
  func evidence(_ now: Date) -> [StyleResult] {
    guard let social else { return [] }
    var links = [SocialPost: UUID]()
    for row in social.visible { links[row.id] = row.script }
    return socialEvidence(
      network: social.network, account: social.account(social.network), measure: social.measure,
      links: links, samples: social.visible.compactMap(\.week), now: now)
  }
  func recommended(_ now: Date) -> ScriptStyle {
    evidence(now).experiment ?? preferred
  }
}

// MARK: - Weekly choices and bounded, reversible experiments
struct WeekChoice: Codable, Equatable {
  let target: String
  let week: String
  let cue: String
  let routine: String?
  let selected: Date
  var handled: String?
}
struct PartialReading: Codable, Equatable, Identifiable {
  let id: UUID
  let started: Date
  let stopped: Date
  let marker: String
  // Older records only have elapsed time. Never infer the selected timer from it.
  var plannedMinutes: Int?
}
struct ReadingTrial: Codable, Equatable {
  let book: UUID
  let start: Date
  var minutes: Int
  var until: Date
}
struct ReadingScore: Equatable {
  var closed = 0
  var partial = 0
  var pending = 0
  var unknownDuration = 0
  var total: Int { closed + partial + pending }
  var label: String {
    total == 0 ? "Sin inicios registrados" : "\(closed) de \(total) lecturas con reflexión"
  }
}
extension Plan {
  func monday(_ date: Date) -> String {
    day(self.date(date, -((calendar.component(.weekday, from: date) + 5) % 7)))
  }
}
extension DayItem {
  var canPin: Bool {
    switch source {
    case .routine: return false
    case .goal(let g): return g.daily || !done
    default: return true
    }
  }
}
extension Practice {
  func score(from: Date, to: Date, plan: Plan, minutes: Int? = nil) -> ReadingScore {
    var result = ReadingScore()
    guard kind == .reading, from < to else { return result }
    let window = from..<to
    for log in history where window.contains(log.started ?? log.completed) {
      if minutes == nil || minutes == log.duration { result.closed += 1 }
    }
    for entry in partials ?? [] where window.contains(entry.started) {
      if minutes == nil || entry.plannedMinutes == minutes {
        result.partial += 1
      } else if entry.plannedMinutes == nil {
        result.unknownDuration += 1
      }
    }
    if let end = until, minutes == nil || minutes == duration {
      if window.contains(end.addingTimeInterval(-60 * Double(duration))) { result.pending = 1 }
    }
    return result
  }
  var lastMarker: String? {
    if let recent = partials?.last, recent.stopped > (history.last?.completed ?? .distantPast),
      !recent.marker.isEmpty
    {
      return recent.marker
    }
    return history.last?.notes.bookmark
  }
  mutating func interrupt(at now: Date, marker: String) throws {
    guard kind == .reading, let end = until, now < end else { throw Problem.invalid }
    let start = end.addingTimeInterval(-60 * Double(duration))
    guard now >= start else { throw Problem.invalid }
    let record = PartialReading(
      id: UUID(), started: start, stopped: now,
      marker: String(marker.trimmingCharacters(in: .whitespacesAndNewlines).prefix(140)),
      plannedMinutes: duration)
    partials = (partials ?? []) + [record]
    until = nil
    day = nil
    notes = PracticeNotes()
    duration = regularMinutes ?? duration
    regularMinutes = nil
  }
  func briefReturn(_ now: Date, _ plan: Plan) -> Bool {
    guard kind == .reading, !archived, until == nil, !done(now, plan) else { return false }
    if let recent = partials?.last, recent.stopped > (history.last?.completed ?? .distantPast) {
      return true
    }
    return history.last.map { $0.id <= plan.day(plan.date(now, -3)) } ?? false
  }
}
extension Journal {
  func pinned(_ now: Date) -> DayItem? {
    guard let choice = coaching?.weekChoice, choice.week == plan.monday(now) else { return nil }
    return agenda(now).first { $0.id == choice.target }
  }
  mutating func pin(_ target: String, cue: String, routine: String?, at now: Date) throws {
    guard let item = agenda(now).first(where: { $0.id == target && $0.canPin }) else {
      throw Problem.invalid
    }
    if let routine {
      guard case .practice(let p) = item.source, p.kind == .reading,
        plan.plans.contains(where: { $0.id == routine && !$0.paused })
      else { throw Problem.invalid }
    }
    var c = coach
    c.weekChoice = WeekChoice(
      target: target, week: plan.monday(now),
      cue: String(cue.trimmingCharacters(in: .whitespacesAndNewlines).prefix(100)),
      routine: routine, selected: now)
    coaching = c
  }
  func readingOffer(_ now: Date) -> (String, Practice)? {
    guard let item = pinned(now), !item.done, !item.ongoing, case .practice(let p) = item.source,
      p.kind == .reading, let choice = coach.weekChoice, let routine = choice.routine,
      let session = today(now).first(where: {
        $0.id == routine + "/" + plan.day(now) && $0.closed == .complete
      }),
      let finished = session.events.last?.at, finished >= choice.selected, finished <= now,
      choice.handled != session.id
    else { return nil }
    return (session.id, p)
  }
  func proposedMinutes(_ p: Practice, at now: Date) -> Int {
    if let trial = coach.trial, trial.book == p.id, trial.start <= now, now < trial.until {
      return trial.minutes
    }
    return p.duration
  }
  mutating func adoptTrial(at now: Date) throws {
    guard let trial = coach.trial, trial.until <= now, (1...180).contains(trial.minutes),
      let index = coach.practices?.firstIndex(where: {
        $0.id == trial.book && $0.kind == .reading && !$0.archived && $0.until == nil
      })
    else { throw Problem.invalid }
    coaching?.practices?[index].duration = trial.minutes
    coaching?.trial = nil
    coaching?.declinedDay = plan.day(now)
  }
  mutating func startTrial(_ id: UUID, minutes: Int, at now: Date) throws {
    guard (1...180).contains(minutes),
      let book = coach.practices?.first(where: {
        $0.id == id && !$0.archived && $0.kind == .reading
      }),
      book.until == nil, coach.trial == nil
    else { throw Problem.invalid }
    coaching?.trial = ReadingTrial(
      book: id, start: now, minutes: minutes,
      until: plan.calendar.date(byAdding: .day, value: 7, to: now)!)
    coaching?.declinedDay = nil
  }
}

// A conversation is private to this profile and device. Only the latest proposal is actionable.
struct CoachTurn: Codable, Identifiable {
  var id = UUID()
  var date = Date()
  var question: String
  var answer: String
  var topic: HabitKind?
  var proposal: Habit?
  var markID: UUID?
  var openID: UUID?
  var generated = false
}

extension Journal {
  var chat: [CoachTurn] { conversation ?? [] }
  mutating func appendTurn(_ turn: CoachTurn) {
    conversation = Array((chat + [turn]).suffix(40))
  }
}

extension Journal {
  func actionableHabit(_ key: String, delivered: Date, now: Date) -> Habit? {
    guard alerts, plan.day(delivered) == plan.day(now), delivered <= now,
      let habit = currentHabit(key, now), [.water, .movement].contains(habit.kind),
      !habit.stamps.contains(where: { $0 >= delivered })
    else { return nil }
    return habit
  }
}
