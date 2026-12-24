internal import AttributeRules

/// Decision 66: what a target's run says of the classes its sources write.
struct ClassFindings {
  /// By file: each class whose name is not read, and each one no selector of the target's stylesheets names; an
  /// `--unstyled` target has no stylesheet to hold a name to.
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
      "\(first.path):\(first.literals[0].line): error: target \(target.name) writes classes (\(count)) and no line of typedhtml-lint.txt names the stylesheet that defines them: add --stylesheet \(target.name): <path>, built by <command> (the path alone for a stylesheet written by hand), or --unstyled \(target.name): <why no stylesheet defines them>; \(kitStylesheetAdvice(for: target))"
    ]
  case .unstyled(let reason, let line)?:
    if count == 0 {
      result.targetFindings = [
        "\(config):\(line): error: --unstyled \(target.name): \(target.name) writes no class this lint reads; delete this line"
      ]
    } else {
      // A class whose name is read passes: a misspelt one, which only a stylesheet tells, and an invalid one too.
      for file in written {
        result.findings[file.path] = file.literals.compactMap { literal in
          refusalOfUnread(literal.form).map { Finding(line: literal.line, text: $0) }
        }
      }
      result.summary = "\(count) classes held to no stylesheet: \(reason)"
    }
  case .stylesheets(let sheets)?:
    guard count > 0 else {
      result.targetFindings = sheets.map {
        "\(config):\($0.line): error: --stylesheet \(target.name): \(target.name) writes no class this lint reads; delete this line"
      }
      break
    }
    let missing = sheets.filter { target.stylesheets[$0.path] == nil }
    guard missing.isEmpty else {
      // A target that reaches no kit has more likely mistyped a path of its own package.
      let advice = target.kits.isEmpty ? "" : "; \(kitStylesheetAdvice(for: target))"
      result.targetFindings = missing.map { sheet in
        let fix =
          sheet.command.map { "run \($0), which builds it, and build again" }
          ?? "correct the path, or name what builds it: --stylesheet \(target.name): \(sheet.written), built by <command>\(advice)"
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
        refusal(of: literal.form, target: target.name, sheets: sheets, defined: defined).map {
          Finding(line: literal.line, text: $0)
        }
      }
    }
    result.summary =
      "\(count) classes, each in \(sheets.map(\.written).joined(separator: " or "))"
  }
  return result
}

/// The words of a refusal that say how a kit's stylesheet is named, the answer for a page made of a kit's parts. The lint
/// knows a kit's folder, and not which stylesheet there is meant, as a kit declares none. It knows the kits decision 60
/// finds, and a target that reaches none of them is told in general words, as it may write the classes of a kit without
/// that file, or without its module.
private func kitStylesheetAdvice(for target: LintTarget) -> String {
  let line = { (kit: String, folder: String) in
    "for \(kit), --stylesheet \(target.name): \(folder)/<path in the kit>"
  }
  let lines =
    target.kits.isEmpty
    ? [line("a kit that swift build checks out", ".build/checkouts/<the kit>")]
    : target.kits.map { line($0.package, $0.folder) }
  return
    "a stylesheet a kit ships is named by its path alone, in the kit's folder as this build has it (a plain swift build has a checkout in .build/checkouts, Xcode and --scratch-path elsewhere): \(lines.joined(separator: "; ")); which stylesheet of a kit the pages load is not known here: look in the kit's README"
}

private func refusal(
  of form: ClassLiteral.Form, target: String, sheets: [LintConfig.Stylesheet], defined: Set<String>
) -> String? {
  guard case .name(let name) = form else { return refusalOfUnread(form) }
  if let refusal = classRefusal(name) { return refusal.withValue }
  return defined.contains(name)
    ? nil : undefined(name, target: target, sheets: sheets, defined: defined)
}

/// The refusal of a class whose name this lint does not read, for a reason that holds with a stylesheet and with none;
/// `nil` for one it reads.
private func refusalOfUnread(_ form: ClassLiteral.Form) -> String? {
  switch form {
  case .name: return nil
  case .severalLines:
    return
      "Class: a literal in \"\"\" may carry a name over the end of a line, so its name is not read: write it on one line, as \"card\""
  case .madeByLabel(let label):
    return refusalOfAnyText(label == "init" ? "Class.init" : "Class(\(label):)")
  case .madeByImplicitInit(let label):
    return
      "\(refusalOfAnyText(".init(\(label):)")); where the value is of another type than Class, write that type's name before .init, as Status.init(\(label):)"
  }
}

private func refusalOfAnyText(_ call: String) -> String {
  "\(call) takes any text, and one put together or chosen at run time no lint can read in the source: write each class as a literal alone where the declared type is Class or [Class], as class: [\"card\"], let tone: Class = \"card\" or let tones: [Class] = [\"card\", \"wide\"]; a class chosen at run time is a switch over literals"
}

private func undefined(
  _ name: String, target: String, sheets: [LintConfig.Stylesheet], defined: Set<String>
) -> String {
  let place = sheets.map(\.written).joined(separator: " or ")
  let misspelt =
    nearestClass(to: name, in: defined).map { "misspelt (the nearest there is \"\($0)\")" }
    ?? "misspelt (none there is near it)"
  let mark =
    "a mark no rule reads: delete it, or write what a script or a test finds the element by as an id: or a dataset: attribute; a class a script styles has its rule in a stylesheet typedhtml-lint.txt names"
  let commands = sheets.compactMap(\.command)
  return commands.isEmpty
    ? "Class \"\(name)\": no selector of \(place) names it: it is \(misspelt), or new, its rule to be written there (never in a stylesheet a kit ships: write it in a stylesheet of your own package, with a line of its own, --stylesheet \(target): <path>), or \(mark)"
    : "Class \"\(name)\": no selector of \(place) names it: if it is new, run \(commands.joined(separator: " and ")) and build again; if it is refused again, it is \(misspelt), or \(mark)"
}
