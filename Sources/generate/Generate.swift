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
  let wordsSources = inputs.librarySources + [elementsSource, aria.source, svg.source]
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
        + wordsParametersSource(wordsSources)
        + formNameElementsSource(wordsSources),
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

/// Decision 55: each public type's init parameters that take `Words`, read from the library's text, so
/// `typedhtml-lint` refuses a blank literal given to one, as the init would. A label another available init of the type
/// takes as a `String` is left out: a literal there is the `String` (`DataAttribute(name:value:)`, whose
/// `data-x=""` is valid), as `Words`' literal init is disfavored. An unavailable init's `String` only names a fix.
func wordsParametersSource(_ sources: [String]) -> String {
  var labels: [String: Set<String>] = [:]
  var stringLabels: [String: Set<String>] = [:]
  for source in sources {
    var type: String?
    var inInit = false
    var attributes = ""
    var initIsUnavailable = false
    for line in source.split(separator: "\n") {
      let trimmed = line.drop { $0 == " " }
      if trimmed.hasPrefix("public init(") {
        inInit = true
        initIsUnavailable = attributes.contains("unavailable")
        attributes = ""
      } else if trimmed.hasPrefix("@") || !attributes.isEmpty && !trimmed.hasPrefix("public ") {
        attributes += trimmed
      } else {
        attributes = ""
      }
      for keyword in ["public struct ", "public enum ", "extension "]
      where trimmed.hasPrefix(keyword) {
        type = String(trimmed.dropFirst(keyword.count).prefix { $0.isLetter || $0.isNumber })
      }
      guard inInit, let type else { continue }
      if trimmed.hasPrefix(")") || trimmed.hasSuffix("{") && !trimmed.hasPrefix("public init(") {
        inInit = false
        continue
      }
      for parameter in trimmed.dropFirst(trimmed.hasPrefix("public init(") ? 12 : 0).split(
        separator: ",")
      {
        let parts = parameter.split(separator: ":", maxSplits: 1).map {
          $0.trimmingCharacters(in: .whitespaces)
        }
        guard parts.count == 2 else { continue }
        let label = parts[0].split(separator: " ").first.map(String.init) ?? parts[0]
        let isString = ["String", "String?"].contains(parts[1]) || parts[1].hasPrefix("String? =")
        if isString && !initIsUnavailable { stringLabels[type, default: []].insert(label) }
        guard parts[1] == "Words" || parts[1].hasPrefix("Words?") || parts[1].hasPrefix("Words =")
        else { continue }
        labels[type, default: []].insert(label)
      }
    }
  }
  var out = "\n/// Each type's init labels that take `Words` (decision 55).\n"
  out += "package let wordsParameters: [String: Set<String>] = [\n"
  for (type, all) in labels.sorted(by: { $0.key < $1.key }) {
    let names = all.subtracting(stringLabels[type] ?? [])
    guard !names.isEmpty else { continue }
    out += "  \"\(type)\": [" + names.sorted().map { "\"\($0)\"" }.joined(separator: ", ") + "],\n"
  }
  return out + "]\n"
}

/// Decision 43: each element type whose `name:` parameter takes `FormName`, so `typedhtml-lint` refuses an empty or
/// `isindex` literal there and leaves `Form(name:)` and `Meta(name:)`, which take `String`, alone.
func formNameElementsSource(_ sources: [String]) -> String {
  var elements: Set<String> = []
  for source in sources {
    var type: String?
    var inInit = false
    for line in source.split(separator: "\n") {
      let trimmed = line.drop { $0 == " " }
      if trimmed.hasPrefix("public init(") {
        inInit = true
      }
      for keyword in ["public struct ", "public enum ", "extension "]
      where trimmed.hasPrefix(keyword) {
        type = String(trimmed.dropFirst(keyword.count).prefix { $0.isLetter || $0.isNumber })
      }
      guard inInit, let type else { continue }
      if trimmed.hasPrefix(")") || trimmed.hasSuffix("{") && !trimmed.hasPrefix("public init(") {
        inInit = false
        continue
      }
      for parameter in trimmed.dropFirst(trimmed.hasPrefix("public init(") ? 12 : 0).split(
        separator: ",")
      {
        let parts = parameter.split(separator: ":", maxSplits: 1).map {
          $0.trimmingCharacters(in: .whitespaces)
        }
        guard parts.count == 2, parts[0] == "name",
          parts[1] == "FormName" || parts[1].hasPrefix("FormName?")
        else { continue }
        elements.insert(type)
      }
    }
  }
  return "\n/// Each element type whose `name:` takes `FormName` (decision 43).\n"
    + "package let formNameElements: Set<String> = ["
    + elements.sorted().map { "\"\($0)\"" }.joined(separator: ", ") + "]\n"
}
