import Foundation
import SourceRules

/// The Swift files under a path; a folder's in the order of their names, a link read as what it leads to. `around` is
/// the folders being read, where a link back to one of them would never end.
func swiftFiles(under path: String, around: [String] = []) throws -> [String] {
  switch pathKind(path) {
  case .missing: throw missing(path)
  case .file: return [path]
  case .folder: break
  }
  let folder = followed(path)
  if around.contains(folder) { return [] }
  var files: [String] = []
  for entry in try FileManager.default.contentsOfDirectory(atPath: path).sorted()
  where !entry.hasPrefix(".") {
    let child = path.hasSuffix("/") ? path + entry : path + "/" + entry
    if pathKind(child) == .folder {
      files += try swiftFiles(under: child, around: around + [folder])
    } else if entry.hasSuffix(".swift") {
      files.append(child)
    }
  }
  return files
}

/// The path with each link in it replaced by what it leads to; one that leads nowhere stays.
func followed(_ path: String) -> String {
  URL(fileURLWithPath: path).resolvingSymlinksInPath().path
}

func pathKind(_ path: String) -> LintConfig.PathKind {
  // fileExists(atPath:isDirectory:) takes a pointer, which strict memory safety refuses unmarked (decision 54), and
  // attributesOfItem says of a link that it is one, not what it leads to.
  let attributes = try? FileManager.default.attributesOfItem(atPath: followed(path))
  switch attributes?[.type] as? FileAttributeType {
  case nil, .typeSymbolicLink?: return .missing
  case .typeDirectory?: return .folder
  default: return .file
  }
}

/// What a link says it leads to, whether or not anything is there; `nil` for what is no link.
func linkTarget(_ path: String) -> String? {
  try? FileManager.default.destinationOfSymbolicLink(atPath: path)
}

/// The folder a file is in, as an absolute path.
func folder(of path: String) -> String {
  URL(fileURLWithPath: path).deletingLastPathComponent().path
}

func missing(_ path: String) -> LintUsageError {
  guard let target = linkTarget(path) else {
    return .commandLine("\(path): no such file or directory")
  }
  return .commandLine(
    "\(path): a link to \(target), where no file is: write that file, or delete the link")
}

func read(_ path: String) throws -> (path: String, text: String) {
  switch pathKind(path) {
  case .missing: throw missing(path)
  case .folder: throw LintUsageError.commandLine("\(path): a folder, where a file is read")
  case .file: return (path, try String(contentsOfFile: path, encoding: .utf8))
  }
}

func run(_ arguments: [String]) throws -> Int32 {
  let arguments = try LintArguments(arguments)
  let files = try arguments.paths.flatMap { try swiftFiles(under: $0) }.map(read)
  let listed = try arguments.partsFromLists.flatMap {
    try read($0).text.split(whereSeparator: \.isNewline).map(String.init)
  }
  let partSources = try (arguments.partsFrom + listed).flatMap { try swiftFiles(under: $0) }.map(
    read)
  let target = try arguments.target.map { target in
    let manifest = try read(target.manifestPath)
    var config = LintConfig.empty
    let written = configPath(manifest: target.manifestPath)
    // A link that leads nowhere is read, and so refused: the lines it was to give are not left out unsaid.
    if pathKind(written) != .missing || linkTarget(written) != nil {
      let file = try read(written)
      config = try LintConfig(
        file.text, file: file.path, pathKind: pathKind, targets: manifestTargets(manifest.text))
    }
    var plugins: [String: [String]] = [:]
    for (package, path) in arguments.kits {
      let file = try read(path)
      plugins[package] = try kitPlugins(file.text, file: file.path)
    }
    let kitPlugins = arguments.reaches.flatMap { reach in
      (plugins[reach.package] ?? []).map {
        LintTarget.KitPlugin(target: reach.target, package: reach.package, plugin: $0)
      }
    }
    let kits = arguments.reaches.filter { $0.target == target.name }.compactMap { reach in
      arguments.kits[reach.package].map { file in
        LintTarget.Kit(
          package: reach.package,
          folder: relativePath(of: folder(of: file), from: folder(of: target.manifestPath)))
      }
    }
    var stylesheets: [String: String] = [:]
    if case .stylesheets(let named)? = config.classes[target.name] {
      for sheet in named where pathKind(sheet.path) == .file {
        // A byte that is no UTF-8 is in no class name a page writes, so it does not stop the run.
        stylesheets[sheet.path] = String(
          decoding: try Data(contentsOf: URL(fileURLWithPath: sheet.path)), as: UTF8.self)
      }
    }
    return LintTarget(
      name: target.name, manifest: manifest, config: config,
      usingTypedHTML: arguments.usingTypedHTML, kitPlugins: kitPlugins, kits: kits,
      stylesheets: stylesheets)
  }
  let result = lint(
    files, partSources: partSources, printsCounts: arguments.printsCounts, target: target)
  for line in result.output {
    print(line)
  }
  for finding in result.findings {
    FileHandle.standardError.write(Data((finding + "\n").utf8))
  }
  return result.findings.isEmpty ? 0 : 1
}

do {
  exit(try run(Array(CommandLine.arguments.dropFirst())))
} catch let error as LintUsageError {
  FileHandle.standardError.write(Data("\(error)\n".utf8))
  exit(2)
} catch {
  FileHandle.standardError.write(Data("typedhtml-lint: \(error)\n".utf8))
  exit(2)
}
