import Foundation
import SourceRules
import Testing

private let packageRoot = URL(filePath: #filePath)
  .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

/// The strings of a source, but the messages of its `@available`, each as the text between its interpolations and the
/// line it stands on.
private func strings(of path: String) throws -> [(line: Int, pieces: [String])] {
  let source = try String(contentsOf: packageRoot.appending(path: path), encoding: .utf8)
  let tokens = lex(source)
  return tokens.indices.compactMap { index in
    guard tokens[index].kind == .string, index < 2 || tokens[index - 2].code != "message" else {
      return nil
    }
    return (tokens[index].line, tokens[index].literalSegments().map(\.text))
  }
}

/// Whether `text` holds the pieces one after another, whatever stands between two.
private func holds(_ text: String, _ pieces: [String]) -> Bool {
  var rest = text[...]
  for piece in pieces where !piece.isEmpty {
    guard let found = rest.range(of: piece) else { return false }
    rest = rest[found.upperBound...]
  }
  return true
}

private let page = "Tests/AcceptanceTests/RefusedPageTests.swift"

/// The wordings that the page does not reach, an interpolation written as "…", each with the test that holds it.
private let heldElsewhere: [String: (file: String, test: String)] = [
  // A page hidden whole has no name judged, so no other refusal of a name would be reached beside it.
  "drop it: the whole page would be hidden": (
    "Tests/AcceptanceTests/PageCheckTests.swift", "ariaHiddenOnTheBodyIsRefused"
  ),
  // The check tells of the first part past the cap alone, which on the page is one that contains itself.
  "… contain each other; give one's content a case that holds none of them": (
    "Tests/AcceptanceTests/StackTests.swift", "twoPartsThatContainEachOtherAreRefusedNamingBoth"
  ),
  // htmx's words, of no refusal.
  "queue first": (
    "Tests/SourceRulesTests/CaseWordsTests.swift", "theWordsOfHxSyncStrategyAreHtmxs"
  ),
  "queue last": (
    "Tests/SourceRulesTests/CaseWordsTests.swift", "theWordsOfHxSyncStrategyAreHtmxs"
  ),
  "queue all": (
    "Tests/SourceRulesTests/CaseWordsTests.swift", "theWordsOfHxSyncStrategyAreHtmxs"
  ),
]

/// A refusal is worded in strings of two words or more, wherever the source keeps them, so each such string of
/// Sources/TypedHTML is taken for one. Two words in a generated file are an element and its parameter ("Rect width"), so
/// a wording there has three. Two wordings that differ in their interpolations alone are one here.
@Test func eachWordingOfARefusalIsReachedByThePageOrByATestNamedForIt() throws {
  let reached = try strings(of: page).map { $0.pieces.joined() }
  let folder = "Sources/TypedHTML"
  var read = 0
  var unreached: Set<String> = []
  for file in try FileManager.default.contentsOfDirectory(
    atPath: packageRoot.appending(path: folder).path
  ).sorted() where file.hasSuffix(".swift") {
    let least = file.hasSuffix(".generated.swift") ? 3 : 2
    for (line, pieces) in try strings(of: "\(folder)/\(file)") {
      let wording = pieces.joined(separator: "…")
      guard wording.split(separator: " ").count >= least, wording.contains(where: \.isLetter)
      else { continue }
      read += 1
      guard !reached.contains(where: { holds($0, pieces) }) else { continue }
      unreached.insert(wording)
      if heldElsewhere[wording] == nil {
        Issue.record(
          "\(folder)/\(file):\(line): \(page) reaches no refusal worded \"\(wording)\": give its page what is refused so, and its wanted the line; or, where the page cannot hold that, write a test that compares the whole refusal and name it in heldElsewhere of Tests/SourceRulesTests/RefusalWordingTests.swift"
        )
      }
    }
  }
  #expect(read > 50, "the wordings are not read")
  for (wording, held) in heldElsewhere {
    #expect(
      unreached.contains(wording),
      "\(folder) has no wording \"\(wording)\", or \(page) reaches it: take its row out of heldElsewhere"
    )
    let source = try String(contentsOf: packageRoot.appending(path: held.file), encoding: .utf8)
    #expect(
      source.contains("func \(held.test)("),
      "\(held.file) has no test \(held.test): name in heldElsewhere the test that holds \"\(wording)\" now"
    )
    #expect(
      try strings(of: held.file).contains {
        holds($0.pieces.joined(), wording.components(separatedBy: "…"))
      },
      "\(held.file) has no text \"\(wording)\": name in heldElsewhere the test that holds it now")
  }
}
