import Testing
import TypedHTML

// Decision 70; form-control-infrastructure.html, "Autofilling form controls".

private func input(_ autocomplete: Autocomplete, type: InputType? = nil) -> Input {
  Input(
    autocomplete: autocomplete, type: type, aria: type == .hidden ? nil : ARIA(label: "Value"),
    fileID: "Pages/Home.swift", line: 1)
}

private let types: [InputType] = [
  .hidden, .text, .search, .tel, .url, .email, .password, .date, .month, .week, .time,
  .datetimeLocal, .number, .range, .color, .checkbox, .radio, .file, .submit, .image, .reset,
  .button,
]

/// Each field, with the types of `Input` that its control group has beside `.hidden`, as the page's table of fields and its
/// list of control groups give them.
private let fields: [(types: [InputType], fields: [AutofillField])] = [
  (
    [.text, .search],
    [
      .name, .honorificPrefix, .givenName, .additionalName, .familyName, .honorificSuffix,
      .nickname, .organizationTitle, .organization, .addressLine1, .addressLine2, .addressLine3,
      .addressLevel4, .addressLevel3, .addressLevel2, .addressLevel1, .country, .countryName,
      .postalCode, .ccName, .ccGivenName, .ccAdditionalName, .ccFamilyName, .ccNumber, .ccCsc,
      .ccType, .transactionCurrency, .language, .sex, .telCountryCode, .telNational, .telAreaCode,
      .telLocal, .telLocalPrefix, .telLocalSuffix, .telExtension,
    ]
  ),
  ([], [.streetAddress]),
  ([.text, .search, .email], [.username, .email]),
  ([.text, .search, .password], [.newPassword, .currentPassword, .oneTimeCode]),
  ([.text, .search, .url], [.url, .photo, .impp]),
  ([.text, .search, .tel], [.tel]),
  (
    [.text, .search, .number],
    [.ccExpMonth, .ccExpYear, .transactionAmount, .bdayDay, .bdayMonth, .bdayYear]
  ),
  ([.text, .search, .month], [.ccExp]),
  ([.text, .search, .date], [.bday]),
]

private func select(_ autocomplete: Autocomplete) -> Select {
  Select(
    autocomplete: autocomplete, aria: ARIA(label: "Value"), options: [Option(text: "a")])
}

private func textarea(_ autocomplete: Autocomplete) -> Textarea {
  Textarea(autocomplete: autocomplete, aria: ARIA(label: "Value"), text: "")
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

@Test func aFieldIsTakenByTheInputsOfItsControlGroupAlone() {
  #expect(Set(types.map(\.rawValue)).count == 22)
  #expect(Set(fields.flatMap(\.fields).map(\.rawValue)).count == 54)
  for (own, fields) in fields {
    for field in fields {
      let taken = types.filter { type in
        !refusals(input(.field(field), type: type)).contains { $0.contains("autocomplete") }
      }
      #expect(taken == types.filter { $0 == .hidden || own.contains($0) }, "\(field)")
    }
  }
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
  for field in fields.flatMap(\.fields) {
    let select = select(.field(field))
    #expect(select.check() == [])
    #expect(select.render().html.contains(" autocomplete=\"\(field.rawValue)\""))
    let textarea = textarea(.field(field, webauthn: true))
    #expect(textarea.check() == [])
    #expect(textarea.render().html.contains(" autocomplete=\"\(field.rawValue) webauthn\""))
  }
}

@Test func aFieldInappropriateForAnInputsTypeIsRefusedNamingTheTypesThatTakeIt() {
  #expect(
    refusals(input(.field(.email), type: .number)) == [
      "Input's autocomplete: .field(.email) on type: .number: HTML has that field in an Input of type .text, .search or .email, a Textarea or a Select: write it in one of those (type: .text with inputmode: .numeric keeps the keypad), or give the field that this control asks for; type: .hidden takes it too, for a value that the page gives and nobody types"
    ])
  #expect(
    refusals(input(.field(.ccNumber), type: .tel)) == [
      "Input's autocomplete: .field(.ccNumber) on type: .tel: HTML has that field in an Input of type .text or .search, a Textarea or a Select: write it in one of those (type: .text with inputmode: .tel keeps the keypad), or give the field that this control asks for; type: .hidden takes it too, for a value that the page gives and nobody types"
    ])
  #expect(
    refusals(input(.field(.streetAddress))) == [
      "Input's autocomplete: .field(.streetAddress) with no type:, which is .text: HTML has that field, of more than one line, in a Textarea or a Select: write a Textarea, or give .field(.addressLine1) in an Input of type .text, for the first line alone; type: .hidden takes it too, for a value that the page gives and nobody types"
    ])
  #expect(
    refusals(input(.field(.email), type: .week)) == [
      "Input's autocomplete: .field(.email) on type: .week: HTML has no field for an Input of that type: leave autocomplete: out"
    ])
}

/// Decision 70: a `Select` refuses `webauthn:`, so it is not named beside it.
@Test func aRefusedFieldWithWebauthnIsNotSentToASelect() {
  #expect(
    refusals(input(.field(.username, webauthn: true), type: .tel)) == [
      "Input's autocomplete: .field(.username) on type: .tel: HTML has that field in an Input of type .text, .search or .email, or a Textarea: write it in one of those (type: .text with inputmode: .tel keeps the keypad), or give the field that this control asks for; type: .hidden takes it too, for a value that the page gives and nobody types"
    ])
  #expect(
    refusals(input(.field(.streetAddress, webauthn: true))) == [
      "Input's autocomplete: .field(.streetAddress) with no type:, which is .text: HTML has that field, of more than one line, in a Textarea: write a Textarea, or give .field(.addressLine1) in an Input of type .text, for the first line alone; type: .hidden takes it too, for a value that the page gives and nobody types"
    ])
}

/// Each field on each type that it is refused on, with every control that the refusal says to write in its place.
@Test(arguments: [false, true]) func whatARefusedFieldIsToldToWritePasses(webauthn: Bool) throws {
  var followed = 0
  for field in fields.flatMap(\.fields) {
    let given = Autocomplete.field(field, webauthn: webauthn)
    for type in types {
      let refused = refusals(input(given, type: type)).filter { $0.contains(".field(") }
      guard let text = refused.first else { continue }
      #expect(refused.count == 1)
      followed += 1
      let fix = String(text.split(separator: ": HTML has ", maxSplits: 1)[1])
      var written: [any Flow]
      if fix.hasSuffix(": leave autocomplete: out") {
        #expect(!fix.contains("."), "names another control: \(text)")
        // An image button needs its address too.
        let address: URLValue? = type == .image ? "/go.png" : nil
        written = [Input(src: address, type: type, aria: ARIA(label: "Value"))]
      } else {
        #expect(fix.hasSuffix("; \(hiddenLast)"), "\(text)")
        #expect(fix.contains("a Select") != webauthn, "\(text)")
        written = [input(given, type: .hidden), textarea(given)]
        if !webauthn { written.append(select(given)) }
        let taking = inputTypes(namedBy: fix)
        #expect(taking.contains(.text), "\(text)")
        #expect(!taking.contains(.hidden), "\(text)")
        let isAddress = field == .streetAddress
        #expect(fix.contains(".field(.addressLine1) in an Input") == isAddress, "\(text)")
        let named = isAddress ? .field(.addressLine1, webauthn: webauthn) : given
        written += taking.map { input(named, type: $0) }
        let keypad: Inputmode? = type == .number ? .numeric : type == .tel ? .tel : nil
        let kept =
          isAddress ? nil : keypad.map { "(type: .text with inputmode: .\($0) keeps the keypad)" }
        #expect(fix.contains("inputmode") == (kept != nil), "\(text)")
        #expect(fix.contains(kept ?? ""), "\(text)")
        written.append(
          Input(autocomplete: named, type: .text, inputmode: keypad, aria: ARIA(label: "Value")))
      }
      #expect(Div(children: written).check().map(\.withValue) == [], "\(text)")
    }
  }
  #expect(followed > 900, "the refusals are not read")
}

/// The types of the Input that a refusal says to write.
private func inputTypes(namedBy fix: String) -> [InputType] {
  let named = fix.firstMatch(of: /an Input of type (\.[a-zA-Z]+(?:(?:, | or )\.[a-zA-Z]+)*)/)?
    .output.1
  let names = named?.replacing(" or ", with: ", ").split(separator: ", ") ?? []
  return types.filter { names.contains(".\($0)") }
}

private let hiddenLast =
  "type: .hidden takes it too, for a value that the page gives and nobody types"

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

/// What takes an `Autocomplete`.
private enum Taker {
  case inputElement(InputType?)
  case selectElement
  case textareaElement
  case kitRefusal

  func node(_ autocomplete: Autocomplete) -> any Flow {
    switch self {
    case .inputElement(let type): input(autocomplete, type: type)
    case .selectElement: select(autocomplete)
    case .textareaElement: textarea(autocomplete)
    case .kitRefusal: KitRefusal(refusing: autocomplete)
    }
  }
}

/// Decision 48: each refusal that an `Autocomplete` has, unnamed and named by a kit. The name stands in the place of
/// what the unnamed one begins with, and the rest is one text.
@Test(
  arguments: [
    (.off, .inputElement(.hidden), "Input's autocomplete: "),
    (.field(.email), .inputElement(.number), "Input's autocomplete: "),
    (.field(.streetAddress), .inputElement(nil), "Input's autocomplete: "),
    (.field(.username, webauthn: true), .selectElement, "Select's autocomplete: "),
    (.field(.email, section: "a b"), .textareaElement, "Autocomplete "),
    (.field(.name, contact: .work), .textareaElement, "Autocomplete"),
    (.field(.name, contact: .work), .kitRefusal, "Autocomplete"),
  ] as [(Autocomplete, Taker, String)])
private func anAutocompleteAKitNamesIsRefusedNamingItsParameterInPlaceOfTheElement(
  value: Autocomplete, taker: Taker, subject: String
) throws {
  let unnamed = refusals(Div(children: [taker.node(value)]))
  #expect(unnamed.count == 1)
  let rule = try #require(unnamed.first)
  #expect(rule.hasPrefix(subject), "\(rule)")
  let named = taker.node(
    value.named("Field autocomplete", fileID: "Pages/Jobs.swift", line: 12))
  let found = Div(children: [named]).check()
  #expect(found.count == 1)
  let text = try #require(found.first?.withValue)
  #expect(text.hasPrefix("Pages/Jobs.swift:12: "), "\(text)")
  #expect(text.hasSuffix(": Field autocomplete: " + rule.dropFirst(subject.count)), "\(text)")
}

@Test func aNamedAutocompleteWritesWhatItWroteAndIsRefusedForNothingMore() {
  let value = Autocomplete.field(.tel, section: "blue", address: .shipping, contact: .home)
  let named = input(value.named("Field autocomplete"), type: .tel)
  #expect(named.render().html == input(value, type: .tel).render().html)
  #expect(named.check() == [])
  #expect(Div(children: [KitRefusal(refusing: value.named("Field autocomplete"))]).check() == [])
}

/// Each value on each type, and on an `Input` with none: the question is answered as the init refuses. A `section:` and a
/// `contact:` that are wrong on every type are refused under other words, and the question leaves them out.
@Test func anAutocompleteIsAppropriateForTheInputsThatDoNotRefuseItForTheirType() {
  let all = fields.flatMap(\.fields)
  let values: [Autocomplete] =
    [.on, .off] + all.map { .field($0) } + all.map { .field($0, webauthn: true) }
    + all.map { .field($0, section: "a b", address: .billing, contact: .work) }
  var answers: [Bool: Int] = [:]
  for value in values {
    for type in [nil] + types.map(Optional.some) {
      let isRefused = refusals(input(value, type: type)).contains {
        $0.hasPrefix("Input's autocomplete: ")
      }
      let isAppropriate = value.isAppropriate(forInputOf: type)
      #expect(isAppropriate != isRefused, "\(value) on \(String(describing: type))")
      #expect(value.named("Field").isAppropriate(forInputOf: type) == isAppropriate)
      answers[isAppropriate, default: 0] += 1
    }
  }
  #expect(answers.count == 2, "\(answers)")
}

/// A kit's part whose fix of a field that HTML does not have for its type is another part of its own.
private struct NumberField: FlowPart {
  let autocomplete: Autocomplete

  var content: [any Flow] {
    let named = autocomplete.named("NumberField autocomplete")
    let label = ARIA(label: "Amount")
    return named.isAppropriate(forInputOf: .number)
      ? [Input(autocomplete: named, type: .number, aria: label)]
      : [
        KitRefusal("NumberField autocomplete is no number: write a TextField(digits: true)"),
        KitRefusal(refusing: named), Input(type: .number, aria: label),
      ]
  }
}

private let kitsOwn = "NumberField autocomplete is no number"
private let sections = "NumberField autocomplete: section: is not one word"
private let contacts = "NumberField autocomplete: .field("

@Test(
  arguments: [
    (.on, []), (.field(.bdayYear), []), (.field(.ccNumber), [kitsOwn]),
    (.field(.bdayYear, section: "a b"), [sections]),
    (.field(.bdayYear, contact: .home), [contacts]),
    (.field(.ccNumber, section: "a b", contact: .home), [kitsOwn, sections, contacts]),
  ] as [(Autocomplete, [String])])
func aPartThatAsksWhetherAnAutocompleteIsAppropriateHasOneRefusalOfEach(
  value: Autocomplete, want: [String]
) {
  let rules = Div(children: [NumberField(autocomplete: value)]).check().map(\.rule)
  #expect(rules.count == want.count, "\(rules)")
  #expect(zip(rules, want).allSatisfy { $0.hasPrefix($1) }, "\(rules)")
}

/// Decision 68: an enum's `init?(rawValue:)` is written by the generator, and knows each of its keywords by its bytes.
@Test func eachFieldIsMadeOfItsNameAndOfNoOther() {
  for field in fields.flatMap(\.fields) {
    #expect(AutofillField(rawValue: field.rawValue) == field)
    #expect(AutofillField(rawValue: field.rawValue + "\u{301}") == nil)
    #expect(AutofillField(rawValue: field.rawValue.uppercased()) == nil)
  }
}

/// Decision 45: what the refusal of a `String` given as `autocomplete:` says to write for a name made at run time.
@Test(arguments: [("email", #" autocomplete="email""#), ("emial", "")])
func aFieldNamedAtRunTimeIsWrittenAsItsRefusalSaysAndLeftOutWhereHTMLHasNone(
  text: String, attribute: String
) {
  let known = Textarea(autocomplete: AutofillField(rawValue: text).map { .field($0) }, text: "")
  #expect(known.render().html == "<textarea\(attribute)></textarea>")
  let given: String? = text
  let optional = Textarea(
    autocomplete: given.flatMap { AutofillField(rawValue: $0) }.map { .field($0) }, text: "")
  #expect(optional.render().html == known.render().html)
}
