import Foundation
import PackagePlugin

/// Decisions 40, 46, 47 and 66. `typedhtml-lint.txt` and each stylesheet it names for the target are inputs, so that an
/// edit to it and a stylesheet built anew run the command again.
@main
struct TypedHTMLLint: BuildToolPlugin {
  func createBuildCommands(context: PluginContext, target: Target) throws -> [Command] {
    guard let module = target.sourceModule else { return [] }
    let sources = module.sourceFiles(withSuffix: "swift").map(\.url)
    guard !sources.isEmpty else { return [] }
    // Not TypedHTML: a module given to --parts-from declares the site's own names, which the consumer rules let pass.
    let dependencies = module.recursiveTargetDependencies.compactMap(\.sourceModule).filter {
      $0.name != "TypedHTML"
    }
    let manifest = context.package.directoryURL.appending(path: "Package.swift")
    let config = context.package.directoryURL.appending(path: "typedhtml-lint.txt")
    // Decision 59: the targets whose dependencies reach TypedHTML, through a kit's product too, are the ones judged.
    let using = context.package.targets.compactMap(\.sourceModule).filter {
      $0.recursiveTargetDependencies.contains { $0.name == "TypedHTML" }
    }
    // Decision 60: a package depended on that holds typedhtml-kit.txt is a kit with its own lint plugin.
    let kits = context.package.dependencies.map(\.package).compactMap { kit in
      let file = kit.directoryURL.appending(path: "typedhtml-kit.txt")
      return FileManager.default.fileExists(atPath: file.path) ? (package: kit, file: file) : nil
    }
    let reaches = context.package.targets.compactMap(\.sourceModule).flatMap { module in
      kits.filter { kit in
        let ids = Set(kit.package.targets.map(\.id))
        return module.recursiveTargetDependencies.contains { ids.contains($0.id) }
      }.flatMap { ["--reaches", "\(module.name)=\($0.package.id)"] }
    }
    let arguments =
      ["--manifest", manifest.path, "--target", target.name]
      + using.flatMap { ["--uses-typedhtml", $0.name] }
      + kits.flatMap { ["--kit", "\($0.package.id)=\($0.file.path)"] } + reaches
      + dependencies.flatMap { ["--parts-from", $0.directoryURL.path] }
    // An input that is not there fails the build ("Build input file cannot be found").
    let inputs =
      sources + [manifest] + (try stylesheets(of: target.name, in: config)) + kits.map(\.file)
      + (FileManager.default.fileExists(atPath: config.path) ? [config] : [])
      + dependencies.flatMap { $0.sourceFiles(withSuffix: "swift").map(\.url) }
    return [
      .buildCommand(
        displayName: "typedhtml-lint \(target.name)",
        executable: try context.tool(named: "typedhtml-lint").url,
        arguments: arguments + sources.map(\.path), inputFiles: inputs, outputFiles: [])
    ]
  }
}

/// The files the config's `--stylesheet <target>: <path>[, built by <command>]` lines name for the target, read as
/// `LintConfig` reads a line, which a plugin cannot import. One that is not there is left to the tool, which refuses it.
private func stylesheets(of target: String, in config: URL) throws -> [URL] {
  guard FileManager.default.fileExists(atPath: config.path) else { return [] }
  let text = try String(contentsOf: config, encoding: .utf8)
  return text.split(separator: "\n").compactMap { line in
    let words = line.split(separator: " ", maxSplits: 1).map(String.init).map(trimmed)
    guard words.count == 2, words[0] == "--stylesheet", let colon = words[1].firstIndex(of: ":"),
      trimmed(String(words[1][..<colon])) == target
    else { return nil }
    let given = String(words[1][words[1].index(after: colon)...])
    let path = trimmed(given.components(separatedBy: ", built by ")[0])
    let file = config.deletingLastPathComponent().appending(path: path)
    return !path.isEmpty && FileManager.default.fileExists(atPath: file.path) ? file : nil
  }
}

private func trimmed(_ text: String) -> String {
  text.trimmingCharacters(in: .whitespaces)
}
