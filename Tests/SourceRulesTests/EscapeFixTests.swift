import Foundation
import SourceRules
import Testing
import TypedHTML

// Decision 27: a fix that is CSS's escape is given as Swift source, which here is read as the compiler reads it.

private func refusals(_ hx: Hx) -> [String] {
  Div(hx: hx, children: []).check().map(\.withValue)
}

/// The text of an attribute selector's string in CSS: each "\" and its six hexadecimal digits are one character.
private func title(ofCSS css: String) throws -> String {
  let match = try #require(css.wholeMatch(of: /\[title='(.*)'\]/), "\(css)")
  return try String(match.1).replacing(/\\([0-9a-f]{6})/) { escape in
    let scalar = try #require(UInt32(escape.1, radix: 16).flatMap(Unicode.Scalar.init))
    return String(Character(scalar))
  }
}

/// Each example of each message, taken out of it: its literal holds the CSS of the title that the message names, and
/// htmx reads the selector whole in every place that draws the message.
@Test func eachEscapeThatAMessageGivesIsSwiftSourceOfTheSelectorItNames() throws {
  let source = HxTriggerSource.element(.css("[title='a, b']"))
  let given: [(messages: [String], count: Int)] = [
    (refusals(Hx(include: [.css("[title='a<b']"), .css("p")])), 2),
    (refusals(Hx(include: [.css("[title='a,inherit,b']")])), 1),
    (refusals(Hx(trigger: [HxTrigger(.click, from: source)])), 1),
    (refusals(Hx(trigger: [HxTrigger(.click, from: .element(.closest("a,b")))])), 1),
  ]
  for (messages, count) in given {
    let message = try #require(messages.count == 1 ? messages.first : nil, "\(messages)")
    let examples = message.matches(of: /\.css\((#".*?"#)\) for the title "([^"]*)"/)
    #expect(examples.count == count, "\(message)")
    #expect(
      message.replacing(/\.css\(#".*?"#\)/, with: "").contains("\\0") == false,
      "an escape stands outside the examples: \(message)")
    for example in examples {
      let tokens = lex(String(example.1))
      let css = try #require(tokens.first).literalSegments().map(\.text).joined()
      #expect(tokens.count == 1, "\(message)")
      #expect(css.contains("\\0"), "\(message)")
      #expect(try title(ofCSS: css) == String(example.2), "\(message)")
      let selector = HxSelector.css("\(css)")
      let hx = Hx(
        target: selector, trigger: [HxTrigger(.click, from: .element(selector))],
        include: [selector, .css("p")])
      #expect(refusals(hx) == [], "\(message)")
    }
  }
}

/// Where a place takes a CSSSelector, the examples are its literal alone, and hold no space, as hx-swap is split at one.
@Test(
  arguments: [
    { (css: CSSSelector) in Hx(swap: HxSwap(.innerHTML, scroll: .topOf(css))) },
    { Hx(swap: HxSwap(.innerHTML, show: .bottomOf($0))) },
    { Hx(swapOOB: .bySelector(.innerHTML, $0)) },
  ] as [@Sendable (CSSSelector) -> Hx])
func theEscapesOfASwapsMessageAreItsPlacesOwnSource(hx: @Sendable (CSSSelector) -> Hx) throws {
  let message = try #require(refusals(hx("[title='a/>b,c']")).first)
  let examples = message.matches(of: /as in (#".*?"#) for the title "a<b" and (#".*?"#) for/)
  let example = try #require(examples.first, "\(message)")
  for (source, named) in [(example.1, "a<b"), (example.2, "a/>b")] {
    let css = try #require(lex(String(source)).first).literalSegments().map(\.text).joined()
    #expect(try title(ofCSS: css) == named, "\(message)")
    #expect(refusals(hx("\(css)")) == [], "\(message)")
  }
}

/// The escape in a name: CSS takes the first space after it for its end, and the second is the one between two elements.
@Test func theEscapeOfACommaInANameIsSwiftSourceOfTheSelectorItNames() throws {
  let source = { (css: String) in
    Hx(trigger: [HxTrigger(.click, from: .element(.css("\(css)")))])
  }
  let message = try #require(refusals(source(#".a\, b"#)).first)
  let example = try #require(
    message.firstMatch(
      of:
        /\.css\((#"[^"]*"#)\), with two spaces, for a (\w+) in an element of the class "([^"]*)"/),
    "\(message)")
  let css = try #require(lex(String(example.1)).first).literalSegments().map(\.text).joined()
  #expect(css.replacing("\\00002c ", with: ",") == ".\(example.3) \(example.2)")
  #expect(refusals(source(css)) == [])
}

/// The same of a swap out of band that a page writes in `attributes:`, which `Hx` writes alike.
@Test(arguments: [("true", HxSwapOOB.replace), ("beforeend", .byID(.beforeend))])
func theEscapeOfAnOutOfBandSwapsMessageIsSwiftSourceOfTheIDItNames(
  given: String, swap: HxSwapOOB
) throws {
  let circle = { (value: String) in
    Circle(r: 1, id: "a,b", attributes: [Attribute(name: "hx-swap-oob", value: value)])
  }
  let message = try #require(circle(given).check().map(\.withValue).first)
  let example = try #require(
    message.firstMatch(of: /value: (#".*?"#) for (.*) and the id "([^"]*)"/), "\(message)")
  let value = try #require(lex(String(example.1)).first).literalSegments().map(\.text).joined()
  #expect(example.2 == given)
  #expect(example.3 == "a,b")
  #expect(circle(value).check() == [])
  let hx = Div(id: "a,b", hx: Hx(swapOOB: swap), children: []).render().html
  #expect(hx == "<div id=\"a,b\" hx-swap-oob=\"\(value)\"></div>")
}
