import Foundation
import Testing
import TypedHTML

// Three pages of the largest shape typedhtml-lint lets a site write: each a page function composing parts, each part
// a function of its own mapped over its values, no body over the limit (decisions 31, 37 and 40).

func largePage() -> Main {
  Main(children: (0..<18).map(largePart))
}

private func largePart(_ index: Int) -> Section {
  Section(
    id: "s\(index)", class: ["part"],
    children: [
      H2(children: ["Part \(index)"]),
      P(children: [
        "Read ", A(href: URLValue("/p/\(index)"), children: ["the part"]), " and ",
        Strong(children: ["its note"]), ".",
      ]),
      P(children: [
        Em(children: ["Short"]), " text ", Code(children: ["x < \(index)"]),
      ]),
      Div(
        class: ["figure"],
        children: [
          Img(
            alt: .text("Figure \(index)"), src: URLValue("/f/\(index).png"), width: 640, height: 480
          ),
          P(children: [Span(class: ["caption"], children: ["Caption \(index)"])]),
        ]),
      ABlock(
        href: URLValue("/more/\(index)"),
        children: [
          H3(children: ["More"]),
          P(children: ["Continue", Br(), Small(children: ["2 min"])]),
        ]),
      Footer(children: [P(children: [Time(datetime: "2026-12-10", children: ["10 Dec"])])]),
    ])
}

@Test func aLargePageWritesEveryElement() {
  let html = largePage().render().html
  #expect(html.components(separatedBy: "<section").count - 1 == 18)
  #expect(html.components(separatedBy: "<img").count - 1 == 18)
  #expect(html.hasSuffix("</footer></section></main>"))
}

func structuredPage() -> Main {
  Main(children: [
    totalsTable(), Ul(items: (0..<30).map(itemLink)), Dl(groups: .bare((0..<20).map(termGroup))),
    choiceDetails(),
    Figure(
      caption: .last(Figcaption(children: ["A chart"])),
      children: [
        Picture(
          sources: [ImageSource(type: "image/avif", srcset: "/c.avif")],
          img: Img(alt: .text("Chart"), src: "/c.png"))
      ]),
  ])
}

private func totalsTable() -> Table {
  Table(
    caption: Caption(children: ["Totals"]),
    head: Thead(rows: [
      Tr(cells: [
        Th(scope: .col, children: ["Name"]), Th(scope: .col, children: ["Count"]),
        Th(scope: .col, children: ["Double"]),
      ])
    ]),
    rows: .bodies([Tbody(rows: (0..<30).map(totalsRow))]),
    foot: Tfoot(rows: [Tr(cells: [Td(colspan: 3, children: ["End"])])]))
}

private func totalsRow(_ index: Int) -> Tr {
  Tr(cells: [
    Th(scope: .row, children: ["Row \(index)"]), Td(children: ["\(index)"]),
    Td(children: [Strong(children: ["\(index * 2)"])]),
  ])
}

private func itemLink(_ index: Int) -> Li {
  Li(children: [A(href: URLValue("/i/\(index)"), children: ["Item \(index)"])])
}

private func termGroup(_ index: Int) -> DlGroup {
  DlGroup(
    term: Dt(children: ["Term \(index)"]),
    detail: Dd(children: [P(children: ["Detail \(index)"])]))
}

private func choiceDetails() -> Details {
  Details(
    summary: Summary(children: ["Pick"]),
    children: [
      Fieldset(
        legend: Legend(children: ["Choice"]),
        children: [Select(name: "choice", options: (0..<4).map(choiceGroup))])
    ])
}

private func choiceGroup(_ group: Int) -> Optgroup {
  Optgroup(
    label: "Group \(group)",
    options: (0..<6).map { Option(value: "\(group)-\($0)", text: "Choice \(group)-\($0)") })
}

@Test func aStructuredPageWritesEveryRowItemGroupAndOption() {
  let html = structuredPage().render().html
  #expect(html.components(separatedBy: "<tr>").count - 1 == 32)
  #expect(html.components(separatedBy: "<li>").count - 1 == 30)
  #expect(html.components(separatedBy: "<dt>").count - 1 == 20)
  #expect(html.components(separatedBy: "<option ").count - 1 == 24)
}

func interactivePage() -> Main {
  Main(
    hx: Hx(boost: true),
    children: [
      Nav(
        aria: ARIA(label: "Sections"),
        children: [
          Ul(
            role: .tablist,
            items: [
              Li(children: [
                A(href: "/", aria: ARIA(current: .page), children: ["All"])
              ]),
              Li(children: [A(href: "/new", children: ["New"])]),
            ]),
          Div(id: "cart", aria: ARIA(atomic: true, live: .polite), children: ["Cart empty"]),
        ]),
      Section(
        class: ["grid"], aria: ARIA(busy: false, label: "Products"),
        children: (0..<24).map(productCard)),
    ])
}

private func productCard(_ index: Int) -> Article {
  Article(
    class: ["card"], aria: ARIA(labelledby: ["card-\(index)-title"]),
    children: [
      H3(id: "card-\(index)-title", children: ["Product \(index)"]),
      P(children: ["A short line about product \(index)."]),
      Button(
        type: .button,
        aria: ARIA(controls: ["card-\(index)-more"], expanded: false),
        hx: Hx(
          request: .get(URLValue("/cards/\(index)/more")), target: .id("card-\(index)-more"),
          swap: HxSwap(.innerHTML, settleDelay: .milliseconds(200)),
          indicator: [.closest("article")]),
        children: [
          SVG(
            viewBox: ViewBox(minX: 0, minY: 0, width: 24, height: 24), width: .number(16),
            height: .number(16),
            fill: .noPaint, stroke: .currentColor, strokeWidth: 2, strokeLinecap: .round,
            strokeLinejoin: .round, aria: ARIA(hidden: true),
            children: [Path(d: "m6 9 6 6 6-6")]),
          "More",
        ]),
      Div(id: "card-\(index)-more", role: .region, aria: ARIA(live: .polite), children: []),
      Form(
        hx: Hx(
          request: .post("/cart"), target: .id("cart"), swap: HxSwap(.outerHTML),
          vals: ["product": "\(index)"], disabledElt: [.find("button")]),
        children: [
          Label(for: "qty-\(index)", children: ["Quantity"]),
          Input(
            name: "qty", type: .number, id: "qty-\(index)",
            aria: ARIA(describedby: ["qty-\(index)-help"])),
          Small(id: "qty-\(index)-help", children: ["Up to 9"]),
          Button(
            type: .submit,
            children: [
              SVG(
                viewBox: ViewBox(minX: 0, minY: 0, width: 24, height: 24),
                width: .number(16),
                height: .number(16),
                fill: .noPaint, stroke: .currentColor, strokeWidth: 2,
                aria: ARIA(hidden: true),
                children: [
                  Circle(cx: 8, cy: 21, r: 1), Circle(cx: 19, cy: 21, r: 1),
                  Path(
                    d:
                      "M2.05 2.05h2l2.66 12.42a2 2 0 0 0 2 1.58h9.78a2 2 0 0 0 1.95-1.57l1.65-7.43H5.12"
                  ),
                ]),
              "Add",
            ]),
        ]),
    ])
}

@Test func anInteractivePageWritesEveryCard() {
  let html = interactivePage().render().html
  #expect(html.components(separatedBy: "<article").count - 1 == 24)
  #expect(html.components(separatedBy: "<svg").count - 1 == 48)
  #expect(html.components(separatedBy: "hx-target=\"#cart\"").count - 1 == 24)
  #expect(html.hasSuffix("</form></article></section></main>"))
}
