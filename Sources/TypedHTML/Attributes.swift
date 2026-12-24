internal import AttributeRules

public struct Attribute: Sendable {
  let name: StaticString
  let value: String?
  /// Decision 53: a name the HTML syntax refuses or with an ASCII capital, SVG's (`pathLength`) included, in words for no
  /// element, which a `KitRefusal` says; `checkUntyped` gives those for the element that takes it (28).
  let refused: Refused?

  public init(
    name: StaticString, value: String?, fileID: StaticString = #fileID, line: UInt = #line
  ) {
    refused = attributeNameRefusal(name.description, value: value, element: nil).map {
      Refused(site: CallSite(fileID: fileID, line: line), text: $0)
    }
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
  let refused: [Refused]
  let isNameRefused: Bool

  public init(
    name: StaticString, value: String, fileID: StaticString = #fileID, line: UInt = #line
  ) {
    var found = Refusals(CallSite(fileID: fileID, line: line))
    let nameRefusal = dataAttributeNameRefusal(name.description)
    if let nameRefusal { found.refuse(nameRefusal) }
    self.name = name
    self.value = value
    refused = found.list
    isNameRefused = nameRefusal != nil
  }

  public init(name: StaticString, value: Words, fileID: StaticString = #fileID, line: UInt = #line)
  {
    var found = Refusals(CallSite(fileID: fileID, line: line))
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
/// (53).
func checkUntyped(
  _ attributes: [Attribute], dataset: [DataAttribute], element: StaticString,
  into found: inout Refusals
) -> (attributes: [Attribute], dataset: [DataAttribute]) {
  var names: Set<ByteText> = []
  var kept: [Attribute] = []
  for attribute in attributes {
    let name = attribute.name.description
    var refusals = Refusals(found.site)
    // One refusal of a name: where it is refused as written, no other rule reads it.
    if let refused = attribute.refused {
      let text =
        attributeNameRefusal(name, value: attribute.value, element: element.description)
        ?? refused.text
      refusals.add([Refused(site: refused.site, text: text)])
    }
    refusals.require(
      names.insert(ByteText(name)).inserted,
      "\(element)'s attributes give \(code: name) twice: give it once")
    if attribute.refused == nil,
      let refusal = attributeRefusal(name, value: attribute.value, element: element.description)
    {
      refusals.refuse(refusal)
    }
    if refusals.list.isEmpty { kept.append(attribute) }
    found.add(refusals.list)
  }
  var dataNames: Set<ByteText> = []
  var keptData: [DataAttribute] = []
  for attribute in dataset {
    let name = attribute.name.description
    var refusals = Refusals(found.site)
    refusals.require(
      dataNames.insert(ByteText(name)).inserted,
      "\(element)'s dataset gives data-\(code: name) twice: give it once")
    if let refusal = datasetRefusal(name, value: attribute.value, element: element.description) {
      refusals.refuse(refusal)
    }
    if refusals.list.isEmpty && !attribute.isNameRefused { keptData.append(attribute) }
    found.add(attribute.refused + refusals.list)
  }
  return (kept, keptData)
}
