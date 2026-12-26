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
  let mistake: Mistake

  init(site: CallSite, text: RefusalText, mistake: Mistake = Mistake()) {
    self.site = site
    self.text = text
    self.mistake = mistake
  }

  /// Of `value`, where it was made. The name that `site` gives stands before the text.
  init(at site: CallSite, _ text: RefusalText, of value: (any AnyObject & Sendable)?) {
    let text = site.named(text)
    self.init(site: site, text: text, mistake: value.map { Mistake($0, site, text) } ?? Mistake())
  }
}

/// Decision 53: what a refusal is known by, so that the render and the check tell each once: the value refused, by where
/// it was made and not by its text, as two values of equal words are two mistakes, with the line and the words that the
/// refusal has. One with no value to name is itself alone, in every node and value that holds it.
struct Mistake: Hashable, Sendable {
  /// Held and not its address alone: a part's nodes are freed while the page is walked, and what is made after them may
  /// have their place in memory.
  private let value: any AnyObject & Sendable
  private let told: ByteText?

  init() {
    value = ValueIdentity()
    told = nil
  }

  init(_ value: any AnyObject & Sendable, _ site: CallSite, _ text: RefusalText) {
    self.value = value
    told = ByteText("\(site): \(text.withValue)")
  }

  static func == (left: Mistake, right: Mistake) -> Bool {
    left.value === right.value && left.told == right.told
  }

  func hash(into hasher: inout Hasher) {
    hasher.combine(ObjectIdentifier(value))
    hasher.combine(told)
  }
}

/// One for each value that is refused, made with it.
final class ValueIdentity: Sendable {}

/// What a value keeps from where it was made, one object for all that hold the value. `site` is the name and the line
/// that a kit gave it (48), nil for none.
protocol ValueOrigin: AnyObject, Sendable {
  var site: CallSite? { get }
}

/// Decision 53: the refusals of one init, gathered while it checks its values. Noncopyable, so what it gathers has
/// one owner (decision 35).
struct InitRefusals: ~Copyable {
  let site: CallSite
  private(set) var list: [InitRefusal] = []

  init(_ site: CallSite) {
    self.site = site
  }

  /// `origin` is that of the value at fault, whose name and line (48) the refusal has in place of this init's line, and
  /// by which it is one mistake wherever the value is taken.
  /// Decision 61: the subject, the value and the rest of the rule apart, the words `Wording`, so they cannot take
  /// the value.
  mutating func require(
    _ condition: Bool, _ subject: @autoclosure () -> Wording,
    _ value: @autoclosure () -> RefusedValue, _ rest: @autoclosure () -> Wording,
    of origin: (any ValueOrigin)? = nil
  ) {
    if !condition { refuse(RefusalText(subject(), value(), rest()), of: origin) }
  }

  /// A refusal naming no value.
  mutating func require(
    _ condition: Bool, _ rule: @autoclosure () -> Wording, of origin: (any ValueOrigin)? = nil
  ) {
    if !condition { refuse(RefusalText(rule()), of: origin) }
  }

  mutating func refuse(
    _ subject: Wording, _ value: RefusedValue, _ rest: Wording, of origin: (any ValueOrigin)? = nil
  ) {
    refuse(RefusalText(subject, value, rest), of: origin)
  }

  /// A refusal naming no value.
  mutating func refuse(_ rule: Wording, of origin: (any ValueOrigin)? = nil) {
    refuse(RefusalText(rule), of: origin)
  }

  mutating func refuse(_ text: RefusalText, of origin: (any ValueOrigin)? = nil) {
    list.append(InitRefusal(at: origin?.site ?? site, text, of: origin))
  }

  /// One of a call on the value of `origin`, at the line and under the name of `site`: the call's line, and not that at
  /// which a kit named the value.
  mutating func refuse(_ text: RefusalText, at site: CallSite, of origin: any ValueOrigin) {
    list.append(InitRefusal(at: site, text, of: origin))
  }

  mutating func add(_ refused: [InitRefusal]) {
    list += refused
  }

  /// What a value was refused for as it was made: at the line of its name, or, with none, at that of the call that made
  /// it of others, or at this init's.
  mutating func add(_ origin: Origin?) {
    guard let origin else { return }
    add(origin.refused)
    if let fault = origin.fault { list.append(fault.refusal(at: origin.site ?? site)) }
  }
}

/// Decision 53: what a value carries from where it was made: the name and line a kit gave it (48), and what was
/// refused making it. A reference, so a value holding none stays one word wide (31).
final class Origin: ValueOrigin {
  let site: CallSite?
  /// Of the values it was made of, each under its own name or at a line of its own, whatever this one is named.
  let refused: [InitRefusal]
  /// Its own, told under its name where it has one.
  let fault: Fault?

  init(site: CallSite?, refused: [InitRefusal] = [], fault: Fault? = nil) {
    self.site = site
    self.refused = refused
    self.fault = fault
  }

  /// Of a literal: nil for one that is not refused.
  convenience init?(refusing text: RefusalText?) {
    guard let text else { return nil }
    self.init(site: nil, fault: Fault(text))
  }

  /// Decision 48: of the value of `origin` under the name of `site`, which is another value from then on. `whole` is what
  /// it is refused for as it now stands, where it was made of a refused one that had no name.
  convenience init(
    naming site: CallSite, _ origin: Origin?, whole: @autoclosure () -> RefusalText? = nil
  ) {
    self.init(
      site: site, refused: origin?.refused ?? [],
      fault: origin?.fault.map { Fault(whole() ?? $0.text) })
  }

  /// What a value made of this one is refused for: under this one's name where it has one, and else as a fault that the
  /// new value's name may still be given to.
  var ofAPart: (refused: [InitRefusal], fault: Fault?) {
    guard let site, let fault else { return (refused, fault) }
    return (refused + [fault.refusal(at: site)], nil)
  }
}

/// Why a value itself is refused.
struct Fault: Sendable {
  let text: RefusalText
  /// By which it is one mistake in all that is made of the value.
  private let value: any AnyObject & Sendable
  /// The line of the call that made another value of it, at which that one is refused while it has no name.
  private let line: CallSite?

  /// Of a value made just now.
  init(_ text: RefusalText) {
    self.init(text, of: ValueIdentity(), line: nil)
  }

  /// Of what is made of the value of `origin`, each time that it is.
  init(_ text: RefusalText, of origin: Origin) {
    self.init(text, of: origin, line: nil)
  }

  private init(_ text: RefusalText, of value: any AnyObject & Sendable, line: CallSite?) {
    self.text = text
    self.value = value
    self.line = line
  }

  /// The same mistake in a value that the call at `line` makes.
  func carried(by line: CallSite) -> Fault {
    Fault(text, of: value, line: self.line ?? line)
  }

  /// `site`: the name's, or where the value is taken.
  func refusal(at site: CallSite) -> InitRefusal {
    InitRefusal(at: site.naming == nil ? line ?? site : site, text, of: value)
  }
}
