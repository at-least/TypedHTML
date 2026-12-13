import Testing
import TypedHTML

struct Greeting: PhrasingPart {
  let name: String

  var content: [any Phrasing] {
    ["Hello, ", name]
  }
}

@Test func aStringIsTextEscapedWhereItIsWritten() {
  #expect(
    P(children: ["a < b & c > d \"e\""]).render().html == "<p>a &lt; b &amp; c &gt; d \"e\"</p>")
}

@Test func aStringKeepsNonASCIIAsWritten() {
  #expect("café — 日本".render().html == "café — 日本")
}

@Test func anAbsentStringWritesNothing() {
  let detail: String? = nil
  #expect(Span(children: [detail]).render().html == "<span></span>")
}

@Test func aPresentOptionalWritesItsNode() {
  let detail: String? = "x"
  #expect(Span(children: [detail]).render().html == "<span>x</span>")
}

@Test func anArrayWritesItsNodesInOrder() {
  #expect(["a", "b", "c"].render().html == "abc")
}

@Test func aPartWritesItsContentEscaped() {
  #expect(Greeting(name: "<Ann>").render().html == "Hello, &lt;Ann&gt;")
}
