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
    // Not TypedHTML: a module given to --parts-from-list declares the site's own names, which the consumer rules let pass.
    let dependencies = module.recursiveTargetDependencies.compactMap(\.sourceModule).filter {
      $0.name != "TypedHTML"
    }
    let manifest = context.package.directoryURL.appending(path: "Package.swift")
    let config = context.package.directoryURL.appending(path: "typedhtml-lint.txt")
    // Decision 59: the targets whose dependencies reach TypedHTML, through a kit's product too, are the ones judged. A
    // macro builds no page, and the tool, which reads none in the manifest, would take its name for one it missed.
    let using = context.package.targets.compactMap(\.sourceModule).filter {
      $0.kind != .macro && $0.recursiveTargetDependencies.contains { $0.name == "TypedHTML" }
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
    // By file, as the manifest may leave files of a module's folder out. In a file of its own, as the paths of all a
    // site depends on may be more than a command line holds, and SwiftPM prints the command of a run that refuses.
    // Written only where it changes, as an input written anew runs the command again.
    let partFiles = dependencies.flatMap { $0.sourceFiles(withSuffix: "swift").map(\.url) }
    let parts = context.pluginWorkDirectoryURL.appending(path: "parts-from.txt")
    let listed = partFiles.map { $0.path + "\n" }.joined()
    if (try? String(contentsOf: parts, encoding: .utf8)) != listed {
      try listed.write(to: parts, atomically: true, encoding: .utf8)
    }
    let arguments =
      ["--manifest", manifest.path, "--target", target.name]
      + using.flatMap { ["--uses-typedhtml", $0.name] }
      + kits.flatMap { ["--kit", "\($0.package.id)=\($0.file.path)"] } + reaches
      + ["--parts-from-list", parts.path]
    // An input that is not there fails the build ("Build input file cannot be found").
    let inputs =
      sources + [manifest] + stylesheets(of: target.name, in: config) + kits.map(\.file)
      + (FileManager.default.fileExists(atPath: config.path) ? [config] : [])
      + [parts] + partFiles
    return [
      .buildCommand(
        displayName: "typedhtml-lint \(target.name)",
        executable: try context.tool(named: "typedhtml-lint").url,
        arguments: arguments + sources.map(\.path), inputFiles: inputs, outputFiles: [])
    ]
  }
}

/// The files the config's `--stylesheet` lines name for the target. One that is not there is left to the tool, which
/// refuses it.
private func stylesheets(of target: String, in config: URL) -> [URL] {
  // A config that is there and cannot be read, a folder at its path, is the tool's to refuse too, in its own words.
  guard let text = try? String(contentsOf: config, encoding: .utf8) else { return [] }
  return configLines(text)
    .compactMap { $0.option == "--stylesheet" ? StylesheetLine($0.value) : nil }
    .filter { $0.target == target }
    .map { config.deletingLastPathComponent().appending(path: $0.path) }
    .filter { FileManager.default.fileExists(atPath: $0.path) }
}
