enum FieldWrite: Equatable {
  case content
  case text
  case element(String)
  case around
  case attributesAndContent
  case rawText
  /// An `InlineScript`'s `reason`, which its init checks and does not keep: it is for the code's reader (decision 10).
  case notWritten
}

struct Field: Equatable {
  let label: String
  let type: String
  var write: FieldWrite = .content
}

/// Decision 18.
struct Structure {
  var typeName: String?
  var conformances: [String] = []
  var attributes: [String]?
  var required: Set<String> = []
  var omittedGlobals: [String: String] = [:]
  var fields: [Field]
  var beforeTag: String?
  var firstContent: String?
  var note: String?
  var parents: [String]?
  var spi: String?
}

let structures: [String: [Structure]] = [
  // grouping-content.html: "Zero or more li and script-supporting elements".
  "ul": [Structure(conformances: ["Flow"], fields: [Field(label: "items", type: "[Li]")])],
  "ol": [Structure(conformances: ["Flow"], fields: [Field(label: "items", type: "[Li]")])],
  "menu": [Structure(conformances: ["Flow"], fields: [Field(label: "items", type: "[Li]")])],
  // "Zero or more groups each consisting of one or more dt elements followed by one or more dd elements", or "one
  // or more div elements": either form for the whole list, `DlGroups` (decision 20).
  "dl": [Structure(conformances: ["Flow"], fields: [Field(label: "groups", type: "DlGroups")])],
  // As a dl's child, one group: "one or more dt elements followed by one or more dd elements". One type per parent
  // (decision 20).
  "div": [
    Structure(conformances: ["Flow"], fields: [Field(label: "children", type: "[any Flow]")]),
    Structure(
      typeName: "DlDiv", fields: [Field(label: "group", type: "DlGroup")],
      note: "One group of a `Dl`, wrapped: what `Dl(groups: .divs(…))` takes.", parents: ["dl"]),
  ],
  // "figcaption followed by flow content", "flow content followed by figcaption", or flow content.
  "figure": [
    Structure(
      conformances: ["Flow"],
      fields: [
        Field(label: "caption", type: "FigureCaption?", write: .around),
        Field(label: "children", type: "[any Flow]"),
      ])
  ],
  // interactive-elements.html: "One summary element followed by flow content".
  "details": [
    Structure(
      conformances: ["Flow"],
      fields: [
        Field(label: "summary", type: "Summary"), Field(label: "children", type: "[any Flow]"),
      ])
  ],
  // "Phrasing content, optionally intermixed with heading content".
  "summary": [Structure(fields: [Field(label: "children", type: "[any PhrasingOrHeading]")])],
  // form-elements.html: "Optionally, a legend element, followed by flow content".
  "fieldset": [
    Structure(
      conformances: ["Flow"],
      fields: [
        Field(label: "legend", type: "Legend?"), Field(label: "children", type: "[any Flow]"),
      ])
  ],
  // Outside an optgroup, "Phrasing content, optionally intermixed with heading content"; a legend in an optgroup
  // is not built.
  "legend": [
    Structure(
      fields: [Field(label: "children", type: "[any PhrasingOrHeading]")], parents: ["fieldset"])
  ],
  // The select's option, optgroup and hr children; its button, div and noscript are not built (decision 22).
  "select": [
    Structure(
      conformances: ["Phrasing"], fields: [Field(label: "options", type: "[any SelectOption]")])
  ],
  // "Zero or more option and script-supporting elements"; the phrasing-content form is not built.
  "datalist": [
    Structure(conformances: ["Phrasing"], fields: [Field(label: "options", type: "[Option]")])
  ],
  // "The label attribute must be specified if the optgroup has no child legend element": with no legend built, the
  // label is required.
  "optgroup": [
    Structure(
      conformances: ["SelectOption"], required: ["label"],
      fields: [Field(label: "options", type: "[Option]")])
  ],
  "option": [
    Structure(
      conformances: ["SelectOption"],
      fields: [Field(label: "text", type: "String", write: .text)])
  ],
  // embedded-content.html: "Zero or more source elements, followed by one img element".
  "picture": [
    Structure(
      conformances: ["Phrasing"],
      fields: [Field(label: "sources", type: "[ImageSource]"), Field(label: "img", type: "Img")])
  ],
  // The source element's requirements "depend on whether the parent is a picture element or a media element": one
  // type for each (decision 20), the attributes each takes as the section's "(in picture)" says.
  "source": [
    Structure(
      typeName: "ImageSource", attributes: ["type", "media", "srcset", "sizes", "width", "height"],
      required: ["srcset"], fields: [],
      note:
        "The image source a `Picture` takes: in a picture, \"the srcset attribute must be present\".",
      parents: ["picture"]),
    Structure(
      typeName: "MediaSource", attributes: ["type", "media", "src"], required: ["src"], fields: [],
      note:
        "The media source a `Video` or an `Audio` takes: in a media element, the src attribute \"must be present\".",
      parents: ["video", "audio"]),
  ],
  // media.html: with a src, "zero or more track elements, then transparent"; without, "zero or more source elements,
  // then zero or more track elements, then transparent". Transparent is phrasing (decision 22).
  "video": [mediaStructure],
  "audio": [mediaStructure],
  // text-level-semantics.html: one base and one annotation, the rp form around it (decision 21).
  "ruby": [
    Structure(
      conformances: ["Phrasing"],
      fields: [
        Field(label: "base", type: "[any Phrasing]"),
        Field(label: "parentheses", type: "RubyParentheses?", write: .around),
        Field(label: "annotation", type: "Rt"),
      ])
  ],
  // sections.html: "Zero or more p elements, followed by one h1, h2, h3, h4, h5, or h6 element, followed by zero or
  // more p elements".
  "hgroup": [
    Structure(
      conformances: ["Flow", "PhrasingOrHeading"],
      fields: [
        Field(label: "before", type: "[P]"), Field(label: "heading", type: "any Heading"),
        Field(label: "after", type: "[P]"),
      ])
  ],
  // tables.html: caption?, colgroup*, thead?, (tbody* | tr+), tfoot?.
  "table": [
    Structure(
      conformances: ["Flow"],
      fields: [
        Field(label: "caption", type: "Caption?"), Field(label: "colgroups", type: "[Colgroup]"),
        Field(label: "head", type: "Thead?"), Field(label: "rows", type: "TableRows"),
        Field(label: "foot", type: "Tfoot?"),
      ])
  ],
  "colgroup": [Structure(fields: [Field(label: "cols", type: "[Col]")])],
  "thead": [Structure(fields: [Field(label: "rows", type: "[Tr]")])],
  "tbody": [Structure(fields: [Field(label: "rows", type: "[Tr]")])],
  "tfoot": [Structure(fields: [Field(label: "rows", type: "[Tr]")])],
  "tr": [Structure(fields: [Field(label: "cells", type: "[any TableCell]")])],
  // semantics.html: "A head element followed by a body element". The title attribute would read as the page's title,
  // so it is not taken (decision 19).
  "html": [
    Structure(
      typeName: "Document", required: ["lang"], omittedGlobals: ["title": pageTitleFix],
      fields: [Field(label: "head", type: "Head"), Field(label: "body", type: "Body")],
      beforeTag: "<!DOCTYPE html>")
  ],
  // scripting.html: a script with a src and an inline one require different things (decision 29); a src script's
  // content may only be "script documentation", which is not taken.
  "script": [
    Structure(
      typeName: "Script", conformances: ["Metadata", "Phrasing"],
      attributes: [
        "src", "type", "nomodule", "async", "defer", "crossorigin", "integrity", "referrerpolicy",
        "blocking", "fetchpriority",
      ],
      required: ["src"], fields: []),
    Structure(
      typeName: "InlineScript", conformances: ["Metadata", "Phrasing"], attributes: ["type"],
      fields: [
        Field(label: "reason", type: "Words", write: .notWritten),
        Field(label: "source", type: "String", write: .rawText),
      ],
      note:
        "Runs code, so it is behind the Raw SPI with a reason, as `Raw` is (decision 29).",
      spi: "Raw"),
  ],
  // "text that gives a conformant style sheet": raw text, which must not hold "</style" or "</noscript" (decision 29).
  "style": [
    Structure(
      conformances: ["Metadata", "Flow"],
      fields: [Field(label: "source", type: "String", write: .rawText)])
  ],
  // "the template contents": a document fragment, of any node (decision 29).
  "template": [
    Structure(
      conformances: ["Metadata", "Phrasing"],
      fields: [Field(label: "children", type: "[any Node]")])
  ],
  // In the body, "transparent, but there must be no noscript element descendants": taken as flow, the place a page
  // gives its fallback; noscript in head is not built (decision 29).
  "noscript": [
    Structure(conformances: ["Flow"], fields: [Field(label: "children", type: "[any Flow]")])
  ],
  // "exactly one is a title element"; the title attribute would read as that title, so it is not taken (decision 19).
  "head": [
    Structure(
      omittedGlobals: ["title": pageTitleFix],
      fields: [
        Field(label: "title", type: "Words", write: .element("title")),
        Field(label: "children", type: "[any Metadata]"),
      ],
      firstContent: "<meta charset=\"utf-8\">")
  ],
]

private let mediaStructure = Structure(
  conformances: ["Phrasing"],
  fields: [
    Field(label: "resource", type: "MediaResource", write: .attributesAndContent),
    Field(label: "tracks", type: "[Track]"),
    Field(label: "fallback", type: "[any Phrasing]"),
  ])

let extraConformances: [String: [String]] = [
  "th": ["TableCell"], "td": ["TableCell"], "hr": ["SelectOption"],
  "h1": ["Heading"], "h2": ["Heading"], "h3": ["Heading"], "h4": ["Heading"], "h5": ["Heading"],
  "h6": ["Heading"],
]

let omittedAttributes: [(element: String, attribute: String, reason: String, fix: String)] = [
  (
    "meta", "charset", "Head writes <meta charset=\"utf-8\"> first (decision 19)",
    "Head writes <meta charset=\"utf-8\"> first: leave it out"
  ),
  ("video", "src", "MediaResource writes it (decision 20)", "pass it as resource: .src(…)"),
  ("audio", "src", "MediaResource writes it (decision 20)", "pass it as resource: .src(…)"),
  (
    "option", "label", "the option's text is its label, the one way to give it (decision 21)",
    "the option's text is its label: give it as text:"
  ),
  (
    "colgroup", "span", "a second way to write a <col span> inside it (decision 21)",
    "give each column as a Col in cols:"
  ),
]

/// The title attribute would read as the page's title (decision 19).
let pageTitleFix = "it would read as the page's title: give that as Head(title:)"
