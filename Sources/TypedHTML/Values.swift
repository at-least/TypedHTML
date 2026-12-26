internal import AttributeRules

/// Checked where an element, `ARIA` or `Hx` takes it, not here: a literal's init cannot take its caller's line
/// (decision 32).
public struct ID: Hashable, Sendable, ExpressibleByStringInterpolation {
  let value: String
  /// Decision 53: equality and hashing read `value` alone.
  let origin: Origin?

  /// An id that is no form control's name has an origin with nothing refused in it, by which each `FormName` made of it
  /// is one mistake (53).
  init(value: String, origin: Origin?) {
    self.value = value
    self.origin = origin ?? (formNameRefusal(value) == nil ? nil : Origin(site: nil))
  }

  private init(text: String) {
    self.init(value: text, origin: Origin(refusing: idRefusal(text)))
  }

  public static func == (left: ID, right: ID) -> Bool {
    ByteText(left.value) == ByteText(right.value)
  }

  public func hash(into hasher: inout Hasher) {
    hasher.combine(ByteText(value))
  }

  @_disfavoredOverload
  public init(stringLiteral value: String) {
    self.init(text: value)
  }

  /// Decision 50.
  @available(
    *, unavailable,
    message:
      "an ID is a literal: write \"\\(text)\" for a String known to be one token; an id made of a row's key is (\"row-\" as ID).extended(byKey: key)"
  )
  public init(_ text: String) {
    self.init(text: text)
  }

  /// Decision 50.
  @available(
    *, deprecated,
    message:
      "an ID is a literal: write \"\\(text)\" for a String known to be one token; an id made of a row's key is (\"row-\" as ID).extended(byKey: key)"
  )
  public init(stringLiteral text: some StringProtocol) {
    self.init(text: String(text))
  }

  /// Decision 39. Both parts are checked: an empty page id would make the suffix alone an id. The name that a kit gave
  /// this id stays the longer one's, and this one's refusal is the longer one's too, told once for both (53).
  public func extended(by suffix: ID, fileID: StaticString = #fileID, line: UInt = #line) -> ID {
    let site = CallSite(fileID: fileID, line: line)
    var ofSuffix = InitRefusals(site)
    suffix.check(into: &ofSuffix)
    let whole = value + suffix.value
    guard let origin else {
      return ID(
        value: whole,
        origin: ofSuffix.list.isEmpty ? nil : Origin(site: nil, refused: ofSuffix.list))
    }
    let (refused, fault) = origin.ofAPart
    return ID(
      value: whole,
      origin: Origin(
        site: isMadeNoCSSIdentifier(by: suffix) ? nil : origin.site,
        refused: refused + ofSuffix.list, fault: fault?.carried(by: site)))
  }

  /// Decision 39: this id followed by a row's key, any text of a page's data. What follows is the key with each byte of
  /// its UTF-8 but ASCII's letters and digits written as "_" and two lowercase hexadecimal digits, or "_" alone for an
  /// empty key: `("card-" as ID).extended(byKey: "Side B")` is `card-Side_20B`. The id is a name in CSS where this one
  /// is, as `Hx(preserve: true)` needs it (69). Nothing of the key is refused, and this id as by `extended(by:)`, which
  /// takes a kit's own suffix.
  ///
  /// After one and the same id, two keys never give one id. What follows a key begins with "-", which no key is written
  /// with, as `extended(by: "-error")`: with "0" the row `a` has the id of the row `a0`. For a row of two keys it is
  /// `base.extended(byKey: album).extended(by: "-").extended(byKey: track)`, after another id than the one before rows
  /// of one key.
  ///
  /// An id's text is not read. Which row a request is of, by its HX-Target header, is
  /// `("\(header)" as ID) == base.extended(byKey: key)`.
  public func extended(
    byKey key: String, fileID: StaticString = #fileID, line: UInt = #line
  ) -> ID {
    extended(by: ID(value: idText(ofKey: key), origin: nil), fileID: fileID, line: line)
  }

  /// Whether the suffix, which is the kit's, is at fault where the whole is no name in CSS (69): the page's name does not
  /// stand for it.
  private func isMadeNoCSSIdentifier(by suffix: ID) -> Bool {
    isCSSIdentifier(value) && !isCSSIdentifier(value + suffix.value)
  }

  /// Decision 48: this value, refused where an element takes it under `name` (a kit's part and parameter, as
  /// "GlobalNav skipLabel") at `fileID` and `line` (the site's, which the part passes on). One extended from a refused id
  /// that has a name stays refused under that.
  public func named(_ name: String, fileID: StaticString = #fileID, line: UInt = #line) -> ID {
    ID(
      value: value,
      origin: Origin(
        naming: CallSite(fileID: fileID, line: line, naming: name), origin,
        whole: idRefusal(value)))
  }

  func check(into found: inout InitRefusals) {
    found.add(origin)
  }

  var isRefused: Bool {
    origin.map { $0.fault != nil || !$0.refused.isEmpty } ?? false
  }

  public init(stringInterpolation: DefaultStringInterpolation) {
    self.init(text: String(stringInterpolation: stringInterpolation))
  }
}

/// A "-" is written so too: a kit adds "-error" or "-0" to an id, and the row `a`'s `card-a-error` is then never the id of
/// the row whose key is `a-error`, `card-a_2derror`.
private func idText(ofKey key: String) -> String {
  guard !key.isEmpty else { return "_" }
  let digits = Array("0123456789abcdef".utf8)
  var bytes: [UInt8] = []
  bytes.reserveCapacity(key.utf8.count)
  for byte in key.utf8 {
    if isASCIIAlphanumeric(byte) {
      bytes.append(byte)
    } else {
      bytes.append(UInt8(ascii: "_"))
      bytes.append(digits[Int(byte >> 4)])
      bytes.append(digits[Int(byte & 0x0F)])
    }
  }
  return String(decoding: bytes, as: UTF8.self)
}

/// `name` is public, unlike `ID`'s value, so a kit can refuse a page's class in its own namespace (decision 39).
public struct Class: Hashable, Sendable, ExpressibleByStringLiteral {
  public let name: String
  /// Decision 53: equality and hashing read `name` alone.
  let origin: Origin?

  init(name: String, origin: Origin?) {
    self.name = name
    self.origin = origin
  }

  private init(text: String) {
    self.init(name: text, origin: Origin(refusing: classRefusal(text)))
  }

  public static func == (left: Class, right: Class) -> Bool {
    ByteText(left.name) == ByteText(right.name)
  }

  public func hash(into hasher: inout Hasher) {
    hasher.combine(ByteText(name))
  }

  @_disfavoredOverload
  public init(stringLiteral name: String) {
    self.init(text: name)
  }

  /// Decision 50.
  @available(
    *, unavailable,
    message:
      "a Class is a literal, as \"card\": a class chosen at run time is a switch over literals"
  )
  public init(_ text: String) {
    self.init(text: text)
  }

  /// Decision 50.
  @available(
    *, deprecated,
    message:
      "a Class is a literal, as \"card\": a class chosen at run time is a switch over literals"
  )
  public init(stringLiteral text: some StringProtocol) {
    self.init(text: String(text))
  }

  /// Decision 48: this value, refused where an element takes it under `name` (a kit's part and parameter, as
  /// "GlobalNav skipLabel") at `fileID` and `line` (the site's, which the part passes on).
  public func named(_ name: String, fileID: StaticString = #fileID, line: UInt = #line) -> Class {
    Class(
      name: self.name,
      origin: Origin(naming: CallSite(fileID: fileID, line: line, naming: name), origin))
  }

  func check(into found: inout InitRefusals) {
    found.add(origin)
  }
}

/// Decision 19.
public struct LanguageTag: Hashable, Sendable, ExpressibleByStringInterpolation {
  let value: String
  /// Decision 53: equality and hashing read `value` alone.
  let origin: Origin?

  init(value: String, origin: Origin?) {
    self.value = value
    self.origin = origin
  }

  private init(text: String) {
    self.init(value: text, origin: Origin(refusing: languageTagRefusal(text)))
  }

  public static func == (left: LanguageTag, right: LanguageTag) -> Bool {
    ByteText(left.value) == ByteText(right.value)
  }

  public func hash(into hasher: inout Hasher) {
    hasher.combine(ByteText(value))
  }

  @_disfavoredOverload
  public init(stringLiteral value: String) {
    self.init(text: value)
  }

  /// Decision 50.
  @available(
    *, unavailable,
    message:
      "a LanguageTag is a literal: write \"\\(text)\" for a String known to be a language tag"
  )
  public init(_ text: String) {
    self.init(text: text)
  }

  /// Decision 50.
  @available(
    *, deprecated,
    message:
      "a LanguageTag is a literal: write \"\\(text)\" for a String known to be a language tag"
  )
  public init(stringLiteral text: some StringProtocol) {
    self.init(text: String(text))
  }

  public init(stringInterpolation: DefaultStringInterpolation) {
    self.init(text: String(stringInterpolation: stringInterpolation))
  }

  /// Decision 48: this value, refused where an element takes it under `name` (a kit's part and parameter, as
  /// "GlobalNav skipLabel") at `fileID` and `line` (the site's, which the part passes on).
  public func named(_ name: String, fileID: StaticString = #fileID, line: UInt = #line)
    -> LanguageTag
  {
    LanguageTag(
      value: value,
      origin: Origin(naming: CallSite(fileID: fileID, line: line, naming: name), origin))
  }

  func check(into found: inout InitRefusals) {
    found.add(origin)
  }
}

/// Text a name requires (decision 42).
public struct Words: Phrasing, Hashable, ExpressibleByStringInterpolation {
  let text: String
  let holdsBlankWords: Bool
  /// Decision 53: equality and hashing read `text` and `holdsBlankWords` alone.
  let origin: Origin?

  /// Words that ask nothing as an `Hx`'s question have an origin with nothing refused in it, by which they are one mistake
  /// for each `Hx` that takes them (53).
  init(text: String, holdsBlankWords: Bool, origin: Origin?) {
    self.text = text
    self.holdsBlankWords = holdsBlankWords
    self.origin = origin ?? (hxQuestionRefusal(text) == nil ? nil : Origin(site: nil))
  }

  public static func == (left: Words, right: Words) -> Bool {
    ByteText(left.text) == ByteText(right.text) && left.holdsBlankWords == right.holdsBlankWords
  }

  public func hash(into hasher: inout Hasher) {
    hasher.combine(ByteText(text))
    hasher.combine(holdsBlankWords)
  }

  private init(literal text: String) {
    self.init(
      text: text, holdsBlankWords: false, origin: Origin(refusing: wordsRefusal(text)))
  }

  @_disfavoredOverload
  public init(stringLiteral text: String) {
    self.init(literal: text)
  }

  /// Decision 50.
  @available(
    *, deprecated,
    message:
      "Words made at run time are Words(text), nil when it is blank: write Words(text) ?? \"what shows when it is blank\"; where a blank is a fault of the data, guard let words = Words(text) else { throw … } before the page is made, with an error of your own that names the text"
  )
  public init(stringLiteral text: some StringProtocol) {
    self.init(literal: String(text))
  }

  /// Blank words that a kit named are refused under that name, as they are alone (53). The whole is refused for those
  /// with no name: as blank where it is, whatever it was joined from, and else for what it holds.
  public init(stringInterpolation joined: StringInterpolation) {
    let text = joined.text
    let refusal =
      joined.refused.isEmpty || joined.holdsUnnamedBlankWords ? wordsRefusal(text) : nil
    let held =
      joined.holdsUnnamedBlankWords
      ? RefusalText(
        "Words", .escaped(text),
        " hold Words that are empty or whitespace: write those words, or leave them out of the interpolation"
      ) : nil
    let fault = (refusal ?? held).map { Fault($0) }
    self.init(
      text: text, holdsBlankWords: joined.holdsBlankWords,
      origin: fault == nil && joined.refused.isEmpty
        ? nil : Origin(site: nil, refused: joined.refused, fault: fault))
  }

  /// Decision 52: text made at run time, `nil` when it is blank (empty, Unicode whitespace or default-ignorable,
  /// decision 57), so the caller says what stands in for it (`Words(row.name) ?? "Untitled"`).
  public init?(_ text: String) {
    guard !AttributeRules.isBlank(text) else { return nil }
    self.init(text: text, holdsBlankWords: false, origin: nil)
  }

  public struct StringInterpolation: StringInterpolationProtocol, Sendable {
    let text: String
    let holdsBlankWords: Bool
    let holdsUnnamedBlankWords: Bool
    /// Of the blank words that have a name.
    let refused: [InitRefusal]

    public init(literalCapacity: Int, interpolationCount: Int) {
      self.init(text: "", holdsBlankWords: false, holdsUnnamedBlankWords: false, refused: [])
    }

    private init(
      text: String, holdsBlankWords: Bool, holdsUnnamedBlankWords: Bool, refused: [InitRefusal]
    ) {
      self.text = text
      self.holdsBlankWords = holdsBlankWords
      self.holdsUnnamedBlankWords = holdsUnnamedBlankWords
      self.refused = refused
    }

    private func adding(_ more: String) -> StringInterpolation {
      StringInterpolation(
        text: text + more, holdsBlankWords: holdsBlankWords,
        holdsUnnamedBlankWords: holdsUnnamedBlankWords, refused: refused)
    }

    public mutating func appendLiteral(_ literal: String) {
      self = adding(literal)
    }

    public mutating func appendInterpolation(_ words: Words) {
      let ofWords = words.origin?.ofAPart
      self = StringInterpolation(
        text: text + words.text,
        holdsBlankWords: holdsBlankWords || words.holdsBlankWords || words.isBlank,
        holdsUnnamedBlankWords: holdsUnnamedBlankWords || ofWords?.fault != nil,
        refused: refused + (ofWords?.refused ?? []))
    }

    @available(
      *, unavailable, message: "an ID names an element, not words: write the words it stands for"
    )
    public mutating func appendInterpolation(_ id: ID) {}

    @available(*, unavailable, message: "a URLValue is no words: write the words its link shows")
    public mutating func appendInterpolation(_ url: URLValue) {}

    /// Decision 52: a number is never blank.
    public mutating func appendInterpolation(_ number: some BinaryInteger) {
      self = adding(number.description)
    }

    /// Decision 52.
    @available(
      *, unavailable,
      message:
        "a String may be blank: interpolate Words(text) ?? \"what shows when it is blank\"; where a blank is a fault of the data, guard let words = Words(text) else { throw … } before the page is made, with an error of your own that names the text"
    )
    public mutating func appendInterpolation(_ text: some StringProtocol) {}

    /// Decision 52.
    @available(
      *, unavailable,
      message:
        "a value's description may be blank: interpolate Words(String(describing: value)) ?? \"what shows when it is blank\"; where a blank is a fault of the data, guard let words = Words(String(describing: value)) else { throw … } before the page is made, with an error of your own that names the text"
    )
    public mutating func appendInterpolation(_ value: some CustomStringConvertible) {}
  }

  public func render(into writer: inout HTMLWriter) {
    writer.text(text)
  }

  /// Whether it says nothing, by the measure that the library refuses words by (decision 57). For a kit's part whose fix of
  /// a blank text is another spelling of the part's own, which the library's refusal cannot name (decision 48). Words
  /// that join a blank part to others, `"\(blank) - Acme"`, are not blank: they are refused where an element takes them,
  /// with a fix of their own, so a part that asks this and passes on what is not blank has one refusal of each.
  /// - Complexity: O(n) in the scalars before the first that draws something, all of them where it is blank.
  public var isBlank: Bool {
    AttributeRules.isBlank(text)
  }

  /// Decision 48: this value, refused where an element takes it under `name` (a kit's part and parameter, as
  /// "GlobalNav skipLabel") at `fileID` and `line` (the site's, which the part passes on).
  public func named(_ name: String, fileID: StaticString = #fileID, line: UInt = #line) -> Words {
    Words(
      text: text, holdsBlankWords: holdsBlankWords,
      origin: Origin(naming: CallSite(fileID: fileID, line: line, naming: name), origin))
  }

  func check(into found: inout InitRefusals) {
    found.add(origin)
  }
}

extension DefaultStringInterpolation {
  @available(
    *, deprecated,
    message:
      "Words are not a String: give them where Words are taken, or interpolate them into Words (\"\\(words) - \\(other)\" as Words)"
  )
  public mutating func appendInterpolation(_ words: Words) {
    appendLiteral(words.text)
  }
}

/// Decision 43; form-control-infrastructure.html refuses `isindex`.
public struct FormName: Hashable, Sendable, ExpressibleByStringInterpolation {
  let value: String
  /// Decision 53: equality and hashing read `value` alone.
  let origin: Origin?

  init(value: String, origin: Origin?) {
    self.value = value
    self.origin = origin
  }

  private init(text: String) {
    self.init(value: text, origin: Origin(refusing: formNameRefusal(text)))
  }

  public static func == (left: FormName, right: FormName) -> Bool {
    ByteText(left.value) == ByteText(right.value)
  }

  public func hash(into hasher: inout Hasher) {
    hasher.combine(ByteText(value))
  }

  @_disfavoredOverload
  public init(stringLiteral value: String) {
    self.init(text: value)
  }

  /// Decision 50.
  @available(
    *, deprecated,
    message:
      "a FormName is a literal: write \"\\(text)\", or FormName(id) for the name an ID spells"
  )
  public init(stringLiteral text: some StringProtocol) {
    self.init(text: String(text))
  }

  public init(stringInterpolation: DefaultStringInterpolation) {
    self.init(text: String(stringInterpolation: stringInterpolation))
  }

  /// It keeps the name that a kit gave the id, and where the id is refused already that refusal stands in the place of
  /// its own, told once for both (53). A name may hold what an id may not, so of an id with a space nothing is said here.
  public init(_ id: ID) {
    guard let origin = id.origin else {
      // An id that is no name has one.
      self.init(value: id.value, origin: nil)
      return
    }
    let site = origin.site
    guard let refusal = formNameRefusal(id.value) else {
      self.init(value: id.value, origin: site.map { Origin(site: $0) })
      return
    }
    guard id.isRefused else {
      self.init(value: id.value, origin: Origin(site: site, fault: Fault(refusal, of: origin)))
      return
    }
    let (refused, fault) = origin.ofAPart
    self.init(value: id.value, origin: Origin(site: site, refused: refused, fault: fault))
  }

  @available(
    *, unavailable,
    message:
      "a FormName is a literal: write \"\\(text)\", or FormName(id) for the name an ID spells"
  )
  public init(_ text: String) {
    self.init(text: text)
  }

  /// Decision 48: this value, refused where an element takes it under `name` (a kit's part and parameter, as
  /// "GlobalNav skipLabel") at `fileID` and `line` (the site's, which the part passes on).
  public func named(_ name: String, fileID: StaticString = #fileID, line: UInt = #line) -> FormName
  {
    FormName(
      value: value,
      origin: Origin(
        naming: CallSite(fileID: fileID, line: line, naming: name), origin,
        whole: formNameRefusal(value)))
  }

  func check(into found: inout InitRefusals) {
    found.add(origin)
  }
}

/// A URL whose scheme a browser reads as `javascript` is refused by the element that takes it, and `about:invalid` is
/// written in its place, but for a `Base`, which is written with no `href`, and a `pushURL:`, which is written as
/// `false` (decision 67). Any other scheme is the site's to judge, before it makes the value.
public struct URLValue: Hashable, Sendable, ExpressibleByStringLiteral {
  /// What is written.
  let value: String
  /// A reference, so a value holding none stays one word wider than its text (31).
  private let origin: URLOrigin?

  private final class URLOrigin: ValueOrigin {
    let site: CallSite?
    /// The refused text `value` stands in for.
    let refused: String?

    init(site: CallSite?, refused: String?) {
      self.site = site
      self.refused = refused
    }
  }

  private init(value: String, origin: URLOrigin?) {
    self.value = value
    self.origin = origin
  }

  public init(_ value: String) {
    let isRefused = urlRefusal(value) != nil
    // Some attributes refuse a blank one, and `pushURL:` a word of htmx's: a mistake that is one for all that take it (53).
    let hasOrigin = isRefused || isBlankURL(value) || hxPushURLRefusal(value) != nil
    self.init(
      value: isRefused ? "about:invalid" : value,
      origin: hasOrigin ? URLOrigin(site: nil, refused: isRefused ? value : nil) : nil)
  }

  @_disfavoredOverload
  public init(stringLiteral value: String) {
    self.init(value)
  }

  /// Decision 50.
  @available(*, deprecated, message: "a URLValue made at run time is URLValue(text)")
  public init(stringLiteral text: some StringProtocol) {
    self.init(String(text))
  }

  /// Whether a browser reads nothing of it: every byte is 0x20 or below, and url.html's basic URL parser takes each C0
  /// control and space off both ends, so `""` and `" "` are the same link, to the page itself. For a kit that shows
  /// something else where an address is missing (decision 39); `A` takes a blank one, as such a link is legal.
  /// - Complexity: O(n) in the bytes before the first that is above 0x20, all of them where it is blank.
  public var isBlank: Bool { isBlankURL(value) }

  var isRefused: Bool { origin?.refused != nil }

  /// For a `Base`, whose `about:invalid` each relative address of its page would be resolved against (decision 67).
  var unlessRefused: URLValue? { isRefused ? nil : self }

  /// The text it was made from: two refused texts are two URLs still.
  private var given: ByteText {
    ByteText(origin?.refused ?? value)
  }

  public static func == (left: URLValue, right: URLValue) -> Bool {
    left.given == right.given
  }

  public func hash(into hasher: inout Hasher) {
    hasher.combine(given)
  }

  /// Decision 48: this value, refused where an element takes it under `name` (a kit's part and parameter, as
  /// "GlobalNav skipLabel") at `fileID` and `line` (the site's, which the part passes on).
  public func named(_ name: String, fileID: StaticString = #fileID, line: UInt = #line) -> URLValue
  {
    URLValue(
      value: value,
      origin: URLOrigin(
        site: CallSite(fileID: fileID, line: line, naming: name), refused: origin?.refused))
  }

  func check(into found: inout InitRefusals) {
    if let refusal = origin?.refused.flatMap(urlRefusal) {
      found.refuse(refusal, of: origin)
    }
  }

  /// Whether an `HxPushURL` writes it.
  var isPushed: Bool { !isRefused && hxPushURLRefusal(value) == nil }

  /// Of an `HxPushURL`.
  func checkPushed(into found: inout InitRefusals) {
    check(into: &found)
    if let refusal = hxPushURLRefusal(value) { found.refuse(refusal, of: origin) }
  }

  /// Of an attribute whose value HTML says is a "Valid non-empty URL potentially surrounded by spaces" (indices.html). The
  /// fix ends with what to leave out, the attribute's parameter or the element (`part`), and what that means.
  func checkFilled(
    _ element: StaticString, _ attribute: StaticString, orLeaveOut part: StaticString,
    meaning: StaticString = "", into found: inout InitRefusals
  ) {
    check(into: &found)
    found.require(
      !isBlank, "\(element) \(attribute)", .escaped(value),
      ": it is blank, where HTML takes no blank URL: give its address, or leave \(part) out\(meaning)",
      of: origin)
  }
}

private func isBlankURL(_ url: String) -> Bool {
  url.utf8.allSatisfy { $0 <= 0x20 }
}

public enum Alt: Hashable, Sendable {
  case text(Words)
  case decorative

  var value: String {
    switch self {
    case .text(let words): words.text
    case .decorative: ""
    }
  }

  /// Decision 48: this value, refused where an element takes it under `name` (a kit's part and parameter, as
  /// "GlobalNav skipLabel") at `fileID` and `line` (the site's, which the part passes on).
  public func named(_ name: String, fileID: StaticString = #fileID, line: UInt = #line) -> Alt {
    switch self {
    case .text(let words): .text(words.named(name, fileID: fileID, line: line))
    case .decorative: .decorative
    }
  }

  func check(into found: inout InitRefusals) {
    if case .text(let words) = self {
      words.check(into: &found)
    }
  }
}

/// Decision 68: the one of `keywords` that `text` names, by its bytes. `init?(rawValue:)` of each generated enum of
/// keywords is this, as a page may make one from its data.
func keyword<Keyword: RawRepresentable<String>>(
  _ text: String, among keywords: [Keyword]
) -> Keyword? {
  keywords.first { $0.rawValue.hasBytes(of: text) }
}
