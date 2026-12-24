import Foundation
import Testing

private let packageRoot = URL(filePath: #filePath)
  .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

/// Each line is the arguments of one run a script refuses.
private let refusedArguments = [
  "frame-sizes.sh": [
    ["--chek"], ["--check"], ["--check", "largePart"],
    ["--check", "largePart=4200", "totalsTable="], ["--check", "largePart=4200"],
  ],
  "oldest-swift.sh": [["--unknown"], ["--any-swift", "--unknown"]],
]

private func scriptNames() throws -> [String] {
  try FileManager.default.contentsOfDirectory(atPath: packageRoot.path + "/scripts")
    .filter { $0.hasSuffix(".sh") }.sorted()
}

/// A folder of the test's own with a copy of the scripts, as some delete what they built before, and of what they read
/// before a build.
private struct Scripts: ~Copyable {
  let root = FileManager.default.temporaryDirectory.resolvingSymlinksInPath()
    .appending(path: "script-tests-\(UUID())")

  /// `stub` is the lines of sh that `swift`, `swiftc`, `xcrun` and `git` run.
  init(stub: String) throws {
    let files = FileManager.default
    try files.createDirectory(at: root, withIntermediateDirectories: false)
    try files.copyItem(
      at: packageRoot.appending(path: "scripts"), to: root.appending(path: "scripts"))
    for path in ["Package.swift", "Tests/OldestSwift"] {
      let copy = root.appending(path: path)
      try files.createDirectory(
        at: copy.deletingLastPathComponent(), withIntermediateDirectories: true)
      try files.copyItem(at: packageRoot.appending(path: path), to: copy)
    }
    for tool in ["swift", "swiftc", "xcrun", "git"] {
      try files.createSymbolicLink(
        at: root.appending(path: tool),
        withDestinationURL: packageRoot.appending(path: "Tests/testdata/stub/run"))
    }
    try stub.write(to: root.appending(path: "stub"), atomically: true, encoding: .utf8)
  }

  deinit { try? FileManager.default.removeItem(at: root) }

  /// How a script ended, and what it wrote on both streams. No file these tests wrote is run as a program, but read by
  /// one: a process that another test starts at that moment has the file open for writing until it runs its own program,
  /// and Linux refuses to run such a file ("Text file busy"). Each is held open so for the whole run, so that one run
  /// as a program fails each time.
  func run(_ name: String, _ arguments: [String]) throws -> (code: Int32, said: String) {
    let script = root.appending(path: "scripts/" + name)
    let stub = root.appending(path: "stub")
    let held = try [script, stub].map { try FileHandle(forUpdating: $0) }
    defer { for file in held { try? file.close() } }
    let output = root.appending(path: "output")
    try Data().write(to: output)
    let written = try FileHandle(forWritingTo: output)
    let process = Process()
    process.executableURL = URL(filePath: "/usr/bin/env")
    process.arguments = ["bash", script.path] + arguments
    let path = ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin"
    process.environment = [
      "PATH": root.path + ":" + path, "TMPDIR": root.path, "STUB": stub.path,
    ]
    process.standardOutput = written
    process.standardError = written
    try process.run()
    process.waitUntilExit()
    return (process.terminationStatus, try String(contentsOf: output, encoding: .utf8))
  }
}

/// A script that takes an argument it does not know without a word runs something else than it was asked. `swift` and
/// `xcrun` are stubs that fail, so a script that does not refuse the argument builds nothing here.
@Test func eachScriptRefusesAnArgumentItDoesNotKnowWithItsUsage() throws {
  let scripts = try Scripts(stub: "exit 70")
  let names = try scriptNames()
  #expect(!names.isEmpty)
  for name in names {
    for arguments in refusedArguments[name] ?? [["--unknown"]] {
      let (code, said) = try scripts.run(name, arguments)
      let run = "scripts/\(name) \(arguments.joined(separator: " "))"
      #expect(code == 2, "\(run) exited \(code) saying \(said): refuse it before anything is built")
      #expect(said.contains("usage: scripts/\(name)"), "\(run) does not say its usage: \(said)")
      #expect(said.contains("\"\(arguments.last ?? "")\""), "\(run) does not name it: \(said)")
    }
  }
}

private let compilersWords = "/src/Page.swift:3:7: error: cannot find 'gone' in scope"

/// What a script runs with when its build is to fail: the arguments, where it takes any.
private let argumentsOfARun = [
  "frame-sizes.sh": ["--check", "each-other=4200"], "oldest-swift.sh": ["--any-swift"],
]

/// SwiftPM writes what the compiler refused on standard error with one of its build systems and on standard output with
/// another, so a script that drops either may end with no word of why. Each script is run with a `swift` whose every
/// build fails.
@Test(arguments: ["1", "2"])
func eachScriptSaysWhatTheCompilerRefusedOnEitherStream(stream: String) throws {
  let scripts = try Scripts(
    stub: """
      case "$1" in
      --version) echo "Swift version 6.4.3 (swift-6.4.3-RELEASE)" ;;
      rev-parse) echo 0123456789abcdef0123456789abcdef01234567 ;;
      status) ;;
      sdk) echo "swift-6.4.3-RELEASE_static-linux-0.1.0" ;;
      *) echo "\(compilersWords)" >&\(stream); exit 1 ;;
      esac
      """)
  for name in try scriptNames() {
    let (code, said) = try scripts.run(name, argumentsOfARun[name] ?? [])
    #expect(code == 1, "scripts/\(name): \(said)")
    #expect(
      said.contains(compilersWords),
      "scripts/\(name) drops what swift build says on stream \(stream) and ends saying \"\(said)\": keep both streams of a build, and print them where it fails, as scripts/link.sh does"
    )
  }
}

/// Decision 65: with a later Swift the site builds and proves nothing of the oldest, so only `--any-swift` builds with one.
@Test func oldestSwiftBuildsWithTheSwiftThatPackageSwiftTakesFirstAlone() throws {
  let manifest = try String(
    contentsOf: packageRoot.appending(path: "Package.swift"), encoding: .utf8)
  let oldest = try #require(manifest.firstMatch(of: /swift-tools-version: ([0-9]+\.[0-9]+)\n/))
    .output.1
  let ended = { (version: String) in
    try Scripts(
      stub: """
        case "$1" in
        --version) echo "Swift version \(version)" ;;
        build) echo "\(compilersWords)"; exit 1 ;;
        esac
        """
    ).run("oldest-swift.sh", [])
  }
  let another = try ended("\(oldest)0.1 (swift-\(oldest)0.1-RELEASE)")
  #expect(another.code == 1, "\(another.said)")
  #expect(another.said.contains("the oldest that Package.swift takes is \(oldest): run this in"))
  #expect(!another.said.contains(compilersWords), "it built with another: \(another.said)")
  let same = try ended("\(oldest).4 (swift-\(oldest).4-RELEASE)")
  #expect(same.said.contains(compilersWords), "it did not build: \(same.said)")
}

/// A part of the large pages that no budget names is held to each-other's, a closure in it too, and a test is not: only
/// the functions that build elements are measured. A budget for a function that the file lacks holds nothing.
@Test(arguments: [
  (
    budgets: ["each-other=2200"],
    want: "closure #1 in part(_:) takes 3000 bytes of stack, over the budget of 2200 for part()"
  ),
  (budgets: ["page=99", "part=3000", "each-other=2200"], want: "over the budget of 99 for page()"),
  (budgets: ["gone=9000", "part=3000", "each-other=2200"], want: "declares no gone(), which"),
  (budgets: ["part=3000", "each-other=2200"], want: nil),
])
func frameSizesHoldsEveryPartOfTheLargePagesToABudget(budgets: [String], want: String?) throws {
  let scripts = try Scripts(
    stub: """
      case "$1" in
      objdump)
        for frame in "mangledPage 100" "mangledPart 64" "mangledClosure 3000" "mangledTest 9000"; do
          printf '0001 <%s>:\\n 1:\\tsub\\tsp, sp, #0x%x\\n' "${frame% *}" "${frame##* }"
        done ;;
      swift-demangle)
        sed 's/mangledPage/page()/; s/mangledPart/part(_:)/; s/mangledClosure/closure #1 in part(_:)/; s/mangledTest/aTest()/' ;;
      esac
      """)
  let pages = scripts.root.appending(path: "Tests/AcceptanceTests/LargePageTests.swift")
  try FileManager.default.createDirectory(
    at: pages.deletingLastPathComponent(), withIntermediateDirectories: true)
  try """
  func page() -> Main {}
  private func part(_ index: Int) -> Section {}
  @Test func aTest() {}
  """.write(to: pages, atomically: true, encoding: .utf8)
  let (code, said) = try scripts.run("frame-sizes.sh", ["--check"] + budgets)
  #expect(code == (want == nil ? 0 : 1), "\(said)")
  #expect(said.contains(want ?? "part(): 3000 bytes of stack, budget 3000"), "\(said)")
  #expect(!said.contains("aTest"), "\(said)")
}

/// What plugin.sh ends with and says, where the build of a package whose path holds a key of `builds` runs that shell line.
/// The tool is the one the tests are built with.
private func plugin(_ builds: KeyValuePairs<String, String>) throws -> (code: Int32, said: String) {
  try Scripts(
    stub: """
      folder="typedhtml-lint: $PWD/Tests/testdata/PluginFolder/typedhtml-lint.txt: a folder, where a file is read"
      case "$*" in
      *--show-bin-path*) echo "\(tool.deletingLastPathComponent().path)" ;;
      *--product*) mkdir -p .build/lint-only ;;
      \(builds.map { "*\($0.key)*) \($0.value) ;;" }.joined(separator: "\n"))
      esac
      """
  ).run("plugin.sh", [])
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
