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
    if try pathKind(child) == .folder {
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

/// Missing is what the system says is not there. What it does not tell, as of a file in a folder that cannot be entered,
/// is an error of its own: to say that such a file is missing would send its reader to build it. A link is followed step
/// by step, as attributesOfItem says of one that it is a link, and resolvingSymlinksInPath gives one back unfollowed where
/// it leads to nothing and where it leads to what may not be seen.
func pathKind(_ path: String) throws(LintUsageError) -> LintConfig.PathKind {
  // fileExists(atPath:isDirectory:) takes a pointer, which strict memory safety refuses unmarked (decision 54).
  var step = path
  for _ in 0...mostLinks {
    let type: FileAttributeType?
    do {
      type = try FileManager.default.attributesOfItem(atPath: step)[.type] as? FileAttributeType
    } catch {
      // ENOTDIR: a path that goes on below a file.
      if [ENOENT, ENOTDIR].contains(systemError(error)?.code) { return .missing }
      throw unreadable(path, error)
    }
    switch type {
    case .typeDirectory?: return .folder
    case .typeSymbolicLink?:
      guard let target = linkTarget(step) else { return .missing }
      step = target.hasPrefix("/") ? target : folderAsWritten(of: step) + target
    default: return .file
    }
  }
  return .missing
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
  let subject = "\(path): " + (linkTarget(path).map { "a link to \($0), which " } ?? "")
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
  guard let target = linkTarget(path) else {
    return .commandLine("\(path): no such file or directory")
  }
  return .commandLine(
    "\(path): a link to \(target), where no file is: write that file, or delete the link")
}

/// A file's text, without the byte order mark that an editor may write before it: no option, name or keyword begins with
/// one.
func read(_ path: String) throws(LintUsageError) -> (path: String, text: String) {
  guard let bytes = try bytes(of: path) else {
    throw .commandLine(
      "\(path): is over \(fileLimit >> 20) MB, the most this lint reads of one file: divide what it holds among several, or, where it is data, have the program read it from a resource"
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
/// to some sixty times its text and a stylesheet to four. A file written by hand is far smaller, and a stylesheet past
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
  // At "\n" alone, which the plugin writes after each path: whatever else ends a line somewhere may stand in one.
  let listed = try arguments.partsFromLists.flatMap {
    try read($0).text.utf8.split(separator: UInt8(ascii: "\n")).map { String(Substring($0)) }
  }
  let partSources = try (arguments.partsFrom + listed).flatMap(sources)
  let target = try arguments.target.map { target in
    let manifest = try read(target.manifestPath)
    var config = LintConfig.empty
    let written = configPath(manifest: target.manifestPath)
    // A link that leads nowhere is read, and so refused: the lines it was to give are not left out unsaid.
    if try pathKind(written) != .missing || linkTarget(written) != nil {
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
  let result = try lint(
    files, partSources: partSources, printsCounts: arguments.printsCounts, target: target
  ) { path throws(LintUsageError) in try read(path).text }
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
