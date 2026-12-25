import AttributeRules
import Foundation

/// Decision 45.
struct RefusedInit {
  let parameters: [String]
  let message: String
}

private func components(of parameter: String) -> (label: String, type: String, required: Bool) {
  let label = parameter.prefix { $0 != ":" }
  let rest = parameter.dropFirst(label.count + 2)
  let type = rest.components(separatedBy: " = ")[0]
  return (String(label), type, !rest.contains(" = "))
}

/// Decisions 6 and 30.
func valueRefusals(_ parameters: [String]) -> [RefusedInit] {
  parameters.enumerated().compactMap { index, parameter in
    let (label, type, _) = components(of: parameter)
    let base = type.hasSuffix("?") ? String(type.dropLast()) : type
    guard
      let (given, message) = valueMessage(
        label: withoutBackticks(label), type: base)
    else { return nil }
    var refused = parameters
    refused[index] = "\(label): \(given)"
    return RefusedInit(parameters: refused, message: message)
  }
}

private func valueMessage(label: String, type: String) -> (given: String, message: String)? {
  switch type {
  case "ID":
    // Decision 50: a row's id is made at `id:`, of its key. Each other label takes the id of an element made elsewhere.
    (
      "String",
      #"\#(label) takes an ID, not a String: pass along the ID the value was made as, or write "\(text)" for a String known to be one token"#
        + (label == "id"
          ? #"; an id made of a row's key is ("row-" as ID).extended(byKey: key)"# : "")
    )
  case "[ID]":
    (
      "[String]",
      #"\#(label) takes [ID], not [String]: pass along the IDs the values were made as, or write "\(text)" for each String known to be one token"#
    )
  case "[Class]":
    (
      "[String]",
      #"\#(label) takes [Class], not [String]: write each class as a literal, as ["card"]; a class chosen at run time is a switch over literals"#
    )
  case "Words":
    (
      "String",
      #"\#(label) takes Words, not a String: pass along the Words the text was made as, or write \#(wordsOfText)"#
    )
  case "LanguageTag":
    (
      "String",
      #"\#(label) takes a LanguageTag, not a String: write it as a literal, as "en", or "\(text)" for a String known to be a language tag"#
    )
  case "URLValue":
    (
      "String",
      #"\#(label) takes a URLValue, not a String: write URLValue(text) for a URL made at run time"#
    )
  case "FormName":
    (
      "String",
      #"\#(label) takes a FormName, not a String: write FormName(id) for the name an ID spells, or "\(text)""#
    )
  case "Autocomplete":
    (
      // A String? too, of which the compiler says alone that it cannot be converted.
      "String?",
      #"\#(label) takes an Autocomplete, not a String: write the field that the text names, as .field(.email), or .off; for a name made at run time, AutofillField(rawValue: text).map { .field($0) }, or, where text is a String?, text.flatMap { AutofillField(rawValue: $0) }.map { .field($0) }: nil where HTML has no such field"#
    )
  case "SVGLength":
    (
      "Double",
      #"\#(label) takes an SVGLength, not a Double: write .number(x), .em(x) or .percent(x)"#
    )
  default: nil
  }
}

/// A required `String` is left to the compiler's "missing argument for parameter", whose fix is plain.
func requiredRefusals(of typeName: String, parameters: [String]) throws -> [RefusedInit] {
  try parameters.enumerated().compactMap { index, parameter in
    let (label, type, required) = components(of: parameter)
    guard required && type != "String" else { return nil }
    var refused = parameters
    refused.remove(at: index)
    return RefusedInit(
      parameters: refused, message: "\(typeName) requires \(label): \(try phrase(type))")
  }
}

func fieldRefusals(
  of typeName: String, parameters: [String], fields: [Field], elementKinds: Set<String>
) throws -> [RefusedInit] {
  try parameters.enumerated().compactMap { index, parameter in
    let (label, type, _) = components(of: parameter)
    guard fields.contains(where: { identifier($0.label) == label }) else { return nil }
    var refused = parameters
    if type == "[any PhrasingOrHeading]" {
      refused[index] = "\(label): [any Flow]"
      return RefusedInit(
        parameters: refused,
        message:
          "\(typeName) takes Phrasing and Heading children: put a Flow element beside the \(typeName), or use Span"
      )
    }
    let optional = type.hasSuffix("?") ? String(type.dropLast()) : type
    let list = optional.hasPrefix("[")
    let element = list ? String(optional.dropFirst().dropLast()) : optional
    guard elementKinds.contains(element) else { return nil }
    refused[index] = "\(label): \(list ? "[any Node]" : "any Node")"
    let message =
      list
      ? "\(typeName) takes \(label): \(optional), each \(try phrase(element))"
      : "\(typeName) takes \(label): \(try phrase(element))"
    return RefusedInit(parameters: refused, message: message)
  }
}

/// Decision 20: HTML writes an `audio`'s and a `video`'s address as `src`, which their `resource:` takes.
func sourceRefusals(of typeName: String, parameters: [String]) -> [RefusedInit] {
  let others = parameters.filter { components(of: $0).type != "MediaResource" }
  guard others.count < parameters.count else { return [] }
  let message =
    #"\#(typeName) takes its source as resource: write \#(typeName)(resource: .src("…"))"#
  return [
    RefusedInit(parameters: ["src: URLValue"] + others, message: message),
    // A literal's too, which the compiler reads as a String here.
    RefusedInit(
      parameters: ["src: String"] + others,
      message: message + ", or .src(URLValue(text)) for a String made at run time"),
  ]
}

/// For `P("Hello")` the compiler names the first defaulted parameter's label (`id:`). One argument at least, so that a
/// call of none still gets the missing parameter's refusal.
func unlabeledRefusal(of typeName: String, content: String?) -> RefusedInit? {
  guard let content else { return nil }
  let (label, type, _) = components(of: content)
  let example =
    type == "String" ? #"\#(label): "…""# : type.hasPrefix("[") ? "\(label): [...]" : "\(label): …"
  return RefusedInit(
    parameters: ["_ first: any Node", "_ rest: any Node..."],
    message: "\(typeName) takes its \(label) labeled: write \(typeName)(\(example))")
}

private func phrase(_ type: String) throws -> String {
  let phrases = [
    "Alt": #".text("what it shows"), or .decorative for an image that adds nothing"#,
    "Words": #"words that name it, as "Settings""#,
    "LanguageTag": #"the language's tag, as "en""#,
    "URLValue": #"its URL, as "/app.js", or URLValue(text)"#,
    "DlGroups": ".bare([DlGroup(term:detail:)]), or .divs([DlDiv(group:)])",
    "TableRows": ".rows([Tr(cells: [...])]), or .bodies([Tbody(rows: [...])])",
    "MediaResource": #".src("…"), or .sources([MediaSource(src: "…")])"#,
    "DlGroup": "DlGroup(term:detail:)",
    "Summary": "Summary(children: [...]), the line that opens it",
    "Head": #"Head(title: "…", children: [...])"#,
    "Body": "Body(children: [...])",
    "Img": "Img(alt:src:), shown where no source fits",
    "Rt": "Rt(children: [...])",
    "any Heading": "one of H1 to H6",
    "Li": "Li(children: [...])",
    "Tr": "Tr(cells: [...])",
    "any TableCell": "Td(children: [...]), or Th(children: [...]) for a header",
    "any SelectOption": #"Option(text: "…"), Optgroup(label:options:) or Hr()"#,
    "Option": #"Option(text: "…")"#,
    "ImageSource": #"ImageSource(srcset: "…")"#,
    "Track": #"Track(src: "…")"#,
    "Colgroup": "Colgroup(cols: [...])",
    "Col": "Col()",
    "Caption": "Caption(children: [...])",
    "Thead": "Thead(rows: [...])",
    "Tfoot": "Tfoot(rows: [...])",
    "Legend": "Legend(children: [...])",
    "P": "P(children: [...])",
  ]
  guard let phrase = phrases[type] else {
    throw SpecError(
      description: "no phrase for \(type): add how one is written to Refusals.swift's phrases")
  }
  return phrase
}

/// The caller's line too, as the init it stands for takes it.
func refusedInitSource(_ refusal: RefusedInit) -> String {
  var out = "\n  @available(*, unavailable, message: \(swiftLiteral(refusal.message)))\n"
  out += "  public init(\n"
  out += (refusal.parameters + initLocation).map { "    \($0)" }.joined(separator: ",\n")
  out += "\n  ) {\n    fatalError(\"unavailable\")\n  }\n"
  return out
}

func keywordLiteralRefusal(enumName: String, firstCase: String, firstKeyword: String) -> String {
  let message =
    "\(enumName) is an enum of its keywords, not a String: write the case, as .\(firstCase) for \"\(firstKeyword)\""
  var out = "\n@available(*, unavailable, message: \(swiftLiteral(message)))\n"
  out += "extension \(enumName): ExpressibleByStringLiteral {\n"
  out += "  public init(stringLiteral value: String) {\n    fatalError(\"unavailable\")\n  }\n}\n"
  return out
}

let initLocation = ["fileID: StaticString = #fileID", "line: UInt = #line"]
