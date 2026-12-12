/// Decision 32. A trap passes it to `fatalError` as file and line, so a message does not repeat it.
struct CallSite: Sendable, CustomStringConvertible {
  let fileID: StaticString
  let line: UInt
  /// Decision 48: the name a kit checks a value under, written before the message.
  let naming: String?

  init(fileID: StaticString, line: UInt, naming: String? = nil) {
    self.fileID = fileID
    self.line = line
    self.naming = naming
  }

  var description: String {
    "\(fileID):\(line)"
  }

  func require(_ condition: Bool, _ message: @autoclosure () -> String) {
    if !condition { fail(message()) }
  }

  func fail(_ message: String) -> Never {
    fatalError(named(message), file: fileID, line: line)
  }

  private func named(_ message: String) -> String {
    naming.map { "\($0): \(message)" } ?? message
  }
}
