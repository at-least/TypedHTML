import Foundation
import SourceRules
import Testing

/// Decision 53: the rule `sourceFindings` applies to a library, held over the library a server runs. The tools that
/// run at build time (the generator, typedhtml-lint, the plugin) may stop a build with fatalError, which prints its
/// message in every build, and are held to the rest: no trap that is silent under -O.
@Test func nothingAServerRunsTraps() throws {
  let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent()
  var found: [String] = []
  var read: [String] = []
  for folder in ["Sources", "Plugins"] {
    let enumerator = FileManager.default.enumerator(atPath: root.appending(path: folder).path)
    while let file = enumerator?.nextObject() as? String {
      guard file.hasSuffix(".swift") else { continue }
      read.append("\(folder)/\(file)")
      let isServed = ["TypedHTML/", "AttributeRules/"].contains { file.hasPrefix($0) }
      let source = try String(
        contentsOf: root.appending(path: "\(folder)/\(file)"), encoding: .utf8)
      found += sourceFindings(lex(source)).filter {
        ($0.problem.hasSuffix("(…)") || $0.problem.hasSuffix("!") || $0.problem.hasSuffix("(!)"))
          && (isServed || $0.problem != "fatalError(…)")
      }.map { "\(folder)/\(file):\($0)" }
    }
  }
  #expect(read.contains("Sources/TypedHTML/CallSite.swift"))
  #expect(read.contains("Plugins/TypedHTMLLint/plugin.swift"))
  #expect(found == [])
}

@Test func aTrapIsRefused() {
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
      fatalError("unavailable")
    }
    """
  let fix =
    "a node never ends the process, which ends every request a server holds: record the refusal for check() and render past it, a kit's rule as KitRefusal in its part's content (TypedHTML's decision 53)"
  #expect(
    sourceFindings(lex(source)).map(\.description) == [
      "2: precondition(…): " + fix,
      "3: preconditionFailure(…): " + fix,
      "4: assert(…): " + fix,
      "5: assertionFailure(…): " + fix,
      "6: precondition(…): " + fix,
      "7: fatalError(…): " + fix,
    ])
}

/// Decision 53: what traps on a value it did not expect, and the prefix "!" and "!=" that do not. A "try !g()" reads
/// as try!, as the lexer keeps no spaces; no source has needed one.
@Test func aForcedUnwrapCastOrTryIsRefused() {
  let source = """
    func f(x: Int?, y: Any) throws -> Int {
      let a = x!
      let b = y as! Int
      let c = try! g()
      let d = h()!.count
      let e = [x][0]!
      if !flag, x != nil, !(a == b) { return !true ? 1 : 2 }
      return e == nil && !c ? 1 : 2
    }
    """
  let fix =
    "a node never ends the process: unwrap with if let or ??, cast with as?, and record what is refused for check() (TypedHTML's decision 53)"
  #expect(
    sourceFindings(lex(source)).map(\.description) == [
      "2: a force unwrap (!): " + fix,
      "3: as!: " + fix,
      "4: try!: " + fix,
      "5: a force unwrap (!): " + fix,
      "6: a force unwrap (!): " + fix,
    ])
}

/// A `!` after `switch`, or first on its line, is a prefix not: Swift reads an operator with space before it as prefix.
@Test func aPrefixNotOnANewLineOrAfterSwitchIsNotAForceUnwrap() {
  let source = """
    func f(flag: Bool, other: Bool) -> Bool {
      switch !flag {
      case true: return true
      case false:
        let both = other
          && !flag
        return both
      }
    }
    func g(found: Bool) -> Bool {
      found
        == !found
    }
    func h(a: Bool) {
      _ = a
      !a ? print("no") : print("yes")
    }
    """
  #expect(sourceFindings(lex(source)) == [])
}

/// Decision 56: the library's one unsafe line is the writer's copy of a StaticString's bytes.
@Test func anUnsafeConstructIsRefusedButTheWritersCopy() {
  let source = """
    func f(value: StaticString, p: UnsafePointer<UInt8>) {
      value.withUTF8Buffer { unsafe bytes.append(contentsOf: $0) }
      let n = unsafe p.pointee
      nonisolated(unsafe) var shared = 0
      let i = unsafeBitCast(n, to: Int8.self)
      let unsafeLooking = "unsafe"
    }
    """
  let fix =
    "a render handles no pointer: use the safe API (an Array, a String's utf8, a Span), as the library's one unsafe line, the writer's copy of a StaticString, is the only one (TypedHTML's decision 56)"
  #expect(
    sourceFindings(lex(source)).map(\.description).sorted()
      == [
        "1: UnsafePointer: " + fix, "3: unsafe: " + fix, "5: unsafeBitCast: " + fix,
        "4: nonisolated(unsafe): make the value a let of a Sendable type, which needs no exemption",
      ].sorted())
}
