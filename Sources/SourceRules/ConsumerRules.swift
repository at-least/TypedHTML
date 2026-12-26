internal import AttributeRules

func consumerFindings(_ tokens: [Token], declared: Set<String>) -> [Finding] {
  conformanceFindings(tokens, declared: declared) + literalFindings(tokens, declared: declared)
    + forcedFindings(tokens) + unsafeFindings(tokens)
}

/// Decision 56: a page handles no pointer; a file that must (a byte buffer of the server's) is listed in
/// typedhtml-lint.txt with its reason.
private func unsafeFindings(_ tokens: [Token]) -> [Finding] {
  tokens.indices.compactMap { index in
    unsafeUse(at: index, in: tokens).map {
      Finding(line: tokens[index].line, text: "\($0): \(unsafeFix)")
    }
  }
}

let unsafeFix =
  "a page handles no pointer, and strict memory safety only asks that one be marked: use the safe API (an Array, a String's utf8, a Span), or exclude a file that must, as --exclude <path>=<reason> in typedhtml-lint.txt (TypedHTML's decision 56)"

/// Decision 53: a site's server ends with the process, and every request it holds with it.
private func forcedFindings(_ tokens: [Token]) -> [Finding] {
  tokens.indices.compactMap { index in
    forced(at: index, in: tokens).map {
      Finding(line: tokens[index].line, text: "\($0): \(forcedFix)")
    }
  }
}

let forcedFix =
  "it ends the server's process on a value it did not expect, and every request with it: unwrap with if let or ?? (\(wordsOfText)), cast with as?, and catch a throw (TypedHTML's decision 53)"

func declaredTypeNames(_ tokens: [Token]) -> Set<String> {
  Set(declarations(in: tokens).filter { $0.keyword != "extension" }.map(\.name))
}

package let nodeProtocolFixes: [String: String] = {
  let part = "conform to FlowPart (or PhrasingPart) and give its content"
  return [
    "Node": part, "Flow": part, "PhrasingOrHeading": part, "Phrasing": part,
    "Metadata":
      "build its elements in a function returning [any Metadata] and give them to Head(children:)",
    "Heading":
      "write a function that returns the H1…H6 element, its children a PhrasingPart if they repeat",
    "TableCell": "write a function that returns the Td or Th, and give it to Tr(cells:)",
    "SelectOption":
      "write a function that returns the Option, Optgroup or Hr, and give it to Select(options:)",
    "SVGContent":
      "write a function that returns the shapes, and give them to SVG(children:) or G(children:)",
  ]
}()

private func conformanceFindings(_ tokens: [Token], declared: Set<String>) -> [Finding] {
  var found: [Finding] = []
  for declaration in declarations(in: tokens) {
    for written in declaration.inherited {
      guard let name = typedHTMLName(written, declared: declared),
        let fix = nodeProtocolFixes[name]
      else { continue }
      let verb = declaration.keyword == "protocol" ? "refines" : "conforms to"
      found.append(
        Finding(
          line: declaration.line,
          text: "\(declaration.name) \(verb) \(name), whose content check() cannot see: \(fix)"))
    }
  }
  return found
}

private struct OpenBracket {
  let index: Int
  let callee: String?
  let label: String?
}

/// A literal in a place of no form read here passes, as the page check lets pass what it cannot read (decision 36).
private func literalFindings(_ tokens: [Token], declared: Set<String>) -> [Finding] {
  var found: [Finding] = []
  var open: [OpenBracket] = []
  for (index, token) in tokens.enumerated() {
    guard let code = token.code else {
      if token.kind == .string,
        let refusal = literalRefusal(at: index, in: tokens, open: open, declared: declared)
      {
        // Decision 61: a literal is the code's own, so the lint quotes it, as a test's check() reads it.
        found.append(Finding(line: token.line, text: refusal.withValue))
      }
      continue
    }
    switch code {
    case "(":
      open.append(
        OpenBracket(
          index: index, callee: callee(before: index, in: tokens, declared: declared), label: nil))
    case "[":
      let label =
        index >= 2 && tokens[index - 1].code == ":" ? tokens[index - 2].code : nil
      open.append(OpenBracket(index: index, callee: nil, label: label))
    case ")", "]":
      _ = open.popLast()
    default:
      break
    }
  }
  return found
}

private func callee(before index: Int, in tokens: [Token], declared: Set<String>) -> String? {
  guard index >= 1, tokens[index - 1].kind == .word, let name = tokens[index - 1].code else {
    return nil
  }
  guard index >= 2, tokens[index - 2].code == "." else {
    return typedHTMLName(name, declared: declared)
  }
  return index >= 3 && tokens[index - 3].code == "TypedHTML" ? name : nil
}

private func isListItem(call index: Int, in tokens: [Token]) -> Bool {
  let before = index >= 2 && tokens[index - 2].code == "." ? index - 4 : index - 2
  return before >= 0 && ["[", ","].contains(tokens[before].code)
}

/// An enum's cases that take a literal the lint judges, and where one is written with no type: the argument of a label of
/// `labels` in a call of `callees`, or an item of the list that is that argument.
private struct CaseCall {
  let type: String
  let cases: Set<String>
  let labels: Set<String>
  let callees: Set<String>
  /// Of the text given to the case named.
  let refusal: @Sendable (_ text: String, _ name: String) -> RefusalText?

  static let all = [
    CaseCall(type: "Alt", cases: ["text"], labels: ["alt"], callees: ["Img"]) { text, _ in
      wordsRefusal(text)
    },
    CaseCall(
      type: "MediaResource", cases: ["src"], labels: ["resource"], callees: ["Audio", "Video"]
    ) { text, _ in urlRefusal(text) },
    CaseCall(
      type: "HxRequest", cases: ["get", "post", "put", "patch", "delete"], labels: ["request"],
      callees: ["Hx"]
    ) { text, _ in urlRefusal(text) },
    CaseCall(type: "HxPushURL", cases: ["url"], labels: ["pushURL"], callees: ["Hx"]) { text, _ in
      urlRefusal(text) ?? hxPushURLRefusal(text)
    },
  ]

  /// Whose names are items of a list, which `paramRefusal` judges by their places in it.
  static let params = CaseCall(
    type: "HxParams", cases: ["only", "not"], labels: ["params"], callees: ["Hx"]
  ) { _, _ in nil }

  /// `open` ends with the call's own bracket.
  func isWritten(
    at call: Int, in tokens: [Token], open: some BidirectionalCollection<OpenBracket>,
    declared: Set<String>
  ) -> Bool {
    guard call >= 2, let name = tokens[call - 1].code, cases.contains(name),
      tokens[call - 2].code == "."
    else { return false }
    if call >= 3, tokens[call - 3].code == type {
      if call >= 5 && tokens[call - 4].code == "." {
        return tokens[call - 5].code == "TypedHTML"
      }
      return !declared.contains(type)
    }
    guard call >= 4 else { return false }
    let around = open.dropLast()
    if tokens[call - 3].code == ":", let label = tokens[call - 4].code, labels.contains(label) {
      return around.last?.callee.map(callees.contains) == true
    }
    return ["[", ","].contains(tokens[call - 3].code)
      && around.last?.label.map(labels.contains) == true
      && around.dropLast().last?.callee.map(callees.contains) == true
  }
}

/// `HxSync(.closest(`, `HxSync(HxSelector.css(` or another selector, the first argument of an `HxSync`. Not `.id(`, whose
/// text is written with nothing in it that htmx reads (decision 27).
private func isSyncSelector(at call: Int, in tokens: [Token], open: [OpenBracket]) -> Bool {
  guard open.count >= 2, open[open.count - 2].callee == "HxSync", call >= 3,
    tokens[call - 2].code == ".",
    ["css", "closest", "find", "next", "previous"].contains(tokens[call - 1].code)
  else { return false }
  let sync = open[open.count - 2].index
  return call - 3 == sync || call - 4 == sync && tokens[call - 3].code == "HxSelector"
}

/// The literal at `index`, an item of the list of an `HxParams.only([` or `.not([`.
private func paramRefusal(
  _ text: String, at index: Int, in tokens: [Token], open: [OpenBracket], declared: Set<String>
) -> RefusalText? {
  guard let list = open.last, tokens[list.index].code == "[", list.label == nil, open.count >= 2,
    ["[", ","].contains(tokens[index - 1].code), [",", "]"].contains(tokens[index + 1].code)
  else { return nil }
  let call = open[open.count - 2].index
  guard call == list.index - 1,
    CaseCall.params.isWritten(at: call, in: tokens, open: open.dropLast(), declared: declared)
  else { return nil }
  let isFirst = index == list.index + 1
  return hxParamRefusal(
    text, opensOnly: isFirst && tokens[call - 1].code == "only",
    isAlone: isFirst && isLast(at: index, before: "]", in: tokens))
}

/// Whether the literal at `index` is the last before the bracket `close`, a "," after it or none.
private func isLast(at index: Int, before close: String, in tokens: [Token]) -> Bool {
  let next = tokens[index + 1].code == "," ? index + 2 : index + 1
  return next < tokens.count && tokens[next].code == close
}

/// `HxTrigger.raw(`, or `.raw(` as an item of an `Hx`'s `trigger: [`.
private func isTriggerRawCall(
  at call: Int, in tokens: [Token], open: [OpenBracket], declared: Set<String>
) -> Bool {
  guard call >= 3, tokens[call - 1].code == "raw", tokens[call - 2].code == "." else {
    return false
  }
  if tokens[call - 3].code == "HxTrigger" {
    return call >= 5 && tokens[call - 4].code == "."
      ? tokens[call - 5].code == "TypedHTML" : !declared.contains("HxTrigger")
  }
  return ["[", ","].contains(tokens[call - 3].code) && open.count >= 3
    && open[open.count - 2].label == "trigger" && open[open.count - 3].callee == "Hx"
}

private func literalRefusal(
  at index: Int, in tokens: [Token], open: [OpenBracket], declared: Set<String>
) -> RefusalText? {
  guard let text = tokens[index].unescapedString(), index >= 3, index + 1 < tokens.count,
    let top = open.last
  else { return nil }
  let previous = tokens[index - 1].code
  let next = tokens[index + 1].code
  if previous == "(" && isLast(at: index, before: ")", in: tokens) && top.label == nil {
    if top.callee == "URLValue" { return urlRefusal(text) }
    if let written = CaseCall.all.first(where: {
      $0.isWritten(at: top.index, in: tokens, open: open, declared: declared)
    }), let refusal = written.refusal(text, tokens[top.index - 1].code ?? "") {
      return refusal
    }
    if isSyncSelector(at: top.index, in: tokens, open: open) {
      return hxSyncSelectorRefusal(text)
    }
  }
  if let refusal = paramRefusal(text, at: index, in: tokens, open: open, declared: declared) {
    return refusal
  }
  if previous == "(" && [",", ")"].contains(next) && top.label == nil
    && isTriggerRawCall(at: top.index, in: tokens, open: open, declared: declared)
  {
    return hxTriggerRawRefusal(text)
  }
  let label = tokens[index - 2].code
  let isArgument =
    previous == ":" && ["(", ","].contains(tokens[index - 3].code) && [",", ")"].contains(next)
  if isArgument, top.label == nil, top.callee == "Hx", label == "confirm",
    let refusal = hxQuestionRefusal(text)
  {
    return refusal
  }
  if isArgument, top.label == nil, let label,
    let kind = literalParameters[top.callee ?? ""]?[label]
  {
    return kind.refusal(text)
  }
  // Decision 58: a StaticString, which the table of typed values does not hold.
  if isArgument, top.label == nil, top.callee == "HxTrigger", label == "filter" {
    return hxTriggerFilterRefusal(text)
  }
  if ["[", ","].contains(previous), [",", "]"].contains(next), let list = top.label,
    open.count >= 2,
    let kind = literalParameters[open[open.count - 2].callee ?? ""]?[list]
  {
    return kind.itemRefusal(text)
  }
  guard label == "name", isArgument, tokens[index - 3].code == "(", next == "," else { return nil }
  // Judged with its name, as the library does, and at the name's line. Nil where it is no literal.
  let value =
    index + 5 < tokens.count && tokens[index + 2].code == "value" && tokens[index + 3].code == ":"
      && [",", ")"].contains(tokens[index + 5].code) ? tokens[index + 4].unescapedString() : nil
  if top.callee == "DataAttribute" {
    return dataAttributeNameRefusal(text)
      ?? datasetRefusal(
        text, value: value,
        element: enclosingElement(of: top, listed: "dataset", in: tokens, open: open))
  }
  guard top.callee == "Attribute" else { return nil }
  let element = enclosingElement(of: top, listed: "attributes", in: tokens, open: open)
  return attributeNameRefusal(text, value: value, element: element)
    ?? attributeRefusal(text, value: value, element: element)
}

/// The element whose `<list>: [` holds the call `top` opens as an item.
private func enclosingElement(
  of top: OpenBracket, listed list: String, in tokens: [Token], open: [OpenBracket]
) -> String? {
  guard open.count >= 3, open[open.count - 2].label == list,
    isListItem(call: top.index, in: tokens),
    let element = open[open.count - 3].callee, elementTypeNames.contains(element)
  else { return nil }
  return element
}

/// A value whose literal the lint judges as its init would, where `literalParameters` names a label taking it.
package enum LiteralValue: Equatable, Sendable {
  case words
  case id
  case idList
  case classList
  case languageTag
  case formName
  case url

  func refusal(_ text: String) -> RefusalText? {
    switch self {
    case .words: wordsRefusal(text)
    case .id: idRefusal(text)
    case .languageTag: languageTagRefusal(text)
    case .formName: formNameRefusal(text)
    case .url: urlRefusal(text)
    case .idList, .classList: nil
    }
  }

  func itemRefusal(_ text: String) -> RefusalText? {
    switch self {
    case .idList: idRefusal(text)
    case .classList: classRefusal(text)
    default: nil
    }
  }
}
