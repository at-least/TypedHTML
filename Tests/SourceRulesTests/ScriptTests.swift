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
