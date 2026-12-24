import Foundation
internal import SourceRules

@main
enum Generate {
  static func main() {
    exit(
      runGenerator(
        root: packageRoot, say: { print($0) },
        complain: { FileHandle.standardError.write(Data(($0 + "\n").utf8)) }))
  }
}

/// Writes each generated file below `root` and says so right after its write, so a run that fails at one has named
/// those it changed. An error is said in its own words, and gives the exit status 1.
func runGenerator(root: String, say: (String) -> Void, complain: (String) -> Void) -> Int32 {
  do {
    let generation = try generate(Inputs(root: root))
    for file in generation.files {
      do {
        try file.source.write(
          toFile: root + "/" + file.path, atomically: true, encoding: .utf8)
      } catch {
        throw SpecError(
          description:
            "\(file.path): cannot be written (\(error.localizedDescription)): see that a file can stand there, then run this again; a file not said above to be written is as it was"
        )
      }
      say(file.report)
    }
    generation.notes.forEach(say)
    return 0
  } catch {
    complain("generate: \(error)")
    return 1
  }
}

/// `var`, so that a test changes one page to reach a refusal the committed pages never do.
struct Inputs {
  var indices: String
  var input: String
  var formControls: String
  var groupingContent: String
  var htmlARIA: String
  var waiARIA: String
  var parsing: String
  var htmxReference: String
  var gomponentsElements: String
  var gomponentsAttributes: String
  var librarySources: [String]

  init(root: String) throws {
    func page(_ path: String) throws -> String {
      do {
        return try String(contentsOfFile: root + "/spec/" + path, encoding: .utf8)
      } catch {
        throw SpecError(
          description:
            "spec/\(path): cannot be read (\(error.localizedDescription)): git checkout -- spec/\(path) gives it back"
        )
      }
    }
    indices = try page("indices.html")
    input = try page("input.html")
    formControls = try page("form-control-infrastructure.html")
    groupingContent = try page("grouping-content.html")
    htmlARIA = try page("html-aria.html")
    waiARIA = try page("wai-aria-1.2.html")
    parsing = try page("parsing.html")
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
  let commandKeywords = buttonCommandKeywords(in: inputs.librarySources)
  for row in spec.attributeRows {
    if case .command(let keywords) = row.kind, keywords.sorted() != commandKeywords {
      throw SpecError(
        description:
          "spec: indices.html's command keywords are \(keywords.sorted()), where Sources/TypedHTML/ButtonCommand.swift writes \(commandKeywords): give the enum a case for each, written as the page has it"
      )
    }
  }
  let emitter = try Emitter(spec: spec)
  let aria = try ARIAEmitter(page: inputs.waiARIA)
  let svg = try SVGEmitter(elements: svgElements)
  let elementsSource = try emitter.source
  let literalSources = inputs.librarySources + [elementsSource, aria.source, svg.source]
  let autofill = try Autofill(formControls: inputs.formControls, input: inputs.input)
  let htmx = try htmxNames(in: inputs.htmxReference)
  let files = [
    GeneratedFile(
      path: elementsGeneratedPath, source: elementsSource,
      report: "wrote \(elementsGeneratedPath): \(spec.elements.count) elements"),
    GeneratedFile(
      path: autofillGeneratedPath, source: autofill.source,
      report: "wrote \(autofillGeneratedPath): \(autofill.fields.count) fields"),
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
      source: try attributeNamesSource(
        rows: emitter.typedAttributesRows + svg.typedAttributesRows,
        htmlGlobals: emitter.htmlGlobals, svgGlobals: svg.svgGlobals,
        urls: spec.attributeRows.filter { [.url, .filledURL, .urls].contains($0.kind) }.map(\.name),
        known: spec.attributeRows.map(\.name) + namesTheParserAdjusts(in: inputs.parsing)
          + eventHandlerNames(in: inputs.indices) + aria.properties.map(\.name) + ["role"]
          + htmx.attributes,
        browserEvents: browserEventNames(in: inputs.indices), htmxEvents: htmx.events),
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
let autofillGeneratedPath = "Sources/TypedHTML/Autofill.generated.swift"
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
  names.formUnion(walkedTypeNames(in: librarySources))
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

/// Decision 55: the keyword each case of the hand-written `ButtonCommand` writes, `case .close: "close"`, sorted.
private func buttonCommandKeywords(in sources: [String]) -> [String] {
  let file = sources.map(lex).first { tokens in
    declarations(in: tokens).contains { $0.keyword == "enum" && $0.name == "ButtonCommand" }
  }
  guard let tokens = file else { return [] }
  return tokens.indices.dropFirst(4).filter {
    tokens[$0 - 1].code == ":" && tokens[$0 - 4].code == "case"
  }.compactMap { tokens[$0].literal }.sorted()
}

func walkedTypeNames(in sources: [String]) -> [String] {
  sources.flatMap { declarations(in: lex($0)) }
    .filter { $0.keyword == "struct" && $0.isPublic && $0.inherited.contains("WalkedNode") }
    .map(\.name)
}

let partProtocolNames = ["FlowPart", "PhrasingPart"]

/// A part protocol renamed stops the generator here, where the lint's part finder would silently find no part.
func nodeProtocolNames(in sources: [String]) throws -> [String] {
  var refined: [String: [String]] = [:]
  for declaration in sources.flatMap({ declarations(in: lex($0)) })
  where declaration.keyword == "protocol" && declaration.isPublic {
    refined[declaration.name] = declaration.inherited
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
/// (decision 55), `ID` and `[ID]`, `[Class]`, `LanguageTag` (19), `FormName` (43) and `URLValue` (67), read from the library's text. A
/// label another available init of the type takes as another type is left out: as a `String`, a literal there is the
/// `String` (`DataAttribute(name:value:)`, whose `data-x=""` is valid), as the value's literal init is disfavored. An
/// unavailable init only names a fix.
func literalParametersSource(_ sources: [String]) -> String {
  let kinds = [
    "Words": "words", "ID": "id", "[ID]": "idList", "[Class]": "classList",
    "LanguageTag": "languageTag", "FormName": "formName", "URLValue": "url",
  ]
  // Each label's types across the type's available inits: a label of overloads of two types is left out, as a
  // literal there picks by the overload's other arguments.
  var given: [String: [String: Set<String>]] = [:]
  for source in sources {
    for found in swiftInits(in: source).inits where !found.isUnavailable {
      guard let type = found.typePath.last else { continue }
      for parameter in found.parameters where parameter.label != "_" {
        let valueType =
          parameter.type.hasSuffix("?") ? String(parameter.type.dropLast()) : parameter.type
        given[type, default: [:]][parameter.label, default: []].insert(valueType)
      }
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
