// Decisions 35, 37 and 32, which a package building on TypedHTML applies to its own library too.

/// `open` is refused only as a call, `open(`, as it is also an access modifier.
package let impureNames: [String: String] = [
  "Date": "a clock",
  "ContinuousClock": "a clock",
  "SuspendingClock": "a clock",
  "DispatchTime": "a clock",
  "clock_gettime": "a clock",
  "gettimeofday": "a clock",
  "mach_absolute_time": "a clock",
  "random": "randomness",
  "randomElement": "randomness",
  "shuffled": "randomness",
  "shuffle": "randomness",
  "SystemRandomNumberGenerator": "randomness",
  "arc4random": "randomness",
  "arc4random_uniform": "randomness",
  "UUID": "randomness",
  "FileManager": "the file system",
  "FileHandle": "the file system",
  "fopen": "the file system",
  "open": "the file system",
  "URLSession": "the network",
  "ProcessInfo": "the environment",
  "getenv": "the environment",
  "setenv": "the environment",
]

public struct SourceFinding: Equatable, Sendable, CustomStringConvertible {
  public let line: Int
  public let problem: String
  public let fix: String

  public init(line: Int, problem: String, fix: String) {
    self.line = line
    self.problem = problem
    self.fix = fix
  }

  public var description: String {
    "\(line): \(problem): \(fix)"
  }
}

public func sourceFindings(_ tokens: [Token], allowedImports: Set<String> = []) -> [SourceFinding] {
  var findings: [SourceFinding] = []
  var scopes: [Scope] = [.file]
  var pendingType: Scope?
  for (index, token) in tokens.enumerated() where token.isCode {
    let next = index + 1 < tokens.count ? tokens[index + 1] : nil
    switch token.code {
    case "{":
      scopes.append(pendingType ?? .block)
      pendingType = nil
    case "}":
      if scopes.count > 1 { scopes.removeLast() }
    case _ where typeKeywords.contains(token.code):
      guard let next, next.kind == .word, !keywordsAfterModifierClass.contains(next.code) else {
        break
      }
      pendingType = .type(
        name: next.text, isNoncopyable: suppressesCopyable(afterName: index + 1, in: tokens))
      let modifiers = modifiers(before: index, in: tokens)
      if ["class", "actor"].contains(token.code)
        && (modifiers.contains("public") || modifiers.contains("open"))
      {
        findings.append(
          SourceFinding(
            line: token.line, problem: "public \(token.text) \(next.text)",
            fix:
              "every public type is a struct or an enum: make it a struct, holding a class of lets inside if it needs one reference (TypedHTML's decision 31)"
          ))
      }
    case "var":
      if let finding = storedVarFinding(at: index, in: tokens, scope: scopes[scopes.count - 1]) {
        findings.append(finding)
      }
    case "@unchecked":
      findings.append(
        SourceFinding(
          line: token.line, problem: "@unchecked Sendable",
          fix: "hold only Sendable lets, so the compiler checks the conformance"))
    case "nonisolated"
    where next?.code == "(" && index + 2 < tokens.count && tokens[index + 2].code == "unsafe":
      findings.append(
        SourceFinding(
          line: token.line, problem: "nonisolated(unsafe)",
          fix: "make the value a let of a Sendable type, which needs no exemption"))
    case "none"
    where [",", ")"].contains(next?.code ?? "") && index >= 3
      && tokens[index - 1].code.hasSuffix(".")
      && (tokens[index - 2].code == "=" || tokens[index - 3].code == "="):
      findings.append(
        SourceFinding(
          line: token.line, problem: "a parameter defaulted to .none",
          fix:
            "write = nil: a .none default is a value each debug frame of each call keeps a slot for (TypedHTML's decision 37)"
        ))
    case "import"
    where (index == 0 || tokens[index - 1].code != ".")
      && !allowedImports.contains(next?.code ?? ""):
      let allowed = ["the standard library"] + allowedImports.sorted()
      findings.append(
        SourceFinding(
          line: token.line, problem: "import \(next?.text ?? "")",
          fix:
            "the library uses \(allowed.joined(separator: ", ")) alone, so a render reads nothing but the node (TypedHTML's decision 13)"
        ))
    // The writer's one copy of a StaticString's bytes, the binary's, alive for the closure (decision 56). An
    // exemption from the concurrency check is refused below, as shared state.
    case _
    where unsafeUse(at: index, in: tokens).map { $0 != "nonisolated(unsafe)" } == true
      && !(token.code == "unsafe" && index >= 2 && tokens[index - 1].code == "{"
        && tokens[index - 2].code == "withUTF8Buffer"):
      findings.append(
        SourceFinding(
          line: token.line, problem: unsafeUse(at: index, in: tokens) ?? "",
          fix:
            "a render handles no pointer: use the safe API (an Array, a String's utf8, a Span), as the library's one unsafe line, the writer's copy of a StaticString, is the only one (TypedHTML's decision 56)"
        ))
    case _ where forced(at: index, in: tokens) != nil:
      let what = forced(at: index, in: tokens) ?? ""
      findings.append(
        SourceFinding(
          line: token.line, problem: what,
          fix:
            "a node never ends the process: unwrap with if let or ??, cast with as?, and record what is refused for check() (TypedHTML's decision 53)"
        ))
    // Swift.precondition is the same call; another type's method of the name is not. An unavailable init's body,
    // fatalError("unavailable"), never runs.
    case _
    where traps.contains(token.code) && next?.code == "("
      && (index < 2 || tokens[index - 1].code != "." || tokens[index - 2].code == "Swift")
      && !(token.code == "fatalError" && index + 2 < tokens.count
        && tokens[index + 2].kind == .string && tokens[index + 2].text == "unavailable"):
      findings.append(
        SourceFinding(
          line: token.line, problem: "\(token.text)(…)",
          fix:
            "a node never ends the process, which ends every request a server holds: record the refusal for check() and render past it, a kit's rule as KitRefusal in its part's content (TypedHTML's decision 53)"
        ))
    default:
      // A declaration of the name is not a use of it: Lucide has an icon named shuffle.
      guard token.kind == .word, let what = impureNames[token.text],
        token.code != "open" || next?.code == "(",
        index == 0 || !["let", "var", "func", "case"].contains(tokens[index - 1].code)
      else { break }
      findings.append(
        SourceFinding(
          line: token.line, problem: "\(token.text) reaches \(what)",
          fix:
            "a render and a check depend on the node alone: take the value as a parameter from the site"
        ))
    }
  }
  return findings
}

private let traps: Set<String> = [
  "precondition", "preconditionFailure", "assert", "assertionFailure", "fatalError",
]

private enum Scope: Equatable {
  case file
  case type(name: String, isNoncopyable: Bool)
  case block
}

private let keywordsAfterModifierClass: Set<String> = [
  "func", "var", "let", "subscript", "init", "deinit", "typealias", "case", "static", "final",
]

private let modifierWords: Set<String> = [
  "public", "open", "package", "internal", "fileprivate", "private", "set", "static", "class",
  "final",
  "override", "lazy", "weak", "unowned", "nonisolated", "unsafe", "mutating", "nonmutating",
  "dynamic",
  "(", ")",
]

private func modifiers(before index: Int, in tokens: [Token]) -> Set<String> {
  var words: Set<String> = []
  var position = index - 1
  while position >= 0,
    modifierWords.contains(tokens[position].code) || tokens[position].code.hasPrefix("@")
  {
    words.insert(tokens[position].text)
    position -= 1
  }
  return words
}

/// A noncopyable struct's instance `var` passes: its one owner is the only one to see it change.
private func storedVarFinding(at index: Int, in tokens: [Token], scope: Scope) -> SourceFinding? {
  if scope == .block { return nil }
  let modifiers = modifiers(before: index, in: tokens)
  let isStatic = modifiers.contains("static") || modifiers.contains("class")
  if !isStatic, case .type(_, isNoncopyable: true) = scope { return nil }
  guard isStored(after: index, in: tokens) else { return nil }
  let name = index + 1 < tokens.count ? tokens[index + 1].text : ""
  let line = tokens[index].line
  switch scope {
  case .file:
    return SourceFinding(
      line: line, problem: "var \(name) at file scope, a global that changes",
      fix: "make it a let, or pass the value where it is needed")
  case .type(let type, _) where isStatic:
    return SourceFinding(
      line: line, problem: "static var \(name) in \(type), state every caller shares",
      fix: "make it a static let, or a computed static var")
  case .type(let type, _):
    return SourceFinding(
      line: line, problem: "stored var \(name) in \(type)",
      fix:
        "stored properties are let: build a new value instead, or make \(type) a ~Copyable struct if it gathers what one owner writes"
    )
  case .block:
    return nil
  }
}

private func isStored(after index: Int, in tokens: [Token]) -> Bool {
  var depth = 0
  var previousLine = tokens[index].line
  for position in (index + 1)..<tokens.count {
    let token = tokens[position]
    if depth == 0 && token.isCode {
      if token.line > previousLine && !["{", "=", ".", "->", "&"].contains(token.code) {
        return true
      }
      switch token.code {
      case "=", ";", "}": return true
      case "{":
        let first = position + 1 < tokens.count ? tokens[position + 1].code : ""
        return first == "willSet" || first == "didSet"
      default: break
      }
    }
    switch token.code {
    case "(", "[": depth += 1
    case ")", "]": depth -= 1
    default: break
    }
    previousLine = token.line
  }
  return true
}

/// The type's own inheritance clause, after its generic parameters and before its `where` or body, holds `~Copyable`:
/// a generic parameter's `~Copyable` makes no noncopyable type of the one declared.
private func suppressesCopyable(afterName name: Int, in tokens: [Token]) -> Bool {
  var index = afterAngles(from: name + 1, in: tokens)
  guard index < tokens.count, tokens[index].code == ":" else { return false }
  while index + 1 < tokens.count, !["{", "where"].contains(tokens[index].code) {
    if tokens[index].code == "~" && tokens[index + 1].code == "Copyable" { return true }
    index += 1
  }
  return false
}
