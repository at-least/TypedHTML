import Foundation
import Testing

// What typedhtml-lint does with the files it is given, by the tool as it is built: its exit status and its words. What
// it says of what stands in them is LintTests'.

/// Beside the test's own bundle, in the folder of what the build made.
private let tool: URL = {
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
    #expect(run.code == 2 && run.said == want, "\(arguments): \(run)")
  }
  let taken = try folder.lint(["Other"])
  #expect(taken.code == 0 && taken.said == "", "\(taken)")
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
  try folder.setPermissions(0, of: "css")
  let closed = try folder.lint(ofTarget)
  try folder.setPermissions(0o755, of: "css")
  #expect(closed.code == 2)
  #expect(closed.said == "typedhtml-lint: css/site.css: \(unreadable)")
  try FileManager.default.removeItem(at: folder.url.appending(path: "css"))
  let missing = try folder.lint(ofTarget)
  #expect(missing.code == 1)
  #expect(
    missing.said
      == "typedhtml-lint.txt:1: error: --stylesheet Site: no file is at css/site.css: run make css, which builds it, and build again\n"
  )
}
