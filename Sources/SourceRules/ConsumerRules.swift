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
  #"it ends the server's process on a value it did not expect, and every request with it: unwrap with if let or ?? (Words(text) ?? "what shows when it is blank"), cast with as?, and catch a throw (TypedHTML's decision 53)"#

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
    guard token.isCode else {
      if token.kind == .string,
        let refusal = literalRefusal(at: index, in: tokens, open: open, declared: declared)
      {
        // Decision 61: a literal is the code's own, so the lint quotes it, as a test's check() reads it.
        found.append(Finding(line: token.line, text: refusal.withValue))
      }
      continue
    }
    switch token.text {
    case "(":
      open.append(
        OpenBracket(
          index: index, callee: callee(before: index, in: tokens, declared: declared), label: nil))
    case "[":
      let label =
        index >= 2 && tokens[index - 1].text == ":" ? tokens[index - 2].text : nil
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
  guard index >= 1, tokens[index - 1].kind == .word else { return nil }
  guard index >= 2, tokens[index - 2].text == "." else {
    return typedHTMLName(tokens[index - 1].text, declared: declared)
  }
  return index >= 3 && tokens[index - 3].text == "TypedHTML" ? tokens[index - 1].text : nil
}

private func isListItem(call index: Int, in tokens: [Token]) -> Bool {
  let before = index >= 2 && tokens[index - 2].text == "." ? index - 4 : index - 2
  return before >= 0 && ["[", ","].contains(tokens[before].text)
}

private func isAltTextCall(
  at call: Int, in tokens: [Token], open: [OpenBracket], declared: Set<String>
) -> Bool {
  guard call >= 2, tokens[call - 1].text == "text", tokens[call - 2].text == "." else {
    return false
  }
  if call >= 3, tokens[call - 3].text == "Alt" {
    if call >= 5 && tokens[call - 4].text == "." {
      return tokens[call - 5].text == "TypedHTML"
    }
    return !declared.contains("Alt")
  }
  return call >= 4 && tokens[call - 3].text == ":" && tokens[call - 4].text == "alt"
    && open.count >= 2 && open[open.count - 2].callee == "Img"
}

private func literalRefusal(
  at index: Int, in tokens: [Token], open: [OpenBracket], declared: Set<String>
) -> RefusalText? {
  let token = tokens[index]
  let text = token.text
  let escape = "\\" + String(repeating: "#", count: token.rawHashes)
  guard !text.contains(escape), !text.contains("\n"), index >= 3, index + 1 < tokens.count,
    let top = open.last
  else { return nil }
  let previous = tokens[index - 1].text
  let next = tokens[index + 1].text
  if previous == "(" && next == ")" && top.label == nil
    && isAltTextCall(at: top.index, in: tokens, open: open, declared: declared)
  {
    return wordsRefusal(text)
  }
  let isArgument =
    previous == ":" && ["(", ","].contains(tokens[index - 3].text) && [",", ")"].contains(next)
  // Decision 55: a blank literal where an init takes Words, which the init would refuse.
  if isArgument, top.label == nil, let callee = top.callee,
    wordsParameters[callee]?.contains(tokens[index - 2].text) == true
  {
    return wordsRefusal(text)
  }
  switch tokens[index - 2].text {
  case "id" where isArgument && top.label == nil && elementTypeNames.contains(top.callee ?? ""):
    return idRefusal(text)
  case "lang" where isArgument && top.label == nil && elementTypeNames.contains(top.callee ?? ""):
    return languageTagRefusal(text)
  case "filter" where isArgument && top.label == nil && top.callee == "HxTrigger":
    return hxTriggerFilterRefusal(text)
  case "name" where isArgument:
    if top.label == nil && formNameElements.contains(top.callee ?? "") {
      return formNameRefusal(text)
    }
    guard tokens[index - 3].text == "(" && next == "," else { return nil }
    if top.callee == "DataAttribute" {
      let list = open.count >= 3 ? open[open.count - 2] : nil
      let enclosing =
        list?.label == "dataset" && isListItem(call: top.index, in: tokens)
        ? open[open.count - 3].callee : nil
      let element = enclosing.flatMap { elementTypeNames.contains($0) ? $0 : nil }
      return dataAttributeNameRefusal(text) ?? element.flatMap { datasetRefusal(text, element: $0) }
    }
    guard top.callee == "Attribute" else { return nil }
    let list = open.count >= 3 ? open[open.count - 2] : nil
    let element =
      list?.label == "attributes" && isListItem(call: top.index, in: tokens)
      ? open[open.count - 3].callee : nil
    return attributeNameRefusal(text) ?? attributeRefusal(text, element: element)
  default:
    guard top.label == "class", ["[", ","].contains(previous), [",", "]"].contains(next),
      open.count >= 2, elementTypeNames.contains(open[open.count - 2].callee ?? "")
    else { return nil }
    return classRefusal(text)
  }
}
