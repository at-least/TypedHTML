import Foundation
import Testing

@testable import SourceRules

/// Decision 33: the page check reads a node of the library's through `WalkedNode`; a node type without it would be
/// opaque to the check and missing from the element names typedhtml-lint counts, with nothing else failing. A
/// declaration that is unavailable is never built, so its conformance is not counted.
@Test func everyNodeTypeOfTheLibraryIsWalked() throws {
  let sources = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent().appending(path: "Sources/TypedHTML")
  var conformances: [String: Set<String>] = [:]
  for file in try FileManager.default.contentsOfDirectory(atPath: sources.path)
  where file.hasSuffix(".swift") {
    let tokens = lex(try String(contentsOf: sources.appending(path: file), encoding: .utf8))
    for declaration in declarations(in: tokens)
    where declaration.keyword != "protocol" && !isUnavailable(declaration, in: tokens) {
      conformances[declaration.name, default: []].formUnion(declaration.inherited)
    }
  }
  let nodes = conformances.filter { !$0.value.isDisjoint(with: nodeProtocolNames) }
  #expect(nodes.count > 100, "node types read: \(nodes.count)")
  let unwalked = nodes.filter { !$0.value.contains("WalkedNode") }.keys.sorted()
  #expect(unwalked == [], "conform each to WalkedNode, or the page check cannot see it")
  // The generator reads an element as a `public struct` declaring WalkedNode: one walked through an extension is
  // no element the lint counts, and only these are.
  let walkedNonElements = conformances.filter { $0.value.contains("WalkedNode") }.keys
    .filter { !elementTypeNames.contains($0) }.sorted()
  #expect(walkedNonElements == ["Array", "KitRefusal", "Optional", "String", "Words"])
}

private func isUnavailable(_ declaration: Declaration, in tokens: [Token]) -> Bool {
  tokens.firstIndex { $0.line == declaration.line && $0.text == declaration.keyword }
    .map { Modifiers(before: $0, in: tokens).isUnavailable } ?? false
}
