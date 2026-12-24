internal import AttributeRules

/// Decision 32: where a value or an element was written, which a refusal names.
struct CallSite: Sendable, CustomStringConvertible {
  let fileID: StaticString
  let line: UInt
  /// Decision 48: the name a kit gives a value, written before the refusal's subject.
  let naming: String?

  init(fileID: StaticString, line: UInt, naming: String? = nil) {
    self.fileID = fileID
    self.line = line
    self.naming = naming
  }

  var description: String {
    "\(fileID):\(line)"
  }

  func named(_ text: RefusalText) -> RefusalText {
    naming.map { text.named($0) } ?? text
  }
}

/// Decision 53: what an init refused, kept in the node it made, which `check()` returns and the render writes past.
/// Decision 61: its text in parts, the value a page's data gave apart from the words.
struct InitRefusal: Sendable {
  let site: CallSite
  let text: RefusalText
}

/// Decision 53: the refusals of one init, gathered while it checks its values. Noncopyable, so what it gathers has
/// one owner (decision 35).
struct InitRefusals: ~Copyable {
  let site: CallSite
  private(set) var list: [InitRefusal] = []

  init(_ site: CallSite) {
    self.site = site
  }

  /// `origin` is where a kit named the value (48), which the refusal names in place of this init's line.
  /// Decision 61: the subject, the value and the rest of the rule apart, the words `Wording`, so they cannot take
  /// the value.
  mutating func require(
    _ condition: Bool, _ subject: @autoclosure () -> Wording,
    _ value: @autoclosure () -> RefusedValue, _ rest: @autoclosure () -> Wording,
    at origin: CallSite? = nil
  ) {
    if !condition { refuse(RefusalText(subject(), value(), rest()), at: origin) }
  }

  /// A refusal naming no value.
  mutating func require(
    _ condition: Bool, _ rule: @autoclosure () -> Wording, at origin: CallSite? = nil
  ) {
    if !condition { refuse(RefusalText(rule()), at: origin) }
  }

  mutating func refuse(
    _ subject: Wording, _ value: RefusedValue, _ rest: Wording, at origin: CallSite? = nil
  ) {
    refuse(RefusalText(subject, value, rest), at: origin)
  }

  /// A refusal naming no value.
  mutating func refuse(_ rule: Wording, at origin: CallSite? = nil) {
    refuse(RefusalText(rule), at: origin)
  }

  mutating func refuse(_ text: RefusalText, at origin: CallSite? = nil) {
    let site = origin ?? site
    list.append(InitRefusal(site: site, text: site.named(text)))
  }

  mutating func add(_ refused: [InitRefusal]) {
    list += refused
  }
}

/// Decision 53: what a value carries from where it was made: the name and line a kit gave it (48), and what was
/// refused making it. A reference, so a value holding none stays one word wide (31).
final class Origin: Sendable {
  let site: CallSite?
  let refused: [InitRefusal]

  init(site: CallSite?, refused: [InitRefusal]) {
    self.site = site
    self.refused = refused
  }
}
