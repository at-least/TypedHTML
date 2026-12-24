import Foundation
import SourceRules

/// The Swift files a path given to the run holds. One that holds none is refused: a gate's step reads the exit status
/// alone, so a folder whose files moved away would pass from then on.
func sources(under path: String) throws(LintUsageError) -> [String] {
  let files = try swiftFiles(under: path)
  guard !files.isEmpty else {
    throw .commandLine(
      "\(path): no Swift file is under it: give the folder that holds the files now, or take the path out of the command"
    )
  }
  return files
}

/// A folder's in the order of their names, a link read as what it leads to. `around` is the folders being read, where a
/// link back to one of them would never end.
func swiftFiles(under path: String, around: [String] = []) throws(LintUsageError) -> [String] {
  switch try pathKind(path) {
  case .missing: throw missing(path)
  case .file: return [path]
  case .folder: break
  }
  let folder = followed(path)
  if around.contains(folder) { return [] }
  let entries: [String]
  do {
    entries = try FileManager.default.contentsOfDirectory(atPath: path)
  } catch {
    throw unreadable(path, error)
  }
  var files: [String] = []
  for entry in entries.sorted() where !entry.hasPrefix(".") {
    let child = path.hasSuffix("/") ? path + entry : path + "/" + entry
    switch try pathKind(child) {
    case .folder: files += try swiftFiles(under: child, around: around + [folder])
    case .file where entry.hasSuffix(".swift"): files.append(child)
    case .file: break
    case .missing:
      // A link whatever its name, as one that led to a folder of sources has no ".swift": the run would pass without
      // them. What is no link was there when the folder was read, and is gone.
      if linkTarget(child) != nil { throw missing(child) }
    }
  }
  return files
}

/// The path with each link in it replaced by what it leads to; one that leads nowhere stays.
func followed(_ path: String) -> String {
  URL(fileURLWithPath: path).resolvingSymlinksInPath().path
}

/// Missing is what the system says is not there. What it does not tell, as of a file in a folder that cannot be entered,
/// is an error of its own: to say that such a file is missing would send its reader to build it.
func pathKind(_ path: String) throws(LintUsageError) -> LintConfig.PathKind {
  // fileExists(atPath:isDirectory:) takes a pointer, which strict memory safety refuses unmarked (decision 54).
  let type: FileAttributeType?
  do {
    let end = followedLinks(from: path).end
    type = try FileManager.default.attributesOfItem(atPath: end)[.type] as? FileAttributeType
  } catch {
    // ENOTDIR: a path that goes on below a file.
    if [ENOENT, ENOTDIR].contains(systemError(error)?.code) { return .missing }
    throw unreadable(path, error)
  }
  return switch type {
  case .typeDirectory?: .folder
  // The links lead round in a circle.
  case .typeSymbolicLink?: .missing
  default: .file
  }
}

/// The links from a path to the first place that is none, or that the system does not say is one: what each says it leads
/// to, and that place as a path. They are followed one by one, as resolvingSymlinksInPath gives a link back unfollowed
/// where it leads to nothing and where it leads to what may not be seen.
func followedLinks(from path: String) -> (targets: [String], end: String) {
  var (targets, end) = ([String](), path)
  while targets.count <= mostLinks, let target = linkTarget(end) {
    targets.append(target)
    end = target.hasPrefix("/") ? target : folderAsWritten(of: end) + target
  }
  return (targets, end)
}

/// How a refusal says that a path is a link, each step of it, as the one that cannot be read may be any; "" where it is
/// none.
func asLink(_ path: String) -> String {
  followedLinks(from: path).targets.map { "a link to \($0), " }.joined(separator: "which is ")
}

/// As many as Linux follows. A path of more leads round in a circle, to no file.
let mostLinks = 40

/// What stands before a path's last name, with its "/"; empty where nothing does. The system reads a `..` after it, by
/// the folder that a link in it leads to.
func folderAsWritten(of path: String) -> String {
  path.utf8.lastIndex(of: UInt8(ascii: "/")).map { String(path[...$0]) } ?? ""
}

/// The system's error under one of Foundation's, by its number; `nil` where there is none.
func systemError(_ error: any Error) -> (code: Int32, words: String)? {
  // Not `as? NSError`, which on Linux gives nil for the error that stands there.
  guard let under = (error as NSError).userInfo[NSUnderlyingErrorKey] as? any Error,
    (under as NSError).domain == NSPOSIXErrorDomain
  else { return nil }
  return (Int32((under as NSError).code), under.localizedDescription)
}

/// What kept a file or a folder from being read. Foundation's own words may not name it.
func unreadable(_ path: String, _ error: any Error) -> LintUsageError {
  let system = systemError(error)
  let link = asLink(path)
  let subject = "\(path): " + (link.isEmpty ? "" : link + "which ")
  if system?.code == EACCES {
    return .commandLine(
      "\(subject)cannot be read: permission denied: give the user that runs this the right to read it and to enter each folder above it"
    )
  }
  return .commandLine(
    "\(subject)cannot be read (\(system?.words ?? error.localizedDescription)): what mends that is not known here: look at it, at each folder above it and at the disk they are on"
  )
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
  let targets = followedLinks(from: path).targets
  // What each link of a circle leads to is there, and the first step alone is said, as the steps have no end.
  if targets.count > mostLinks {
    return .commandLine(
      "\(path): a link to \(targets[0]), and the links lead round in a circle: delete the link, or make it lead to a file"
    )
  }
  let link = asLink(path)
  // What a link led to, a file or a folder, its name does not tell: `App.docc` is a folder's.
  return .commandLine(
    link.isEmpty
      ? "\(path): no such file or directory"
      : "\(path): \(link)where nothing is: put back what it led to, or delete the link")
}

/// What a file is to the run, which tells what the reader of a refusal can do with one that is too large.
enum FileUse {
  /// A source that the run judges.
  case source
  /// A source read for the names it declares, of a module that `target` depends on; `nil` in a run by hand.
  case dependency(target: String?)
  case manifest, lintConfig, kitConfig, list

  var fixOfSize: String {
    switch self {
    case .source:
      "divide what it holds among several files, or, where it is data, have the program read it from a resource"
    case .dependency(let target?):
      "it is of a module that \(target) depends on, and read for the names it declares: divide it where that module is written, or take the lint's plugin off \(target) and write in typedhtml-lint.txt --unlinted \(target): <reason>"
    case .dependency(nil):
      "it is read for the names it declares: divide it where its module is written, or give no --parts-from that holds it"
    case .manifest:
      "take out what tells SwiftPM nothing of the package's targets and dependencies, as data or a comment of that length"
    case .lintConfig:
      "it holds one line for each file or target it names: look at what wrote so much into it, and keep those lines alone"
    case .kitConfig:
      "it names the kit's own lint plugins, a line each, and is the kit's: have it mended there, and depend on a version of the kit from before it grew until then"
    case .list:
      "it names the files read for the names they declare, a line each: give the target fewer modules to depend on, or, in a run by hand, write several lists, each with a --parts-from-list of its own"
    }
  }
}

/// A file's text, without the byte order mark that an editor may write before it: no option, name or keyword begins with
/// one.
func read(_ path: String, as use: FileUse) throws(LintUsageError) -> (path: String, text: String) {
  guard let bytes = try bytes(of: path) else {
    throw .commandLine(
      "\(path): is over \(fileLimit >> 20) MB, the most this lint reads of one file: \(use.fixOfSize)"
    )
  }
  guard let text = String(validating: withoutByteOrderMark(bytes), as: UTF8.self) else {
    throw .commandLine("\(path): is not UTF-8 text: save it as UTF-8")
  }
  return (path, text)
}

func withoutByteOrderMark(_ bytes: Data) -> Data {
  bytes.starts(with: [0xEF, 0xBB, 0xBF]) ? bytes.dropFirst(3) : bytes
}

/// The most bytes read of one file, which is read whole: what a run holds grows with its largest file, a source's tokens
/// to some sixty times its text and a stylesheet to four times. A file written by hand is far smaller, and a stylesheet past
/// this is another file, or the output of a build that keeps every class there may be.
let fileLimit = 16 << 20

/// The bytes of a file, or `nil` where it holds more than `fileLimit`, of which no more is read.
func bytes(of path: String) throws(LintUsageError) -> Data? {
  switch try pathKind(path) {
  case .missing: throw missing(path)
  case .folder: throw .commandLine("\(path): a folder, where a file is read")
  case .file: break
  }
  do {
    let file = try FileHandle(forReadingFrom: URL(fileURLWithPath: path))
    defer { try? file.close() }
    let bytes = try file.read(upToCount: fileLimit + 1) ?? Data()
    return bytes.count > fileLimit ? nil : bytes
  } catch {
    throw unreadable(path, error)
  }
}

func run(_ arguments: [String]) throws -> Int32 {
  let arguments = try LintArguments(arguments)
  let files = try arguments.paths.flatMap(sources)
  // At "\n" alone, which the plugin writes after each path: whatever else ends a line somewhere may stand in one. A "\n"
  // may too, and such a path is read as two, as a rule neither a file's, so that the run is refused at the first.
  let listed = try arguments.partsFromLists.flatMap {
    try read($0, as: .list).text.utf8.split(separator: UInt8(ascii: "\n")).map {
      String(Substring($0))
    }
  }
  let partSources = try (arguments.partsFrom + listed).flatMap(sources)
  let target = try arguments.target.map { target in
    let manifest = try read(target.manifestPath, as: .manifest)
    var config = LintConfig.empty
    let written = configPath(manifest: target.manifestPath)
    // A link that leads nowhere is read, and so refused: the lines it was to give are not left out unsaid.
    if try pathKind(written) != .missing || linkTarget(written) != nil {
      let file = try read(written, as: .lintConfig)
      config = try LintConfig(
        file.text, file: file.path, pathKind: pathKind, targets: manifestTargets(manifest.text),
        // The run is of a target that SwiftPM has, too.
        usingTypedHTML: arguments.usingTypedHTML.union([target.name]))
    }
    var plugins: [String: [String]] = [:]
    for (package, path) in arguments.kits {
      let file = try read(path, as: .kitConfig)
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
    var stylesheets: [String: Set<String>] = [:]
    if case .stylesheets(let named)? = config.classes[target.name] {
      for sheet in named where try pathKind(sheet.path) == .file {
        guard let css = try bytes(of: sheet.path) else {
          throw LintUsageError.configLine(
            place: "\(written):\(sheet.line)",
            "--stylesheet \(target.name): \(sheet.written) is over \(fileLimit >> 20) MB, the most this lint reads of one: name the stylesheet built for these pages alone, or write it as several, each with a line of its own"
          )
        }
        // A byte that is no UTF-8 is in no class name a page writes, so it does not stop the run.
        stylesheets[sheet.path] = stylesheetClasses(
          String(decoding: withoutByteOrderMark(css), as: UTF8.self))
      }
    }
    return LintTarget(
      name: target.name, manifest: manifest, config: config,
      usingTypedHTML: arguments.usingTypedHTML, kitPlugins: kitPlugins, kits: kits,
      stylesheets: stylesheets)
  }
  let judged = Set(files)
  let result = try lint(
    files, partSources: partSources, printsCounts: arguments.printsCounts, target: target
  ) { path throws(LintUsageError) in
    try read(path, as: judged.contains(path) ? .source : .dependency(target: target?.name)).text
  }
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
