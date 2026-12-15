import TypedHTML

/// Decision 53: nil when `node.check()` holds a refusal at `line` of the calling file whose full text (`withValue`) holds
/// `text`, else what was wanted and what it found.
func missingRefusal(
  _ node: some Node, line: Int, holding text: String, fileID: String = #fileID
) -> String? {
  missing(node, at: "\(fileID):\(line): ", wanted: "holding \(text)") { $0.contains(text) }
}

/// The same of a refusal whose full text ends with `text`, for one whose end matters.
func missingRefusal(
  _ node: some Node, line: Int, ending text: String, fileID: String = #fileID
) -> String? {
  missing(node, at: "\(fileID):\(line): ", wanted: "ending \(text)") { $0.hasSuffix(text) }
}

private func missing(
  _ node: some Node, at place: String, wanted: String, where matches: (String) -> Bool
) -> String? {
  let found = node.check().map(\.withValue)
  guard !found.contains(where: { $0.hasPrefix(place) && matches($0) }) else { return nil }
  return "no refusal at \(place)\(wanted); check() found \(found)"
}
