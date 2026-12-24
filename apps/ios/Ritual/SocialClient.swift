import AuthenticationServices
import CryptoKit
import SwiftUI

enum SocialError: LocalizedError {
  case server, setup, callback, expired, read, account, cancelled
  var errorDescription: String? {
    switch self {
    case .server: return "Comprueba el dominio HTTPS del servicio de Ritual."
    case .setup: return "Falta configurar esta red en el servicio de Ritual."
    case .callback: return "No se validó la autorización. Intenta conectar de nuevo."
    case .expired: return "La sesión venció. Desconecta y vuelve a autorizar esta red."
    case .read:
      return
        "No se pudieron actualizar las estadísticas. Revisa tu conexión y los permisos de lectura."
    case .account: return "La respuesta corresponde a otra cuenta. No se guardaron los datos."
    case .cancelled: return "Conexión cancelada."
    }
  }
}

private final class NoRedirect: NSObject, URLSessionTaskDelegate {
  func urlSession(
    _ session: URLSession, task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
    completionHandler: @escaping (URLRequest?) -> Void
  ) { completionHandler(nil) }
}

struct SocialBatch: Decodable {
  let account: String
  let captured: Date
  let videos: [Clip]
  let skipped: Int
  struct Clip: Decodable {
    let id: String
    let url: String?
    let published: Date
    let views: Int?
    let shares: Int?
    let saves: Int?
  }
  func merge(_ connection: SocialConnection, into data: inout SocialData) throws -> Int {
    let n = connection.network
    guard account == connection.account, account != "manual",
      data.connection(n)?.session == connection.session,
      captured <= Date().addingTimeInterval(300), videos.count <= 30
    else { throw SocialError.account }
    var discarded = skipped
    for clip in videos {
      guard let views = clip.views else {
        discarded += 1
        continue
      }
      let post = SocialPost(network: n, account: account, video: clip.id)
      let link = clip.url.flatMap { URL(string: $0) }.flatMap { url -> URL? in
        guard url.scheme == "https", let host = url.host,
          [n.rawValue + ".com", "www." + n.rawValue + ".com"].contains(host), url.user == nil,
          url.password == nil
        else { return nil }
        return url
      }
      try data.record(
        SocialSample(
          post: post, published: clip.published, captured: captured, views: views,
          shares: clip.shares, saves: clip.saves), url: link)
    }
    if let i = data.connections.firstIndex(where: { $0.network == n }) {
      data.connections[i].refreshed = captured
    }
    return discarded
  }
}

@MainActor
private final class SocialPresentation: NSObject, ASWebAuthenticationPresentationContextProviding {
  let window: UIWindow
  init(_ window: UIWindow) { self.window = window }
  func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
    window
  }
}

@MainActor final class SocialClient {
  private var auth: ASWebAuthenticationSession?
  private static let session = URLSession(
    configuration: .ephemeral, delegate: NoRedirect(), delegateQueue: nil)
  static func origin(_ value: String) throws -> String {
    let s = value.trimmingCharacters(in: .whitespacesAndNewlines)
    guard let url = URLComponents(string: s), url.scheme == "https", let host = url.host,
      host.contains("."),
      url.user == nil, url.password == nil, url.port == nil, url.fragment == nil, url.query == nil,
      url.path.isEmpty || url.path == "/",
      host.range(of: "^[a-zA-Z0-9.-]+$", options: .regularExpression) != nil
    else { throw SocialError.server }
    return "https://" + host.lowercased()
  }
  private func send<T: Decodable>(
    _ base: String, _ path: String, secret: String? = nil, ticket: String? = nil
  ) async throws -> T {
    guard let url = URL(string: try Self.origin(base) + "/social/" + path) else {
      throw SocialError.server
    }
    var req = URLRequest(url: url, timeoutInterval: 50)
    if let secret {
      req.httpMethod = "POST"
      req.setValue("Bearer " + secret, forHTTPHeaderField: "Authorization")
    }
    if let ticket { req.setValue(ticket, forHTTPHeaderField: "X-Ritual-Ticket") }
    let (bytes, response) = try await Self.session.data(for: req)
    guard let http = response as? HTTPURLResponse else { throw SocialError.read }
    if http.statusCode == 401 { throw SocialError.expired }
    guard http.statusCode == 200, bytes.count < 250000 else { throw SocialError.read }
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .secondsSince1970
    return try decoder.decode(T.self, from: bytes)
  }
  func available(_ base: String) async throws -> [SocialNetwork] {
    struct Status: Decodable { let providers: [SocialNetwork] }
    let status: Status = try await send(base, "status")
    return status.providers
  }
  func connect(_ n: SocialNetwork, base: String) async throws -> SocialConnection {
    let origin = try Self.origin(base)
    guard try await available(origin).contains(n) else { throw SocialError.setup }
    let proof = SymmetricKey(size: .bits256).withUnsafeBytes {
      $0.map { String(format: "%02x", $0) }.joined()
    }
    let challenge = SHA256.hash(data: Data(proof.utf8)).map { String(format: "%02x", $0) }.joined()
    guard let url = URL(string: origin + "/social/" + n.rawValue + "/start?challenge=" + challenge)
    else { throw SocialError.server }
    guard
      let window = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
        .first(where: { $0.activationState == .foregroundActive })?.keyWindow
    else { throw SocialError.callback }
    let presenter = SocialPresentation(window)
    defer {
      auth = nil
      withExtendedLifetime(presenter) {}
    }
    let callback: URL = try await withCheckedThrowingContinuation { continuation in
      let browser = ASWebAuthenticationSession(url: url, callback: .customScheme("ritual-local")) {
        url, _ in
        if let url {
          continuation.resume(returning: url)
        } else {
          continuation.resume(throwing: SocialError.cancelled)
        }
      }
      browser.presentationContextProvider = presenter
      browser.prefersEphemeralWebBrowserSession = true
      auth = browser
      if !browser.start() { continuation.resume(throwing: SocialError.callback) }
    }
    guard let parts = URLComponents(url: callback, resolvingAgainstBaseURL: false),
      parts.scheme == "ritual-local", parts.host == "social", parts.path == "/" + n.rawValue,
      parts.queryItems?.first(where: { $0.name == "challenge" })?.value == challenge,
      let ticket = parts.queryItems?.first(where: { $0.name == "ticket" })?.value,
      ticket.range(of: "^[0-9a-f]{64}$", options: .regularExpression) != nil
    else { throw SocialError.callback }
    struct Grant: Decodable {
      let session: String
      let account: String
    }
    let grant: Grant = try await send(origin, n.rawValue + "/claim", secret: proof, ticket: ticket)
    guard grant.session.range(of: "^[0-9a-f]{64}$", options: .regularExpression) != nil,
      !grant.account.isEmpty, grant.account != "manual"
    else { throw SocialError.callback }
    return SocialConnection(network: n, session: grant.session, account: grant.account)
  }
  func videos(_ c: SocialConnection, base: String) async throws -> SocialBatch {
    try await send(base, c.network.rawValue + "/videos", secret: c.session)
  }
  func disconnect(_ c: SocialConnection, base: String) async throws {
    struct Receipt: Decodable { let removed: Bool }
    let receipt: Receipt = try await send(
      base, c.network.rawValue + "/disconnect", secret: c.session)
    if !receipt.removed { throw SocialError.read }
  }
}
