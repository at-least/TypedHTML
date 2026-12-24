// Decision 61: a refusal's text in parts, so the value a page's data gave stays out of what a server logs.

/// The words of a refusal, which hold no value from a page's data: a literal, an interpolated `StaticString` or
/// number, other `Wording`, or a `String` from the code itself, marked `code:` (an element's or a type's name, a
/// keyword). A `String` alone does not interpolate, so a value cannot be written into the words by accident.
package struct Wording: Sendable, ExpressibleByStringInterpolation {
  package let text: String

  package init(stringLiteral text: StaticString) {
    self.text = text.description
  }

  package init(stringInterpolation: StringInterpolation) {
    text = stringInterpolation.text
  }

  /// A `String` the code holds, never a page's: a kit's own message or name, a table's fix.
  package init(code text: String) {
    self.text = text
  }

  package struct StringInterpolation: StringInterpolationProtocol, Sendable {
    let text: String

    package init(literalCapacity: Int, interpolationCount: Int) {
      text = ""
    }

    private init(text: String) {
      self.text = text
    }

    package mutating func appendLiteral(_ literal: StaticString) {
      self = StringInterpolation(text: text + literal.description)
    }

    package mutating func appendInterpolation(_ literal: StaticString) {
      self = StringInterpolation(text: text + literal.description)
    }

    package mutating func appendInterpolation(_ wording: Wording) {
      self = StringInterpolation(text: text + wording.text)
    }

    package mutating func appendInterpolation(_ number: some BinaryInteger) {
      self = StringInterpolation(text: text + number.description)
    }

    package mutating func appendInterpolation(code text: String) {
      self = StringInterpolation(text: self.text + text)
    }
  }
}

/// A value a refusal names, as given, and how the full text writes it after the subject.
package struct RefusedValue: Sendable {
  package let value: String
  let written: String

  /// ` "value"`, its characters as they are.
  package static func quoted(_ value: String) -> RefusedValue {
    RefusedValue(value: value, written: " \"\(value)\"")
  }

  /// ` "value"`, a quote, a backslash and a control character escaped as Swift writes them.
  package static func escaped(_ value: String) -> RefusedValue {
    RefusedValue(value: value, written: " " + value.debugDescription)
  }

  /// ` value`, for a number or a duration.
  package static func bare(_ value: String) -> RefusedValue {
    RefusedValue(value: value, written: " " + value)
  }

  /// `("value")`, escaped, the argument of the call the subject names.
  package static func argument(_ value: String) -> RefusedValue {
    RefusedValue(value: value, written: "(" + value.debugDescription + ")")
  }

  /// `(value)`, a number or a duration as the argument of the call the subject names.
  package static func bareArgument(_ value: String) -> RefusedValue {
    RefusedValue(value: value, written: "(" + value + ")")
  }
}

/// A refusal's subject (what was refused: `Words`, `ID`, `Rect height`), the value it names, if any, and the rest of
/// its rule, which follows the value (its fix in it). The text without the value is what a log takes; with it, what a test reads.
package struct RefusalText: Sendable {
  let subject: Wording
  package let value: RefusedValue?
  let rest: Wording

  package init(_ subject: Wording, _ value: RefusedValue, _ rest: Wording) {
    self.subject = subject
    self.value = value
    self.rest = rest
  }

  /// A refusal naming no value: its whole text is the rule.
  package init(_ rule: Wording) {
    subject = ""
    value = nil
    rest = rule
  }

  package var withoutValue: String {
    subject.text + rest.text
  }

  package var withValue: String {
    subject.text + (value?.written ?? "") + rest.text
  }

  /// Decision 48: the name a kit gave the value, written before the subject.
  package func named(_ name: String) -> RefusalText {
    RefusalText(subject: "\(code: name): \(subject)", value: value, rest: rest)
  }

  private init(subject: Wording, value: RefusedValue?, rest: Wording) {
    self.subject = subject
    self.value = value
    self.rest = rest
  }
}

/// Decision 52: what a refusal of a `String` given as `Words`, or of a `Words(text)!`, says to write.
package let wordsOfText =
  #"Words(text) ?? "what shows when it is blank"; "# + blankWordsAreAFault

/// The second way of the two, which each `@available` message of the library writes out, as it takes a literal alone.
package let blankWordsAreAFault =
  "where a blank is a fault of the data, guard let words = Words(text) else { throw … } before the page is made, with an error of your own that names the text"
