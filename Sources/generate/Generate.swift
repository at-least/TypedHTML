import Foundation

@main
enum Generate {
  static func main() throws {
    let generation = try generate(Inputs(root: packageRoot))
    for file in generation.files {
      try file.source.write(
        toFile: packageRoot + "/" + file.path, atomically: true, encoding: .utf8)
    }
    for line in generation.files.map(\.report) + generation.notes {
      print(line)
    }
  }
}

/// `var`, so that a test changes one page to reach a refusal the committed pages never do.
struct Inputs {
  var indices: String
  var input: String
  var groupingContent: String
  var htmlARIA: String
  var waiARIA: String
  var htmxReference: String
  var gomponentsElements: String
  var gomponentsAttributes: String
  var librarySources: [String]

  init(root: String) throws {
    func page(_ path: String) throws -> String {
      try String(contentsOfFile: root + "/spec/" + path, encoding: .utf8)
    }
    indices = try page("indices.html")
    input = try page("input.html")
    groupingContent = try page("grouping-content.html")
    htmlARIA = try page("html-aria.html")
    waiARIA = try page("wai-aria-1.2.html")
    htmxReference = try page("htmx/reference.html")
    gomponentsElements = try page("gomponents/html-elements.go.txt")
    gomponentsAttributes = try page("gomponents/html-attributes.go.txt")
    let directory = root + "/Sources/TypedHTML"
    librarySources = try FileManager.default.contentsOfDirectory(atPath: directory).sorted()
      .filter { $0.hasSuffix(".swift") && !$0.hasSuffix(".generated.swift") }
      .map { try String(contentsOfFile: directory + "/" + $0, encoding: .utf8) }
  }
}

struct GeneratedFile {
  let path: String
  let source: String
  let report: String
}

struct Generation {
  let files: [GeneratedFile]
  let notes: [String]
}

/// Built in memory, so that a refusal leaves every file unwritten.
func generate(_ inputs: Inputs) throws -> Generation {
  let spec = try Spec(inputs)
  let problems = additionProblems(
    elements: addedElements, attributes: addedAttributes, emitted: spec.emitted,
    indexElements: spec.indexElements, indexAttributes: Set(spec.attributeRows.map(\.name)),
    htmxReference: inputs.htmxReference)
  guard problems.isEmpty else {
    throw SpecError(
      description: "Sources/generate/Additions.swift: " + problems.joined(separator: "; "))
  }
  for row in spec.attributeRows {
    if case .command(let keywords) = row.kind, keywords != buttonCommandKeywords {
      throw SpecError(
        description:
          "the command keywords are now \(keywords): give Sources/TypedHTML/ButtonCommand.swift each, then buttonCommandKeywords in Sources/generate/Spec.swift"
      )
    }
  }
  let emitter = try Emitter(spec: spec)
  let aria = try ARIAEmitter(page: inputs.waiARIA)
  let svg = try SVGEmitter(elements: svgElements)
  let elementsSource = try emitter.source
  let literalSources = inputs.librarySources + [elementsSource, aria.source, svg.source]
  let files = [
    GeneratedFile(
      path: elementsGeneratedPath, source: elementsSource,
      report: "wrote \(elementsGeneratedPath): \(spec.elements.count) elements"),
    GeneratedFile(
      path: ariaGeneratedPath, source: aria.source,
      report:
        "wrote \(ariaGeneratedPath): \(aria.properties.count) states and properties, \(aria.roles.count) roles"
    ),
    GeneratedFile(
      path: checkGeneratedPath,
      source: try CheckTablesEmitter(
        indices: inputs.indices, waiARIA: inputs.waiARIA, htmlARIARows: spec.htmlARIARows
      ).source,
      report: "wrote \(checkGeneratedPath)"),
    GeneratedFile(
      path: svgGeneratedPath, source: svg.source,
      report: "wrote \(svgGeneratedPath): \(svg.elements.count) elements"),
    GeneratedFile(
      path: elementNamesPath,
      source: try elementNamesSource(
        librarySources: inputs.librarySources, emitter: emitter, svg: svg)
        + literalParametersSource(literalSources),
      report: "wrote \(elementNamesPath)"),
    GeneratedFile(
      path: attributeNamesPath,
      source: attributeNamesSource(
        rows: emitter.typedAttributesRows + svg.typedAttributesRows,
        htmlGlobals: emitter.htmlGlobals, svgGlobals: svg.svgGlobals),
      report: "wrote \(attributeNamesPath)"),
  ]
  return Generation(files: files, notes: notes(spec))
}

private func notes(_ spec: Spec) -> [String] {
  var notes = spec.unmapped.map { "not mapped: \($0.name): \($0.reason)" }
  notes += spec.rowless.map { "no attributes-table row, typed String: \($0)" }
  notes += spec.openKeywordLists.map { "open keyword list, typed String: \($0)" }
  notes += omittedGlobalAttributes.sorted { $0.key < $1.key }.map {
    "not taken: global \($0.key): \($0.value)"
  }
  notes += omittedAttributes.map {
    "not taken: \($0.element)'s \($0.attribute): \($0.reason)"
  }
  notes.append("event handlers, not typed: \(spec.eventHandlers.joined(separator: ", "))")
  notes.append(
    "not emitted (neither gomponents' nor an addition, decision 38), elements: \(spec.notEmittedElements.joined(separator: ", "))"
  )
  notes.append("not emitted, attributes: \(spec.notEmittedAttributes.joined(separator: ", "))")
  return notes
}

let elementsGeneratedPath = "Sources/TypedHTML/Elements.generated.swift"
let ariaGeneratedPath = "Sources/TypedHTML/ARIA.generated.swift"
let checkGeneratedPath = "Sources/TypedHTML/Check.generated.swift"
let elementNamesPath = "Sources/SourceRules/ElementNames.generated.swift"

/// The hand-written declarations are read as text, not listed here: a list would miss a protocol or a walked type
/// added there.
func elementNamesSource(librarySources: [String], emitter: Emitter, svg: SVGEmitter) throws
  -> String
{
  let nodeProtocols = try nodeProtocolNames(in: librarySources)
  var names = Set(emitter.spec.elements.flatMap(typeNames)).union(svg.elements.map(\.typeName))
  for source in librarySources {
    for line in source.split(separator: "\n") where line.hasPrefix("public struct ") {
      let declaration = line.dropFirst("public struct ".count)
      guard let colon = declaration.firstIndex(of: ":"),
        declaration[colon...].contains("WalkedNode")
      else { continue }
      names.insert(String(declaration[..<colon]))
    }
  }
  var out = "// Code generated by swift run generate. DO NOT EDIT.\n"
  out +=
    "// From Sources/generate's tables and Sources/TypedHTML: each element type, which typedhtml-lint counts, each\n"
  out +=
    "// protocol a site's own type conforms to to be a part, and each it takes only through a part, which it refuses\n"
  out += "// (DESIGN.md decision 40).\n\n"
  out += "package let elementTypeNames: Set<String> = [\n"
  for name in names.sorted() {
    out += "  \"\(name)\",\n"
  }
  out += "]\n\n"
  out += "let partProtocolNames: Set<String> = ["
  out += partProtocolNames.map { "\"\($0)\"" }.joined(separator: ", ") + "]\n\n"
  out += "package let nodeProtocolNames: Set<String> = ["
  out += nodeProtocols.map { "\"\($0)\"" }.joined(separator: ", ") + "]\n"
  return out
}

let partProtocolNames = ["FlowPart", "PhrasingPart"]

/// A part protocol renamed stops the generator here, where the lint's part finder would silently find no part.
func nodeProtocolNames(in sources: [String]) throws -> [String] {
  var refined: [String: [String]] = [:]
  for source in sources {
    for line in source.split(separator: "\n") where line.hasPrefix("public protocol ") {
      let declaration = line.dropFirst("public protocol ".count)
      let name = declaration.prefix { $0.isLetter || $0.isNumber || $0 == "_" }
      let clause = declaration.dropFirst(name.count).drop { $0 == " " }
      guard clause.hasPrefix(":") else {
        refined[String(name)] = []
        continue
      }
      let end =
        clause.firstRange(of: " where ")?.lowerBound ?? clause.firstIndex(of: "{")
        ?? clause.endIndex
      refined[String(name)] = clause.dropFirst()[..<end].split(separator: ",").map {
        String($0.trimmingCharacters(in: .whitespaces))
      }
    }
  }
  var names: Set<String> = ["Node"]
  var grew = true
  while grew {
    let next = names.union(refined.filter { $0.value.contains(where: names.contains) }.keys)
    grew = next.count > names.count
    names = next
  }
  let missing = partProtocolNames.filter { !names.contains($0) }
  guard missing.isEmpty else {
    throw SpecError(
      description:
        "Sources/TypedHTML: no public protocol refining Node named \(missing.joined(separator: ", ")); correct partProtocolNames in Sources/generate/Generate.swift"
    )
  }
  return names.subtracting(partProtocolNames).sorted()
}

let packageRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
  .deletingLastPathComponent()
  .deletingLastPathComponent().path

/// Each public type's init labels whose value's literal `typedhtml-lint` judges as the value's init would: `Words`
/// (decision 55), `ID` and `[ID]`, `[Class]`, `LanguageTag` (19) and `FormName` (43), read from the library's text. A
/// label another available init of the type takes as another type is left out: as a `String`, a literal there is the
/// `String` (`DataAttribute(name:value:)`, whose `data-x=""` is valid), as the value's literal init is disfavored. An
/// unavailable init only names a fix.
func literalParametersSource(_ sources: [String]) -> String {
  let kinds = [
    "Words": "words", "ID": "id", "[ID]": "idList", "[Class]": "classList",
    "LanguageTag": "languageTag", "FormName": "formName",
  ]
  // Each label's types across the type's available inits: a label of overloads of two types is left out, as a
  // literal there picks by the overload's other arguments.
  var given: [String: [String: Set<String>]] = [:]
  for source in sources {
    for (type, label, valueType, unavailable) in initParameters(source)
    where label != "_" && !unavailable {
      given[type, default: [:]][label, default: []].insert(valueType)
    }
  }
  let labels = given.mapValues { types in
    types.compactMapValues { $0.count == 1 ? $0.first.flatMap { kinds[$0] } : nil }
  }.filter { !$0.value.isEmpty }
  var out =
    "\n/// Each library type's init labels whose literal is judged as the value's init judges it.\n"
  out += "package let literalParameters: [String: [String: LiteralValue]] = [\n"
  for (type, all) in labels.sorted(by: { $0.key < $1.key }) {
    let kept = all.sorted { $0.key < $1.key }
    out +=
      "  \"\(type)\": [" + kept.map { "\"\($0.key)\": .\($0.value)" }.joined(separator: ", ")
      + "],\n"
  }
  return out + "]\n"
}

/// Each `public init(…)` parameter of a source, in order, as its label, its type without `?` and default, and whether
/// the init is unavailable, with the declaration the init stands in.
private func initParameters(_ source: String) -> [(
  type: String, label: String, valueType: String, unavailable: Bool
)] {
  var found: [(type: String, label: String, valueType: String, unavailable: Bool)] = []
  var type: String?
  var attributes = ""
  var parameters: String?
  var depth = 0
  var unavailable = false
  for line in source.split(separator: "\n") {
    var trimmed = line.drop { $0 == " " }
    if parameters == nil {
      for keyword in ["public struct ", "public enum ", "extension "]
      where trimmed.hasPrefix(keyword) {
        type = String(trimmed.dropFirst(keyword.count).prefix { $0.isLetter || $0.isNumber })
      }
      if trimmed.hasPrefix("@") || !attributes.isEmpty && !trimmed.hasPrefix("public ") {
        attributes += trimmed
        continue
      }
      guard trimmed.hasPrefix("public init(") else {
        attributes = ""
        continue
      }
      unavailable = attributes.contains("unavailable")
      attributes = ""
      parameters = ""
      depth = 1
      trimmed = trimmed.dropFirst("public init(".count)
    }
    for character in trimmed {
      if "([".contains(character) { depth += 1 }
      if ")]".contains(character) { depth -= 1 }
      if depth == 0 { break }
      parameters?.append(character)
    }
    guard depth == 0, let text = parameters, let type else {
      parameters?.append(" ")
      continue
    }
    parameters = nil
    for parameter in topLevelParts(text) {
      let parts = parameter.split(separator: ":", maxSplits: 1)
      guard parts.count == 2, let label = parts[0].split(separator: " ").first else { continue }
      var valueType = parts[1].prefix { $0 != "=" }.trimmingCharacters(in: .whitespaces)
      if valueType.hasSuffix("?") { valueType.removeLast() }
      found.append((type, String(label), valueType, unavailable))
    }
  }
  return found
}

/// The text split at each `,` outside brackets.
private func topLevelParts(_ text: String) -> [String] {
  var parts = [""]
  var depth = 0
  for character in text {
    if "([<".contains(character) { depth += 1 }
    if ")]>".contains(character) && !(character == ">" && parts[parts.count - 1].hasSuffix("-")) {
      depth -= 1
    }
    if character == "," && depth == 0 {
      parts.append("")
    } else {
      parts[parts.count - 1].append(character)
    }
  }
  return parts
}
