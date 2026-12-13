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
    left.value == right.value
  }

  public func hash(into hasher: inout Hasher) {
    hasher.combine(value)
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
    var found = Refusals(CallSite(fileID: fileID, line: line))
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

  func check(into found: inout Refusals) {
    found.add(origin?.refused ?? [])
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
    left.name == right.name
  }

  public func hash(into hasher: inout Hasher) {
    hasher.combine(name)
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

  func check(into found: inout Refusals) {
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
    left.value == right.value
  }

  public func hash(into hasher: inout Hasher) {
    hasher.combine(value)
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

  /// RFC 5646's well-formed syntax, not its registry; `x` and `i` begin a private-use or grandfathered tag.
  /// Decision 48: this value, refused where an element takes it under `name` (a kit's part and parameter, as
  /// "GlobalNav skipLabel") at `fileID` and `line` (the site's, which the part passes on).
  public func named(_ name: String, fileID: StaticString = #fileID, line: UInt = #line)
    -> LanguageTag
  {
    LanguageTag(
      value: value,
      origin: Origin(site: CallSite(fileID: fileID, line: line, naming: name), refused: []))
  }

  func check(into found: inout Refusals) {
    let subtags = value.utf8.split(separator: 0x2D, omittingEmptySubsequences: false)
    let first = subtags[0]
    found.require(
      subtags.allSatisfy { (1...8).contains($0.count) && $0.allSatisfy(isASCIIAlphanumeric) }
        && first.allSatisfy(isASCIILetter)
        && (first.count >= 2
          || ["x", "i", "X", "I"].contains(String(decoding: first, as: UTF8.self))),
      #"LanguageTag "\#(value)": a language tag is BCP 47's: subtags of 1 to 8 ASCII letters or digits joined by "-", the first of letters, such as "en" or "zh-Hant-TW""#,
      at: origin?.site
    )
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
    left.text == right.text && left.holdsBlankWords == right.holdsBlankWords
  }

  public func hash(into hasher: inout Hasher) {
    hasher.combine(text)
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
      "Words made at run time are Words(text), nil when it is blank: write Words(text) ?? \"what shows when it is blank\""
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

  /// Decision 52: text made at run time, `nil` when it is empty or ASCII whitespace, so the caller says what stands
  /// in for it (`Words(row.name) ?? "Untitled"`).
  public init?(_ text: String) {
    guard !text.utf8.allSatisfy(isASCIIWhitespace) else { return nil }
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
      message: "a String may be blank: interpolate Words(text) ?? \"what shows when it is blank\""
    )
    public mutating func appendInterpolation(_ text: some StringProtocol) {}

    /// Decision 52.
    @available(
      *, unavailable,
      message:
        "a value's description may be blank: interpolate Words(String(describing: value)) ?? \"what shows when it is blank\""
    )
    public mutating func appendInterpolation(_ value: some CustomStringConvertible) {}
  }

  public func render(into writer: inout HTMLWriter) {
    writer.text(text)
  }

  var isBlank: Bool {
    text.utf8.allSatisfy(isASCIIWhitespace)
  }

  /// Decision 48: this value, refused where an element takes it under `name` (a kit's part and parameter, as
  /// "GlobalNav skipLabel") at `fileID` and `line` (the site's, which the part passes on).
  public func named(_ name: String, fileID: StaticString = #fileID, line: UInt = #line) -> Words {
    Words(
      text: text, holdsBlankWords: holdsBlankWords,
      origin: Origin(site: CallSite(fileID: fileID, line: line, naming: name), refused: []))
  }

  func check(into found: inout Refusals) {
    found.require(
      !isBlank,
      "Words \(text.debugDescription) are empty or whitespace: words name something, so write them, or leave out the parameter or child they stand in",
      at: origin?.site
    )
    found.require(
      !holdsBlankWords,
      "Words \(text.debugDescription) hold Words that are empty or whitespace: write those words, or leave them out of the interpolation",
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
    left.value == right.value
  }

  public func hash(into hasher: inout Hasher) {
    hasher.combine(value)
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

  func check(into found: inout Refusals) {
    found.require(
      !value.isEmpty && value != "isindex",
      "FormName \(value.debugDescription): a form control's name is not empty and not isindex; write the name its form submits, such as \"email\"",
      at: origin?.site
    )
  }
}

public struct URLValue: Hashable, Sendable, ExpressibleByStringLiteral {
  let value: String

  public init(_ value: String) {
    self.value = value
  }

  @_disfavoredOverload
  public init(stringLiteral value: String) {
    self.value = value
  }

  /// Decision 50.
  @available(*, deprecated, message: "a URLValue made at run time is URLValue(text)")
  public init(stringLiteral text: some StringProtocol) {
    value = String(text)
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

  func check(into found: inout Refusals) {
    if case .text(let words) = self {
      words.check(into: &found)
    }
  }
}
