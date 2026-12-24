import AttributeRules
import Foundation
import Testing

/// Decision 52: `@available` takes a literal alone, so each message for a `String` given as `Words` holds the two ways to
/// write it, and the documents say both.
@Test func eachMessageOfAStringGivenAsWordsHasBothWaysToWriteIt() throws {
  let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent()
  let folder = root.appending(path: "Sources/TypedHTML")
  let files = try FileManager.default.contentsOfDirectory(atPath: folder.path)
    .filter { $0.hasSuffix(".swift") }.sorted()
  var held = 0
  for file in files {
    let text = try String(contentsOf: folder.appending(path: file), encoding: .utf8)
    for (index, line) in text.split(separator: "\n", omittingEmptySubsequences: false).enumerated()
    where line.contains(#") ?? \"what "#) {
      held += 1
      let message = line.replacing(#"\""#, with: "\"")
        .replacing("Words(String(describing: value))", with: "Words(text)")
      #expect(
        message.contains("; " + blankWordsAreAFault),
        "Sources/TypedHTML/\(file):\(index + 1): write \"; \(blankWordsAreAFault)\" after what shows when the text is blank"
      )
    }
  }
  #expect(
    held > 100,
    "the messages are worded otherwise now: write their new words in the line's test above")
  for document in ["DESIGN.md", "README.md"] {
    let text = try String(contentsOf: root.appending(path: document), encoding: .utf8)
    #expect(text.contains("= Words(album.name) else { throw "), "\(document) lost the second way")
  }
}
