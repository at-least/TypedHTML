/// Decision 32: where a value or an element was written, which a refusal names.
struct CallSite: Sendable, CustomStringConvertible {
  let fileID: StaticString
  let line: UInt
  /// Decision 48: the name a kit gives a value, written before the message.
  let naming: String?

  init(fileID: StaticString, line: UInt, naming: String? = nil) {
    self.fileID = fileID
    self.line = line
    self.naming = naming
  }

  var description: String {
    "\(fileID):\(line)"
  }

  func named(_ message: String) -> String {
    naming.map { "\($0): \(message)" } ?? message
  }
}

/// Decision 53: what an init refused, kept in the node it made, which `check()` returns and the render writes past.
struct Refused: Sendable {
  let site: CallSite
  let message: String
}

/// Decision 53: the refusals of one init, gathered while it checks its values. Noncopyable, so what it gathers has
/// one owner (decision 35).
struct Refusals: ~Copyable {
  let site: CallSite
  private(set) var list: [Refused] = []

  init(_ site: CallSite) {
    self.site = site
  }

  /// `origin` is where a kit named the value (48), which the refusal names in place of this init's line.
  mutating func require(
    _ condition: Bool, _ message: @autoclosure () -> String, at origin: CallSite? = nil
  ) {
    if !condition { refuse(message(), at: origin) }
  }

  mutating func refuse(_ message: String, at origin: CallSite? = nil) {
    let site = origin ?? site
    list.append(Refused(site: site, message: site.named(message)))
  }

  mutating func add(_ refused: [Refused]) {
    list += refused
  }
}

/// Decision 53: what a value carries from where it was made: the name and line a kit gave it (48), and what was
/// refused making it. A reference, so a value holding none stays one word wide (31).
final class Origin: Sendable {
  let site: CallSite?
  let refused: [Refused]

  init(site: CallSite?, refused: [Refused]) {
    self.site = site
    self.refused = refused
  }
}
