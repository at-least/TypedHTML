// Decision 45: what an agent writes from habit or from another library, refused with its fix. The generated
// elements' and keyword enums' refusals are Sources/generate/Refusals.swift's.

// The compiler reports an unavailable type only once its call typechecks, so each takes the calls a habit writes.

@available(
  *, unavailable, message: "the html element is Document(lang:head:body:), which writes it"
)
public struct Html: Node {
  public init(lang: LanguageTag, head: Head, body: Body) {}
  public init(lang: LanguageTag? = nil, children: [any Node]) {}

  public func render(into writer: inout HTMLWriter) {}
}

@available(*, unavailable, message: "Head writes the page's title: give it as Head(title: \"…\")")
public struct Title: Metadata {
  public init(_ text: String) {}
  public init(text: String) {}
  public init(children: [any Phrasing]) {}

  public func render(into writer: inout HTMLWriter) {}
}

@available(
  *, unavailable,
  message: "an Alt is .text(\"what it shows\"), or .decorative for an image that adds nothing"
)
extension Alt: ExpressibleByStringLiteral {
  public init(stringLiteral value: String) {
    fatalError("unavailable")
  }
}

extension Alt {
  @available(
    *, unavailable,
    message:
      "Alt.text takes Words, not a String: write .text(Words(text) ?? \"what it shows\"); where a blank is a fault of the data, guard let words = Words(text) else { throw … } before the page is made, with an error of your own that names the text"
  )
  public static func text(_ text: String) -> Alt {
    fatalError("unavailable")
  }
}

/// Decision 50: with it a site's own extension of `Class` by this protocol does not build either.
@available(
  *, unavailable,
  message:
    "a Class is a whole literal, as \"card\", with nothing interpolated: a class chosen at run time is a switch over whole literals, as [wide ? \"card-wide\" : \"card\"]"
)
extension Class: ExpressibleByStringInterpolation {
  public init(stringInterpolation: DefaultStringInterpolation) {
    fatalError("unavailable")
  }
}

extension HxSelector {
  @available(
    *, unavailable,
    message:
      "HxSelector.id takes an ID, not a String: pass along the ID the value was made as, or write .id(\"\\(text)\") for a String known to be one token"
  )
  public static func id(_ text: String) -> HxSelector {
    fatalError("unavailable")
  }
}

extension Paint {
  @available(
    *, unavailable,
    message:
      "Paint.url takes an ID, not a String: pass along the ID the value was made as, or write .url(\"\\(text)\") for a String known to be one token"
  )
  public static func url(_ text: String) -> Paint {
    fatalError("unavailable")
  }
}

@available(
  *, unavailable, message: "an SVGLength says its unit: .number(16), .em(1) or .percent(100)"
)
extension SVGLength: ExpressibleByIntegerLiteral, ExpressibleByFloatLiteral {
  public init(integerLiteral value: Int) {
    fatalError("unavailable")
  }

  public init(floatLiteral value: Double) {
    fatalError("unavailable")
  }
}

@available(
  *, unavailable,
  message: "a Paint is .noPaint for \"none\", .currentColor, .color(\"…\") or .url(id)"
)
extension Paint: ExpressibleByStringLiteral {
  public init(stringLiteral value: String) {
    fatalError("unavailable")
  }
}

@available(
  *, unavailable,
  message: "a PreserveAspectRatio is .noAlignment for \"none\", or .align(.xMidYMid, .meet)"
)
extension PreserveAspectRatio: ExpressibleByStringLiteral {
  public init(stringLiteral value: String) {
    fatalError("unavailable")
  }
}

@available(
  *, unavailable,
  message:
    "a DlGroups is .bare([DlGroup(term:detail:)]), or .divs([DlDiv(group:)]) for groups each in a div"
)
extension DlGroups: ExpressibleByArrayLiteral {
  public init(arrayLiteral elements: DlGroup...) {
    fatalError("unavailable")
  }
}

extension DlGroups {
  @available(
    *, unavailable,
    message:
      "a Dl's group is DlGroup(term: Dt(…), detail: Dd(…)): put each term and its details in one"
  )
  public static func bare(_ nodes: [any Node]) -> DlGroups {
    fatalError("unavailable")
  }
}

@available(
  *, unavailable,
  message:
    "a TableRows is .rows([Tr(cells: [...])]), or .bodies([Tbody(rows: [...])]) for row groups"
)
extension TableRows: ExpressibleByArrayLiteral {
  public init(arrayLiteral elements: any Node...) {
    fatalError("unavailable")
  }
}

extension TableRows {
  @available(
    *, unavailable, message: "TableRows.rows takes [Tr]: put the cells in Tr(cells: [...])"
  )
  public static func rows(_ nodes: [any Node]) -> TableRows {
    fatalError("unavailable")
  }

  @available(
    *, unavailable,
    message:
      "TableRows.bodies takes [Tbody]: put the rows in Tbody(rows: [...]), or write .rows([...])"
  )
  public static func bodies(_ nodes: [any Node]) -> TableRows {
    fatalError("unavailable")
  }
}

@available(
  *, unavailable,
  message:
    "a MediaResource is .src(\"…\"), or .sources([MediaSource(src: \"…\")]) for several formats"
)
extension MediaResource: ExpressibleByStringLiteral, ExpressibleByArrayLiteral {
  public init(stringLiteral value: String) {
    fatalError("unavailable")
  }

  public init(arrayLiteral elements: any Node...) {
    fatalError("unavailable")
  }
}

@available(
  *, unavailable, message: "a FigureCaption is .first(Figcaption(…)) or .last(Figcaption(…))"
)
extension FigureCaption: ExpressibleByStringLiteral {
  public init(stringLiteral value: String) {
    fatalError("unavailable")
  }
}

@available(
  *, unavailable, message: "an HxRequest is its verb and URL: .get(\"/x\"), .post(\"/x\"), …"
)
extension HxRequest: ExpressibleByStringLiteral {
  public init(stringLiteral value: String) {
    fatalError("unavailable")
  }
}

@available(
  *, unavailable,
  message:
    "an HxSelector says its kind: .id(\"list\") for \"#list\", .closest(\"…\"), .find(\"…\"), .css(\"…\") or .this"
)
extension HxSelector: ExpressibleByStringLiteral {
  public init(stringLiteral value: String) {
    fatalError("unavailable")
  }
}

@available(
  *, unavailable, message: "an HxScroll is .top, .bottom, .topOf(\"…\") or .bottomOf(\"…\")"
)
extension HxScroll: ExpressibleByStringLiteral {
  public init(stringLiteral value: String) {
    fatalError("unavailable")
  }
}

@available(
  *, unavailable,
  message: "an HxShow is .top, .bottom, .topOf(\"…\"), .bottomOf(\"…\"), .windowTop, …"
)
extension HxShow: ExpressibleByStringLiteral {
  public init(stringLiteral value: String) {
    fatalError("unavailable")
  }
}

@available(
  *, unavailable,
  message: "an HxEvent is a case, as .click, or .custom(\"…\") for an event of a site's own"
)
extension HxEvent: ExpressibleByStringLiteral {
  public init(stringLiteral value: String) {
    fatalError("unavailable")
  }
}

@available(
  *, unavailable, message: "an HxTriggerSource is .document, .window or .element(selector)"
)
extension HxTriggerSource: ExpressibleByStringLiteral {
  public init(stringLiteral value: String) {
    fatalError("unavailable")
  }
}

@available(*, unavailable, message: "an HxPushURL is .true, .false or .url(\"…\")")
extension HxPushURL: ExpressibleByStringLiteral {
  public init(stringLiteral value: String) {
    fatalError("unavailable")
  }
}

@available(
  *, unavailable, message: "an HxParams is .all for \"*\", .noParams, .only([…]) or .not([…])"
)
extension HxParams: ExpressibleByStringLiteral {
  public init(stringLiteral value: String) {
    fatalError("unavailable")
  }
}

@available(
  *, unavailable,
  message:
    "an HxSwapOOB is .replace for \"true\", .byID(.beforeend) for a style, or .bySelector(.beforeend, \"…\") for a style and a selector"
)
extension HxSwapOOB: ExpressibleByStringLiteral, ExpressibleByBooleanLiteral {
  public init(stringLiteral value: String) {
    fatalError("unavailable")
  }

  public init(booleanLiteral value: Bool) {
    fatalError("unavailable")
  }
}

@available(
  *, unavailable,
  message: "an HxDisinherit is .all for \"*\" or .only([.select, .swap]) for the attributes named"
)
extension HxDisinherit: ExpressibleByStringLiteral, ExpressibleByArrayLiteral {
  public init(stringLiteral value: String) {
    fatalError("unavailable")
  }

  public init(arrayLiteral elements: HxInherited...) {
    fatalError("unavailable")
  }
}

@available(
  *, unavailable,
  message:
    "an HxInherited is a case named as Hx's parameter: .select for \"hx-select\", .swap, .target, …"
)
extension HxInherited: ExpressibleByStringLiteral {
  public init(stringLiteral value: String) {
    fatalError("unavailable")
  }
}

@available(*, unavailable, message: "a StrokeLinecap is a case: .butt, .round or .square")
extension StrokeLinecap: ExpressibleByStringLiteral {
  public init(stringLiteral value: String) {
    fatalError("unavailable")
  }
}

@available(
  *, unavailable, message: "a StrokeLinejoin is a case, as .round or .miterClip for \"miter-clip\""
)
extension StrokeLinejoin: ExpressibleByStringLiteral {
  public init(stringLiteral value: String) {
    fatalError("unavailable")
  }
}

@available(*, unavailable, message: "an SVGAlignment is a case, as .xMidYMid")
extension SVGAlignment: ExpressibleByStringLiteral {
  public init(stringLiteral value: String) {
    fatalError("unavailable")
  }
}

@available(*, unavailable, message: "an SVGMeetOrSlice is .meet or .slice")
extension SVGMeetOrSlice: ExpressibleByStringLiteral {
  public init(stringLiteral value: String) {
    fatalError("unavailable")
  }
}

@available(*, unavailable, message: "an HxSwapStyle is a case, as .innerHTML or .outerHTML")
extension HxSwapStyle: ExpressibleByStringLiteral {
  public init(stringLiteral value: String) {
    fatalError("unavailable")
  }
}

@available(*, unavailable, message: "an HxQueue is .first, .last or .all")
extension HxQueue: ExpressibleByStringLiteral {
  public init(stringLiteral value: String) {
    fatalError("unavailable")
  }
}

@available(
  *, unavailable,
  message:
    "a ButtonCommand is a case, as .showModal or .togglePopover, or .custom(\"--…\") for a custom command"
)
extension ButtonCommand: ExpressibleByStringLiteral {
  public init(stringLiteral value: String) {
    fatalError("unavailable")
  }
}

@available(
  *, unavailable,
  message:
    "an Autocomplete is .on, .off or .field(…): \"current-password\" is .field(.currentPassword), and \"section-blue shipping home tel\" is .field(.tel, section: \"blue\", address: .shipping, contact: .home)"
)
extension Autocomplete: ExpressibleByStringLiteral {
  public init(stringLiteral value: String) {
    fatalError("unavailable")
  }
}

@available(
  *, unavailable,
  message:
    "an Autocomplete is no Bool, as a Form's autocomplete: is: write .off for false, .on for true, or .field(…) for what the browser is to fill in"
)
extension Autocomplete: ExpressibleByBooleanLiteral {
  public init(booleanLiteral value: Bool) {
    fatalError("unavailable")
  }
}

@available(*, unavailable, message: "an HxSyncStrategy is a case, as .drop, .abort or .replace")
extension HxSyncStrategy: ExpressibleByStringLiteral {
  public init(stringLiteral value: String) {
    fatalError("unavailable")
  }
}

extension Hx {
  /// Decision 51.
  @available(
    *, unavailable,
    message:
      "confirm takes Words, not a String: pass along the Words the text was made as, or write Words(text) ?? \"what shows when it is blank\"; where a blank is a fault of the data, guard let words = Words(text) else { throw … } before the page is made, with an error of your own that names the text"
  )
  public init(
    request: HxRequest? = nil,
    target: HxSelector? = nil,
    swap: HxSwap? = nil,
    trigger: [HxTrigger] = [],
    select: CSSSelector? = nil,
    vals: [String: String] = [:],
    confirm: String,
    indicator: [HxSelector] = [],
    pushURL: HxPushURL? = nil,
    boost: Bool? = nil,
    disabledElt: [HxSelector] = [],
    include: [HxSelector] = [],
    params: HxParams? = nil,
    headers: [String: String] = [:],
    sync: HxSync? = nil,
    swapOOB: HxSwapOOB? = nil,
    disinherit: HxDisinherit? = nil,
    preserve: Bool = false,
    fileID: StaticString = #fileID,
    line: UInt = #line
  ) {
    fatalError("unavailable")
  }
}
