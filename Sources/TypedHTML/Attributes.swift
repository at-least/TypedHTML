internal import AttributeRules

public struct Attribute: Sendable {
  let name: StaticString
  let value: String?
  /// Decision 53: a name the HTML syntax refuses or with an ASCII capital, SVG's (`pathLength`) included, in words for no
  /// element, which a `KitRefusal` says; `checkUntyped` gives those for the element that takes it (28).
  let refused: [InitRefusal]

  public init(
    name: StaticString, value: String?, fileID: StaticString = #fileID, line: UInt = #line
  ) {
    refused =
      attributeNameRefusal(name.description, value: value, element: nil).map {
        [InitRefusal(site: CallSite(fileID: fileID, line: line), text: $0)]
      } ?? []
    self.name = name
    self.value = value
  }

  /// Decision 45.
  @available(
    *, unavailable,
    message:
      "an attribute's name is a literal (a StaticString): write it in the call, as Attribute(name: \"hx-ext\", value: …)"
  )
  public init(name: String, value: String?, fileID: StaticString = #fileID, line: UInt = #line) {
    fatalError("unavailable")
  }

  func render<Writer: AttributeWriter & ~Copyable>(into writer: inout Writer) {
    if let value {
      writer.attribute(name, value)
    } else {
      writer.boolean(name, true)
    }
  }
}

public struct DataAttribute: Sendable {
  let name: StaticString
  let value: String
  /// Decision 53: a name outside dom.html's "custom data attribute" names, restricted to ASCII, and words empty or
  /// whitespace (42).
  let refused: [InitRefusal]
  let isNameRefused: Bool

  public init(
    name: StaticString, value: String, fileID: StaticString = #fileID, line: UInt = #line
  ) {
    var found = InitRefusals(CallSite(fileID: fileID, line: line))
    let nameRefusal = dataAttributeNameRefusal(name.description)
    if let nameRefusal { found.refuse(nameRefusal) }
    self.name = name
    self.value = value
    refused = found.list
    isNameRefused = nameRefusal != nil
  }

  public init(name: StaticString, value: Words, fileID: StaticString = #fileID, line: UInt = #line)
  {
    var found = InitRefusals(CallSite(fileID: fileID, line: line))
    let nameRefusal = dataAttributeNameRefusal(name.description)
    if let nameRefusal { found.refuse(nameRefusal) }
    value.check(into: &found)
    self.name = name
    self.value = value.text
    refused = found.list
    isNameRefused = nameRefusal != nil
  }

  /// Decision 45.
  @available(
    *, unavailable,
    message:
      "a data attribute's name is a literal (a StaticString): write it in the call, or make the value a type of the kit's own that names it"
  )
  public init(name: String, value: String, fileID: StaticString = #fileID, line: UInt = #line) {
    fatalError("unavailable")
  }

  func render<Writer: AttributeWriter & ~Copyable>(into writer: inout Writer) {
    writer.dataAttribute(name, value)
  }
}

/// Decision 28. What it refuses is left out of what it returns, so the render writes no attribute the element refused
/// (53). In place of a refused swap out of band stands one that swaps nothing, where `hx` gives none.
func checkUntyped(
  _ attributes: [Attribute], dataset: [DataAttribute], element: StaticString, id: ID?, hx: Hx?,
  into found: inout InitRefusals
) -> (attributes: [Attribute], dataset: [DataAttribute]) {
  var isSwapRefused = false
  var names: Set<ByteText> = []
  var kept: [Attribute] = []
  for attribute in attributes {
    let name = attribute.name.description
    var isKept = true
    var refusals = InitRefusals(found.site)
    // One refusal of a name: where it is refused as written, no other rule reads it.
    for refused in attribute.refused {
      let text =
        attributeNameRefusal(name, value: attribute.value, element: element.description)
        ?? refused.text
      refusals.add([InitRefusal(site: refused.site, text: text, mistake: refused.mistake)])
    }
    refusals.require(
      names.insert(ByteText(name)).inserted,
      "\(element)'s attributes give \(code: name) twice: give it once")
    if attribute.refused.isEmpty,
      let refusal = attributeRefusal(name, value: attribute.value, element: element.description)
    {
      refusals.refuse(refusal)
    } else if let id, name.hasBytes(of: swapOOBName), !namesItsElement(attribute.value ?? "") {
      // The id's own refusal says it.
      isKept = !id.value.isEmpty
      if htmxSplits(ownID: id) {
        refusals.refuse(
          "\(element)'s id", .quoted(id.value),
          " holds a comma, at which htmx splits what it finds the element of hx-swap-oob by, or whitespace, which it takes off its end: name the element in the attribute's value after the style, with CSS's escape, as in \(swapByAnEscapedID(attribute.value))"
        )
      }
    }
    if refusals.list.isEmpty && isKept {
      kept.append(attribute)
    } else if name.hasBytes(of: swapOOBName) || name.hasBytes(of: "data-" + swapOOBName)
      || standsForSwapOOB(name)
    {
      isSwapRefused = true
    }
    found.add(refusals.list)
  }
  var dataNames: Set<ByteText> = []
  var keptData: [DataAttribute] = []
  for attribute in dataset {
    let name = attribute.name.description
    var refusals = InitRefusals(found.site)
    refusals.require(
      dataNames.insert(ByteText(name)).inserted,
      "\(element)'s dataset gives data-\(code: name) twice: give it once")
    if let refusal = datasetRefusal(name, value: attribute.value, element: element.description) {
      refusals.refuse(refusal)
    }
    if refusals.list.isEmpty && !attribute.isNameRefused { keptData.append(attribute) }
    if name.hasBytes(of: swapOOBName) || standsForSwapOOB(name) { isSwapRefused = true }
    found.add(attribute.refused + refusals.list)
  }
  if isSwapRefused && hx?.storage.swapOOB == nil
    && !kept.contains(where: { $0.name.description.hasBytes(of: swapOOBName) })
  {
    kept.append(Attribute(name: HxAttribute.swapOOB.name, value: swapsNothing.text(ownID: nil)))
  }
  return (kept, keptData)
}

/// Whether the value of an `hx-swap-oob` gives a selector: `oobSwap` of htmx 2.0.11 looks for one after a colon that
/// begins nothing.
private func namesItsElement(_ value: String) -> Bool {
  value.utf8.dropFirst().contains(UInt8(ascii: ":"))
}

/// By the bytes of the text that names each (68), where `HxSwapStyle(rawValue:)` compares by Unicode's equivalence.
private let swapStyles: [ByteText: HxSwapStyle] = Dictionary(
  uniqueKeysWithValues: [
    HxSwapStyle.innerHTML, .outerHTML, .textContent, .beforebegin, .afterbegin, .beforeend,
    .afterend, .delete, .noSwap,
  ].map { (ByteText($0.rawValue), $0) })

/// The value to write for one that finds its element by the id "a,b", in the style that stands there. One that is not
/// htmx's own is the page's text, and the example is then `true`'s.
private func swapByAnEscapedID(_ value: String?) -> Wording {
  let style = value.flatMap { swapStyles[ByteText($0)] }
  let shown = style ?? .outerHTML
  let given = style == nil ? "true" : shown.rawValue
  return
    ##"value: #"\##(code: shown.rawValue):#a\00002cb"# for \##(code: given) and the id "a,b""##
}
