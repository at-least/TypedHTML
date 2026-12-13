import PackagePlugin

/// Stands in for a kit's lint: the check here is only whether a target applies it.
@main
struct CardLint: BuildToolPlugin {
  func createBuildCommands(context: PluginContext, target: Target) throws -> [Command] { [] }
}
