import Foundation
import Testing

private let packageRoot = URL(filePath: #filePath)
  .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

/// Each line is the arguments of one run a script refuses.
private let refusedArguments = [
  "frame-sizes.sh": [
    ["--chek"], ["--check"], ["--check", "largePart"],
    ["--check", "largePart=4200", "totalsTable="],
  ]
]

private func scriptNames() throws -> [String] {
  try FileManager.default.contentsOfDirectory(atPath: packageRoot.path + "/scripts")
    .filter { $0.hasSuffix(".sh") }.sorted()
}

/// A script that takes an argument it does not know without a word runs something else than it was asked. `swift` and
/// `xcrun` are stubs that fail, so a script that does not refuse the argument builds nothing here.
@Test func eachScriptRefusesAnArgumentItDoesNotKnowWithItsUsage() throws {
  let tools = FileManager.default.temporaryDirectory.appending(path: "script-tests-\(UUID())")
  try FileManager.default.createDirectory(at: tools, withIntermediateDirectories: false)
  defer { try? FileManager.default.removeItem(at: tools) }
  for tool in ["swift", "swiftc", "xcrun"] {
    let stub = tools.appending(path: tool)
    try "#!/bin/sh\nexit 70\n".write(to: stub, atomically: true, encoding: .utf8)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: stub.path)
  }
  let names = try scriptNames()
  #expect(!names.isEmpty)
  for name in names {
    for arguments in refusedArguments[name] ?? [["--unknown"]] {
      let (code, said) = try run(name, arguments, tools: tools)
      let run = "scripts/\(name) \(arguments.joined(separator: " "))"
      #expect(code == 2, "\(run) exited \(code) saying \(said): refuse it before anything is built")
      #expect(said.contains("usage: scripts/\(name)"), "\(run) does not say its usage: \(said)")
      #expect(said.contains("\"\(arguments.last ?? "")\""), "\(run) does not name it: \(said)")
    }
  }
}

private func run(_ name: String, _ arguments: [String], tools: URL) throws -> (Int32, String) {
  let process = Process()
  process.executableURL = packageRoot.appending(path: "scripts/" + name)
  process.arguments = arguments
  let path = ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin"
  process.environment = ["PATH": tools.path + ":" + path]
  let errors = Pipe()
  process.standardError = errors
  process.standardOutput = FileHandle.nullDevice
  try process.run()
  let said = try errors.fileHandleForReading.readToEnd() ?? Data()
  process.waitUntilExit()
  return (process.terminationStatus, String(decoding: said, as: UTF8.self))
}

private let compilersWords = "/src/Page.swift:3:7: error: cannot find 'gone' in scope"

/// What a script runs with when its build is to fail: the arguments, where it takes any.
private let argumentsOfARun = ["frame-sizes.sh": ["--check", "largePart=4200"]]

/// SwiftPM writes what the compiler refused on standard error with one of its build systems and on standard output with
/// another, so a script that drops either may end with no word of why. A copy of each script is run, as one deletes what
/// it built before, with a `swift` whose every build fails.
@Test(arguments: ["1", "2"])
func eachScriptSaysWhatTheCompilerRefusedOnEitherStream(stream: String) throws {
  let root = FileManager.default.temporaryDirectory.appending(path: "script-tests-\(UUID())")
  defer { try? FileManager.default.removeItem(at: root) }
  try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
  try FileManager.default.copyItem(
    at: packageRoot.appending(path: "scripts"), to: root.appending(path: "scripts"))
  let stub = root.appending(path: "swift")
  try """
  #!/bin/sh
  case "$1" in
  --version) echo "swift-6.4.3-RELEASE" ;;
  sdk) echo "swift-6.4.3-RELEASE_static-linux-0.1.0" ;;
  *) echo "\(compilersWords)" >&\(stream); exit 1 ;;
  esac
  """.write(to: stub, atomically: true, encoding: .utf8)
  try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: stub.path)
  for name in try scriptNames() {
    let output = root.appending(path: "output")
    try Data().write(to: output)
    let process = Process()
    process.executableURL = root.appending(path: "scripts/" + name)
    process.arguments = argumentsOfARun[name] ?? []
    let path = ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin"
    process.environment = ["PATH": root.path + ":" + path, "TMPDIR": root.path]
    let handle = try FileHandle(forWritingTo: output)
    process.standardOutput = handle
    process.standardError = handle
    try process.run()
    process.waitUntilExit()
    let said = try String(contentsOf: output, encoding: .utf8)
    #expect(process.terminationStatus == 1, "scripts/\(name): \(said)")
    #expect(
      said.contains(compilersWords),
      "scripts/\(name) drops what swift build says on stream \(stream) and ends saying \"\(said)\": keep both streams of a build, and print them where it fails, as scripts/link.sh does"
    )
  }
}

/// What plugin.sh ends with and says, where the build of a package whose path holds a key of `builds` runs that shell line.
/// The tool is the one the tests are built with.
private func plugin(_ builds: KeyValuePairs<String, String>) throws -> (code: Int32, said: String) {
  let root = FileManager.default.temporaryDirectory.resolvingSymlinksInPath()
    .appending(path: "script-tests-\(UUID())")
  defer { try? FileManager.default.removeItem(at: root) }
  try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
  try FileManager.default.copyItem(
    at: packageRoot.appending(path: "scripts"), to: root.appending(path: "scripts"))
  let stub = root.appending(path: "swift")
  let folder = root.appending(path: "Tests/testdata/PluginFolder/typedhtml-lint.txt").path
  try """
  #!/bin/sh
  folder="typedhtml-lint: \(folder): a folder, where a file is read"
  case "$*" in
  *--show-bin-path*) echo "\(tool.deletingLastPathComponent().path)" ;;
  *--product*) mkdir -p .build/lint-only ;;
  \(builds.map { "*\($0.key)*) \($0.value) ;;" }.joined(separator: "\n"))
  esac
  """.write(to: stub, atomically: true, encoding: .utf8)
  try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: stub.path)
  let output = root.appending(path: "output")
  try Data().write(to: output)
  let process = Process()
  process.executableURL = root.appending(path: "scripts/plugin.sh")
  let path = ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin"
  process.environment = ["PATH": root.path + ":" + path, "TMPDIR": root.path]
  let written = try FileHandle(forWritingTo: output)
  process.standardOutput = written
  process.standardError = written
  try process.run()
  process.waitUntilExit()
  return (process.terminationStatus, try String(contentsOf: output, encoding: .utf8))
}

/// The builds of plugin.sh that come after the tool's own, of the package whose config is a folder and of the fixture,
/// each made to fail for what the compiler says on one of the streams.
@Test(arguments: ["PluginFolder", "PluginFixture"], ["1", "2"])
func pluginSaysWhatEachBuildOfAFixtureRefusedOnEitherStream(failing: String, stream: String) throws
{
  let ended = try plugin([
    failing: "echo \"\(compilersWords)\" >&\(stream); exit 1",
    "PluginFolder": "echo \"$folder\" >&\(stream); exit 1",
  ])
  #expect(ended.code == 1, "\(ended.said)")
  #expect(
    ended.said.contains(failing == "PluginFolder" ? "PluginFolder did not say" : "not wanted"))
  #expect(
    ended.said.contains(compilersWords),
    "scripts/plugin.sh drops what the build of \(failing) says on stream \(stream) and ends saying \"\(ended.said)\": keep both streams of a build"
  )
}

/// A tool that says its refusal and ends with 0 fails no build.
@Test func pluginEndsWhereABuildThatIsToFailPasses() throws {
  let ended = try plugin(["PluginFolder": "echo \"$folder\" >&2"])
  #expect(ended.code == 1, "\(ended.said)")
  #expect(
    ended.said
      == "plugin: the build of Tests/testdata/PluginFolder passed, where its typedhtml-lint.txt is a folder: a refusal of typedhtml-lint ends it with a status that is not 0\n"
  )
}
