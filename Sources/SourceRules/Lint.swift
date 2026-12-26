// Here, not in typedhtml-lint, so that a test holds its refusals.

package enum LintUsageError: Error, Equatable, CustomStringConvertible {
  case commandLine(String)
  case usage(String?)
  case configLine(place: String, String)

  package var description: String {
    switch self {
    case .commandLine(let message): "typedhtml-lint: \(message)"
    case .usage(let message): (message.map { "typedhtml-lint: \($0)\n" } ?? "") + usageLine
    case .configLine(let place, let message): inDependencyCheckout("\(place): error: \(message)")
    }
  }
}

/// No option names the part to show or a file to leave out: `ExamplePart` finds the one and the config holds the
/// other, so each is given in one place.
package struct LintArguments: Sendable {
  package let paths: [String]
  package let printsCounts: Bool
  package let partsFrom: [String]
  /// Files that name such a path a line, as the plugin gives each source file of the modules a target depends on.
  package let partsFromLists: [String]
  package let target: (name: String, manifestPath: String)?
  /// Decision 59: the plugin names each target of the package whose dependencies reach TypedHTML.
  package let usingTypedHTML: Set<String>
  /// Decision 60: each kit's package id and the path of its typedhtml-kit.txt.
  package let kits: [String: String]
  /// Decision 60: each target and the id of a kit's package its dependencies reach.
  package let reaches: [(target: String, package: String)]

  package init(_ arguments: [String]) throws(LintUsageError) {
    var paths: [String] = []
    var printsCounts = false
    var partsFrom: [String] = []
    var partsFromLists: [String] = []
    var manifest: String?
    var target: String?
    var usingTypedHTML: Set<String> = []
    var kits: [String: String] = [:]
    var reaches: [(target: String, package: String)] = []
    var remaining = arguments[...]
    while let argument = remaining.popFirst() {
      if argument == "--counts" {
        printsCounts = true
        continue
      }
      guard argument.hasPrefix("-") else {
        paths.append(argument)
        continue
      }
      guard let takes = optionValues[argument] else {
        throw .usage("unknown option \(argument)")
      }
      guard let value = remaining.popFirst() else {
        throw .commandLine("\(argument) takes \(takes)")
      }
      // A target's name may begin with a "-", so only an option of the tool's tells that the value was forgotten.
      guard value != "--counts", optionValues[value] == nil else {
        throw .commandLine("\(argument) takes \(takes), and \(value), an option, stands there")
      }
      switch argument {
      case "--parts-from": partsFrom.append(value)
      case "--parts-from-list": partsFromLists.append(value)
      case "--manifest": manifest = value
      case "--uses-typedhtml": usingTypedHTML.insert(value)
      case "--kit", "--reaches":
        guard let equals = value.firstIndex(of: "=") else {
          throw .commandLine("\(argument) takes \(takes)")
        }
        let (left, right) = (String(value[..<equals]), String(value[value.index(after: equals)...]))
        if argument == "--kit" { kits[left] = right } else { reaches.append((left, right)) }
      default: target = value
      }
    }
    guard !paths.isEmpty else { throw .usage(nil) }
    switch (target, manifest) {
    case (let name?, let manifest?): self.target = (name, manifest)
    case (nil, nil): self.target = nil
    default: throw .commandLine("--manifest and --target go together: give both")
    }
    self.paths = paths
    self.printsCounts = printsCounts
    self.partsFrom = partsFrom
    self.partsFromLists = partsFromLists
    self.usingTypedHTML = usingTypedHTML
    self.kits = kits
    self.reaches = reaches
  }
}

private let optionValues = [
  "--parts-from": "the path of a file or folder whose parts and type names count",
  "--parts-from-list": "the path of a file that names, a line each, what --parts-from takes",
  "--manifest": "the path of the package's Package.swift",
  "--target": "the name of the target the files are",
  "--uses-typedhtml": "the name of a target whose dependencies reach TypedHTML",
  "--kit": "<package id>=<path of its typedhtml-kit.txt>",
  "--reaches": "<target>=<package id of a kit its dependencies reach>",
]

let usageLine =
  "usage: typedhtml-lint [--counts] [--parts-from <path>]... [--manifest <path> --target <name>] <path>..."

package struct LintResult: Equatable, Sendable {
  package let output: [String]
  package let findings: [String]
}

/// Decision 60: the plugins a kit's `typedhtml-kit.txt` names, one `--plugin <name>` a line.
package func kitPlugins(_ text: String, file: String) throws(LintUsageError) -> [String] {
  var plugins: [String] = []
  for line in configLines(text) {
    guard line.option == "--plugin", !line.value.isEmpty, !line.value.contains(" ") else {
      throw .configLine(
        place: "\(file):\(line.number)",
        "a kit's typedhtml-kit.txt takes --plugin <name>, the name of the kit's lint plugin")
    }
    plugins.append(String(line.value))
  }
  return plugins
}

package func configPath(manifest: String) -> String {
  guard let slash = manifest.lastIndex(of: "/") else { return "typedhtml-lint.txt" }
  return manifest[...slash] + "typedhtml-lint.txt"
}

package struct LintConfig: Equatable, Sendable {
  package enum PathKind: Sendable {
    case file
    case folder
    case missing
  }

  package let excluded: [String: String]
  package let unlinted: [String: Unlinted]

  package struct Unlinted: Equatable, Sendable {
    package let reason: String
    /// Its line in typedhtml-lint.txt, where a line naming a target that is not judged is refused (decision 59).
    package let line: Int
  }

  /// Decision 66: what holds each target's classes, its `--stylesheet` lines or its `--unstyled` one.
  package let classes: [String: ClassSource]

  package enum ClassSource: Equatable, Sendable {
    case stylesheets([Stylesheet])
    case unstyled(reason: String, line: Int)
  }

  package struct Stylesheet: Equatable, Sendable {
    /// The path as its line has it, from the config's folder.
    package let written: String
    package let path: String
    /// What builds it; `nil` for one written by hand or shipped by a kit.
    package let command: String?
    package let line: Int

    package init(written: String, path: String, command: String? = nil, line: Int) {
      self.written = written
      self.path = path
      self.command = command
      self.line = line
    }
  }

  package static let empty = LintConfig()

  package init(
    excluded: [String: String] = [:], unlinted: [String: Unlinted] = [:],
    classes: [String: ClassSource] = [:]
  ) {
    self.excluded = excluded
    self.unlinted = unlinted
    self.classes = classes
  }

  package init(
    _ text: String, file: String, pathKind: (String) throws(LintUsageError) -> PathKind,
    targets: [ManifestTarget], usingTypedHTML: Set<String> = []
  ) throws(LintUsageError) {
    let folder = file.lastIndex(of: "/").map { String(file[...$0]) } ?? ""
    var excluded: [String: String] = [:]
    var excludingLines: [String: Int] = [:]
    var unlinted: [String: Unlinted] = [:]
    var classes: [String: ClassSource] = [:]
    for line in configLines(text) {
      let place = "\(file):\(line.number)"
      let value = line.value
      guard !value.isEmpty,
        ["--exclude", "--unlinted", "--stylesheet", "--unstyled"].contains(line.option)
      else {
        throw .configLine(
          place: place,
          "write one of: --exclude <path>=<reason>; --unlinted <target>: <reason>; --stylesheet <target>: <path>, built by <command>; --unstyled <target>: <reason>"
        )
      }
      if line.option == "--unlinted" {
        let (name, reason) = try unlintedLine(
          value, place: place, targets: targets, usingTypedHTML: usingTypedHTML)
        if let first = unlinted[name] {
          throw .configLine(
            place: place,
            "--unlinted \(name): line \(first.line) names \(name) too, and one reason would be lost; delete one of the two"
          )
        }
        unlinted[name] = Unlinted(reason: reason, line: line.number)
        continue
      }
      if line.option != "--exclude" {
        let (name, source) = try classLine(
          line.option, value, place: place, line: line.number, folder: folder,
          targets: targets, usingTypedHTML: usingTypedHTML)
        switch (classes[name], source) {
        case (nil, _): classes[name] = source
        case (.stylesheets(let sheets)?, .stylesheets(let more)):
          classes[name] = .stylesheets(sheets + more)
        default:
          throw .configLine(
            place: place,
            "\(line.option) \(name): a line above has \(name)'s classes another way, and a target has --stylesheet lines or one --unstyled line; delete one of the two"
          )
        }
        continue
      }
      guard let equals = value.firstIndex(of: "="),
        !value[value.index(after: equals)...].allSatisfy(\.isWhitespace)
      else {
        throw .configLine(
          place: place, "--exclude takes <path>=<reason>: say why the file is left out")
      }
      let written = trimmed(value[..<equals])
      let path = folder + written
      switch try pathKind(path) {
      case .file:
        if let first = excludingLines.updateValue(line.number, forKey: standardized(path)) {
          throw .configLine(
            place: place,
            "--exclude \(written): line \(first) leaves that file out too, and one reason would be lost; delete one of the two"
          )
        }
        excluded[standardized(path)] = String(value[value.index(after: equals)...])
      case .folder:
        throw .configLine(place: place, "--exclude \(written) is a folder; name each file")
      case .missing:
        throw .configLine(place: place, "--exclude \(written): no such file")
      }
    }
    self.init(excluded: excluded, unlinted: unlinted, classes: classes)
  }
}

/// Decision 66: `<target>: <path>[, built by <command>]` or `<target>: <reason>`, a target that applies the plugin.
private func classLine(
  _ option: String, _ value: Substring, place: String, line: Int, folder: String,
  targets: [ManifestTarget], usingTypedHTML: Set<String>
) throws(LintUsageError) -> (target: String, source: LintConfig.ClassSource) {
  let sheet = option == "--stylesheet" ? StylesheetLine(value) : nil
  guard let colon = value.firstIndex(of: ":"),
    case let given = trimmed(value[value.index(after: colon)...]), !given.isEmpty,
    option == "--unstyled" || sheet != nil
  else {
    throw .configLine(
      place: place,
      option == "--unstyled"
        ? "--unstyled takes <target>: <reason>: say why no stylesheet defines the target's classes"
        : "--stylesheet takes <target>: <path>, built by <command>, or the path alone for a stylesheet written by hand or shipped by a kit"
    )
  }
  let name = String(trimmed(value[..<colon]))
  switch targets.first(where: { $0.name == name })?.lint {
  case nil where !usingTypedHTML.contains(name) && !targets.contains { $0.name == nil }:
    throw .configLine(place: place, "\(option) \(name): \(namesNoTarget(name))")
  case .omitted:
    throw .configLine(
      place: place,
      "\(option) \(name): \(name) does not apply the TypedHTMLLint plugin, which alone reads its classes; delete this line"
    )
  case nil, .applied, .unread: break
  }
  guard let sheet else { return (name, .unstyled(reason: String(given), line: line)) }
  return (
    name,
    .stylesheets([
      LintConfig.Stylesheet(
        written: sheet.path, path: folder + sheet.path, command: sheet.command, line: line)
    ])
  )
}

/// Of a line for a target that neither the reader nor SwiftPM's list has: whether another call declares it is not known.
private func namesNoTarget(_ name: String) -> String {
  "the manifest, as far as it is read, declares no .target, .executableTarget or .testTarget named \(name), and none of that name reaches TypedHTML; delete this line"
}

/// Decision 47: `<target>: <reason>`, a target of the manifest that does not apply the plugin.
private func unlintedLine(
  _ value: Substring, place: String, targets: [ManifestTarget], usingTypedHTML: Set<String>
) throws(LintUsageError) -> (name: String, reason: String) {
  guard let colon = value.firstIndex(of: ":"),
    !value[value.index(after: colon)...].allSatisfy(\.isWhitespace)
  else {
    throw .configLine(
      place: place, "--unlinted takes <target>: <reason>: say why the target builds no page")
  }
  let name = String(trimmed(value[..<colon]))
  let reason = String(value[value.index(after: colon)...].drop(while: \.isWhitespace))
  switch targets.first(where: { $0.name == name })?.lint {
  case nil where usingTypedHTML.contains(name) || targets.contains { $0.name == nil }:
    return (name, reason)
  case nil:
    throw .configLine(place: place, "--unlinted \(name): \(namesNoTarget(name))")
  case .applied:
    throw .configLine(
      place: place,
      "--unlinted \(name): \(name) applies the TypedHTMLLint plugin; delete this line")
  case .omitted, .unread:
    return (name, reason)
  }
}

func standardized(_ path: String) -> String {
  var components: [Substring] = []
  for component in path.split(separator: "/") where component != "." {
    if component == "..", let last = components.last, last != ".." {
      components.removeLast()
    } else {
      components.append(component)
    }
  }
  let joined = components.joined(separator: "/")
  if path.hasPrefix("/") { return "/" + joined }
  return joined.isEmpty ? "." : joined
}

/// The path that leads from the folder `base` to `folder`, both absolute; "." where they are one.
package func relativePath(of folder: String, from base: String) -> String {
  let (to, from) = (
    standardized(folder).split(separator: "/"), standardized(base).split(separator: "/")
  )
  let shared = zip(to, from).prefix { $0 == $1 }.count
  let steps = Array(repeating: "..", count: from.count - shared) + to.dropFirst(shared)
  return steps.isEmpty ? "." : steps.joined(separator: "/")
}

package struct LintTarget: Sendable {
  package let name: String
  package let manifest: (path: String, text: String)
  package let config: LintConfig
  /// Decision 59: the targets judged, those whose dependencies reach TypedHTML, as the plugin reads them.
  package let usingTypedHTML: Set<String>
  /// Decision 60: each target whose dependencies reach a kit, the kit's package id, and a plugin it declares.
  package let kitPlugins: [KitPlugin]
  /// Decision 66: each kit this target's dependencies reach, for the refusal that says where a kit's stylesheet is.
  package let kits: [Kit]
  /// Decision 66: the classes that the selectors of each stylesheet the config names for this target name
  /// (`stylesheetClasses`), by its path; none for one not there.
  package let stylesheets: [String: Set<String>]

  package struct KitPlugin: Equatable, Sendable {
    package let target: String
    package let package: String
    package let plugin: String

    package init(target: String, package: String, plugin: String) {
      self.target = target
      self.package = package
      self.plugin = plugin
    }
  }

  package struct Kit: Equatable, Sendable {
    /// The id of its package.
    package let package: String
    /// Its folder in this build, as a path from the config's folder.
    package let folder: String

    package init(package: String, folder: String) {
      self.package = package
      self.folder = folder
    }
  }

  package init(
    name: String, manifest: (path: String, text: String), config: LintConfig,
    usingTypedHTML: Set<String>, kitPlugins: [KitPlugin] = [], kits: [Kit] = [],
    stylesheets: [String: Set<String>] = [:]
  ) {
    self.name = name
    self.manifest = manifest
    self.config = config
    self.usingTypedHTML = usingTypedHTML
    self.kitPlugins = kitPlugins
    self.kits = kits
    self.stylesheets = stylesheets
  }
}

/// What a run asks of every file it is given before it judges one.
private struct GatheredNames {
  /// The element types and the parts, whose inits `bodyRuleFindings` counts.
  private(set) var builders = elementTypeNames
  private(set) var declared: Set<String> = []
  private(set) var classes = ClassPlaces()

  mutating func add(_ tokens: [Token], parts: [String], readsClasses: Bool) {
    builders.formUnion(parts)
    declared.formUnion(declaredTypeNames(tokens))
    if readsClasses { classes.add(tokens) }
  }
}

/// The first part of the file first by its path, which a refusal names as an example.
private struct ExamplePart {
  private var first: (path: String, line: Int)?

  mutating func offer(_ path: String, line: Int?) {
    guard let line, first.map({ path < $0.path }) ?? true else { return }
    first = (path, line)
  }

  var place: String? { first.map { "\($0.path):\($0.line)" } }
}

/// The files are given by their paths, and `read` gives the text of one. They are read one after another, and of each its
/// names alone are kept, so that memory does not follow the size of a target or of the modules it depends on; a file
/// judged is read a second time, once the names of all are known.
///
/// Parts and type names are read from the excluded files and `partSources` too: a part declared there still counts
/// where it is called (decision 40), and a type of the site's own is never read as TypedHTML's.
package func lint<Failure: Error>(
  _ files: [String], partSources: [String], printsCounts: Bool, target: LintTarget?,
  read: (String) throws(Failure) -> String
) throws(Failure) -> LintResult {
  let excluded = target?.config.excluded ?? [:]
  let reason = { (path: String) in excluded[standardized(path)] }
  let scanned = files.filter { reason($0) == nil }
  var names = GatheredNames()
  var (own, others) = (ExamplePart(), ExamplePart())
  for (path, isPartSource) in files.map({ ($0, false) }) + partSources.map({ ($0, true) }) {
    let tokens = lex(try read(path))
    let parts = partDeclarations(in: tokens)
    names.add(tokens, parts: parts.map(\.name), readsClasses: target != nil)
    if isPartSource {
      others.offer(path, line: parts.first?.line)
    } else if reason(path) == nil {
      own.offer(path, line: parts.first?.line)
    }
  }
  let example = own.place ?? others.place
  var findings: [String] = []
  var settings: (text: String, isRead: Bool)?
  var unlinted: [String] = []
  var notJudged: [(target: String, why: String)] = []
  /// Decision 47: the targets found to apply the plugin, by the run that judges them.
  var judged: [String] = []
  var knowsNoOther = false
  /// Decision 47: whose run judges the others, where that is not this one's.
  var judgedElsewhere: String?
  if let target {
    let manifest = target.manifest
    // Decision 47: one target judges the others, so a build says each refusal once; not a test target when another
    // applies the plugin, as a plain `swift build` builds no test target.
    let targets = manifestTargets(manifest.text)
    // One that SwiftPM names, a test target too, comes before one it does not, which the manifest may declare for some
    // builds alone: in the others its run is none.
    let applying = targets.filter(\.lint.isApplied)
    let built = applying.filter { $0.name.map { target.usingTypedHTML.contains($0) } ?? false }
    let judging =
      built.first { $0.kind != .test } ?? built.first ?? applying.first { $0.kind != .test }
      ?? applying.first
    let judgesHere = judging?.name == target.name
    // The one that applies the plugin is none that SwiftPM names as reaching TypedHTML: it builds no page, and its run
    // refuses the others all the same, or the manifest declares it for other builds than this. No run can tell which.
    let mayBeOfNoRun = built.isEmpty && !target.usingTypedHTML.isEmpty
    // With none read as applying the plugin no run is the one that judges: each says so of itself, as each does where
    // that run may be none.
    if judging == nil || judgesHere || mayBeOfNoRun {
      judged = applying.compactMap(\.name).filter(target.usingTypedHTML.contains)
      // Decision 59: a target whose dependencies do not reach TypedHTML builds no page, and is not judged.
      for other in targets where !other.lint.isApplied {
        guard let name = other.name, target.usingTypedHTML.contains(name) else { continue }
        if let line = target.config.unlinted[name] {
          unlinted.append("\(name): \(line.reason)")
        } else if case .unread(let why) = other.lint {
          notJudged.append((name, why))
        } else if let judging, judgesHere {
          findings.append(
            "\(manifest.path):\(other.line): error: target \(name) builds without the TypedHTMLLint plugin: \(fixOfAMissingPlugin(on: name, asOn: judging, of: target))"
          )
        } else {
          notJudged.append((name, notRefused(without: "TypedHTMLLint", judging: judging)))
        }
      }
      // A target that reaches TypedHTML and that no call read has the name of.
      let whereDeclared = targetsNotFound(in: manifest.text)
      for name in target.usingTypedHTML.subtracting(targets.compactMap(\.name)).sorted() {
        if let line = target.config.unlinted[name] {
          unlinted.append("\(name): \(line.reason)")
        } else {
          notJudged.append((name, whereDeclared(name)))
        }
      }
      // Decision 60: a target building with a kit applies the kit's own plugin, as it applies this one.
      var kitTargets: [String: [ManifestTarget]] = [:]
      for need in target.kitPlugins {
        let parsed =
          kitTargets[need.plugin] ?? manifestTargets(manifest.text, plugin: need.plugin)
        kitTargets[need.plugin] = parsed
        guard let other = parsed.first(where: { $0.name == need.target }) else {
          notJudged.append(("\(need.target) for \(need.plugin)", whereDeclared(need.target)))
          continue
        }
        switch other.lint {
        case .applied: break
        case .unread(let why): notJudged.append(("\(need.target) for \(need.plugin)", why))
        case .omitted where !judgesHere:
          notJudged.append(
            (
              "\(need.target) for \(need.plugin)",
              notRefused(without: need.plugin, judging: judging)
            ))
        case .omitted:
          findings.append(
            "\(manifest.path):\(other.line): error: target \(need.target) depends on \(need.package), whose kit is checked by its \(need.plugin) plugin: add .plugin(name: \"\(need.plugin)\", package: \"\(need.package)\") to its plugins: (or, where the manifest gives that dependency a name: of its own, that name as the package:)"
          )
        }
      }
      let config = configPath(manifest: manifest.path)
      for (name, line) in target.config.unlinted.sorted(by: { $0.value.line < $1.value.line })
      where (judging == nil || judgesHere) && !target.usingTypedHTML.isEmpty
        && !target.usingTypedHTML.contains(name) && targets.contains(where: { $0.name == name })
      {
        findings.append(
          "\(config):\(line.line): error: --unlinted \(name): \(name)'s dependencies do not reach TypedHTML, so it builds no page and is not judged; delete this line"
        )
      }
    }
    knowsNoOther = target.usingTypedHTML.isEmpty
    if let judging, let name = judging.name, !judgesHere, !knowsNoOther {
      judgedElsewhere =
        (judging.kind == .test
          ? "test target \(name), which a plain swift build does not run" : "target \(name)")
        + (mayBeOfNoRun
          ? ", where this build has that target, as SwiftPM does not name it as reaching TypedHTML"
          : "")
    }
    switch warningsAsErrors(manifest: manifest.text, target: target.name) {
    case .set:
      settings = ("target \(target.name) builds with warnings as errors", true)
    case .refused(let line, let text):
      findings.append("\(manifest.path):\(line): error: \(text)")
    case .unread(let why):
      settings = ("target \(target.name)'s settings not read (\(manifest.path)): \(why)", false)
    }
  }
  let reader = target.map { _ in ClassReader(names.classes, declared: names.declared) }
  var sizes: [(file: String, size: BodySize)] = []
  var judgedFiles: [(path: String, body: [Finding], consumer: [Finding])] = []
  var written: [(path: String, literals: [ClassLiteral])] = []
  for path in scanned {
    // The second read of these files, as their tokens are not kept. One written between the two is judged as it stands
    // now, by the names it held before: a name it has just been given may be refused as one nothing declares, or one of
    // TypedHTML's judged that is the site's own by now. No run is wrong for long: a build runs this again on a file that
    // changed since it began, as the file is an input of the command.
    let tokens = lex(try read(path))
    let found = bodyRuleFindings(tokens, builders: names.builders, example: example)
    sizes += found.sizes.map { (path, $0) }
    judgedFiles.append(
      (
        path, found.findings,
        target == nil ? [] : consumerFindings(tokens, declared: names.declared)
      ))
    if let reader { written.append((path, reader.literals(in: tokens))) }
  }
  let classes = target.map { classFindings(of: $0, in: written) }
  findings += classes?.targetFindings ?? []
  for (path, body, consumer) in judgedFiles {
    // A class no name at all is refused by both readers, in one text.
    let undefined = (classes?.findings[path] ?? []).filter { !consumer.contains($0) }
    let ordered = (body + consumer + undefined).enumerated().sorted {
      ($0.element.line, $0.offset) < ($1.element.line, $1.offset)
    }
    findings += ordered.map { "\(path):\($0.element.line): error: \($0.element.text)" }
  }
  sizes.sort {
    ($0.size.elements, $1.file, $1.size.line) > ($1.size.elements, $0.file, $0.size.line)
  }
  var output: [String] = []
  if printsCounts {
    output += sizes.filter { $0.size.elements > 0 }.map {
      "\($0.file):\($0.size.line): \($0.size.name): \($0.size.elements)"
    }
  }
  if findings.isEmpty {
    let largest = sizes.first(where: { $0.size.elements > 0 }).map {
      "\($0.size.elements) elements (\($0.file):\($0.size.line) \($0.size.name))"
    }
    let excludedFiles = files.compactMap { path in reason(path).map { "\(path): \($0)" } }
    var summary =
      "typedhtml-lint: \(files.count - excludedFiles.count) files, largest body \(largest ?? "none"), limit \(bodyElementLimit)"
    if !excludedFiles.isEmpty {
      summary += "; \(excludedFiles.count) excluded (\(excludedFiles.joined(separator: "; ")))"
    }
    if !judged.isEmpty {
      summary +=
        "; \(judged.count) targets judged for the plugin (\(judged.joined(separator: ", ")))"
    }
    if let judgedElsewhere {
      summary += "; targets judged for the plugin by the run of \(judgedElsewhere)"
    }
    if !unlinted.isEmpty {
      summary += "; \(unlinted.count) unlinted (\(unlinted.joined(separator: "; ")))"
    }
    if !notJudged.isEmpty {
      summary +=
        "; \(notJudged.count) targets not judged (\(byReason(notJudged).joined(separator: "; ")))"
    }
    if knowsNoOther {
      summary += "; no other target judged for the plugin: no --uses-typedhtml"
    }
    if let held = classes?.summary {
      summary += "; \(held)"
    }
    if let settings {
      summary += "; \(settings.text)"
    }
    if !notJudged.isEmpty || settings?.isRead == false {
      summary +=
        "; what is not followed is refused in no build: write it as a list, a let or a + to have it checked, or leave it"
    }
    if target == nil {
      summary += "; consumer rules off: no --target"
    }
    output.append(summary)
  }
  return LintResult(output: output, findings: findings.map(inDependencyCheckout))
}

/// Each reason once, after the targets it is of.
private func byReason(_ notJudged: [(target: String, why: String)]) -> [String] {
  var targets: [String: [String]] = [:]
  for (target, why) in notJudged { targets[why, default: []].append(target) }
  return notJudged.compactMap { _, why in
    targets.removeValue(forKey: why).map { "\($0.joined(separator: ", ")): \(why)" }
  }
}

/// Of a target without the plugin, in a run that refuses no other: no run does, or that of `judging` alone.
private func notRefused(without plugin: String, judging: ManifestTarget?) -> String {
  guard let name = judging?.name else {
    return
      "without the \(plugin) plugin, and no run refuses that, as the reader finds TypedHTMLLint for sure on no target"
  }
  return "without the \(plugin) plugin, which the run of target \(name) alone refuses"
}

/// Decision 47: what mends the target `name`: the plugin to add, with the `package:` the manifest gives it for
/// `judging`, the target this run is for, or the line of typedhtml-lint.txt that names the target.
private func fixOfAMissingPlugin(
  on name: String, asOn judging: ManifestTarget, of target: LintTarget
) -> String {
  let line = "in typedhtml-lint.txt as --unlinted \(name): <why it builds no page>"
  if case .applied(let package?) = judging.lint {
    return
      "add .plugin(name: \"TypedHTMLLint\", package: \"\(package)\") to its plugins:, or name it \(line)"
  }
  return
    "add that plugin to its plugins: as the manifest gives it to target \(target.name) (\(target.manifest.path):\(judging.line)), .plugin(name: \"TypedHTMLLint\", package: …) with the same package:, which this lint does not read as one name (look in \(target.name)'s plugins:, in a constant it names, or in a loop over package.targets); or name \(name) \(line)"
}

/// Decision 62: a refusal in a package SwiftPM or Xcode checked out as a dependency is no line its reader can mend
/// there, as the build replaces the checkout: it says the package's version predates the rule.
package func inDependencyCheckout(_ finding: String) -> String {
  let components = finding.prefix { $0 != ":" }.split(separator: "/")
  guard
    let checkouts = components.indices.dropFirst().dropLast(2).first(where: {
      components[$0] == "checkouts" && [".build", "SourcePackages"].contains(components[$0 - 1])
    })
  else { return finding }
  let package = components[checkouts + 1]
  return finding
    + " (this file is in the checkout of the dependency \(package), which the build replaces: its version predates the rule, so move \(package) to a version made for this TypedHTML)"
}
