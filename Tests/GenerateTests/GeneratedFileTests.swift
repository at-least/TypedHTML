import Foundation
import Testing

@testable import generate

@Test func theGeneratedFileIsWhatTheGeneratorWritesNow() throws {
  let files = try generate(Inputs(root: packageRoot)).files
  #expect(
    files.map(\.path) == [
      elementsGeneratedPath, autofillGeneratedPath, ariaGeneratedPath, checkGeneratedPath,
      svgGeneratedPath,
      elementNamesPath, attributeNamesPath,
    ])
  for file in files {
    let got = try String(contentsOfFile: packageRoot + "/" + file.path, encoding: .utf8)
    #expect(got == file.source, "\(file.path) is stale: run swift run generate")
  }
}

/// A review leaves out what .gitattributes marks, so a file written by hand never has a name its pattern takes.
@Test func theFilesMarkedGeneratedAreThoseTheGeneratorWrites() throws {
  let mark = "/Sources/*/*.generated.swift linguist-generated"
  let marks = try String(contentsOfFile: packageRoot + "/.gitattributes", encoding: .utf8)
  #expect(
    marks.split(separator: "\n").filter {
      !$0.hasPrefix("#") && $0.contains("linguist-generated")
    } == [mark[...]],
    ".gitattributes: its one linguist-generated line is \(mark)")
  let named = try FileManager.default.subpathsOfDirectory(atPath: packageRoot + "/Sources")
    .filter { $0.hasSuffix(".generated.swift") }.map { "Sources/" + $0 }
  #expect(
    try named.sorted() == generatedSources().keys.sorted(),
    "a file swift run generate does not write is named *.generated.swift: give it another name")
}

/// Each file of spec/, by its path below it.
private func specFiles() throws -> [String] {
  pathsOfFiles(among: try FileManager.default.subpathsOfDirectory(atPath: packageRoot + "/spec"))
}

/// The paths that are neither a folder's nor of what a system leaves in one, as .DS_Store.
private func pathsOfFiles(among paths: [String]) -> [String] {
  paths.sorted().filter { path in
    !paths.contains { $0.hasPrefix(path + "/") } && !path.contains("/.") && !path.hasPrefix(".")
  }
}

@Test func aFolderAndWhatASystemLeavesInOneAreNoFilesOfSpec() {
  let paths = [".DS_Store", "films", "films/.DS_Store", "films/a.html", "cast.html"]
  #expect(pathsOfFiles(among: paths) == ["cast.html", "films/a.html"])
}

/// The files of spec/ that are copies of another's, which leaves out those written here.
private func pinnedFiles(of files: [String]) -> [String] {
  files.filter { $0 != "README.md" && $0 != "gomponents/versions" && !$0.hasSuffix(".date") }
}

/// The line of .gitattributes that marks a pinned file of spec/: its folder's pages or Go sources by their ending, any
/// other file by its name.
private func vendoredMark(_ path: String) -> String {
  let folder = path.split(separator: "/").dropLast().map { "/" + $0 }.joined()
  let name = path.split(separator: "/").last.map(String.init) ?? path
  let ending = [".html", ".go.txt"].first(where: name.hasSuffix).map { "*" + $0 }
  return "/spec\(folder)/\(ending ?? name) linguist-vendored"
}

/// A review leaves out what .gitattributes marks, so each pinned file of spec/ is marked and none of ours is.
@Test func theFilesMarkedVendoredAreThePinnedOnesOfSpec() throws {
  let files = try specFiles()
  let pinned = pinnedFiles(of: files)
  let marks = try String(contentsOfFile: packageRoot + "/.gitattributes", encoding: .utf8)
    .split(separator: "\n").map(String.init)
    .filter { !$0.hasPrefix("#") && $0.contains("linguist-vendored") }
  for mark in Set(pinned.map(vendoredMark)).subtracting(marks).sorted() {
    Issue.record("a pinned file of spec/ has no mark in .gitattributes: write the line \(mark)")
  }
  for mark in Set(marks).subtracting(pinned.map(vendoredMark)).sorted() {
    Issue.record(
      ".gitattributes marks a path that no pinned file of spec/ has: delete the line \(mark)")
  }
  for page in pinned where page.hasSuffix(".html") && !page.contains("/") {
    #expect(
      files.contains(page.dropLast(5) + ".date"),
      "spec/\(page) is marked as a pinned page and has no .date file naming its URL")
  }
}

/// spec/README.md's list tells what the code reads each pinned file for, so it names each, and no folder
/// and no file that is gone, of the names `disagreementsOfTheList` takes for one.
@Test func theListOfSpecsReadmeAgreesWithItsFiles() throws {
  let readme = try String(contentsOfFile: packageRoot + "/spec/README.md", encoding: .utf8)
  let (unlisted, gone) = disagreementsOfTheList(in: readme, with: try specFiles())
  for (name, files) in unlisted {
    let followed = name.hasSuffix("/") ? "its files" : "it"
    Issue.record(
      """
      \(files.map { "spec/" + $0 }.joined(separator: ", ")): pinned, and the list in spec/README.md has no \
      `\(name)`, where it names each pinned file in backticks, one in a folder by the folder its item begins with, an \
      item being a line that begins with "- " and the lines under it indented by two spaces: add to the list the line \
      "- `\(name)`: <what the code follows \(followed) for>", or, where the list still has it by an old name, write \
      `\(name)` in place of that name
      """)
  }
  for (line, name) in gone {
    let isFolder = name.hasSuffix("/")
    let putBack =
      if isFolder {
        "put its files back into spec/ from where the item says they come"
      } else if name.hasSuffix(".html") {
        "put the page and its .date into spec/ as the first paragraph of spec/README.md describes"
      } else if name.hasSuffix(".date") {
        "write it in spec/ as the first paragraph of spec/README.md describes a .date"
      } else {
        "put it back into spec/ from where the item says it comes"
      }
    Issue.record(
      """
      spec/README.md:\(line): the list names `\(name)`, and spec/ holds no such \
      \(isFolder ? "folder" : "file"), where each one the list names is there. Where the code follows it, \(putBack); \
      where spec/ has it by another name, write that name in place of `\(name)`; where the code follows it no more, \
      take `\(name)` and what is said of it out of the list; where the words mean nothing of spec/, write them \
      without the backticks
      """)
  }
}

@Test(arguments: [
  // A page is named in backticks, on any line of an item, and its .date needs no name.
  (
    "- `films.html`: a\n- `cast.html`: b,\n  `crew.html`: c", ["films.html", "films.date"],
    ["2: cast.html", "3: crew.html"]
  ),
  ("- `films.html`: a,\n  `cast.html`: b", ["cast.html", "films.html"], []),
  (
    "- films.html, crew.html, cast.html, sets.html, props.html: a",
    ["films.html", "crew.html", "cast.html", "sets.html", "props.html"],
    [
      "no cast.html for cast.html", "no crew.html for crew.html", "no films.html for films.html",
      "no props.html for props.html", "no sets.html for sets.html",
    ]
  ),
  // The name is the file's whole name.
  ("- `new-films.html`: a", ["films.html", "new-films.html"], ["no films.html for films.html"]),
  // The text before and after the list is not the list.
  (
    "As `films.html`.\n\n- `cast.html`: a\n\n`films.html` is free.", ["cast.html", "films.html"],
    ["no films.html for films.html"]
  ),
  ("As `films.html`.\n\n- `cast.html`: a\n\n`films.html` is free.", [], ["3: cast.html"]),
  // A folder's files are named by the folder an item begins with, not by a mention of it or by their own names.
  ("- `films/`: a", ["films/a.html", "films/old/b.txt"], []),
  (
    "- `cast/`: a", ["films/a.html", "films/old/b.txt"],
    ["no films/ for films/a.html, films/old/b.txt", "1: cast/"]
  ),
  ("- `cast.html`: as `films/`", ["cast.html", "films/a.html"], ["no films/ for films/a.html"]),
  ("- `a.html`: b", ["films/a.html"], ["no films/ for films/a.html"]),
  ("- `films/`: a", ["a.html"], ["no a.html for a.html", "1: films/"]),
  ("- `old/`: a", ["films/old/b.txt"], ["no films/ for films/old/b.txt", "1: old/"]),
  // Beside its folder a file may be named too, by its whole name.
  ("- `films/`: `a.html`", ["films/a.html"], []),
  ("- `films/`: `a.html`", ["films/cinema.html"], ["1: a.html"]),
  // A name is a file's by its ending; an ending alone, a pattern, a URL and other code are none.
  ("- `films/`: `films.date`, `a.go.txt`", ["films/a.html"], ["1: films.date", "1: a.go.txt"]),
  ("- `films/`: `new_b-1.2.html`", ["films/a.html"], ["1: new_b-1.2.html"]),
  (
    "- `films/`: `.html`, `*.html`, `https://example.com/a.html`, `Films.swift`, `video`, `cast/`",
    ["films/a.html"], []
  ),
  (
    "- `films/`: `Overview.html`, `my_Films.html`, `_a.html`, `1.html`, `xhtml`, `update`, `films.htmlx`",
    ["films/a.html"], ["1: Overview.html", "1: my_Films.html", "1: _a.html", "1: 1.html"]
  ),
  // A pinned file of another ending is named as any is.
  ("- `LICENSE`: a", ["LICENSE"], []),
])
func theListOfSpecsReadmeIsReadByItsItems(readme: String, files: [String], want: [String]) {
  let (unlisted, gone) = disagreementsOfTheList(in: readme, with: files)
  let got =
    unlisted.map { "no \($0.name) for \($0.files.joined(separator: ", "))" }
    + gone.map { "\($0.line): \($0.name)" }
  #expect(got == want)
}

/// The pinned files the list of spec/README.md does not name, under the name it would have them by, and the names of
/// files and folders in the list that `files` does not hold, each with its line.
private func disagreementsOfTheList(in readme: String, with files: [String]) -> (
  unlisted: [(name: String, files: [String])], gone: [(line: Int, name: String)]
) {
  let names = namesListed(in: readme)
  let pinned = Dictionary(grouping: pinnedFiles(of: files)) { path in
    path.firstIndex(of: "/").map { String(path[...$0]) } ?? path
  }
  let unlisted = pinned.filter { name, _ in !names.contains { $0.name == name } }
    .sorted { $0.key < $1.key }.map { (name: $0.key, files: $0.value) }
  let gone = names.filter { _, name in
    if name.hasSuffix("/") { return !files.contains { $0.hasPrefix(name) } }
    let isFile = name.wholeMatch(of: /[A-Za-z0-9_][A-Za-z0-9_.\-]*\.(html|date|go\.txt)/) != nil
    return isFile && !files.contains { ("/" + $0).hasSuffix("/" + name) }
  }
  return (unlisted, gone)
}

/// What the list's items have in backticks, a folder only where an item begins with it: another is a mention, as the
/// folder of another repository a file was copied from.
private func namesListed(in readme: String) -> [(line: Int, name: String)] {
  let lines = readme.split(separator: "\n", omittingEmptySubsequences: false)
  return lines.enumerated().flatMap { index, line -> [(line: Int, name: String)] in
    guard line.hasPrefix("- ") || line.hasPrefix("  ") else { return [] }
    return line.matches(of: /`([^`]+)`/).map { (line: index + 1, name: String($0.output.1)) }
      .filter { !$0.name.hasSuffix("/") || line.hasPrefix("- `\($0.name)`") }
  }
}

/// What `swift run generate` prints first: a line for each file it wrote, with what it counted; each count is N here,
/// as the pinned pages set the numbers.
@Test func generateReportsEachFileWithWhatItCounted() throws {
  let reports = try generate(Inputs(root: packageRoot)).files.map {
    $0.report.replacing(/[0-9]+/, with: "N")
  }
  #expect(
    reports == [
      "wrote Sources/TypedHTML/Elements.generated.swift: N elements",
      "wrote Sources/TypedHTML/Autofill.generated.swift: N fields",
      "wrote Sources/TypedHTML/ARIA.generated.swift: N states and properties, N roles",
      "wrote Sources/TypedHTML/Check.generated.swift",
      "wrote Sources/TypedHTML/SVG.generated.swift: N elements",
      "wrote Sources/SourceRules/ElementNames.generated.swift",
      "wrote Sources/AttributeRules/AttributeNames.generated.swift",
    ])
}

private func generatedSources() throws -> [String: String] {
  Dictionary(
    uniqueKeysWithValues: try generate(Inputs(root: packageRoot)).files.map { ($0.path, $0.source) }
  )
}

@Test func theAttributeNamesAreEachElementsTypedNames() throws {
  let source = try #require(try generatedSources()[attributeNamesPath])
  for row in [
    "  \"A\": TypedAttributes(own: [\"href\": \"pass it as href:\", \"target\": \"pass it as target:\", \"download\": \"pass it as download:\", \"rel\": \"pass it as rel:\", \"type\": \"pass it as type:\", \"referrerpolicy\": \"pass it as referrerpolicy:\"], globals: htmlTypedGlobals, ariaRefusal: nil, takesHx: true),\n",
    "  \"Base\": TypedAttributes(own: [\"href\": \"pass it as href:\", \"target\": \"pass it as target:\"], globals: htmlTypedGlobals, ariaRefusal: \"ARIA in HTML allows Base no role or aria-* attribute\", takesHx: false),\n",
    "  \"SVG\": TypedAttributes(own: [\"viewBox\": \"pass it as viewBox:\", \"preserveAspectRatio\": \"pass it as preserveAspectRatio:\", \"width\": \"pass it as width:\", \"height\": \"pass it as height:\"], globals: svgTypedGlobals, ariaRefusal: nil, takesHx: false),\n",
    "  \"G\": TypedAttributes(own: [:], globals: svgTypedGlobals, ariaRefusal: \"G takes no role or aria-* attribute\", takesHx: false),\n",
    "\"fill\": \"a line has no inside to fill: leave it out\"",
    "  \"tabindex\": \"pass it as tabindex:\",\n",
    "  \"stroke-width\": \"pass it as strokeWidth:\",\n",
    "  \"xmlns\": \"SVG writes it: leave it out\",\n",
  ] {
    #expect(source.contains(row), "no \(row)")
  }
}

/// Each element's init traps through its row of `AttributeRules`' table, so none falls back to the rule for an
/// element not read.
@Test func eachElementCheckingItsAttributesHasARow() throws {
  let sources = try generatedSources()
  let rows = try #require(sources[attributeNamesPath])
  let marker = "checkUntyped(attributes, dataset: dataset, element: \""
  let inits = [elementsGeneratedPath, svgGeneratedPath].compactMap { sources[$0] }.joined()
    .components(separatedBy: marker).dropFirst()
  #expect(inits.count > 100)
  for call in inits {
    let name = String(call.prefix { $0 != "\"" })
    #expect(rows.contains("  \"\(name)\": TypedAttributes("), "no row for \(name)")
  }
}

/// A table the SVG emitter would write wrong stops the generator: a typed parameter's fix is the one its trap names,
/// and `checkUntyped` takes the dataset with the attributes.
@Test(arguments: [
  (
    SVGElement(
      typeName: "Box", tag: "box", placement: .content(containers: "SVG"),
      parameters: [SVGParameter(label: "width", type: .number)], shared: [.id],
      leftOut: [("width", "a box has no width")], content: .nothing),
    "SVGTable.swift: Box leaves out width, which is no shared attribute it leaves out"
  ),
  (
    SVGElement(
      typeName: "Box", tag: "box", placement: .content(containers: "SVG"), shared: [.fill],
      leftOut: [("fill", "a box has no inside")], content: .nothing),
    "SVGTable.swift: Box leaves out fill, which is no shared attribute it leaves out"
  ),
  (
    SVGElement(
      typeName: "Box", tag: "box", placement: .content(containers: "SVG"), shared: [.attributes],
      content: .nothing),
    "SVGTable.swift: Box takes one of dataset and attributes: take both or neither"
  ),
  (
    SVGElement(
      typeName: "Box", tag: "box", placement: .content(containers: "SVG"),
      parameters: [
        SVGParameter(label: "x", type: .number), SVGParameter(label: "y", type: .number),
      ],
      renderOrder: ["y", "z"], shared: [], content: .nothing),
    #"SVGTable.swift: Box's renderOrder ["y", "z"] is not its parameters ["x", "y"], each once"#
  ),
])
func anSVGTableTheEmitterWouldWriteWrongStopsIt(element: SVGElement, want: String) {
  let error = #expect(throws: SpecError.self) {
    try SVGEmitter(elements: [element])
  }
  #expect(error?.description == want)
}

/// Each SVG element's own parameters are written in its render order and checked in it, the root's `xmlns` first.
@Test func theSVGRootWritesItsNamespaceAndItsParametersInRenderOrder() throws {
  let source = try SVGEmitter(elements: svgElements).source
  let render = [
    #"writer.attribute("xmlns", "http://www.w3.org/2000/svg")"#,
    #"writer.attribute("width", width?.text)"#, #"writer.attribute("height", height?.text)"#,
    #"writer.attribute("viewBox", viewBox?.text)"#,
    #"writer.attribute("preserveAspectRatio", preserveAspectRatio?.text)"#,
    "common.render(into: &writer)",
  ]
  #expect(source.contains(render.map { "      " + $0 + "\n" }.joined()))
  #expect(
    source.contains(
      #"@available(*, unavailable, message: "SVGTitle is SVG content: put it in SVG, G or Defs")"#))
}

/// Each public protocol refining `Node`, through any other, but a part's.
@Test func theNodeProtocolsAreThoseRefiningNodeButAPartsOwn() throws {
  let sources = [
    "public protocol Node: Sendable {\n  func render()\n}\npublic protocol Flow: Node {}\n",
    "public protocol Tile: Flow, Sendable {}\npublic protocol FlowPart: Flow {\n}\npublic protocol Other {}\n",
    "protocol Hidden: Node {}\npublic protocol Cell: Tile where Self: Sendable {}\n",
    "public protocol PhrasingPart: Tile {}\n",
  ]
  #expect(try nodeProtocolNames(in: sources) == ["Cell", "Flow", "Node", "Tile"])
}

/// A declaration over several lines is read whole, and one in a comment or a string is none.
@Test func theLibrarysDeclarationsAreReadAsSwiftReadsThem() throws {
  let sources = [
    """
    public protocol Node: Sendable {}
    public protocol Flow: Node {}
    public protocol FlowPart: Flow {}
    public protocol PhrasingPart: Flow {}
    public protocol Tile:
      Flow
    {}
    public protocol Cell: Flow  // a cell
    {}
    /*
    public protocol Gone: Node {}
    */
    public struct Plain: Sendable {  // no WalkedNode
    }
    public struct Board:
      Flow, WalkedNode
    {}
    struct Hidden: WalkedNode {}
    """
  ]
  #expect(try nodeProtocolNames(in: sources) == ["Cell", "Flow", "Node", "Tile"])
  #expect(walkedTypeNames(in: sources) == ["Board"])
}

@Test func theElementNamesListThePartAndNodeProtocols() throws {
  let source = try #require(try generatedSources()[elementNamesPath])
  let names = #"""
    let partProtocolNames: Set<String> = ["FlowPart", "PhrasingPart"]

    package let nodeProtocolNames: Set<String> = ["Flow", "Heading", "Metadata", "Node", "Phrasing", "PhrasingOrHeading", "SVGContent", "SelectOption", "TableCell"]

    """#
  #expect(source.contains(names))
}

/// The lint finds a part by these names: one the library no longer declares as a node protocol stops the generator.
@Test func aPartProtocolTheLibraryDoesNotDeclareStopsTheGenerator() {
  let sources = [
    "public protocol Node {}\npublic protocol Flow: Node {}\npublic protocol FlowPart: Flow {}\n"
  ]
  let error = #expect(throws: SpecError.self) { try nodeProtocolNames(in: sources) }
  #expect(
    error?.description
      == "Sources/TypedHTML: no public protocol refining Node named PhrasingPart; correct partProtocolNames in Sources/generate/Generate.swift"
  )
}

@Test func theElementNamesAreEveryElementType() throws {
  let source = try #require(try generatedSources()[elementNamesPath])
  for name in ["Div", "H1", "Document", "DlDiv", "ABlock", "SVG", "Line", "SVGTitle", "Raw"] {
    #expect(source.contains("  \"\(name)\",\n"), "no \(name)")
  }
  for name in ["Text", "ARIA", "Hx", "DlGroup", "Attribute"] {
    #expect(!source.contains("  \"\(name)\",\n"), "\(name) is no element")
  }
}

@Test(arguments: [
  ("Boolean attribute", ValueKind.boolean),
  ("ID*", .id),
  ("Unordered set of unique space-separated tokens consisting of IDs*", .ids),
  ("Valid non-empty URL potentially surrounded by spaces", .filledURL),
  ("Set of space-separated tokens consisting of valid non-empty URLs", .urls),
  ("Valid non-negative integer greater than zero", .integer),
  (
    "\"anonymous\"; \"use-credentials\"; the empty string",
    .keyword(["anonymous", "use-credentials"])
  ),
  ("\"close\"; \"show-modal\"; a custom command keyword", .command(["close", "show-modal"])),
  ("Valid floating-point number*", .text),
  ("Autofill field name and related tokens*", .autocomplete),
  ("\"true\"; \"false\"; the empty string", .keywordPair(on: "true", off: "false")),
  ("\"on\"; \"off\"", .keywordPair(on: "on", off: "off")),
  ("\"yes\"; \"no\"; the empty string", .keywordPair(on: "yes", off: "no")),
  ("\"\"; \"a\"", .text),
  ("Set of space-separated tokens consisting of \"a\" \"\"", .keywords(["a"])),
  (
    "Unordered set of unique space-separated tokens, ASCII case-insensitive, consisting of \"allow-forms\"\"allow-popups\"",
    .keywords(["allow-forms", "allow-popups"])
  ),
])
func anAttributesValueColumnGivesItsKind(value: String, want: ValueKind) {
  #expect(Spec.valueKind(value, inputTypes: []) == want)
}

@Test func keywordEnumsAreNamedAsDecision16Says() throws {
  let names = Set(try Emitter(spec: Spec(Inputs(root: packageRoot))).enumNames.values)
  for want in [
    "Dir", "InputType", "ButtonType", "FormMethod", "Enctype",
  ] {
    #expect(names.contains(want), "no enum \(want) among \(names.sorted())")
  }
  #expect(!names.contains("Method"), "Method is Foundation's (the Objective-C runtime's)")
  #expect(!names.contains("Formmethod"), "formmethod shares method's list, so its enum")
  for pair in ["FormAutocomplete", "Autocorrect", "Translate"] {
    #expect(!names.contains(pair), "\(pair)'s list is a keyword pair, so a Bool")
  }
}

@Test func eachSuffixedNameIsAFoundationType() {
  let foundationTypes: [String: Any.Type] = ["data": Data.self, "progress": Progress.self]
  #expect(Set(foundationTypes.keys) == suffixedNames)
  #if canImport(ObjectiveC)
    let enumTypes: [String: Any.Type] = ["Method": unsafe Method.self]
    #expect(Set(enumTypes.keys) == foundationEnumNames)
  #endif
}

@Test(arguments: [
  (
    "Roles: menuitemcheckbox, option or switch; button if used with aria-pressed. (checkbox is also allowed, but NOT RECOMMENDED.) Authors MUST NOT use the aria-checked attribute",
    "el-input-checkbox",
    #".only(["button", "checkbox", "menuitemcheckbox", "option", "switch"])"#
  ),
  (
    "Roles: group, none or presentation. (If not a descendant of an article, then role=banner is also allowed, but NOT RECOMMENDED. Otherwise, role=generic is also allowed, but SHOULD NOT be used.) Naming Prohibited if exposed as generic.",
    "el-header", #".only(["banner", "generic", "group", "none", "presentation"])"#
  ),
  (
    "Roles: button or link. (img or image is also allowed, but NOT RECOMMENDED.) DPub Role: doc-cover",
    "el-img", #".only(["button", "image", "img", "link"])"#
  ),
  (
    "Roles: alert or status. (role=region is also allowed, but NOT RECOMMENDED. role=generic SHOULD NOT be used.) DPub Roles: doc-toc Global aria-* attributes.",
    "el-section", #".only(["alert", "generic", "region", "status"])"#
  ),
  ("No role other than link, which is NOT RECOMMENDED.", "el-area", #".only(["link"])"#),
  ("No role Naming Prohibited Otherwise, global aria-* attributes.", "el-legend", ".noRole"),
  ("Roles: doc-cover or img", "el-x", #".only(["img"])"#),
  ("Roles: button or link DPub Role: doc-cover", "el-x", #".only(["button", "link"])"#),
])
func anARIAInHTMLCellGivesItsAllowedRoles(cell: String, row: String, want: String) throws {
  #expect(try allowedRoles(cell, row: row) == want)
}

/// An implicit role is the cell's first, or, where a list or a table decides it, the one that supports what the others do.
@Test(arguments: [
  ("role=button", "el-button", "button"), ("No corresponding role", "el-dl", nil),
  ("If a child of a list: role=listitem. Otherwise, role=generic", "el-li", "listitem"),
  ("role=cell if in a table role=gridcell if in a grid", "el-td", "gridcell"),
])
func anARIAInHTMLCellGivesItsImplicitRole(cell: String, row: String, want: String?) throws {
  #expect(try implicitRole(cell, row: row) == want)
}

@Test func anImplicitRoleGoneFromItsRowStopsTheGenerator() {
  let error = #expect(throws: SpecError.self) { try implicitRole("role=cell", row: "el-td") }
  #expect(
    error?.description
      == #"spec: html-aria.html: row el-td's implicit role "role=cell" names no gridcell: correct widestImplicitRoles in Sources/generate/CheckTables.swift"#
  )
}

/// A cell whose roles the generator does not read stops it, where the page check would judge nothing.
@Test func anARIAInHTMLCellWhoseRolesAreNotReadStopsTheGenerator() {
  let error = #expect(throws: SpecError.self) {
    try allowedRoles("Authors choose.", row: "el-x")
  }
  #expect(
    error?.description
      == #"spec: html-aria.html: row el-x's roles are not read from "Authors choose.": read them in allowedRoles, or name the row in conditionalRoleRows"#
  )
}

/// A cell naming no `aria-*` stops it, where the page check would misread the default as the global attributes.
@Test func anARIAInHTMLCellNamingNoARIAStopsTheGenerator() {
  let error = #expect(throws: SpecError.self) {
    try allowedARIA("Authors choose.", row: "el-x")
  }
  #expect(
    error?.description
      == #"spec: html-aria.html: row el-x names no aria-* attribute in "Authors choose.": read it in allowedARIA"#
  )
}

@Test(arguments: [
  (
    "No role Naming Prohibited Otherwise, global aria-* attributes.",
    #".forRole(namingProhibited: true, applicableRole: nil, extra: [])"#
  ),
  (
    "Naming Prohibited if exposed as generic. Otherwise, global aria-* attributes",
    #".forRole(namingProhibited: false, applicableRole: nil, extra: [])"#
  ),
  (
    "Global aria-* attributes, aria-disabled, aria-invalid and aria-required attributes.",
    #".forRole(namingProhibited: false, applicableRole: nil, extra: ["aria-disabled", "aria-invalid", "aria-required"])"#
  ),
  (
    "Role: alertdialog. Global aria-* attributes and any aria-* attributes applicable to the dialog role.",
    #".forRole(namingProhibited: false, applicableRole: "dialog", extra: [])"#
  ),
  ("No role or aria-* attributes", ".noAttributes"),
  (
    "Roles: none or presentation Authors MAY specify the aria-hidden attribute on the br element. Otherwise, no other allowed aria-* attributes.",
    ".onlyHidden"
  ),
])
func anARIAInHTMLCellGivesItsAllowedARIA(cell: String, want: String) throws {
  #expect(try allowedARIA(cell, row: "el-x") == want)
}

@Test(arguments: [
  ("el-button", HTMLARIARowKey.elements(["button"])),
  ("el-h1-h6", .elements(["h1", "h2", "h3", "h4", "h5", "h6"])),
  ("el-input-checkbox", .inputType("checkbox")),
  ("el-input-text-list", .variant(element: "input", constant: "htmlARIAInputTextListRule")),
  ("el-a-no-href", .variant(element: "a", constant: "htmlARIAANoHrefRule")),
  ("el-param", .notWalked(reason: "obsolete: no row of indices.html, so not built")),
])
func eachARIAInHTMLRowIsKeyedForThePageCheck(id: String, want: HTMLARIARowKey) throws {
  let got = try htmlARIARowKey(
    id, elements: ["button", "h1", "h2", "h3", "h4", "h5", "h6", "a", "input"],
    inputTypes: ["text", "checkbox"])
  #expect(got == want)
}

/// A row renamed in html-aria.html stops the generator, where the page check would read no rule for it.
@Test(arguments: [
  (
    "el-button", "el-button-element",
    "spec: html-aria.html: row el-button-element is no element of indices.html, no input type and no row of htmlARIAVariantRows or htmlARIANotWalkedRows: key it in Sources/generate/ARIA.swift"
  ),
  (
    "el-img-no-name", "el-img-unnamed",
    "spec: html-aria.html: row el-img-unnamed is no element of indices.html, no input type and no row of htmlARIAVariantRows or htmlARIANotWalkedRows: key it in Sources/generate/ARIA.swift"
  ),
])
func aRenamedARIAInHTMLRowStopsTheGenerator(id: String, renamed: String, want: String) throws {
  let inputs = try Inputs(root: packageRoot)
  let page = inputs.htmlARIA.replacingOccurrences(
    of: "<th id=\"\(id)\"", with: "<th id=\"\(renamed)\"")
  #expect(page != inputs.htmlARIA)
  let error = #expect(throws: SpecError.self) {
    try htmlARIATableRows(
      in: page, elements: Spec(inputs).indexElements,
      inputTypes: inputTypeKeywords(in: inputs.input))
  }
  #expect(error?.description == want)
}

/// A row of a variant or of an input type gone from html-aria.html stops the generator.
@Test(arguments: [
  ("el-input-week", "spec: html-aria.html has no row for input type week"),
  (
    "el-a-no-href",
    "spec: html-aria.html has no row el-a-no-href: correct htmlARIAVariantRows"
  ),
])
func aMissingARIAInHTMLRowStopsTheGenerator(id: String, want: String) throws {
  let inputs = try Inputs(root: packageRoot)
  let page = inputs.htmlARIA.replacingOccurrences(
    of: "<th id=\"\(id)\"", with: "<th class=\"\(id)\"")
  #expect(page != inputs.htmlARIA)
  let error = #expect(throws: SpecError.self) {
    try htmlARIATableRows(
      in: page, elements: Spec(inputs).indexElements,
      inputTypes: inputTypeKeywords(in: inputs.input))
  }
  #expect(error?.description == want)
}

/// What `generate` prints after the files. The elements, attributes and handlers left out are read here from the page's
/// rows, less what was built, and not from the lists of `Spec` that the notes are made of, which may lose a name.
@Test func theNotesNameWhatIsLeftOutAndWhy() throws {
  let inputs = try Inputs(root: packageRoot)
  let spec = try Spec(inputs)
  let built = Dictionary(grouping: spec.elements, by: \.name).mapValues {
    Set($0.flatMap(\.attributes).map(\.name))
  }
  var want = [
    "not mapped: autonomous custom elements: the row names no element",
    "no attributes-table row, typed String: form's rel",
    "open keyword list, typed String: type (script)",
  ]
  want += handSkipped.map { "not mapped: \($0.key): \($0.value)" }
  want += omittedGlobalAttributes.map { "not taken: global \($0.key): \($0.value)" }
  want += omittedAttributes.map { "not taken: \($0.element)'s \($0.attribute): \($0.reason)" }
  var elements: [String] = []
  var attributes: [String] = []
  var handlers: [String] = []
  for row in try elementTableRows(in: inputs.indices) {
    for name in row[0].codes where handSkipped[name] == nil {
      guard let typed = built[name] else {
        elements.append(name)
        continue
      }
      for attribute in row[5].codes where !typed.contains(attribute) {
        if attribute.hasPrefix("on") {
          handlers.append("\(name)'s \(attribute)")
        } else if !omittedAttributes.contains(where: {
          $0.element == name && $0.attribute == attribute
        }) {
          attributes.append("\(name)'s \(attribute)")
        }
      }
    }
  }
  want += [
    "event handlers, not typed: \(handlers.joined(separator: ", "))",
    "not emitted (neither gomponents' nor an addition, decision 38), elements: \(elements.joined(separator: ", "))",
    "not emitted, attributes: \(attributes.joined(separator: ", "))",
  ]
  let notes = try generate(inputs).notes
  #expect(
    notes.filter { !want.contains($0) } == [],
    "the generator notes what the page's rows do not say is left out, or gives another reason: mend the lists its notes are written from (notes, in Sources/generate/Generate.swift), or, where a list says a reason in other words now, the note written out in want here"
  )
  #expect(
    want.filter { !notes.contains($0) } == [],
    "this is left out and no note says so: have Sources/generate/Generate.swift note it, or have the generator emit it"
  )
  #expect(
    notes.count == want.count,
    "a note is given twice: find it in what swift run generate prints, and what adds it in Sources/generate/Generate.swift"
  )
}

@Test func olTypeKeywordsAreNamedForTheirStates() throws {
  let spec = try Spec(Inputs(root: packageRoot))
  #expect(
    spec.caseNames[["1", "a", "A", "i", "I"]]
      == ["decimal", "lowerAlpha", "upperAlpha", "lowerRoman", "upperRoman"])
}

// Decision 38.
@Test func everyElementOfTheIndexIsBuiltOrLeftOutWithAReason() throws {
  let spec = try Spec(Inputs(root: packageRoot))
  #expect(
    Set(spec.unmapped.map(\.name)) == [
      "selectedcontent", "svg", "title", "autonomous custom elements",
    ])
  #expect(spec.notEmittedElements == ["bdi", "bdo", "map", "math"])
}

// Decision 38.
@Test func everyEmittedNameIsGomponentsOrAnAddition() throws {
  let spec = try Spec(Inputs(root: packageRoot))
  let elements = spec.emitted.gomponentsElements.union(addedElements.map(\.name))
  let attributes = spec.emitted.gomponentsAttributes.union(addedAttributes.map(\.name))
  for element in spec.elements {
    #expect(elements.contains(element.name), "element \(element.name) is emitted")
    for attribute in element.attributes + element.globalOverrides.values {
      #expect(
        attributes.contains(attribute.name), "\(element.name)'s \(attribute.name) is emitted")
    }
  }
  for global in globalAttributes {
    #expect(attributes.contains(global.name), "global \(global.name) is emitted")
  }
}

private func oneOfEach() throws -> Emitted {
  try Emitted(elementsSource: #"g.El("div")"#, attributesSource: #"g.Attr("class")"#)
}

@Test(arguments: [
  (
    Addition(name: "command", need: " "),
    "command: no need written: name the site or part that needs it, and why"
  ),
  (Addition(name: "class", need: "x"), "attribute class: gomponents has it: remove the addition"),
  (
    Addition(name: "tooltip", need: "x"),
    "attribute tooltip: no row of spec/indices.html's attributes table or of htmx's reference: correct the name"
  ),
  (
    Addition(name: "hx-swap-oob", need: "x"),
    "attribute hx-swap-oob: no row of spec/indices.html's attributes table or of htmx's reference: correct the name"
  ),
])
func anAttributeAdditionWithoutANeedOrARowIsRefused(addition: Addition, want: String) throws {
  let got = try additionProblems(
    elements: [], attributes: [addition], emitted: oneOfEach(), indexElements: [],
    indexAttributes: ["command"], htmxReference: "")
  #expect(got == [want])
}

@Test func anElementAdditionIsARowOfTheIndexGomponentsLacks() throws {
  let got = try additionProblems(
    elements: [
      Addition(name: "bdi", need: "x"), Addition(name: "div", need: "x"),
      Addition(name: "marquee", need: "x"),
    ], attributes: [], emitted: oneOfEach(), indexElements: ["bdi", "div"], indexAttributes: [],
    htmxReference: "")
  #expect(
    got == [
      "element div: gomponents has it: remove the addition",
      "element marquee: no row of spec/indices.html's elements table: correct the name",
    ])
}

@Test func anElementAdditionWithoutANeedIsRefused() throws {
  let got = try additionProblems(
    elements: [Addition(name: "bdi", need: " ")], attributes: [], emitted: oneOfEach(),
    indexElements: ["bdi"], indexAttributes: [], htmxReference: "")
  #expect(got == ["bdi: no need written: name the site or part that needs it, and why"])
}

/// An `hx-` addition is a row of htmx's reference; any other a row of the index, even one the reference names.
@Test(arguments: [
  ("hx-swap-oob", [String]()),
  (
    "tooltip",
    [
      "attribute tooltip: no row of spec/indices.html's attributes table or of htmx's reference: correct the name"
    ]
  ),
])
func anAttributeAdditionIsARowOfItsOwnPage(name: String, want: [String]) throws {
  let reference = #"<a href="/attributes/\#(name)/"><code>\#(name)</code></a>"#
  let got = try additionProblems(
    elements: [], attributes: [Addition(name: name, need: "x")], emitted: oneOfEach(),
    indexElements: [], indexAttributes: [], htmxReference: reference)
  #expect(got == want)
}

@Test func gomponentsNamesAreReadFromItsGoSource() throws {
  let emitted = try Spec(Inputs(root: packageRoot)).emitted
  #expect(emitted.gomponentsElements.count == 111)
  #expect(emitted.gomponentsAttributes.count == 91)
  #expect(emitted.gomponentsElements.isSuperset(of: ["div", "html", "data", "slot", "style"]))
  #expect(!emitted.gomponentsAttributes.contains("aria-"))
  #expect(!emitted.gomponentsAttributes.contains("data-"))
}

/// A Go source whose calls are no longer read stops the generator, where it would emit nothing.
@Test(arguments: [
  ("func Div() {}", #"g.Attr("class")"#), (#"g.El("div")"#, "func Class() {}"),
])
func gomponentsSourceOfAnotherShapeStopsTheGenerator(elements: String, attributes: String) {
  let error = #expect(throws: SpecError.self) {
    try Emitted(elementsSource: elements, attributesSource: attributes)
  }
  #expect(
    error?.description
      == #"spec/gomponents: no g.El("…") or g.Attr("…") call read: the Go source changed shape"#)
}

// Decision 24.
@Test func everyGlobalAttributeIsTypedOrLeftOutWithAReason() throws {
  let spec = try Spec(Inputs(root: packageRoot))
  let rows = Set(spec.attributeRows.filter(\.isGlobal).map(\.name))
  let decided = Set(globalAttributes.map(\.name)).union(omittedGlobalAttributes.keys)
  #expect(rows == decided)
}

@Test func aKeywordNoneIsNamedForItsEnum() {
  #expect(caseName("none", in: "Preload") == "noPreload")
  #expect(caseName("plaintext-only", in: "Contenteditable") == "plaintextOnly")
}

@Test func theRolesAreThoseAnAuthorMayWrite() throws {
  let roles = try ARIAEmitter(page: Inputs(root: packageRoot).waiARIA).roles
  #expect(roles.contains("tablist"))
  #expect(!roles.contains("widget"), "abstract")
  #expect(!roles.contains("directory"), "deprecated in ARIA 1.2")
  #expect(!roles.contains("none"), "presentation's synonym, which no case can be named")
}

/// Decision 42: the page check lets a `select` of role `menu` pass with no name, and refuses each other control a label
/// names; a page of ARIA pinned anew that requires a name of other roles stops here.
@Test func aMenuIsTheOneRoleOfAControlThatRequiresNoName() throws {
  let inputs = try Inputs(root: packageRoot)
  let roles = try htmlARIATableRows(
    in: inputs.htmlARIA, elements: Spec(inputs).indexElements,
    inputTypes: inputTypeKeywords(in: inputs.input)
  ).filter { row in
    ["input", "select", "textarea"].contains(where: row.key.isRule)
      && !["hidden", "submit", "reset", "image", "button"].contains { row.key == .inputType($0) }
  }.flatMap { row in
    try allowedRoles(row.rules, row: row.id).split(separator: "\"").map(String.init)
      .filter { $0.allSatisfy(\.isLetter) }
  }
  #expect(roles.contains("menuitemcheckbox"))
  let unnamed = Set(roles).filter { role in
    let section = inputs.waiARIA.components(separatedBy: "<section class=\"role").first {
      $0.contains("id=\"\(role)\"")
    }
    return section?.contains("<td class=\"role-namerequired\">True</td>") != true
  }
  #expect(unnamed == ["menu"])
}

@Test func ariaValueTypesMapToTheirKinds() throws {
  let properties = try ARIAEmitter(page: Inputs(root: packageRoot).waiARIA).properties
  let kinds = Dictionary(uniqueKeysWithValues: properties.map { ($0.name, $0.kind) })
  #expect(kinds["aria-busy"] == .trueFalse)
  #expect(kinds["aria-expanded"] == .trueFalseUndefined)
  #expect(kinds["aria-pressed"] == .tristate)
  #expect(kinds["aria-describedby"] == .idReferenceList)
  #expect(kinds["aria-current"] == .token(["page", "step", "location", "date", "time", "true"]))
  #expect(kinds["aria-grabbed"] == nil, "deprecated in ARIA 1.1")
}

@Test(arguments: [
  ("meta", ARIAAllowance(allowsARIA: false, allowsRole: false)),
  ("html", ARIAAllowance(allowsARIA: false, allowsRole: false)),
  ("button", ARIAAllowance(allowsARIA: true, allowsRole: true)),
  ("body", ARIAAllowance(allowsARIA: true, allowsRole: false)),
  ("input", ARIAAllowance(allowsARIA: true, allowsRole: true)),
  ("h3", ARIAAllowance(allowsARIA: true, allowsRole: true)),
  ("picture", ARIAAllowance(allowsARIA: true, allowsRole: false)),
  ("form", ARIAAllowance(allowsARIA: true, allowsRole: true)),
])
func ariaInHTMLGivesEachElementItsAllowance(element: String, want: ARIAAllowance) throws {
  let spec = try Spec(Inputs(root: packageRoot))
  #expect(try ariaAllowance(for: element, rows: spec.htmlARIARows) == want)
}

/// A copy of what the generator reads and writes, in a folder of the test's own; the caller deletes it.
private func copyOfThePackage() throws -> String {
  let root = FileManager.default.temporaryDirectory.path + "/generate-\(UUID())"
  for folder in ["spec", "Sources/TypedHTML", "Sources/SourceRules", "Sources/AttributeRules"] {
    try FileManager.default.createDirectory(
      atPath: URL(fileURLWithPath: root + "/" + folder).deletingLastPathComponent().path,
      withIntermediateDirectories: true)
    try FileManager.default.copyItem(
      atPath: packageRoot + "/" + folder, toPath: root + "/" + folder)
  }
  return root
}

private func run(root: String) -> (code: Int32, said: [String], complained: [String]) {
  var said: [String] = []
  var complained: [String] = []
  let code = runGenerator(
    root: root, say: { said.append($0) }, complain: { complained.append($0) })
  return (code, said, complained)
}

/// A refusal is said as it is written, with its fix, and the run fails: an error that nothing catches ends the process
/// by a trap, with a backtrace on Linux.
@Test func aRefusalOfTheGeneratorIsSaidInItsWords() throws {
  let root = try copyOfThePackage()
  defer { try? FileManager.default.removeItem(atPath: root) }
  let page = root + "/spec/indices.html"
  let whole = try String(contentsOfFile: page, encoding: .utf8)
  try whole.replacingOccurrences(of: "<caption>", with: "<p>")
    .write(toFile: page, atomically: true, encoding: .utf8)
  let refusal = #expect(throws: SpecError.self) { try generate(Inputs(root: root)) }
  let refused = run(root: root)
  #expect(refused.code == 1)
  #expect(refused.said == [])
  #expect(refused.complained == ["generate: \(try #require(refusal).description)"])
  try FileManager.default.removeItem(atPath: page)
  let missing = run(root: root)
  #expect(missing.code == 1)
  #expect(missing.said == [])
  #expect(
    missing.complained.first?.hasPrefix("generate: spec/indices.html: cannot be read (") == true)
}

/// Each file is told as it is written, so a run that cannot write one says which have changed.
@Test func eachFileIsToldAsItIsWritten() throws {
  let root = try copyOfThePackage()
  defer { try? FileManager.default.removeItem(atPath: root) }
  let whole = run(root: root)
  let files = try generate(Inputs(root: root)).files
  let reports = files.map(\.report)
  #expect(whole.code == 0)
  #expect(whole.complained == [])
  #expect(whole.said.starts(with: reports))
  #expect(whole.said.count > reports.count)
  // A folder at its path, which no file is written over.
  try FileManager.default.removeItem(atPath: root + "/" + checkGeneratedPath)
  try FileManager.default.createDirectory(
    atPath: root + "/" + checkGeneratedPath + "/kept", withIntermediateDirectories: true)
  let stopped = run(root: root)
  #expect(stopped.code == 1)
  #expect(stopped.said == files.prefix { $0.path != checkGeneratedPath }.map(\.report))
  #expect(stopped.complained.count == 1)
  #expect(
    stopped.complained.first?.hasPrefix("generate: \(checkGeneratedPath): cannot be written (")
      == true)
}
