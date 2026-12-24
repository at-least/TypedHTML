import Foundation
import Testing

@testable import generate

private func inputs(
  replacing old: String, with new: String, on page: WritableKeyPath<Inputs, String>
) throws -> Inputs {
  var inputs = try Inputs(root: packageRoot)
  let text = inputs[keyPath: page]
  try #require(text.components(separatedBy: old).count == 2, "\(old) is not on the page once")
  inputs[keyPath: page] = text.replacingOccurrences(of: old, with: new)
  return inputs
}

/// The cell of `element`'s row in indices.html's elements table at `column` (4 children, 5 attributes), as the
/// page writes it.
private func elementsTableCell(_ element: String, column: Int) throws -> String {
  let rows = try elementTableRows(in: Inputs(root: packageRoot).indices)
  return try #require(rows.first { $0[0].codes == [element] }, "no row \(element)")[column].html
}

@Test func anElementWhoseChildrenNameElementsWithoutAStructureIsLeftOut() throws {
  let children = try elementsTableCell("p", column: 4)
  let spec = try Spec(inputs(replacing: children, with: "<code>li</code>", on: \.indices))
  #expect(!spec.elements.contains { $0.name == "p" })
  let unmapped = spec.unmapped.map { "\($0.name): \($0.reason)" }
  #expect(
    unmapped.contains(#"p: children "li" name element kinds: give it a Structure"#),
    "\(unmapped)")
}

@Test func anElementWhoseChildrenAreNoCategoryIsLeftOut() throws {
  let children = try elementsTableCell("p", column: 4)
  let spec = try Spec(inputs(replacing: children, with: "comments", on: \.indices))
  #expect(!spec.elements.contains { $0.name == "p" })
  let unmapped = spec.unmapped.map { "\($0.name): \($0.reason)" }
  #expect(unmapped.contains(#"p: children "comments" map to no category"#), "\(unmapped)")
}

@Test func anEmittedAttributeNoTypeOfItsElementTakesStopsTheGenerator() throws {
  let attributes = try elementsTableCell("source", column: 5)
  let changed = try inputs(
    replacing: attributes, with: "<code>href</code>; " + attributes, on: \.indices)
  let error = #expect(throws: SpecError.self) { try Spec(changed) }
  #expect(
    error?.description
      == "source's href is emitted, but no type of source takes it: name its fix in Spec.refused")
}

@Test func anAdditionGomponentsNowHasStopsTheGenerator() throws {
  let names = addedAttributes.prefix(2).map(\.name)
  try #require(names.count == 2, "two additions name each problem: \(names)")
  var inputs = try Inputs(root: packageRoot)
  inputs.gomponentsAttributes += names.map { #"g.Attr("\#($0)")"# }.joined(separator: " ")
  let error = #expect(throws: SpecError.self) { try generate(inputs) }
  let problems = names.map { "attribute \($0): gomponents has it: remove the addition" }
  #expect(
    error?.description
      == "Sources/generate/Additions.swift: " + problems.joined(separator: "; "))
}

/// An open keyword list is a row of quoted keywords typed String, never a text row of another value.
@Test func anOpenKeywordListIsARowOfQuotedKeywordsTypedString() throws {
  let spec = try Spec(Inputs(root: packageRoot))
  #expect(spec.openKeywordLists == ["type (script)"])
  for list in spec.openKeywordLists {
    let name = String(list.prefix { $0 != " " })
    #expect(
      spec.attributeRows.contains {
        $0.name == name && $0.value.hasPrefix("\"") && $0.kind == .text
      },
      "\(list) has no row of quoted keywords typed String")
  }
}

@Test func twoKeywordListsOneEnumWouldNameStopTheGenerator() throws {
  var spec = try Spec(Inputs(root: packageRoot))
  spec.elements.append(
    Element(
      name: "x", description: "", categories: [], children: .nothing,
      attributes: [
        Attribute(name: "dir", kind: .keyword(["up", "down"]), isRequired: false, enumName: "Dir")
      ], globalOverrides: [:], structure: nil, parents: [],
      allowance: ARIAAllowance(allowsARIA: false, allowsRole: false), refusedAttributes: []))
  let error = #expect(throws: SpecError.self) { try Emitter(spec: spec) }
  #expect(
    error?.description
      == #"two keyword lists would be named ["Dir"]: extend decision 16's naming"#)
}

/// An event handler is neither typed nor refused, even once gomponents writes it.
@Test func anEventHandlerIsNeitherTypedNorRefused() throws {
  var inputs = try Inputs(root: packageRoot)
  inputs.gomponentsAttributes += #"g.Attr("onafterprint")"#
  let body = try #require(try Spec(inputs).elements.first { $0.name == "body" })
  #expect(!body.attributes.contains { $0.name == "onafterprint" })
  #expect(!body.refusedAttributes.contains { $0.name == "onafterprint" })
}
