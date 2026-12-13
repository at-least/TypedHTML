import Testing
import TypedHTML

/// Decision 53: `node.check()` holds a refusal at `line` of the calling file whose full text (`withValue`) holds `text`.
func expectRefusal(
  _ node: some Node, line: Int, holding text: String, fileID: String = #fileID,
  sourceLocation: SourceLocation = #_sourceLocation
) {
  let found = node.check().map(\.withValue)
  #expect(
    found.contains { $0.hasPrefix("\(fileID):\(line): ") && $0.contains(text) },
    "check() found \(found)", sourceLocation: sourceLocation)
}

/// Decision 53: `node.check()` holds a refusal at `line` of the calling file whose full text (`withValue`) ends with `text`, for a
/// refusal whose end matters.
func expectRefusal(
  _ node: some Node, line: Int, ending text: String, fileID: String = #fileID,
  sourceLocation: SourceLocation = #_sourceLocation
) {
  let found = node.check().map(\.withValue)
  #expect(
    found.contains { $0.hasPrefix("\(fileID):\(line): ") && $0.hasSuffix(text) },
    "check() found \(found)", sourceLocation: sourceLocation)
}
