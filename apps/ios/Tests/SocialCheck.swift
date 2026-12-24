import Foundation

@main struct SocialCheck {
  static func main() throws {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let date = now.addingTimeInterval(-7 * 86400)
    var data = CompanionData()
    var links = [SocialPost: UUID]()
    var samples = [SocialSample]()
    func add(
      _ n: Int, _ style: ScriptStyle, _ count: Int?, views: Int = 1000, account: String = "a",
      network: SocialNetwork = .instagram, age: Double = 7
    ) {
      let draft = ScriptDraft(source: "demo", style: style, published: date)
      data.save(draft, at: date)
      let post = SocialPost(network: network, account: account, video: String(n))
      links[post] = draft.id
      samples.append(
        SocialSample(
          post: post, published: now.addingTimeInterval(-age * 86400), captured: now, views: views,
          shares: count, saves: nil))
    }
    func result(_ metric: SocialMeasure = .shares) -> [StyleResult] {
      data.socialEvidence(
        network: .instagram, account: "a", measure: metric, links: links, samples: samples, now: now
      )
    }
    add(1, .tutorial, 10)
    add(2, .tutorial, 20)
    add(3, .tutorial, 30)
    add(4, .story, 1)
    add(5, .story, 2)
    samples += samples
    add(7, .story, 50, account: "b")
    add(8, .story, 90, network: .tiktok)
    add(9, .story, nil)
    add(10, .story, 70, age: 1)
    add(11, .story, 50, views: 0)
    precondition(result().experiment == nil)
    add(6, .story, 800)
    let test = result()
    precondition(
      test.experiment == .tutorial && test[0].videos == 3 && test[0].medianPerThousand == 20)
    precondition(test[1].medianPerThousand == 2 && result(.saves).isEmpty)
    let legacy = try JSONDecoder().decode(CompanionData.self, from: JSONEncoder().encode(data))
    precondition(legacy.social == nil)
    var social = SocialData()
    let connection = SocialConnection(network: .instagram, session: "fake", account: "a")
    social.connections.append(connection)
    for sample in samples where sample.post.network == .instagram && sample.post.account == "a" {
      try social.record(sample, script: links[sample.post])
    }
    let later = now.addingTimeInterval(2 * 86400)
    try social.record(
      SocialSample(
        post: samples[0].post, published: date, captured: later, views: 5000, shares: 1, saves: nil)
    )
    let row = social.rows.first { $0.id == samples[0].post }!
    precondition(row.current.views == 5000 && row.week?.views == 1000 && row.script != nil)
    data.social = social
    data = try JSONDecoder().decode(CompanionData.self, from: JSONEncoder().encode(data))
    precondition(
      data.evidence(later).experiment == .tutorial && data.recommended(later) == .tutorial)
    data.social?.network = .tiktok
    precondition(data.evidence(later).isEmpty)
    data.social?.network = .instagram
    data.social?.disconnect(.instagram)
    precondition(data.social?.rows.isEmpty == true && data.evidence(later).isEmpty)
    precondition(data.recommended(later) == data.preferred && !data.drafts.isEmpty)
    links.removeValue(forKey: samples[0].post)
    precondition(result().experiment == nil)
    data.learningSince = now
    precondition(result().isEmpty)
    print(
      "OK · synthetic, independent accounts, network, age, metric, explicit links, duplicates, unknown values, outlier, reset"
    )
  }
}
