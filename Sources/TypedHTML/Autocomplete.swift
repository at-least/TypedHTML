internal import AttributeRules

/// Decision 70: form-control-infrastructure.html's "Autofilling form controls". What a browser is to fill a control with,
/// and whether; with none, the form's `autocomplete:` says it.
public struct Autocomplete: Sendable {
  private enum Choice {
    case on
    case off
    case field(
      AutofillField, section: String?, address: AutofillAddress?, contact: AutofillContact?,
      webauthn: Bool)
  }

  /// Decision 31, and by it a mistake in this value is one for all the controls that take it (53).
  private final class Storage: ValueOrigin {
    let choice: Choice
    /// Decision 48: where a kit named it, and as what.
    let site: CallSite?

    init(_ choice: Choice, site: CallSite?) {
      self.choice = choice
      self.site = site
    }
  }

  private let storage: Storage

  private var choice: Choice { storage.choice }

  private init(_ choice: Choice, site: CallSite? = nil) {
    storage = Storage(choice, site: site)
  }

  /// The browser may fill it, and guesses with what.
  public static var on: Autocomplete { Autocomplete(.on) }
  public static var off: Autocomplete { Autocomplete(.off) }

  /// The browser may fill it with this. `section:` is a word that sets controls of one group apart from those of
  /// another in the form, written after "section-"; `address:` and `contact:` say whose or which; with `webauthn:` the
  /// browser offers a passkey too.
  public static func field(
    _ field: AutofillField, section: String? = nil, address: AutofillAddress? = nil,
    contact: AutofillContact? = nil, webauthn: Bool = false
  ) -> Autocomplete {
    Autocomplete(
      .field(field, section: section, address: address, contact: contact, webauthn: webauthn))
  }

  /// Decision 48: this value, refused where an element takes it under `name` (a kit's part and parameter, as
  /// "GlobalNav skipLabel") at `fileID` and `line` (the site's, which the part passes on). The name stands in the place
  /// of the element's, as "Input's autocomplete", which the page never wrote.
  public func named(_ name: String, fileID: StaticString = #fileID, line: UInt = #line)
    -> Autocomplete
  {
    Autocomplete(choice, site: CallSite(fileID: fileID, line: line, naming: name))
  }

  var value: String {
    switch choice {
    case .on: "on"
    case .off: "off"
    case .field(let field, let section, let address, let contact, let isWebauthn):
      [
        section.map { "section-" + $0 }, address?.rawValue, contact?.rawValue, field.rawValue,
        isWebauthn ? "webauthn" : nil,
      ].compactMap { $0 }.joined(separator: " ")
    }
  }

  /// `subject` where no kit named this value, whose name is written there otherwise.
  private func unlessNamed(_ subject: Wording) -> Wording {
    storage.site == nil ? subject : ""
  }

  /// What is refused on any control.
  func check(into found: inout InitRefusals) {
    guard case .field(let field, let section, _, let contact, _) = choice else { return }
    if let section, section.isEmpty || section.utf8.contains(where: isASCIIWhitespace) {
      found.refuse(
        "\(unlessNamed("Autocomplete "))section:", .escaped(section),
        " is not one word: give one that each control of the group has and no other does, as section: \"blue\", or leave section: out where the form has one group",
        of: storage
      )
    }
    if let contact, !field.takesContact {
      found.refuse(
        "\(unlessNamed("Autocomplete")).field(.\(code: "\(field)"), contact: .\(code: "\(contact)")): contact: stands with .tel and the fields of its parts, .email or .impp alone, and a browser reads nothing of the whole otherwise: leave contact: out",
        of: storage
      )
    }
  }

  func check(on control: AutofillControl, into found: inout InitRefusals) {
    check(into: &found)
    if let refused = refusal(on: control) {
      found.refuse(
        "\(unlessNamed("\(refused.element)'s autocomplete: "))\(refused.rule)", of: storage)
    }
  }

  /// Whether HTML has this for an `Input` of `type`, nil being one with no `type:`, by the rule that the `Input` refuses it
  /// by (decision 70): a field on a type outside its control group, `.on` and `.off` on `.hidden`. For a kit's part whose
  /// fix is a spelling of its own, which the library's refusal cannot name (decision 48). It leaves out a `section:` that is
  /// not one word and a `contact:` that the field does not take: they are wrong on every type, and the `Input` refuses
  /// them with a fix of their own. So a part that refuses what is not appropriate and passes on what is has one refusal of
  /// each; where it passes nothing on, `KitRefusal(refusing:)` beside its own refuses those two.
  public func isAppropriate(forInputOf type: InputType?) -> Bool {
    refusal(on: .input(type)) == nil
  }

  /// What is refused for the control that takes this, whose name begins it.
  private func refusal(on control: AutofillControl) -> (element: StaticString, rule: Wording)? {
    switch (choice, control) {
    case (.on, .input(.hidden)), (.off, .input(.hidden)):
      return (
        "Input",
        ".\(code: value) on type: .hidden: the user fills in no such input, and what stands there says what its value is: leave autocomplete: out, or write that, as .field(.transactionAmount)"
      )
    case (.field(_, _, _, _, webauthn: true), .select):
      return (
        "Select",
        "webauthn: true: a passkey is offered at an Input or a Textarea alone: leave webauthn: out"
      )
    case (.field(let field, _, _, _, let isWebauthn), .input(let type))
    where !field.inputTypes.contains(type ?? .text):
      let given: Wording =
        type.map { "on type: .\(code: "\($0)")" } ?? "with no type:, which is .text"
      return (
        "Input",
        ".field(.\(code: "\(field)")) \(given): \(whatTakes(field, isWebauthn: isWebauthn, insteadOf: type ?? .text))"
      )
    default: return nil
    }
  }
}

/// Where HTML has `field`, for an `Input` of a type that it is inappropriate for. `.hidden` is each field's, and comes last,
/// as what it is: the user can type nothing there. A `Select` is left out beside `webauthn:`, which it refuses.
private func whatTakes(
  _ field: AutofillField, isWebauthn: Bool, insteadOf type: InputType
) -> Wording {
  guard type.takesAnAutofillField else {
    return "HTML has no field for an Input of that type: leave autocomplete: out"
  }
  let hidden: Wording =
    "type: .hidden takes it too, for a value that the page gives and nobody types"
  let names = field.inputTypes.filter { $0 != .hidden }.map { ".\($0)" }
  guard let last = names.last else {
    let line: Wording =
      field == .streetAddress
      ? ", or give .field(.addressLine1) in an Input of type .text, for the first line alone" : ""
    let orSelect: Wording = isWebauthn ? "" : " or a Select"
    return
      "HTML has that field, of more than one line, in a Textarea\(orSelect): write a Textarea\(line); \(hidden)"
  }
  let types = names.count == 1 ? last : names.dropLast().joined(separator: ", ") + " or " + last
  let keypad: Wording =
    switch type {
    case .number: " (type: .text with inputmode: .numeric keeps the keypad)"
    case .tel: " (type: .text with inputmode: .tel keeps the keypad)"
    default: ""
    }
  let others: Wording = isWebauthn ? ", or a Textarea" : ", a Textarea or a Select"
  return
    "HTML has that field in an Input of type \(code: types)\(others): write it in one of those\(keypad), or give the field that this control asks for; \(hidden)"
}

/// The control that takes an `Autocomplete`; an `Input`'s type is nil where the page gives none, and is then `.text`.
enum AutofillControl {
  case input(InputType?)
  case select
  case textarea
}
