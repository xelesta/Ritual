import Foundation

struct CoachConversation {
  let journal: Journal
  let now: Date
  var plan: Plan { journal.plan }
  private var habits: [Habit] { (journal.habits ?? []).filter { !$0.archived } }

  private static let recallPattern =
    #"\b(que (te )?(pregunte|pedi|dije|conte)|ultima pregunta|ultimo mensaje|recuerdas|te acuerdas|te (comente|mencione|conte|dije|pregunte)|como se llama (el|mi)|busca en (mi |el )?chat)\b"#

  private func recall(_ text: String) -> String {
    let ignored: Set<String> = [
      "que", "con", "por", "mis", "del", "las", "los", "sobre", "para", "era", "como", "llama",
      "nombre", "cual", "estaba", "habia", "algo", "antes", "ayer", "hoy", "acerca", "nuestro",
      "ultima", "pasado", "pasada", "estoy", "esta", "donde", "dime", "alguna", "vez", "ese", "eso",
      "esas", "cuando", "recuerdas", "acuerdas", "dije", "comenté", "comente", "mencione", "conte",
      "pregunte", "pregunta", "ultimo", "mensaje", "pedi", "busca", "chat", "haciendo",
    ]
    func tokens(_ input: String) -> Set<String> {
      let words = input.folding(
        options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "es_MX")
      )
      .split { !$0.isLetter && !$0.isNumber }.map(String.init)
      return Set(words.filter { $0.count >= 3 && !ignored.contains($0) })
    }
    let target = tokens(text)
    let date =
      text.contains("ayer")
      ? plan.day(plan.date(now, -1)) : text.contains("hoy") ? plan.day(now) : nil
    var best: CoachTurn?
    var score = -1
    for turn in journal.chat.reversed() {
      if let date, plan.day(turn.date) != date { continue }
      let message = turn.question.folding(
        options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "es_MX"))
      if message.range(of: Self.recallPattern, options: .regularExpression) != nil { continue }
      let count = target.intersection(tokens(message)).count
      if count > score && (count > 0 || target.isEmpty) {
        best = turn
        score = count
      }
    }
    guard let best else {
      return "No encontré un mensaje tuyo sobre eso en este chat. ¿Me das otra palabra para buscar?"
    }
    return "El " + plan.day(best.date) + " a las " + plan.clock(best.date) + " me dijiste «"
      + best.question + "»."
  }

  func respond(_ question: String) -> CoachTurn? {
    let text = question.folding(
      options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es_MX")
    )
    .replacingOccurrences(of: "¿", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
    let previous = journal.chat.last
    func has(_ pattern: String) -> Bool {
      text.range(of: pattern, options: .regularExpression) != nil
    }
    if has(Self.recallPattern) { return CoachTurn(question: question, answer: recall(text)) }
    if has(#"^(recuerda que |acuerdate de que |ten en cuenta que )"#) {
      return CoachTurn(
        question: question,
        answer:
          "Lo guardé en el chat. Puedes preguntarme por una palabra de ese mensaje mientras esté entre los últimos 40."
      )
    }
    if has(
      #"que (me )?(toca|sigue|tengo|hay)|(mis|que|dime las) (rutinas|habitos|recordatorios)|mi dia|agenda|rutinas de hoy|^rutinas[?]?$"#
    ) {
      let items = journal.agenda(now)
      let lines = items.map { item in
        let prefix = item.done ? "✓" : item.time.map(plan.clock) ?? "•"
        return prefix + "  " + item.title + " · " + item.detail
      }
      return CoachTurn(
        question: question,
        answer: lines.isEmpty
          ? "Tu agenda está libre. ¿Qué hábito quieres empezar?"
          : "Tu día · " + plan.day(now) + "\n" + lines.joined(separator: "\n"))
    }
    let water = has(#"\bagua\b|hidrat"#)
    let stretch = has(#"estir|levant|pausa(s)? activa|moverme|camina|descansar de la silla"#)
    if water && stretch {
      return CoachTurn(
        question: question,
        answer: "Vamos con uno a la vez. ¿Empezamos con agua o con una pausa activa?")
    }
    let cadence = has(#"\bcada\b"#) && !has(#"cada cuanto"#)
    let followUp =
      cadence || has(#"^(y |mejor |ya |a las |de |desde |cuantas |cuando |otra vez|si,? ya)"#)
    let direct: HabitKind? =
      water ? .water : stretch ? .movement : has(#"ejercicio|entrenar"#) ? .exercise : nil
    let kind = direct ?? (followUp ? previous?.topic : nil)
    let creating =
      cadence || has(#"recuerdame|avisame|pon (un )?recordatorio|programa |a las |todos los dias"#)
    guard let kind else {
      if creating {
        return CoachTurn(
          question: question,
          answer:
            "¿Para qué actividad? Puedo preparar avisos diarios de agua, pausas activas o ejercicio. Para otra actividad, toca «Otro hábito»."
        )
      }
      return nil
    }
    func reply(_ message: String) -> CoachTurn {
      CoachTurn(question: question, answer: message, topic: kind)
    }
    let existing = habits.filter { $0.kind == kind }
    if existing.count > 1 {
      return reply(
        "Hay varios hábitos de este tipo. Para evitar confundirlos, elige el que quieres en Hoy → Mi día."
      )
    }
    let current = existing.first
    let base = previous?.topic == kind ? previous?.proposal ?? current : current
    if has(#"\b(no quiero|no me|cancela|quita|deja de|borra|desactiva|elimina|deten)\b"#) {
      var turn = reply(
        current == nil
          ? "No hay un hábito activo de este tipo."
          : "En tu hábito puedes editar los avisos o archivarlo.")
      turn.openID = current?.id
      return turn
    }
    if has(#"cada cuanto|que horario|que hora me|cuando me|mis avisos"#), let current {
      var turn = reply(
        current.title + " · " + current.times(now, plan).map(plan.clock).joined(separator: " · "))
      turn.openID = current.id
      return turn
    }
    if creating || (base != nil && has(#"^(mejor |desde |de [0-9])"#)) {
      if has(
        #"lunes|martes|miercoles|jueves|viernes|sabado|domingo|entre semana|fin de semana|solo hoy|manana a las|una sola vez|en [0-9]+ (min|hora)"#
      ) {
        return reply(
          "Por ahora puedo preparar horarios diarios. ¿Qué intervalo quieres repetir todos los días?"
        )
      }
      guard let schedule = Self.schedule(text, base: base, cadence: cadence) else {
        return reply(
          "Necesito un intervalo de 15 a 720 minutos y hasta 12 avisos en el mismo día. Prueba «cada 60 minutos de 9 a 18»."
        )
      }
      var h = current ?? Habit(kind: kind, title: kind.name, hour: schedule.start)
      h.hour = schedule.start
      h.count = schedule.count
      h.interval = schedule.interval
      h.notify = true
      h.stamps = []
      var turn = reply(
        current == nil
          ? "Te propongo este horario diario. Revísalo antes de guardarlo."
          : "Ya tienes este hábito. Puedes ajustar su horario sin perder tus registros.")
      turn.answer +=
        "\n" + h.title + (h.count > 1 ? " cada \(h.interval) min" : "") + " · "
        + h.times(now, plan).map(plan.clock).joined(separator: " · ")
      turn.proposal = h
      return turn
    }
    if !has(
      #"\?|cuant|cuando|registro|llevo|ya |tome|bebi|hice|estire|tomaste|agua$|pausa activa$|estirar$"#
    ) {
      return nil
    }
    guard let h = current else {
      return reply(
        "No tienes un hábito de \(kind.name.lowercased()) activo. ¿Cada cuánto quieres que te avise?"
      )
    }
    let marks = h.marks(now, plan)
    let last = marks.last.map { " Último registro a las " + plan.clock($0) + "." } ?? ""
    var turn = reply("\(h.title) · \(marks.count) de \(h.count) registros hoy." + last)
    turn.openID = h.id
    if marks.count < h.count { turn.markID = h.id }
    return turn
  }

  // Parse only supported schedules. The preview always shows the resulting daily times.
  static func schedule(_ text: String, base: Habit?, cadence: Bool) -> (
    start: Int, count: Int, interval: Int
  )? {
    func groups(_ pattern: String) -> [String]? {
      guard let regex = try? NSRegularExpression(pattern: pattern),
        let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text))
      else { return nil }
      return (1..<match.numberOfRanges).map { i in
        Range(match.range(at: i), in: text).map { String(text[$0]) } ?? ""
      }
    }
    func hour(_ value: String) -> Int? {
      let digits = value.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
      guard let h = digits.first, h < 24, digits.count <= 2 else { return nil }
      let m = digits.count == 2 ? digits[1] : 0
      guard m < 60 else { return nil }
      if value.contains("p") || value.contains("a") {
        guard (1...12).contains(h) else { return nil }
        return (h % 12 + (value.contains("p") ? 12 : 0)) * 60 + m
      }
      return h * 60 + m
    }
    var interval = base?.interval ?? 120
    if cadence {
      guard
        let parts = groups(
          #"\bcada\s+(?:(\d{1,3}|una|dos|tres|cuatro|media)\s*)?(horas?|hrs?|h|minutos?|mins?|m)\b"#
        )
      else { return nil }
      let factor = parts[1].hasPrefix("h") ? 60 : 1
      let n = Int(parts[0]) ?? ["una": 1, "dos": 2, "tres": 3, "cuatro": 4, "": 1][parts[0]] ?? 0
      interval = parts[0] == "media" && factor == 60 ? 30 : n * factor
      guard (15...720).contains(interval) else { return nil }
    }
    let clock = #"(\d{1,2}(?::\d\d)?(?:\s*[ap]\.?\s*m\.?)?)\b"#
    var start = base?.hour ?? 540
    var end: Int?
    if let pair = groups(
      #"\b(?:de|desde)\s+(?:las?\s+)?"# + clock + #"\s+(?:a|hasta)\s+(?:las?\s+)?"# + clock)
    {
      guard let a = hour(pair[0]), let b = hour(pair[1]), b >= a else { return nil }
      start = a
      end = b
    } else if let single = groups(#"\b(?:a las|desde las|desde)\s+"# + clock) {
      guard let a = hour(single[0]) else { return nil }
      start = a
    } else if text.contains("a las") || text.contains("desde") || text.contains("hasta") {
      return nil
    }
    if end != nil && !cadence && base == nil { return nil }
    let count: Int
    if let end {
      count = (end - start) / interval + 1
    } else if cadence {
      let oldEnd =
        base.flatMap { $0.count > 1 ? $0.hour + ($0.count - 1) * $0.interval : nil } ?? 1140
      count = min(12, (max(start, oldEnd) - start) / interval + 1)
    } else {
      count = 1
    }
    guard count <= 12 else { return nil }
    return (start, count, interval)
  }
}
