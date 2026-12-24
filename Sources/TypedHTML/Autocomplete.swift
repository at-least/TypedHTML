internal import AttributeRules

/// Decision 70: form-control-infrastructure.html's "Autofilling form controls". What a browser is to fill a control with,
/// and whether; with none, the form's `autocomplete:` says it.
public enum Autocomplete: Sendable {
  /// The browser may fill it, and guesses with what.
  case on
  case off
  /// The browser may fill it with this. `section:` is a word that sets controls of one group apart from those of
  /// another in the form, written after "section-"; `address:` and `contact:` say whose or which; with `webauthn:` the
  /// browser offers a passkey too.
  case field(
    AutofillField, section: String? = nil, address: AutofillAddress? = nil,
    contact: AutofillContact? = nil, webauthn: Bool = false)

  var value: String {
    switch self {
    case .on: "on"
    case .off: "off"
    case .field(let field, let section, let address, let contact, let isWebauthn):
      [
        section.map { "section-" + $0 }, address?.rawValue, contact?.rawValue, field.rawValue,
        isWebauthn ? "webauthn" : nil,
      ].compactMap { $0 }.joined(separator: " ")
    }
  }

  /// What is refused on any control.
  func check(into found: inout InitRefusals) {
    guard case .field(let field, let section, _, let contact, _) = self else { return }
    if let section, section.isEmpty || section.utf8.contains(where: isASCIIWhitespace) {
      found.refuse(
        "Autocomplete section:", .escaped(section),
        " is not one word: give one that each control of the group has and no other does, as section: \"blue\", or leave section: out where the form has one group"
      )
    }
    if let contact, !field.takesContact {
      found.refuse(
        "Autocomplete.field(.\(code: "\(field)"), contact: .\(code: "\(contact)")): contact: stands with .tel and the fields of its parts, .email or .impp alone, and a browser reads nothing of the whole otherwise: leave contact: out"
      )
    }
  }

  func check(on control: AutofillControl, into found: inout InitRefusals) {
    check(into: &found)
    switch (self, control) {
    case (.on, .input(.hidden)), (.off, .input(.hidden)):
      found.refuse(
        "Input's autocomplete: .\(code: value) on type: .hidden: the user fills in no such input, and what stands there says what its value is: leave autocomplete: out, or write that, as .field(.transactionAmount)"
      )
    case (.field(_, _, _, _, webauthn: true), .select):
      found.refuse(
        "Select's autocomplete: webauthn: true: a passkey is offered at an Input or a Textarea alone: leave webauthn: out"
      )
    case (.field(let field, _, _, _, _), .input(let type))
    where !field.inputTypes.contains(type ?? .text):
      let names = field.inputTypes.map { ".\($0)" }
      let types =
        names.count == 1
        ? names[0] : names.dropLast().joined(separator: ", ") + " or " + names[names.count - 1]
      let given: Wording =
        type.map { "on type: .\(code: "\($0)")" } ?? "with no type:, which is .text"
      found.refuse(
        "Input's autocomplete: .field(.\(code: "\(field)")) \(given): HTML has that field in a Textarea, a Select or an Input of type \(code: types) alone: write it in one of those, or give the field that this control asks for"
      )
    default: break
    }
  }
}

/// The control that takes an `Autocomplete`; an `Input`'s type is nil where the page gives none, and is then `.text`.
enum AutofillControl {
  case input(InputType?)
  case select
  case textarea
}
