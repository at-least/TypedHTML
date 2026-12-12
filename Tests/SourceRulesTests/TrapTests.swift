import Foundation
import SourceRules
import Testing

/// Decision 32: the rule `sourceFindings` applies to a library, held over all this package builds, as typedhtml-lint
/// and the plugin a consumer builds trap too.
@Test func nothingThisPackageBuildsTrapsSilentlyInARelease() throws {
  let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent()
  var found: [String] = []
  var read: [String] = []
  for folder in ["Sources", "Plugins"] {
    let enumerator = FileManager.default.enumerator(atPath: root.appending(path: folder).path)
    while let file = enumerator?.nextObject() as? String {
      guard file.hasSuffix(".swift") else { continue }
      read.append("\(folder)/\(file)")
      let source = try String(
        contentsOf: root.appending(path: "\(folder)/\(file)"), encoding: .utf8)
      found += sourceFindings(lex(source)).filter { $0.problem.hasSuffix("(…)") }.map {
        "\(folder)/\(file):\($0)"
      }
    }
  }
  #expect(read.contains("Sources/TypedHTML/CallSite.swift"))
  #expect(read.contains("Plugins/TypedHTMLLint/plugin.swift"))
  #expect(found == [])
}

@Test func aTrapThatIsSilentInAReleaseIsRefused() {
  let source = """
    func f(x: Int) {
      precondition(x > 0, "x")
      preconditionFailure("y")
      assert(x > 0)
      assertionFailure("z")
      Swift.precondition(x > 0)
      if x < 0 { fatalError("w") }
      let precondition = 1
      check.precondition(x)
    }
    """
  #expect(
    sourceFindings(lex(source)).map(\.description) == [
      "2: precondition(…): trap with fatalError(message, file: fileID, line: line) behind an if: precondition prints no message, file or line under -O, the build a server runs (TypedHTML's decision 32)",
      "3: preconditionFailure(…): trap with fatalError(message, file: fileID, line: line) behind an if: preconditionFailure prints no message, file or line under -O, the build a server runs (TypedHTML's decision 32)",
      "4: assert(…): trap with fatalError(message, file: fileID, line: line) behind an if: assert does not run under -O, the build a server runs (TypedHTML's decision 32)",
      "5: assertionFailure(…): trap with fatalError(message, file: fileID, line: line) behind an if: assertionFailure does not run under -O, the build a server runs (TypedHTML's decision 32)",
      "6: precondition(…): trap with fatalError(message, file: fileID, line: line) behind an if: precondition prints no message, file or line under -O, the build a server runs (TypedHTML's decision 32)",
    ])
}
