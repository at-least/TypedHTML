import Foundation
import PackagePlugin

/// Decisions 40, 46 and 47. `typedhtml-lint.txt` is an input so that an edit to it runs the command again.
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
    let arguments =
      ["--manifest", manifest.path, "--target", target.name]
      + using.flatMap { ["--uses-typedhtml", $0.name] }
      + dependencies.flatMap { ["--parts-from", $0.directoryURL.path] }
    // An input that is not there fails the build ("Build input file cannot be found").
    let inputs =
      sources + [manifest] + (FileManager.default.fileExists(atPath: config.path) ? [config] : [])
      + dependencies.flatMap { $0.sourceFiles(withSuffix: "swift").map(\.url) }
    return [
      .buildCommand(
        displayName: "typedhtml-lint \(target.name)",
        executable: try context.tool(named: "typedhtml-lint").url,
        arguments: arguments + sources.map(\.path), inputFiles: inputs, outputFiles: [])
    ]
  }
}
