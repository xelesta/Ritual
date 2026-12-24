import Foundation

struct ShoppingNeed: Codable, Identifiable, Equatable {
  enum Reason: String, Codable, CaseIterable {
    case empty = "Se me agotó"
    case missing = "Aún no lo compro"
  }
  var id = UUID()
  let stockID: UUID?
  let stepID: UUID?
  let name: String
  var reason: Reason = .empty
  var lastSearch: ShopSearch?

  init(_ step: Product) {
    stockID = step.card?.stockID
    stepID = step.localID
    let label = step.card?.label.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    name = label.isEmpty ? step.name : label
  }

  func matches(_ other: Self) -> Bool {
    if let stockID, let second = other.stockID { return stockID == second }
    if let stepID, stepID == other.stepID { return true }
    return name.compare(other.name, options: [.caseInsensitive, .diacriticInsensitive])
      == .orderedSame
  }
}

extension Journal {
  var purchases: [ShoppingNeed] { shopping ?? [] }
  func pendingPurchase(_ item: ShoppingNeed) -> ShoppingNeed? {
    purchases.first { $0.id == item.id || $0.matches(item) }
  }
  mutating func remember(_ item: ShoppingNeed) {
    guard pendingPurchase(item) == nil else { return }
    shopping = purchases + [item]
  }
  mutating func saveResults(_ response: ShopSearch, for id: UUID) -> Bool {
    guard let index = shopping?.firstIndex(where: { $0.id == id }) else { return false }
    shopping?[index].lastSearch = response
    return true
  }
  mutating func resolve(_ id: UUID, obtained: Bool) {
    guard let item = purchases.first(where: { $0.id == id }) else { return }
    shopping = purchases.filter { $0.id != id }
    if obtained, let stock = item.stockID, let i = inventory?.firstIndex(where: { $0.id == stock })
    {
      inventory?[i].refill = nil
    }
  }

  // Use the plan's time zone even when traveling. If 11 falls in quiet hours, wait for wake.
  var shoppingTime: DateComponents? {
    guard alerts, !purchases.isEmpty else { return nil }
    var t = 11 * 60
    if plan.level == 3, let start = minutes(plan.quiet ?? "23:00"),
      let end = minutes(plan.wake ?? "06:00"),
      start < end ? (start..<end).contains(t) : start != end && (t >= start || t < end)
    {
      t = end
    }
    return DateComponents(timeZone: plan.calendar.timeZone, hour: t / 60, minute: t % 60)
  }
}

struct ShopSearch: Codable, Equatable {
  let matches: [ShopMatch]
  let query: String
  let assisted: Bool
  let input: String
  var date = Date()
}

struct ShopMatch: Codable, Identifiable, Equatable {
  let title: String
  let url: URL
  let available: Bool?
  var id: URL { url }
}

enum ProductCatalog {
  static let host = "dermapharma.mx"
  static func words(_ query: String) -> [String] {
    query.folding(
      options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "es_MX")
    )
    .split { !$0.isLetter && !$0.isNumber }.map(String.init)
  }
  static func approvedTerms(_ suggestion: String, from name: String) -> [String]? {
    let source = words(name)
    let proposed = words(suggestion)
    guard proposed.count == 2, Set(proposed).count == 2,
      proposed.allSatisfy({
        $0.count >= 2 && $0.contains(where: { $0.isLetter }) && source.contains($0)
      })
    else { return nil }
    return proposed
  }
  static func url(_ search: String, manual: Bool = false) -> URL? {
    var c = URLComponents()
    c.scheme = "https"
    c.host = host
    c.path = manual ? "/search" : "/search/suggest.json"
    c.queryItems = [URLQueryItem(name: "q", value: search)]
    if !manual {
      c.queryItems?.append(URLQueryItem(name: "resources[type]", value: "product"))
      c.queryItems?.append(URLQueryItem(name: "resources[limit]", value: "8"))
    }
    c.percentEncodedQuery = c.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
    return c.url
  }

  private struct Response: Decodable {
    struct Resources: Decodable {
      struct Results: Decodable {
        struct Listing: Decodable {
          let title: String
          let url: String
          let available: Bool?
        }
        let products: [Listing]
      }
      let results: Results
    }
    let resources: Resources
  }
  static func matches(_ data: Data, terms: [String], name: String) throws -> [ShopMatch] {
    let listings = try JSONDecoder().decode(Response.self, from: data).resources.results.products
    let desired = Set(words(name))
    var seen = Set<URL>()
    var ranked = [(ShopMatch, Int)]()
    for result in listings {
      let tokens = Set(words(result.title))
      guard !terms.isEmpty, tokens.isSuperset(of: terms), result.title.count <= 220,
        let path = result.url.split(separator: "?").first, path.hasPrefix("/products/"),
        !path.contains(".."), !path.contains("#"),
        let link = URL(string: "https://" + host + path), link.host == host,
        link.pathComponents.count == 3, seen.insert(link).inserted
      else { continue }
      let match = ShopMatch(title: result.title, url: link, available: result.available)
      ranked.append((match, desired.intersection(tokens).count))
    }
    return ranked.sorted { $0.1 > $1.1 }.prefix(4).map { $0.0 }
  }
}
