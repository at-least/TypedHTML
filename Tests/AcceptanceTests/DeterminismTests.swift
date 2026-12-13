import Testing
@_spi(Raw) import TypedHTML

// Decision 35, in one process. Across processes Swift seeds Set and Dictionary hashing differently: the README test's
// and the rendering tests' exact outputs hold that.

/// A page breaking several rules, so its refusals are compared, not two empty lists.
private func refusedPage() -> Document {
  let missing: ID = "missing"
  return Document(
    lang: "en", head: Head(title: "Refused"),
    body: Body(children: [
      Main(children: [
        P(id: "twice", children: ["One"]),
        P(id: "twice", children: ["Two"]),
        Label(for: missing, children: ["Name"]),
        A(href: "/x", children: [Button(type: .button, children: ["Go"])]),
        Raw(reason: "a vendor's widget", html: "<div class=\"widget\"></div>"),
      ])
    ]))
}

@Test func everyPageRendersTheSameBytesTwice() {
  let pages: [any Node] = [
    largePage(), structuredPage(), interactivePage(), page, jobsPage(), refusedPage(),
  ]
  for node in pages {
    #expect(node.render().html == node.render().html)
  }
}

@Test func everyPageIsCheckedTheSameTwice() {
  let pages: [any Node] = [
    largePage(), structuredPage(), interactivePage(), page, jobsPage(), refusedPage(),
  ]
  for node in pages {
    #expect(node.check() == node.check())
  }
  #expect(refusedPage().check().count >= 3)
}
