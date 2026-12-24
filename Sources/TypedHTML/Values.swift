internal import AttributeRules

/// Checked where an element, `ARIA` or `Hx` takes it, not here: a literal's init cannot take its caller's line
/// (decision 32).
public struct ID: Hashable, Sendable, ExpressibleByStringInterpolation {
  let value: String
  /// Decision 53: equality and hashing read `value` alone.
  let origin: Origin?

  init(value: String, origin: Origin?) {
    self.value = value
    self.origin = origin
  }

  public static func == (left: ID, right: ID) -> Bool {
    ByteText(left.value) == ByteText(right.value)
  }

  public func hash(into hasher: inout Hasher) {
    hasher.combine(ByteText(value))
  }

  @_disfavoredOverload
  public init(stringLiteral value: String) {
    self.value = value
    origin = nil
  }

  /// Decision 50.
  @available(
    *, unavailable,
    message: "an ID is a literal: write \"\\(text)\" for a String known to be one token"
  )
  public init(_ text: String) {
    value = text
    origin = nil
  }

  /// Decision 50.
  @available(
    *, deprecated,
    message: "an ID is a literal: write \"\\(text)\" for a String known to be one token"
  )
  public init(stringLiteral text: some StringProtocol) {
    value = String(text)
    origin = nil
  }

  /// Decision 39. Both parts are checked: an empty page id would make the suffix alone an id.
  public func extended(by suffix: ID, fileID: StaticString = #fileID, line: UInt = #line) -> ID {
    var found = InitRefusals(CallSite(fileID: fileID, line: line))
    check(into: &found)
    suffix.check(into: &found)
    return ID(value: value + suffix.value, origin: Origin(site: nil, refused: found.list))
  }

  /// Decision 48: this value, refused where an element takes it under `name` (a kit's part and parameter, as
  /// "GlobalNav skipLabel") at `fileID` and `line` (the site's, which the part passes on).
  public func named(_ name: String, fileID: StaticString = #fileID, line: UInt = #line) -> ID {
    ID(
      value: value,
      origin: Origin(
        site: CallSite(fileID: fileID, line: line, naming: name), refused: origin?.refused ?? []))
  }

  /// An ID extended from a refused part is refused as that part was, and again only under a name given to the whole:
  /// its own line is the kit's, not the site's.
  func check(into found: inout InitRefusals) {
    let refusedParts = origin?.refused ?? []
    found.add(refusedParts)
    guard refusedParts.isEmpty || origin?.site != nil else { return }
    if let refusal = idRefusal(value) {
      found.refuse(refusal, at: origin?.site)
    }
  }

  public init(stringInterpolation: DefaultStringInterpolation) {
    value = String(stringInterpolation: stringInterpolation)
    origin = nil
  }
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

  public static func == (left: Class, right: Class) -> Bool {
    ByteText(left.name) == ByteText(right.name)
  }

  public func hash(into hasher: inout Hasher) {
    hasher.combine(ByteText(name))
  }

  @_disfavoredOverload
  public init(stringLiteral name: String) {
    self.name = name
    origin = nil
  }

  /// Decision 50.
  @available(
    *, unavailable,
    message:
      "a Class is a literal, as \"card\": a class chosen at run time is a switch over literals"
  )
  public init(_ text: String) {
    name = text
    origin = nil
  }

  /// Decision 50.
  @available(
    *, deprecated,
    message:
      "a Class is a literal, as \"card\": a class chosen at run time is a switch over literals"
  )
  public init(stringLiteral text: some StringProtocol) {
    name = String(text)
    origin = nil
  }

  /// Decision 48: this value, refused where an element takes it under `name` (a kit's part and parameter, as
  /// "GlobalNav skipLabel") at `fileID` and `line` (the site's, which the part passes on).
  public func named(_ name: String, fileID: StaticString = #fileID, line: UInt = #line) -> Class {
    Class(
      name: self.name,
      origin: Origin(site: CallSite(fileID: fileID, line: line, naming: name), refused: []))
  }

  func check(into found: inout InitRefusals) {
    if let refusal = classRefusal(name) {
      found.refuse(refusal, at: origin?.site)
    }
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

  public static func == (left: LanguageTag, right: LanguageTag) -> Bool {
    ByteText(left.value) == ByteText(right.value)
  }

  public func hash(into hasher: inout Hasher) {
    hasher.combine(ByteText(value))
  }

  @_disfavoredOverload
  public init(stringLiteral value: String) {
    self.value = value
    origin = nil
  }

  /// Decision 50.
  @available(
    *, unavailable,
    message:
      "a LanguageTag is a literal: write \"\\(text)\" for a String known to be a language tag"
  )
  public init(_ text: String) {
    value = text
    origin = nil
  }

  /// Decision 50.
  @available(
    *, deprecated,
    message:
      "a LanguageTag is a literal: write \"\\(text)\" for a String known to be a language tag"
  )
  public init(stringLiteral text: some StringProtocol) {
    value = String(text)
    origin = nil
  }

  public init(stringInterpolation: DefaultStringInterpolation) {
    value = String(stringInterpolation: stringInterpolation)
    origin = nil
  }

  /// Decision 48: this value, refused where an element takes it under `name` (a kit's part and parameter, as
  /// "GlobalNav skipLabel") at `fileID` and `line` (the site's, which the part passes on).
  public func named(_ name: String, fileID: StaticString = #fileID, line: UInt = #line)
    -> LanguageTag
  {
    LanguageTag(
      value: value,
      origin: Origin(site: CallSite(fileID: fileID, line: line, naming: name), refused: []))
  }

  func check(into found: inout InitRefusals) {
    if let refusal = languageTagRefusal(value) {
      found.refuse(refusal, at: origin?.site)
    }
  }
}

/// Text a name requires (decision 42).
public struct Words: Phrasing, Hashable, ExpressibleByStringInterpolation {
  let text: String
  let holdsBlankWords: Bool
  /// Decision 53: equality and hashing read `text` and `holdsBlankWords` alone.
  let origin: Origin?

  init(text: String, holdsBlankWords: Bool, origin: Origin?) {
    self.text = text
    self.holdsBlankWords = holdsBlankWords
    self.origin = origin
  }

  public static func == (left: Words, right: Words) -> Bool {
    ByteText(left.text) == ByteText(right.text) && left.holdsBlankWords == right.holdsBlankWords
  }

  public func hash(into hasher: inout Hasher) {
    hasher.combine(ByteText(text))
    hasher.combine(holdsBlankWords)
  }

  @_disfavoredOverload
  public init(stringLiteral text: String) {
    self.text = text
    holdsBlankWords = false
    origin = nil
  }

  /// Decision 50.
  @available(
    *, deprecated,
    message:
      "Words made at run time are Words(text), nil when it is blank: write Words(text) ?? \"what shows when it is blank\"; where a blank is a fault of the data, guard let words = Words(text) else { throw … } before the page is made, with an error of your own that names the text"
  )
  public init(stringLiteral text: some StringProtocol) {
    self.text = String(text)
    holdsBlankWords = false
    origin = nil
  }

  public init(stringInterpolation: StringInterpolation) {
    text = stringInterpolation.text
    holdsBlankWords = stringInterpolation.holdsBlankWords
    origin = nil
  }

  /// Decision 52: text made at run time, `nil` when it is blank (empty, Unicode whitespace or default-ignorable,
  /// decision 57), so the caller says what stands in for it (`Words(row.name) ?? "Untitled"`).
  public init?(_ text: String) {
    guard !AttributeRules.isBlank(text) else { return nil }
    self.text = text
    holdsBlankWords = false
    origin = nil
  }

  public struct StringInterpolation: StringInterpolationProtocol, Sendable {
    let text: String
    let holdsBlankWords: Bool

    public init(literalCapacity: Int, interpolationCount: Int) {
      text = ""
      holdsBlankWords = false
    }

    private init(text: String, holdsBlankWords: Bool) {
      self.text = text
      self.holdsBlankWords = holdsBlankWords
    }

    public mutating func appendLiteral(_ literal: String) {
      self = StringInterpolation(text: text + literal, holdsBlankWords: holdsBlankWords)
    }

    public mutating func appendInterpolation(_ words: Words) {
      self = StringInterpolation(
        text: text + words.text,
        holdsBlankWords: holdsBlankWords || words.holdsBlankWords || words.isBlank)
    }

    @available(
      *, unavailable, message: "an ID names an element, not words: write the words it stands for"
    )
    public mutating func appendInterpolation(_ id: ID) {}

    @available(*, unavailable, message: "a URLValue is no words: write the words its link shows")
    public mutating func appendInterpolation(_ url: URLValue) {}

    /// Decision 52: a number is never blank.
    public mutating func appendInterpolation(_ number: some BinaryInteger) {
      self = StringInterpolation(text: text + number.description, holdsBlankWords: holdsBlankWords)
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
  public var isBlank: Bool {
    AttributeRules.isBlank(text)
  }

  /// Decision 48: this value, refused where an element takes it under `name` (a kit's part and parameter, as
  /// "GlobalNav skipLabel") at `fileID` and `line` (the site's, which the part passes on).
  public func named(_ name: String, fileID: StaticString = #fileID, line: UInt = #line) -> Words {
    Words(
      text: text, holdsBlankWords: holdsBlankWords,
      origin: Origin(site: CallSite(fileID: fileID, line: line, naming: name), refused: []))
  }

  func check(into found: inout InitRefusals) {
    // Blank as a whole they have that refusal alone, whatever they were joined from.
    if let refusal = wordsRefusal(text) { return found.refuse(refusal, at: origin?.site) }
    found.require(
      !holdsBlankWords,
      "Words", .escaped(text),
      " hold Words that are empty or whitespace: write those words, or leave them out of the interpolation",
      at: origin?.site
    )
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

  public static func == (left: FormName, right: FormName) -> Bool {
    ByteText(left.value) == ByteText(right.value)
  }

  public func hash(into hasher: inout Hasher) {
    hasher.combine(ByteText(value))
  }

  @_disfavoredOverload
  public init(stringLiteral value: String) {
    self.value = value
    origin = nil
  }

  /// Decision 50.
  @available(
    *, deprecated,
    message:
      "a FormName is a literal: write \"\\(text)\", or FormName(id) for the name an ID spells"
  )
  public init(stringLiteral text: some StringProtocol) {
    value = String(text)
    origin = nil
  }

  public init(stringInterpolation: DefaultStringInterpolation) {
    value = String(stringInterpolation: stringInterpolation)
    origin = nil
  }

  public init(_ id: ID) {
    value = id.value
    origin = nil
  }

  @available(
    *, unavailable,
    message:
      "a FormName is a literal: write \"\\(text)\", or FormName(id) for the name an ID spells"
  )
  public init(_ text: String) {
    value = text
    origin = nil
  }

  /// Decision 48: this value, refused where an element takes it under `name` (a kit's part and parameter, as
  /// "GlobalNav skipLabel") at `fileID` and `line` (the site's, which the part passes on).
  public func named(_ name: String, fileID: StaticString = #fileID, line: UInt = #line) -> FormName
  {
    FormName(
      value: value,
      origin: Origin(site: CallSite(fileID: fileID, line: line, naming: name), refused: []))
  }

  func check(into found: inout InitRefusals) {
    if let refusal = formNameRefusal(value) {
      found.refuse(refusal, at: origin?.site)
    }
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

  private final class URLOrigin: Sendable {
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
    self.init(
      value: isRefused ? "about:invalid" : value,
      origin: isRefused ? URLOrigin(site: nil, refused: value) : nil)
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
  public var isBlank: Bool { value.utf8.allSatisfy { $0 <= 0x20 } }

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
      found.refuse(refusal, at: origin?.site)
    }
  }

  /// Whether an `HxPushURL` writes it.
  var isPushed: Bool { !isRefused && hxPushURLRefusal(value) == nil }

  /// Of an `HxPushURL`.
  func checkPushed(into found: inout InitRefusals) {
    check(into: &found)
    if let refusal = hxPushURLRefusal(value) { found.refuse(refusal, at: origin?.site) }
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
      at: origin?.site)
  }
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
