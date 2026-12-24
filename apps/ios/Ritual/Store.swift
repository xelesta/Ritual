import SwiftUI
import UserNotifications

final class Notifications: NSObject, UNUserNotificationCenterDelegate {
  static let shared = Notifications()
  static let testing = ProcessInfo.processInfo.environment["RITUAL_TEST_NOTICE"] == "1"
  static func report(_ line: String) {
    guard testing else { return }
    FileHandle.standardError.write(Data(("RITUAL_NOTICE " + line + "\n").utf8))
  }
  let center = UNUserNotificationCenter.current()
  func start() {
    center.delegate = self
    let actions = [
      UNNotificationAction(identifier: "open", title: "Empezar ahora", options: .foreground),
      UNNotificationAction(identifier: "later", title: "Posponer 10 min", options: .foreground),
      UNNotificationAction(identifier: "arrival", title: "Al llegar a casa", options: .foreground),
      UNNotificationAction(identifier: "skip", title: "Hoy no puedo", options: .foreground),
    ]
    center.setNotificationCategories([
      UNNotificationCategory(
        identifier: "water",
        actions: [
          UNNotificationAction(
            identifier: "markHabit", title: "Ya tomé agua", options: [.authenticationRequired])
        ], intentIdentifiers: []),
      UNNotificationCategory(
        identifier: "movement",
        actions: [
          UNNotificationAction(
            identifier: "markHabit", title: "Ya hice la pausa", options: [.authenticationRequired])
        ], intentIdentifiers: []),
      UNNotificationCategory(
        identifier: "practice",
        actions: [
          UNNotificationAction(identifier: "beginPractice", title: "Iniciar", options: .foreground)
        ], intentIdentifiers: []),
      UNNotificationCategory(
        identifier: "recall",
        actions: [
          UNNotificationAction(identifier: "reflect", title: "Responder", options: .foreground)
        ], intentIdentifiers: []),
      UNNotificationCategory(
        identifier: "resume",
        actions: [
          UNNotificationAction(identifier: "resume", title: "Continuar", options: .foreground)
        ], intentIdentifiers: []),
      UNNotificationCategory(identifier: "routine", actions: actions, intentIdentifiers: []),
    ])
  }
  func userNotificationCenter(
    _ center: UNUserNotificationCenter, willPresent notification: UNNotification
  ) async -> UNNotificationPresentationOptions {
    if notification.request.identifier == "test" { Self.report("foreground-received") }
    return [.banner, .list, .sound]
  }
  func userNotificationCenter(
    _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
  ) async {
    let id = response.notification.request.content.userInfo["key"] as? String
    if id == "test" { Self.report("opened") }
    let later = response.actionIdentifier == "later"
    let action = response.actionIdentifier
    let arrival = response.notification.request.content.userInfo["arrival"] as? Bool == true
    await MainActor.run {
      let store = Store.shared
      if let text = response.notification.request.content.userInfo["resume"] as? String,
        let url = URL(string: text)
      {
        store.openTimer(url)
        return
      }
      if action == "markHabit", let id {
        store.refresh()
        if let h = store.journal?.actionableHabit(
          id, delivered: response.notification.date, now: Date())
        {
          store.mark(h.id)
          store.alerts.center.removeDeliveredNotifications(withIdentifiers: [
            response.notification.request.identifier
          ])
        }
        return
      }
      if arrival, var j = store.journal {
        if j.arrivalSession == id {
          j.arrivalSession = nil
          store.commit(j)
        }
        if !j.rows.contains(where: { $0.id == id && $0.active(Date()) }) {
          store.refresh()
          store.tab = 0
          return
        }
      }
      if let id, id.hasPrefix("practice:") {
        store.openPractice(id, start: action == "beginPractice")
        return
      }
      store.open(id, later)
      if let id, store.journal?.rows.contains(where: { $0.id == id && $0.active(Date()) }) == true {
        if action == "skip" { store.skipPrompt = id }
        if action == "arrival" { store.arrivalPrompt = id }
      }
    }
    if action == "markHabit" { await Store.shared.syncTask?.value }
  }
  func request(_ item: Reminder, link: URL? = nil, habit: HabitKind? = nil) -> UNNotificationRequest
  {
    let c = UNMutableNotificationContent()
    c.title = "Ritual"
    c.sound = .default
    c.userInfo = ["key": item.key]
    if let link { c.userInfo["resume"] = link.absoluteString }
    c.body =
      item.key == "test"
      ? "Este es tu aviso de prueba."
      : item.evidence ? "Solo falta guardar tu foto" : "Tienes una rutina pendiente"
    if item.key.hasPrefix("habit:") {
      switch habit {
      case .water:
        c.categoryIdentifier = "water"
        c.body = "¿Ya tomaste agua? Puedes registrarlo aquí."
      case .movement:
        c.categoryIdentifier = "movement"
        c.body = "¿Hacemos una pausa para estirarnos?"
      default: c.body = "Es hora de tu hábito. ¿Lo hacemos?"
      }
    }
    if item.key.hasPrefix("refill-") { c.body = "Revisa la reposición de tu neceser." }
    if item.key.hasPrefix("focus-") { c.body = "Terminó tu tiempo de enfoque. ¿Cómo te fue?" }
    if item.key.hasPrefix("practice:") {
      c.categoryIdentifier = "practice"
      if item.key.hasPrefix("practice:review:") {
        c.body = "¿Qué recuerdas de tu última lectura?"
        c.categoryIdentifier = "recall"
      } else if item.key.hasPrefix("practice:end:") {
        c.body = "Terminó tu lectura. ¿Qué entendiste?"
        c.categoryIdentifier = "recall"
      } else {
        c.body =
          item.key.hasPrefix("practice:reading:")
          ? "Es hora de leer. ¿Empezamos?" : "¿Qué tres cosas buenas te pasaron hoy?"
      }
    }
    if item.key == "pause" {
      c.body = "Terminó tu pausa."
      c.categoryIdentifier = "resume"
    }
    if item.key.contains("/") { c.categoryIdentifier = "routine" }
    let version = item.key.hasPrefix("habit:") ? "v2-" : ""
    let id =
      item.key == "test"
      ? "test" : "\(version)\(item.key):\(Int(item.time.timeIntervalSince1970)):\(item.evidence)"
    return UNNotificationRequest(
      identifier: id, content: c,
      trigger: UNTimeIntervalNotificationTrigger(
        timeInterval: max(1, item.time.timeIntervalSinceNow), repeats: false))
  }
}
@MainActor @Observable final class Store {
  static var shared: Store { ProfileRouter.shared.active }
  let second: Bool
  var retired = false
  var journal: Journal?
  var published: [Glance]?
  let live = LiveTimers()
  var showBag = false
  var showShopping = false
  var shoppingScheduled = false
  var showCoach = false
  var showChat = false
  var voiceQuestion: String?
  var practiceOpen: Practice?
  var habitOpen: Habit?
  var diaryDate: Date?
  var skipPrompt: String?
  var arrivalPrompt: String?
  var homePoint: HomePoint?
  var portrait: UIImage?

  private func loadPortrait(_ storage: Storage) {
    do {
      if let saved = try storage.read("portrait") { portrait = UIImage(data: saved) }
      let file = storage.portraitImport
      guard FileManager.default.fileExists(atPath: file.path) else { return }
      let data = try Data(contentsOf: file)
      guard let image = UIImage(data: data) else { throw Problem.unavailable }
      try storage.put("portrait", data)
      if var next = journal {
        next.guideStyle = .personal
        try storage.save(next)
        journal = next
      } else {
        try storage.db.save()
      }
      portrait = image
      try FileManager.default.removeItem(at: file)
    } catch {
      storage.db.rollback()
      self.error = "No se pudo completar la importación de tu avatar."
    }
  }
  var db: Storage?
  var now = Date()
  var error: String?
  var tab = 0
  var route: String?
  var status = "Avisos desactivados"
  var testStatus = ""
  var scheduled = [Reminder]()
  var canAlert: Bool?
  var canHearNotice = false
  let sounds = TimerSounds()
  var syncTask: Task<Void, Never>?
  var lastRingingLink: URL?
  var lastAction = Date.distantPast
  let alerts = Notifications.shared
  init(second: Bool = false, storage provided: Storage? = nil) {
    self.second = second
    do {
      let storage = try provided ?? Storage(second: second)
      db = storage
      if let data = try? storage.read("home-point") {
        homePoint = try? JSONDecoder().decode(HomePoint.self, from: data)
      }
      if let data = try storage.read("state") {
        journal = try JSONDecoder().decode(Journal.self, from: data)
      }
      #if targetEnvironment(simulator)
        if !second, ProcessInfo.processInfo.arguments.contains("-preview"), journal == nil {
          let afternoon = ProcessInfo.processInfo.arguments.contains("-afternoon")
          let p = Plan(
            name: "Sofía", zone: "America/Hermosillo",
            plans: [
              Routine(
                name: "Mañana", time: afternoon ? "07:30" : "00:00",
                steps: [
                  Product(name: "Limpieza suave", how: "Lava tu rostro con agua tibia."),
                  Product(name: "Hidratante", how: "Distribuye la crema sobre el rostro."),
                  Product(name: "Protector solar", how: "Aplica el protector."),
                ]),
              Routine(
                name: "Noche", time: afternoon ? "21:30" : "23:59", photo: true,
                steps: [Product(name: "Limpieza", how: "Lava tu rostro.")]),
            ])
          var j = Journal(plan: p)
          if ProcessInfo.processInfo.arguments.contains("-yesterday") {
            let when = p.date(now, -1).addingTimeInterval(36000)
            var sample = Practice(kind: .reading, title: "Viaje", hour: 1200)
            var notes = PracticeNotes()
            notes.summary = "El viajero encontró el camino observando las estrellas."
            notes.answer = "El cielo le ayudó a orientarse."
            notes.question = "¿Cómo lo hizo?"
            sample.history = [
              PracticeLog(id: p.day(when), completed: when, duration: 10, notes: notes)
            ]
            j.coaching = Coaching(practices: [sample])
          }
          if ProcessInfo.processInfo.arguments.contains("-alarm-route"),
            let test = ProcessInfo.processInfo.environment["TEST_PROFILE"],
            UUID(uuidString: test) != nil
          {
            if ProcessInfo.processInfo.arguments.contains("-idea-expiry") { j.timerAlarms = false }
            // Enter a real one-minute session with 16 seconds remaining.
            var sample = Practice(kind: .reading, title: "Costa", hour: 1200)
            try sample.begin(at: now.addingTimeInterval(-44), plan: p, minutes: 1)
            j.coaching = Coaching(practices: [sample])
          }
          if ProcessInfo.processInfo.arguments.contains("-ideas-due") {
            var coach = j.coach
            coach.goals = [
              Goal(title: "Lectura", step: "Abrir el libro en el marcador"),
              Goal(title: "Probar un club de lectura", reviewDay: p.day(now)),
              Goal(title: "Grabar una reseña de un minuto"),
            ]
            j.coaching = coach
          }
          if ProcessInfo.processInfo.arguments.contains("-timer") {
            j.plan.plans[0].steps[1].waitMinutes = 2
          }
          if ProcessInfo.processInfo.arguments.contains("-compare") {
            j.skin = []
            for (i, name) in ["Dawn", "CareMan"].enumerated() {
              let entry = SkinEntry(
                date: now.addingTimeInterval(Double(i - 2) * 86400), hasImage: true)
              if let data = UIImage(named: name)?.pngData() {
                try storage.put(entry.key, data)
                j.skin?.append(entry)
              }
            }
          }
          j.refresh(now)
          if !afternoon { try j.rows[0].apply("step", index: 0, now: now) }
          if let id = ProcessInfo.processInfo.environment["TEST_PROFILE"],
            UUID(uuidString: id) != nil
          {
            let end = now.addingTimeInterval(18)
            if ProcessInfo.processInfo.arguments.contains("-trial-finished") {
              var book = Practice(kind: .reading, title: "Costa", hour: 1200)
              let start = p.date(now, -7)
              for (days, minutes) in [(-10, 15), (-6, 5), (-4, 2), (-2, 2)] {
                let when = p.date(now, days).addingTimeInterval(36000)
                try book.begin(at: when, plan: p, minutes: minutes)
                if days == -4 {
                  try book.interrupt(at: when.addingTimeInterval(45), marker: "Río")
                } else {
                  book.notes.summary = "El tren pasó por el valle"
                  book.notes.question = "¿Qué viste?"
                  book.notes.answer = "Una luz verde"
                  try book.complete(at: when.addingTimeInterval(Double(minutes * 60)), plan: p)
                  book.history[book.history.count - 1].review = BookReview(
                    attempt: "Recordé el tren", revealed: true, verdict: BookReview.choices[0])
                }
              }
              j.coaching = Coaching(
                trial: ReadingTrial(book: book.id, start: start, minutes: 2, until: p.date(now, 0)),
                practices: [book])
            } else if ProcessInfo.processInfo.arguments.contains("-alarm-focus") {
              let goal = Goal(title: "Escribir", step: "Abrir el cuaderno")
              j.coaching = Coaching(goals: [goal], focus: FocusBlock(goal: goal.id, until: end))
            } else if ProcessInfo.processInfo.arguments.contains("-alarm-pause") {
              j.pause = Pause(session: j.rows[0].id, start: end.addingTimeInterval(-60), end: end)
            }
          }
          try storage.save(j)
          journal = j
        }
        if ProcessInfo.processInfo.arguments.contains("-guide") { route = journal?.rows.first?.id }
        if ProcessInfo.processInfo.arguments.contains("-history") { tab = 1 }
      #endif
      journal?.linkSteps()
      journal?.migrateInventory()
      #if targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("-package"),
          ProcessInfo.processInfo.arguments.contains("-preview"),
          let step = journal?.rows.first?.steps.dropFirst().first, step.card == nil,
          let id = step.localID,
          let data = UIImage(named: "Dawn")?.jpegData(compressionQuality: 0.8)
        {
          try saveCard(ProductCard(photoID: UUID()), for: id, image: data)
        }
      #endif
      loadPortrait(storage)
      refresh()
    } catch {
      db = nil
      self.error =
        "No se pudo abrir tu registro privado. Desbloquea el iPhone y vuelve a abrir Ritual."
    }
  }
  func refresh() {
    guard !retired else { return }
    now = Date()
    guard var j = journal else { return }
    let old = j.through
    let expired = j.rows.contains { $0.closed == nil && $0.end <= now }
    j.refresh(now)
    let done = j.pause != nil && j.pendingPause(now) == nil
    if done {
      j.lastPause = j.pause
      j.pause = nil
    }
    if let id = j.arrivalSession,
      !j.alerts || !j.rows.contains(where: { $0.id == id && $0.active(now) })
    {
      j.arrivalSession = nil
    }
    if old != j.through || expired || done || j.arrivalSession != journal?.arrivalSession {
      commit(j)
    } else {
      sync()
    }
  }
  @discardableResult func commit(
    _ j: Journal?, photo: Data? = nil, skinKey: String? = nil, remove: String? = nil
  ) -> Bool {
    guard !retired else { return false }
    do {
      guard let db else { throw Problem.unavailable }
      try db.save(
        j, photo: photo, skinKey: skinKey, remove: remove,
        previousProducts: journal?.productKeys ?? [])
      let instant = Date()
      let needsPermission =
        j?.timerAlarms == nil && sounds.permission == .notDetermined
        && !(Set(j?.timerEnds(instant) ?? []).subtracting(journal?.timerEnds(instant) ?? []))
          .isEmpty
      journal = j
      if j == nil {
        portrait = nil
        homePoint = nil
      }
      now = Date()
      sync()
      if needsPermission { Task { await enableTimerSounds() } }
      return true
    } catch {
      self.error = "No se guardó el cambio. Revisa el espacio disponible y vuelve a intentar."
      return false
    }
  }
  var styleBinding: Binding<GuideStyle?> {
    Binding(
      get: { self.journal?.guideStyle },
      set: { value in
        guard var next = self.journal, let value, next.guideStyle != value else { return }
        next.guideStyle = value
        self.commit(next)
      })
  }
  func saveCard(_ card: ProductCard?, for id: UUID, image: Data?) throws {
    guard var next = journal, let db else { throw Problem.unavailable }
    if let card {
      var item = next.inventory?.first(where: { $0.id == card.stockID }) ?? Stock()
      item.card = card
      if item.card.label.isEmpty {
        item.card.label =
          next.plan.plans.flatMap(\.steps).first(where: { $0.localID == id })?.name ?? ""
      }
      try next.upsert(item)
      var linked = card
      linked.stockID = item.id
      try next.setCard(linked, for: id)
    } else {
      try next.setCard(nil, for: id)
    }
    do {
      if let image, let key = card?.key { try db.put(key, image) }
      try db.save(next, previousProducts: journal?.productKeys ?? [])
      journal = next
      sync()
    } catch {
      db.db.rollback()
      throw error
    }
  }
  func configure(_ plan: Plan, style: GuideStyle?) throws {
    try plan.validate()
    var j = journal ?? Journal(plan: plan)
    j.guideStyle = style ?? j.guideStyle
    var revised = plan
    let old = journal?.plan.plans.flatMap(\.steps) ?? []
    for r in revised.plans.indices {
      for i in revised.plans[r].steps.indices {
        let step = revised.plans[r].steps[i]
        if step.localID == nil
          || old.contains(where: { $0.localID == step.localID && $0.name != step.name })
        {
          revised.plans[r].steps[i].localID = UUID()
          revised.plans[r].steps[i].card = nil
        }
      }
    }
    if journal == nil {
      j.plan = revised
      j.refresh(Date())
    } else {
      try j.update(revised, now: Date())
    }
    let live = Set(revised.plans.flatMap(\.steps).compactMap(\.localID))
    for s in j.rows.indices where j.rows[s].closed == nil {
      for i in j.rows[s].steps.indices where !live.contains(j.rows[s].steps[i].localID ?? UUID()) {
        j.rows[s].steps[i].card = nil
      }
    }
    j.migrateInventory()
    guard commit(j) else { throw Problem.unavailable }
    tab = 0
  }
  func open(_ id: String?, _ later: Bool) {
    refresh()
    if id == "shopping" {
      route = nil
      showCoach = false
      practiceOpen = nil
      habitOpen = nil
      tab = 0
      showShopping = journal?.purchases.isEmpty == false
      return
    }
    if let id, id.hasPrefix("habit:") {
      showChat = false
      if let h = journal?.currentHabit(id, now), route == nil {
        tab = 0
        showCoach = false
        habitOpen = h
      }
      return
    }
    if id?.hasPrefix("focus-") == true {
      if route == nil {
        tab = 0
        showCoach = true
      }
      return
    }
    if id?.hasPrefix("refill-") == true {
      route = nil
      tab = 2
      showBag = true
      return
    }
    let id =
      id == "pause"
      ? (journal?.pause?.session ?? journal?.rows.first(where: { $0.active(now) })?.id) : id
    guard let id, let s = journal?.rows.first(where: { $0.id == id }) else {
      tab = id == "test" ? 3 : 0
      return
    }
    showCoach = false
    tab = 0
    route = id
    if later && s.active(now) { act(s, "later") }
  }
  func beginEarly(_ session: Session) {
    guard var j = journal else { return }
    do {
      try j.beginEarly(session.id, at: Date())
      commit(j)
    } catch {
      refresh()
      if !session.active(now) {
        self.error =
          "Revisa la rutina en curso y espera a que termine cualquier pausa antes de adelantar la siguiente."
      }
    }
  }
  func act(
    _ s: Session, _ action: String, photo: Data? = nil, skin: SkinEntry? = nil, note: String? = nil
  ) {
    guard var j = journal, let i = j.rows.firstIndex(where: { $0.id == s.id }) else { return }
    let t = Date()
    if action == "step", let pause = j.pause, pause.session == s.id, pause.end > t { return }
    if action == "step" && t.timeIntervalSince(lastAction) < 0.6 { return }
    do {
      if action == "later", j.plan.silent(t.addingTimeInterval(600)) { throw Problem.invalid }
      let hash = photo.map(Storage.digest)
      if let hash, j.rows.contains(where: { $0.hash == hash }) { throw Problem.duplicate }
      try j.rows[i].apply(action, index: s.count, now: t, digest: hash)
      if action == "step" {
        j.beginPause(after: s.count, in: j.rows[i], at: t)
      } else if j.pause?.session == s.id && action != "later" {
        j.pause = nil
      }
      if j.arrivalSession == s.id { j.arrivalSession = nil }
      if let note { j.rows[i].note = note }
      if var entry = skin {
        guard action == "finish", photo != nil else { throw Problem.invalid }
        entry.date = t
        entry.hasImage = true
        j.skin = (j.skin ?? []) + [entry]
      }
      if commit(j, photo: photo, skinKey: skin?.key) {
        lastAction = t
        if ["later", "skip", "cancel"].contains(action) { route = nil }
      }
    } catch {
      refresh()
      self.error = "La acción ya no está disponible. Revisa tu avance y el horario."
    }
  }
  func testNotice() async {
    let center = alerts.center
    let start = Date()
    let settings = await center.notificationSettings()
    Notifications.report(
      "permission=\(settings.authorizationStatus.rawValue) alerts=\(settings.alertSetting.rawValue) sound=\(settings.soundSetting.rawValue) routines=\(journal?.alerts == true)"
    )
    await permission(true)
    let pending = await center.pendingNotificationRequests()
    Notifications.report(
      "pending=\(pending.contains { $0.identifier == "test" }) routinePending=\(pending.contains { $0.content.categoryIdentifier == "routine" })"
    )
    try? await Task.sleep(for: .seconds(13))
    let delivered = await center.deliveredNotifications()
    Notifications.report(
      "inCenter=\(delivered.contains { $0.request.identifier == "test" && $0.date >= start })")
  }
  func permission(_ test: Bool) async {
    do {
      guard try await alerts.center.requestAuthorization(options: [.alert, .sound, .badge]) else {
        error = "Activa las notificaciones de Ritual iOS en Configuración."
        return
      }
      if test {
        try await alerts.center.add(
          alerts.request(
            Reminder(key: "test", time: Date().addingTimeInterval(10), evidence: false)))
        testStatus =
          await alerts.center.pendingNotificationRequests().contains { $0.identifier == "test" }
          ? "Prueba programada en 10 segundos." : "iOS no registró el aviso."
      } else if var j = journal {
        j.alerts = true
        commit(j)
      }
    } catch { self.error = "No se pudo programar el aviso." }
  }
  func sync() {
    guard !retired else { return }
    publish()
    live.reconcile(self)
    let previous = syncTask
    syncTask = Task {
      await previous?.value
      let c = alerts.center
      let snapshot = journal
      await sounds.reconcile(snapshot)
      guard let j = snapshot else {
        c.removeAllPendingNotificationRequests()
        c.removeAllDeliveredNotifications()
        shoppingScheduled = false
        scheduled = []
        return
      }
      let items = j.upcoming(Date(), alarmed: sounds.scheduled)
      let timers = j.timerEnds(Date())
      var requests = items.map { item in
        let timer = timers.first { $0.key == item.key && $0.time == item.time }
        let kind = item.key.hasPrefix("habit:") ? j.currentHabit(item.key, item.time)?.kind : nil
        return alerts.request(item, link: timer?.resumeLink, habit: kind)
      }
      let shopping = j.shoppingTime.map { time in
        let content = UNMutableNotificationContent()
        content.title = "Ritual"
        content.body = "¿Revisamos tu lista de compras?"
        content.sound = .default
        content.userInfo = ["key": "shopping"]
        let trigger = UNCalendarNotificationTrigger(dateMatching: time, repeats: true)
        let key = "shopping-\(j.plan.zone)-\(time.hour ?? 11)-\(time.minute ?? 0)"
        return UNNotificationRequest(identifier: key, content: content, trigger: trigger)
      }
      if let shopping { requests.append(shopping) }
      var wanted = Set(requests.map(\.identifier))
      if j.alerts, let key = j.arrivalSession,
        j.rows.contains(where: { $0.id == key && $0.active(Date()) })
      {
        wanted.insert("arrival-" + key)
      }
      let pending = Set(await c.pendingNotificationRequests().map(\.identifier))
      c.removePendingNotificationRequests(
        withIdentifiers: Array(pending.subtracting(wanted).subtracting(["test"])))
      let closed = Set(j.rows.filter { $0.closed != nil }.map(\.id))
      let obsolete = await c.deliveredNotifications().compactMap { n -> String? in
        let key = n.request.content.userInfo["key"] as? String ?? ""
        let staleFocus =
          key.hasPrefix("focus-") && key != j.coach.focus.map { "focus-" + $0.goal.uuidString }
        let stalePractice =
          key.hasPrefix("practice:")
          && !(j.coach.practices ?? []).contains { $0.accepts(key, now: Date(), plan: j.plan) }
        let staleHabit = key.hasPrefix("habit:") && j.currentHabit(key, Date()) == nil
        if key == "shopping" && shopping == nil { return n.request.identifier }
        return key != "test"
          && (staleHabit || !j.alerts || closed.contains(key) || staleFocus || stalePractice)
          ? n.request.identifier : nil
      }
      c.removeDeliveredNotifications(withIdentifiers: obsolete)
      do {
        for r in requests where !pending.contains(r.identifier) { try await c.add(r) }
        let ids = Set(await c.pendingNotificationRequests().map(\.identifier))
        shoppingScheduled = shopping.map { ids.contains($0.identifier) } ?? false
        scheduled = zip(items, requests).compactMap { ids.contains($1.identifier) ? $0 : nil }
        status =
          !j.alerts
          ? "Avisos desactivados"
          : scheduled.isEmpty
            ? (shoppingScheduled ? "Aviso diario de compras" : "Sin avisos programados")
            : "\(scheduled.count) avisos hasta el \(j.plan.day(scheduled.last!.time))"
        let settings = await c.notificationSettings()
        canAlert = settings.authorizationStatus == .authorized && settings.alertSetting == .enabled
        canHearNotice = canAlert == true && settings.soundSetting == .enabled
        if j.alerts && canAlert == false {
          status = "Revisa los permisos de iOS"
        }
      } catch {
        shoppingScheduled = false
        scheduled = []
        status = "Faltan avisos por programar. Vuelve a abrir Ritual."
      }
    }
  }
}
