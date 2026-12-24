import Testing
import TypedHTML

// Decision 70; form-control-infrastructure.html, "Autofilling form controls".

private func input(_ autocomplete: Autocomplete, type: InputType? = nil) -> Input {
  Input(
    autocomplete: autocomplete, type: type, aria: type == .hidden ? nil : ARIA(label: "Value"),
    fileID: "Pages/Home.swift", line: 1)
}

/// The rule of each refusal, with its value.
private func refusals(_ node: some Node) -> [String] {
  node.check().map { String($0.withValue.split(separator: ": ", maxSplits: 2)[2]) }
}

@Test(
  arguments: [
    (.on, "on"), (.off, "off"), (.field(.email), "email"),
    (.field(.currentPassword), "current-password"), (.field(.addressLine1), "address-line1"),
    (.field(.postalCode, address: .shipping), "shipping postal-code"),
    (.field(.tel, contact: .home), "home tel"),
    (.field(.username, webauthn: true), "username webauthn"),
    (
      .field(.email, section: "blue", address: .billing, contact: .work, webauthn: true),
      "section-blue billing work email webauthn"
    ),
  ] as [(Autocomplete, String)])
func anAutocompleteWritesItsTokensInTheStandardsOrder(value: Autocomplete, want: String) {
  let control = input(value)
  #expect(control.render().html == "<input autocomplete=\"\(want)\" aria-label=\"Value\">")
  #expect(control.check() == [])
}

/// A field of each control group on the types that the group has beside `hidden`, `text` and `search`, which have each
/// but the group of more than one line.
@Test(
  arguments: [
    (.name, []), (.username, [.email]), (.email, [.email]), (.oneTimeCode, [.password]),
    (.url, [.url]), (.impp, [.url]), (.tel, [.tel]), (.telNational, []), (.ccExp, [.month]),
    (.ccExpYear, [.number]), (.bday, [.date]), (.bdayDay, [.number]),
  ] as [(AutofillField, [InputType])])
func aFieldIsTakenByTheInputsOfItsControlGroupAlone(field: AutofillField, own: [InputType]) {
  let types: [InputType] = [
    .hidden, .text, .search, .tel, .url, .email, .password, .date, .month, .week, .time,
    .datetimeLocal, .number, .range, .color,
  ]
  let taken = types.filter { input(.field(field), type: $0).check().isEmpty }
  #expect(taken == types.filter { [.hidden, .text, .search].contains($0) || own.contains($0) })
}

/// No control group has a type that `autocomplete` does not apply to, so a field is inappropriate there; whether `.on`
/// or `.off` stands there is not judged.
@Test(arguments: [.checkbox, .radio, .file, .submit, .image, .reset, .button] as [InputType])
func aTypeOfNoControlGroupTakesOnAndOffAndNoField(type: InputType) {
  func rules(_ autocomplete: Autocomplete) -> [String] {
    refusals(input(autocomplete, type: type)).filter { $0.contains("autocomplete") }
  }
  #expect(rules(.on) == [])
  #expect(rules(.off) == [])
  #expect(rules(.field(.name)).count == 1)
}

@Test func aSelectAndATextareaTakeEachField() {
  let fields: [AutofillField] = [.streetAddress, .email, .currentPassword, .bday, .ccExpMonth]
  for field in fields {
    let select = Select(
      autocomplete: .field(field), aria: ARIA(label: "Value"), options: [Option(text: "a")])
    #expect(select.check() == [])
    #expect(select.render().html.contains(" autocomplete=\"\(field.rawValue)\""))
    let textarea = Textarea(
      autocomplete: .field(field, webauthn: true), aria: ARIA(label: "Value"), text: "")
    #expect(textarea.check() == [])
    #expect(textarea.render().html.contains(" autocomplete=\"\(field.rawValue) webauthn\""))
  }
}

@Test func aFieldInappropriateForAnInputsTypeIsRefusedNamingTheTypesThatTakeIt() {
  #expect(
    refusals(input(.field(.email), type: .number)) == [
      "Input's autocomplete: .field(.email) on type: .number: HTML has that field in a Textarea, a Select or an Input of type .hidden, .text, .search or .email alone: write it in one of those, or give the field that this control asks for"
    ])
  #expect(
    refusals(input(.field(.streetAddress))) == [
      "Input's autocomplete: .field(.streetAddress) with no type:, which is .text: HTML has that field in a Textarea, a Select or an Input of type .hidden alone: write it in one of those, or give the field that this control asks for"
    ])
}

@Test func aContactWithAFieldThatTakesNoneIsRefused() {
  #expect(
    refusals(
      Textarea(autocomplete: .field(.name, contact: .work), aria: ARIA(label: "x"), text: ""))
      == [
        "Autocomplete.field(.name, contact: .work): contact: stands with .tel and the fields of its parts, .email or .impp alone, and a browser reads nothing of the whole otherwise: leave contact: out"
      ])
}

@Test(arguments: ["", " ", "a b", "a\tb"]) func aSectionThatIsNotOneWordIsRefused(section: String) {
  #expect(
    refusals(input(.field(.email, section: section))) == [
      "Autocomplete section: \(section.debugDescription) is not one word: give one that each control of the group has and no other does, as section: \"blue\", or leave section: out where the form has one group"
    ])
}

@Test func webauthnOnASelectIsRefused() {
  let select = Select(
    autocomplete: .field(.username, webauthn: true), aria: ARIA(label: "x"),
    options: [Option(text: "a")])
  #expect(
    refusals(select) == [
      "Select's autocomplete: webauthn: true: a passkey is offered at an Input or a Textarea alone: leave webauthn: out"
    ])
}

@Test(arguments: [(.on, "on"), (.off, "off")] as [(Autocomplete, String)])
func onAndOffOnAHiddenInputAreRefused(value: Autocomplete, word: String) {
  #expect(
    refusals(input(value, type: .hidden)) == [
      "Input's autocomplete: .\(word) on type: .hidden: the user fills in no such input, and what stands there says what its value is: leave autocomplete: out, or write that, as .field(.transactionAmount)"
    ])
}

/// Decision 53: what no control is needed to judge.
@Test func anAutocompleteWrittenIntoNoElementIsRefusedByKitRefusal() {
  let refused = Autocomplete.field(.name, section: "a b", contact: .fax)
  #expect(
    refusals(Div(children: [KitRefusal(refusing: refused)])) == [
      "Autocomplete section: \"a b\" is not one word: give one that each control of the group has and no other does, as section: \"blue\", or leave section: out where the form has one group",
      "Autocomplete.field(.name, contact: .fax): contact: stands with .tel and the fields of its parts, .email or .impp alone, and a browser reads nothing of the whole otherwise: leave contact: out",
    ])
  #expect(
    Div(children: [KitRefusal(refusing: Autocomplete.field(.tel, contact: .fax))]).check() == [])
}
