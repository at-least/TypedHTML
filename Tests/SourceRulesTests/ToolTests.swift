import Foundation
import Testing

// What typedhtml-lint does with the files it is given, by the tool as it is built: its exit status and its words. What
// it says of what stands in them is LintTests'.

/// Beside the test's own bundle, in the folder of what the build made.
let tool: URL = {
  let bundle = Bundle(for: Marker.self).bundleURL
  let built = bundle.pathExtension == "xctest" ? bundle.deletingLastPathComponent() : bundle
  return built.appending(path: "typedhtml-lint")
}()

private final class Marker {}

/// A folder of the test's own, deleted when the test ends.
private struct Folder: ~Copyable {
  let url: URL

  init() throws {
    url = FileManager.default.temporaryDirectory.resolvingSymlinksInPath()
      .appending(path: "typedhtml-lint-\(UUID())")
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
  }

  deinit { try? FileManager.default.removeItem(at: url) }

  func write(_ path: String, _ bytes: some Sequence<UInt8>) throws {
    let file = url.appending(path: path)
    try FileManager.default.createDirectory(
      at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data(bytes).write(to: file)
  }

  func setPermissions(_ mode: Int, of path: String) throws {
    try FileManager.default.setAttributes(
      [.posixPermissions: mode], ofItemAtPath: url.appending(path: path).path)
  }

  /// The run's exit status and what it wrote to standard error, this folder's path written as "…".
  func lint(_ arguments: [String]) throws -> (code: Int32, said: String) {
    let process = Process()
    process.executableURL = tool
    process.arguments = arguments
    process.currentDirectoryURL = url
    let errors = Pipe()
    process.standardError = errors
    process.standardOutput = FileHandle.nullDevice
    try process.run()
    let said = try errors.fileHandleForReading.readToEnd() ?? Data()
    process.waitUntilExit()
    return (
      process.terminationStatus,
      String(decoding: said, as: UTF8.self).replacingOccurrences(of: url.path, with: "…")
    )
  }
}

/// A gate's step reads the status alone, so a folder whose files moved away would pass for good.
@Test(arguments: ["Sources", "Sources/"])
func aPathGivenByHandThatHoldsNoSwiftFileIsRefused(path: String) throws {
  let folder = try Folder()
  try folder.write("Sources/notes.txt", "a".utf8)
  try folder.write("Sources/.hidden/Page.swift", "a".utf8)
  try folder.write("Other/Page.swift", "let a = 1\n".utf8)
  let want =
    "typedhtml-lint: \(path): no Swift file is under it: give the folder that holds the files now, or take the path out of the command\n"
  for arguments in [[path], ["Other", path], ["Other", "--parts-from", path]] {
    let run = try folder.lint(arguments)
    #expect(run.code == 2, "\(arguments)")
    #expect(run.said == want, "\(arguments)")
  }
  let taken = try folder.lint(["Other"])
  #expect(taken.code == 0)
  #expect(taken.said == "")
}

private let manifest = """
  let package = Package(
    name: "site",
    targets: [
      .target(
        name: "Site", swiftSettings: [.treatAllWarnings(as: .error)],
        plugins: [.plugin(name: "TypedHTMLLint", package: "typed-html")])
    ])
  """

private let ofTarget = ["Page.swift", "--manifest", "Package.swift", "--target", "Site"]

/// SwiftPM takes a target's name that begins with "-", and the plugin gives each name as it is.
@Test func aTargetWhoseNameBeginsWithAHyphenIsJudged() throws {
  let folder = try Folder()
  try folder.write("Page.swift", "let a = Div(id: \"a b\")\n".utf8)
  try folder.write("Package.swift", manifest.replacingOccurrences(of: "Site", with: "-Site").utf8)
  let names = ["--manifest", "Package.swift", "--target", "-Site", "--uses-typedhtml", "-Site"]
  let run = try folder.lint(names + ["--reaches", "-Site=kit", "Page.swift"])
  #expect(run.code == 1)
  #expect(run.said.hasPrefix("Page.swift:1: error: ID \"a b\": "), "\(run.said)")
  let forgotten = try folder.lint(["--target", "--manifest", "Package.swift", "Page.swift"])
  #expect(forgotten.code == 2)
  #expect(
    forgotten.said
      == "typedhtml-lint: --target takes the name of the target the files are, and --manifest, an option, stands there\n"
  )
}

/// Latin-1's é is no UTF-8.
@Test(arguments: ["Page.swift", "Package.swift", "typedhtml-lint.txt"])
func aFileThatIsNotUTF8IsRefusedWithItsPath(path: String) throws {
  let folder = try Folder()
  try folder.write("Page.swift", "let a = 1\n".utf8)
  try folder.write("Package.swift", manifest.utf8)
  try folder.write(path, [0x2F, 0x2F, 0x20, 0xE9, 0x0A])
  let run = try folder.lint(ofTarget)
  #expect(run.code == 2)
  #expect(run.said == "typedhtml-lint: \(path): is not UTF-8 text: save it as UTF-8\n")
}

/// An editor may write the bytes EF BB BF before a UTF-8 text. Each file here begins with a word that would be another
/// with the mark in it: a run gives what it gives without the mark, whichever file has it.
@Test(arguments: [
  "Page.swift", "Package.swift", "typedhtml-lint.txt", "Kit/typedhtml-kit.txt", "module.txt",
  "site.css",
])
func aByteOrderMarkBeforeAFileIsNoPartOfIt(path: String) throws {
  let files = [
    "Page.swift": "struct Div {}\nlet card = Div(id: \"a b\", class: Class(\"card\"))\n",
    "Package.swift": "let name = \"Site\"\n" + manifest.replacing("\"Site\"", with: "name"),
    "typedhtml-lint.txt": "--stylesheet Site: site.css, built by make css\n",
    "Kit/typedhtml-kit.txt": "--plugin CardLint\n",
    "module.txt": "Module/Kept.swift\n",
    "Module/Kept.swift": "struct Kept {}\n",
    "site.css": "card, .card {}\n",
  ]
  let arguments =
    ofTarget + [
      "--kit", "cards=Kit/typedhtml-kit.txt", "--reaches", "Site=cards", "--parts-from-list",
      "module.txt",
    ]
  let folder = try Folder()
  for (path, text) in files { try folder.write(path, text.utf8) }
  let plain = try folder.lint(arguments)
  #expect(plain.code == 1)
  #expect(
    plain.said.hasPrefix(
      "Package.swift:6: error: target Site depends on cards, whose kit is checked by its CardLint plugin: "
    ))
  #expect(plain.said.count { $0 == "\n" } == 1, "\(plain.said)")
  try folder.write(path, [0xEF, 0xBB, 0xBF] + (files[path] ?? "").utf8)
  let marked = try folder.lint(arguments)
  #expect(marked.code == plain.code)
  #expect(marked.said == plain.said)
}

/// Every file is read whole, so each has a largest size, and one past it is refused before it is read to its end, with
/// what can be done with that one: a manifest is not divided, and a dependency's source is not the reader's.
@Test(arguments: [
  (
    "Page.swift",
    "divide what it holds among several files, or, where it is data, have the program read it from a resource"
  ),
  (
    "Module/Part.swift",
    "it is of a module that Site depends on, and read for the names it declares: divide it where that module is written, or take the lint's plugin off Site and write in typedhtml-lint.txt --unlinted Site: <reason>"
  ),
  (
    "Package.swift",
    "take out what tells SwiftPM nothing of the package's targets and dependencies, as data or a comment of that length"
  ),
  (
    "typedhtml-lint.txt",
    "it holds one line for each file or target it names: look at what wrote so much into it, and keep those lines alone"
  ),
  (
    "typedhtml-kit.txt",
    "it names the kit's own lint plugins, a line each, and is the kit's: have it mended there, and depend on a version of the kit from before it grew until then"
  ),
  (
    "module.txt",
    "it names the files read for the names they declare, a line each: give the target fewer modules to depend on, or, in a run by hand, write several lists, each with a --parts-from-list of its own"
  ),
])
func aFileOverTheLargestSizeIsRefusedWithWhatCanBeDoneWithIt(path: String, fix: String) throws {
  let folder = try Folder()
  try folder.write("Page.swift", "let a = 1\n".utf8)
  try folder.write("Package.swift", manifest.utf8)
  try folder.write("typedhtml-kit.txt", "--plugin CardLint\n".utf8)
  try folder.write("Module/Part.swift", "struct Part {}\n".utf8)
  try folder.write("module.txt", "Module/Part.swift\n".utf8)
  try folder.write(path, [UInt8](repeating: 0x20, count: 16 << 20 + 1))
  let run = try folder.lint(
    ofTarget + ["--kit", "cards=typedhtml-kit.txt", "--parts-from-list", "module.txt"])
  #expect(run.code == 2)
  #expect(
    run.said
      == "typedhtml-lint: \(path): is over 16 MB, the most this lint reads of one file: \(fix)\n")
}

/// A run by hand has no target to take the plugin off.
@Test func aFileOverTheLargestSizeGivenForItsNamesByHandIsNamedByItsOption() throws {
  let folder = try Folder()
  try folder.write("Page.swift", "let a = 1\n".utf8)
  try folder.write("Part.swift", [UInt8](repeating: 0x20, count: 16 << 20 + 1))
  let run = try folder.lint(["Page.swift", "--parts-from", "Part.swift"])
  #expect(run.code == 2)
  #expect(
    run.said.hasSuffix(
      ": it is read for the names it declares: divide it where its module is written, or give no --parts-from that holds it\n"
    ))
}

/// The plugin writes each path and then "\n": a mark that ends a line elsewhere may stand in the name of a file.
@Test(arguments: ["\u{2028}", "\u{85}", "\u{C}", "\r"])
func aListOfFilesIsSplitAtTheLineEndThatThePluginWrites(mark: String) throws {
  let folder = try Folder()
  let paths = ["Module/A\(mark)B.swift", "Module/C.swift"]
  try folder.write("Page.swift", "let a = Div(id: \"a b\")\nlet b = Br(id: \"a b\")\n".utf8)
  try folder.write("Package.swift", manifest.utf8)
  try folder.write(paths[0], "struct Div {}\n".utf8)
  try folder.write(paths[1], "struct Br {}\n".utf8)
  try folder.write("module.txt", paths.map { $0 + "\n" }.joined().utf8)
  let run = try folder.lint(ofTarget + ["--parts-from-list", "module.txt"])
  #expect(run.code == 0)
  #expect(run.said == "")
}

/// Root reads every file, whatever its permissions.
private let isRoot = getuid() == 0

private let unreadable =
  "cannot be read: permission denied: give the user that runs this the right to read it and to enter each folder above it\n"

@Test(.disabled(if: isRoot, "root reads every file"), arguments: ["Site/Page.swift", "Site"])
func aSourceThatCannotBeReadIsRefusedWithItsPathAndWhatKeepsIt(path: String) throws {
  let folder = try Folder()
  try folder.write("Site/Page.swift", "let a = 1\n".utf8)
  try folder.setPermissions(0, of: path)
  let run = try folder.lint(["Site"])
  try folder.setPermissions(0o755, of: path)
  #expect(run.code == 2)
  #expect(run.said == "typedhtml-lint: \(path): \(unreadable)")
}

/// A stylesheet in a folder that cannot be entered is there for all the lint knows, and the command that builds it
/// changes nothing; one that is not there is told so with that command.
@Test(.disabled(if: isRoot, "root reads every file"))
func aStylesheetThatCannotBeReadIsNotTakenForAMissingOne() throws {
  let folder = try Folder()
  try folder.write("Page.swift", "let card = P(class: [\"card\"], children: [])\n".utf8)
  try folder.write("Package.swift", manifest.utf8)
  try folder.write(
    "typedhtml-lint.txt", "--stylesheet Site: css/site.css, built by make css\n".utf8)
  try folder.write("css/site.css", ".card {}".utf8)
  #expect(try folder.lint(ofTarget).code == 0)
  for path in ["css", "css/site.css"] {
    try folder.setPermissions(0, of: path)
    let closed = try folder.lint(ofTarget)
    try folder.setPermissions(0o755, of: path)
    #expect(closed.code == 2)
    #expect(closed.said == "typedhtml-lint: css/site.css: \(unreadable)", "\(path) is closed")
  }
  try FileManager.default.removeItem(at: folder.url.appending(path: "css"))
  let missing = try folder.lint(ofTarget)
  #expect(missing.code == 1)
  #expect(
    missing.said
      == "typedhtml-lint.txt:1: error: --stylesheet Site: no file is at css/site.css: run make css, which builds it, and build again\n"
  )
}

/// A link says where it leads, and not whether that is there: one into a folder that cannot be entered is no missing
/// file, and one that leads nowhere is.
@Test(
  .disabled(if: isRoot, "root reads every file"),
  arguments: ["Page.swift", "site.css", "typedhtml-lint.txt"])
func aLinkIntoAFolderThatCannotBeEnteredIsNotTakenForAMissingFile(path: String) throws {
  let folder = try Folder()
  try folder.write("Page.swift", "let card = P(class: [\"card\"], children: [])\n".utf8)
  try folder.write("Package.swift", manifest.utf8)
  try folder.write(
    "typedhtml-lint.txt", "--stylesheet Site: site.css, built by make css\n".utf8)
  try folder.write("site.css", ".card {}".utf8)
  try FileManager.default.createDirectory(
    at: folder.url.appending(path: "closed"), withIntermediateDirectories: false)
  try FileManager.default.moveItem(
    at: folder.url.appending(path: path), to: folder.url.appending(path: "closed/" + path))
  // Two links, the second in a folder of its own, whose ".." is that folder's.
  try FileManager.default.createDirectory(
    at: folder.url.appending(path: "links"), withIntermediateDirectories: false)
  try FileManager.default.createSymbolicLink(
    atPath: folder.url.appending(path: "links/" + path).path,
    withDestinationPath: "../closed/" + path)
  try FileManager.default.createSymbolicLink(
    atPath: folder.url.appending(path: path).path, withDestinationPath: "links/" + path)
  #expect(try folder.lint(ofTarget).code == 0)
  try folder.setPermissions(0, of: "closed")
  let closed = try folder.lint(ofTarget)
  try folder.setPermissions(0o755, of: "closed")
  #expect(closed.code == 2)
  #expect(
    closed.said
      == "typedhtml-lint: \(path): a link to links/\(path), which is a link to ../closed/\(path), which \(unreadable)"
  )
  try FileManager.default.removeItem(at: folder.url.appending(path: "closed"))
  let missing = try folder.lint(ofTarget)
  let absent = path == "site.css" ? "no file is at site.css" : "where nothing is"
  #expect(missing.said.contains(absent), "\(missing.said)")
}

/// The run would pass without the files that a link led to. Its name tells nothing of what that was: a folder's has no
/// ".swift", and may have another ending. A name that begins with "." is passed over as any such is, as an editor's lock
/// on a file is a link to none.
@Test(arguments: ["Sources/Shared", "Sources/App.docc"])
func aLinkThatLeadsNowhereIsRefusedInAFolderThatIsRead(path: String) throws {
  let folder = try Folder()
  try folder.write("Sources/Home.swift", "let a = 1\n".utf8)
  let link = { (path: String, target: String) in
    try FileManager.default.createSymbolicLink(
      atPath: folder.url.appending(path: path).path, withDestinationPath: target)
  }
  try link("Sources/.#Home.swift", "someone@here.1")
  #expect(try folder.lint(["Sources"]).code == 0)
  try link(path, "../gone")
  let run = try folder.lint(["Sources"])
  #expect(run.code == 2)
  #expect(
    run.said
      == "typedhtml-lint: \(path): a link to ../gone, where nothing is: put back what it led to, or delete the link\n"
  )
}

/// Links that lead round in a circle lead to no file, though what each leads to is there: a link to itself, and two that
/// lead to each other, given to the run and met in a folder that it walks.
@Test(arguments: [
  (links: ["Page.swift": "Page.swift"], given: "Page.swift", first: "Page.swift"),
  (links: ["a": "b", "b": "a"], given: "a", first: "a"),
  (links: ["Sources/a": "b", "Sources/b": "a"], given: "Sources", first: "Sources/a"),
])
func aLinkThatLeadsRoundInACircleIsRefusedAsOne(
  links: [String: String], given: String, first: String
) throws {
  let folder = try Folder()
  try folder.write("Sources/Home.swift", "let a = 1\n".utf8)
  for (path, target) in links {
    try FileManager.default.createSymbolicLink(
      atPath: folder.url.appending(path: path).path, withDestinationPath: target)
  }
  let run = try folder.lint([given])
  #expect(run.code == 2)
  #expect(
    run.said
      == "typedhtml-lint: \(first): a link to \(links[first] ?? ""), and the links lead round in a circle: delete the link, or make it lead to a file\n"
  )
}

#if os(Linux)
  /// The most memory the tool has held so far, in bytes, as Linux counts it since the program began; `nil` once it has
  /// ended, and before it has begun: a new process has the memory of these tests for a moment after `run` returns, and
  /// only then its own.
  private func peak(of process: Process) -> Int? {
    let entry = "/proc/\(process.processIdentifier)"
    let program = try? FileManager.default.destinationOfSymbolicLink(atPath: entry + "/exe")
    let status = try? String(contentsOfFile: entry + "/status", encoding: .utf8)
    guard program == tool.resolvingSymlinksInPath().path else { return nil }
    return status?.firstMatch(of: /VmHWM:\s+(\d+) kB/).flatMap { Int($0.output.1) }.map {
      $0 * 1024
    }
  }

  /// Files are read one after another and of each its names are kept, so a run holds as much for a module of 36 files as
  /// for one, whether it is the target's or one it depends on: here less than the module's text alone. Each file is a
  /// long comment, whose text would be held, and code, whose tokens take many times its text.
  @Test(
    arguments: [
      (["--parts-from-list", "module.txt", "Page.swift"], 1), (["Module", "Page.swift"], 37),
    ] as [([String], Int)])
  func aRunsMemoryDoesNotFollowWhatItReads(arguments: [String], judged: Int) throws {
    let folder = try Folder()
    let comment = "/*" + String(repeating: "a line of a comment\n", count: 1 << 16) + "*/\n"
    let code = (0..<100).map {
      "public func row\($0)(name: String) -> [String] {\n  [name, \"\\(name.count + \($0)) rows\"].map { $0.uppercased() + \"x\" }\n}\n"
    }.joined()
    let files = (0..<36).map { "Module/F\($0).swift" }
    for file in files { try folder.write(file, (comment + code).utf8) }
    try folder.write("module.txt", files.map { $0 + "\n" }.joined().utf8)
    try folder.write("Page.swift", "let card = P(class: [\"card\"], children: [])\n".utf8)
    try folder.write("Package.swift", manifest.utf8)
    try folder.write("typedhtml-lint.txt", "--unstyled Site: none\n".utf8)
    let bound = 44 << 20
    #expect(files.count * (comment + code).utf8.count > bound)

    let process = Process()
    process.executableURL = tool
    process.arguments = ["--manifest", "Package.swift", "--target", "Site"] + arguments
    process.currentDirectoryURL = folder.url
    let output = folder.url.appending(path: "output")
    try Data().write(to: output)
    let written = try FileHandle(forWritingTo: output)
    process.standardError = written
    process.standardOutput = written
    try process.run()
    var most = 0
    while process.isRunning {
      most = max(most, peak(of: process) ?? 0)
      Thread.sleep(forTimeInterval: 0.002)
    }
    // A tool that refused what it was given would hold little too.
    let said = try String(contentsOf: output, encoding: .utf8)
    #expect(process.terminationStatus == 0, "\(said)")
    #expect(
      said.split(separator: "\n").last?.hasPrefix(
        "typedhtml-lint: \(judged) files, largest body ") == true, "\(said)")
    #expect(most > 0, "the peak was not read")
    #expect(
      most < bound,
      "a run of \(arguments) held \(most >> 20) MB, over \(bound >> 20): keep what is asked of a file, not its text or its tokens"
    )
  }
#endif

/// A stylesheet's is said at the line that names it, where another can be named.
@Test func aStylesheetOverTheLargestSizeIsRefusedAtItsLine() throws {
  let folder = try Folder()
  try folder.write("Page.swift", "let card = P(class: [\"card\"], children: [])\n".utf8)
  try folder.write("Package.swift", manifest.utf8)
  try folder.write("typedhtml-lint.txt", "--stylesheet Site: site.css, built by make css\n".utf8)
  try folder.write("site.css", Array(".card {}".utf8) + [UInt8](repeating: 0x20, count: 16 << 20))
  let run = try folder.lint(ofTarget)
  #expect(run.code == 2)
  #expect(
    run.said
      == "typedhtml-lint.txt:1: error: --stylesheet Site: site.css is over 16 MB, the most this lint reads of one: name the stylesheet built for these pages alone, or write it as several, each with a line of its own\n"
  )
}
