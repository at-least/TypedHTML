import TypedHTML

// A node of the site's own, and a class literal check() would refuse: both refused by the build.
struct Badge: Phrasing {
  func render(into writer: inout HTMLWriter) {}
}

func badges() -> P {
  P(class: ["badge wide"], children: [Badge()])
}

// An id, a data attribute's name and an attribute's name check() would refuse.
func tags() -> Div {
  Div(
    id: "two words",
    dataset: [DataAttribute(name: "Wide", value: "x")],
    attributes: [Attribute(name: "title", value: "x")],
    children: [])
}

// Decision 53: a blank name would end the process.
func albumTitle(_ name: String) -> Head {
  // swift-format-ignore: NeverForceUnwrap
  Head(title: Words(name)!)
}

// Decision 56: a page handles no pointer.
func byteCount(_ text: StaticString) -> Int {
  text.withUTF8Buffer { unsafe $0.count }
}
