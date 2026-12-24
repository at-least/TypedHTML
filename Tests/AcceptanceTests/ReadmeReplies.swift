import TypedHTML

struct ReplyRow: Sendable {
  let id: Int
  let text: String
}

struct ReplyThread: FlowPart {
  let reply: ReplyRow
  /// The rows that answer each, by its id.
  let answers: [Int: [ReplyRow]]

  var content: [any Flow] {
    [
      Article(children: [
        P(children: [reply.text]),
        (answers[reply.id] ?? []).map { ReplyThread(reply: $0, answers: answers) },
      ])
    ]
  }
}
