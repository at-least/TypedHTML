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

// Decision 53: a blank name would end the process,
// and every request it holds.
func albumTitle(_ name: String) -> Head {
  Head(title: Words(name)!)
}

// Decision 56: a page handles no pointer.
func byteCount(_ text: StaticString) -> Int {
  text.withUTF8Buffer { unsafe $0.count }
}

// Decision 66: a class the target's stylesheet does not define, one letter from one it does.
func jobs() -> P {
  P(class: ["job-lst"], children: [])
}

// A class the kit's stylesheet alone defines, which passes by the line that names it in the kit's folder.
func kitCard() -> P {
  P(class: ["kit-card"], children: [])
}
