internal import AttributeRules

/// Decision 66: what a target's run says of the classes its sources write.
struct ClassFindings {
  /// By file: each class no selector of the target's stylesheets names, and each literal that is not read.
  var findings: [String: [Finding]] = [:]
  /// The target's lines in the config, or the lack of one.
  var targetFindings: [String] = []
  var summary: String?
}

func readClasses(
  of target: LintTarget, in files: [(path: String, tokens: [Token])], reader: ClassReader
) -> ClassFindings {
  let config = configPath(manifest: target.manifest.path)
  let written = files.map { (path: $0.path, literals: reader.literals(in: $0.tokens)) }
  let count = written.reduce(0) { $0 + $1.literals.count }
  var result = ClassFindings()
  switch target.config.classes[target.name] {
  case nil:
    guard let first = written.first(where: { !$0.literals.isEmpty }) else { break }
    result.targetFindings = [
      "\(first.path):\(first.literals[0].line): error: target \(target.name) writes classes (\(count)) and no line of typedhtml-lint.txt names the stylesheet that defines them: add --stylesheet \(target.name): <path>, built by <command> (the path alone for a stylesheet written by hand), or --unstyled \(target.name): <why no stylesheet defines them>"
    ]
  case .unstyled(let reason, let line)?:
    if count == 0 {
      result.targetFindings = [
        "\(config):\(line): error: --unstyled \(target.name): \(target.name) writes no class; delete this line"
      ]
    } else {
      result.summary = "\(count) classes held to no stylesheet: \(reason)"
    }
  case .stylesheets(let sheets)?:
    guard count > 0 else {
      result.targetFindings = sheets.map {
        "\(config):\($0.line): error: --stylesheet \(target.name): \(target.name) writes no class; delete this line"
      }
      break
    }
    let missing = sheets.filter { target.stylesheets[$0.path] == nil }
    guard missing.isEmpty else {
      result.targetFindings = missing.map { sheet in
        let fix =
          sheet.command.map { "run \($0), which builds it, and build again" }
          ?? "correct the path, or name what builds it: --stylesheet \(target.name): \(sheet.written), built by <command>"
        return
          "\(config):\(sheet.line): error: --stylesheet \(target.name): no file is at \(sheet.written): \(fix)"
      }
      break
    }
    let defined = target.stylesheets.values.reduce(into: Set<String>()) {
      $0.formUnion(stylesheetClasses($1))
    }
    for file in written {
      result.findings[file.path] = file.literals.compactMap { literal in
        refusal(of: literal.form, sheets: sheets, defined: defined).map {
          Finding(line: literal.line, text: $0)
        }
      }
    }
    result.summary =
      "\(count) classes, each in \(sheets.map(\.written).joined(separator: " or "))"
  }
  return result
}

private func refusal(
  of form: ClassLiteral.Form, sheets: [LintConfig.Stylesheet], defined: Set<String>
) -> String? {
  switch form {
  case .severalLines:
    return
      "Class: a literal in \"\"\" is not held to the stylesheet: write it on one line, as \"card\""
  case .madeByLabel(let label):
    let call = label == "init" ? "Class.init" : "Class(\(label):)"
    return
      "\(call) takes any text, which is not held to the stylesheet: write the literal alone, as \"card\"; a class chosen at run time is a switch over literals"
  case .name(let name):
    if let refusal = classRefusal(name) { return refusal.withValue }
    return defined.contains(name) ? nil : undefined(name, sheets: sheets, defined: defined)
  }
}

private func undefined(
  _ name: String, sheets: [LintConfig.Stylesheet], defined: Set<String>
) -> String {
  let place = sheets.map(\.written).joined(separator: " or ")
  let misspelt =
    nearestClass(to: name, in: defined).map { "misspelt (the nearest there is \"\($0)\")" }
    ?? "misspelt (none there is near it)"
  let mark =
    "a mark no rule reads: delete it, or write what a script or a test finds the element by as an id: or a dataset: attribute; a class a script styles has its rule in a stylesheet typedhtml-lint.txt names"
  let commands = sheets.compactMap(\.command)
  return commands.isEmpty
    ? "Class \"\(name)\": no selector of \(place) names it: it is \(misspelt), or new, its rule to be written there, or \(mark)"
    : "Class \"\(name)\": no selector of \(place) names it: if it is new, run \(commands.joined(separator: " and ")) and build again; if it is refused again, it is \(misspelt), or \(mark)"
}
