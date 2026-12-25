internal import AttributeRules

/// A list even for one element, so a part chooses its elements at run time (decision 9).
public protocol FlowPart: Flow {
  var content: [any Flow] { get }
}

extension FlowPart {
  public func render(into writer: inout HTMLWriter) {
    writer.part(content, of: Self.self)
  }
}

public protocol PhrasingPart: Phrasing {
  var content: [any Phrasing] { get }
}

extension PhrasingPart {
  public func render(into writer: inout HTMLWriter) {
    writer.part(content, of: Self.self)
  }
}

/// Decision 53: a kit's own rule refused (44), standing in its part's content where the refusal is about. It writes
/// nothing; `check()` returns it on the element it stands in, at `fileID` and `line` (the site's, which the part
/// passes on). `message` is "<what is wrong>: <the fix>", as each of TypedHTML's, and holds no value a page's data
/// gave, as a server logs it (decision 61); `init(_:value:rule:)` takes such a value apart.
///
/// The place says too whether it is about a name: in a link or a button, or in the `Label` around a control or of its id,
/// `check()` does not refuse that element as well for having no accessible name (decision 42). So a kit whose own rule
/// refuses a label puts this inside the `Label`, in the label's place, and not beside it.
///
/// `init(refusing:)` refuses what the value's own init or `named(_:fileID:line:)` would where an element takes it,
/// for a value a part takes and writes into no element (a label used only some of the time): a value is otherwise
/// refused only where an element takes it. A value with nothing to refuse makes one that refuses nothing, and of one that an
/// element tells too, at the same line, the mistake is told once.
public struct KitRefusal: Phrasing {
  let refused: [InitRefusal]

  public init(_ message: String, fileID: StaticString = #fileID, line: UInt = #line) {
    refused = [
      InitRefusal(
        site: CallSite(fileID: fileID, line: line), text: RefusalText(Wording(code: message)))
    ]
  }

  /// Decision 61: a refusal naming a value a page's data gave, apart from the words, as TypedHTML's own: `subject`
  /// is what was refused and `rule` "<what is wrong>: <the fix>", which the library writes after it with ": ". So
  /// `KitRefusal("Card title", value: title, rule: "longer than a card shows: shorten it")` is `Card title: longer
  /// than …` in `description` and `Card title "…": longer than …` in `withValue`, and `Refusal.value` is `title`.
  public init(
    _ subject: String, value: String, rule: String, fileID: StaticString = #fileID,
    line: UInt = #line
  ) {
    refused = [
      InitRefusal(
        site: CallSite(fileID: fileID, line: line),
        text: RefusalText(Wording(code: subject), .escaped(value), ": \(code: rule)"))
    ]
  }

  public init(refusing value: Words, fileID: StaticString = #fileID, line: UInt = #line) {
    self.init(fileID: fileID, line: line) { value.check(into: &$0) }
  }

  public init(refusing value: ID, fileID: StaticString = #fileID, line: UInt = #line) {
    self.init(fileID: fileID, line: line) { value.check(into: &$0) }
  }

  public init(refusing value: Class, fileID: StaticString = #fileID, line: UInt = #line) {
    self.init(fileID: fileID, line: line) { value.check(into: &$0) }
  }

  public init(refusing value: FormName, fileID: StaticString = #fileID, line: UInt = #line) {
    self.init(fileID: fileID, line: line) { value.check(into: &$0) }
  }

  public init(refusing value: URLValue, fileID: StaticString = #fileID, line: UInt = #line) {
    self.init(fileID: fileID, line: line) { value.check(into: &$0) }
  }

  public init(refusing value: LanguageTag, fileID: StaticString = #fileID, line: UInt = #line) {
    self.init(fileID: fileID, line: line) { value.check(into: &$0) }
  }

  public init(refusing value: Alt, fileID: StaticString = #fileID, line: UInt = #line) {
    self.init(fileID: fileID, line: line) { value.check(into: &$0) }
  }

  /// What an `Hx`'s init, its values, `confirming` and `swappingOOB` refused, each at its own line and in its own words,
  /// under a name given by `named` too. What it asks of an element's id is refused by the element that takes it alone.
  public init(refusing value: Hx, fileID: StaticString = #fileID, line: UInt = #line) {
    self.init(fileID: fileID, line: line) { value.check(into: &$0) }
  }

  public init(refusing value: ARIA, fileID: StaticString = #fileID, line: UInt = #line) {
    self.init(fileID: fileID, line: line) { value.check(into: &$0) }
  }

  public init(refusing value: ButtonCommand, fileID: StaticString = #fileID, line: UInt = #line) {
    self.init(fileID: fileID, line: line) { value.check(into: &$0) }
  }

  /// What an `Autocomplete` is refused for on any control: the one that takes it judges its own type.
  public init(refusing value: Autocomplete, fileID: StaticString = #fileID, line: UInt = #line) {
    self.init(fileID: fileID, line: line) { value.check(into: &$0) }
  }

  public init(refusing value: Attribute, fileID: StaticString = #fileID, line: UInt = #line) {
    self.init(fileID: fileID, line: line) { $0.add(value.refused) }
  }

  public init(refusing value: DataAttribute, fileID: StaticString = #fileID, line: UInt = #line) {
    self.init(fileID: fileID, line: line) { $0.add(value.refused) }
  }

  private init(fileID: StaticString, line: UInt, check: (inout InitRefusals) -> Void) {
    var found = InitRefusals(CallSite(fileID: fileID, line: line))
    check(&found)
    refused = found.list
  }

  public func render(into writer: inout HTMLWriter) {
    writer.refuse(refused)
  }
}

extension KitRefusal: WalkedNode {
  var levels: Int { 0 }

  func walk(_ walker: inout PageWalker) {
    for each in refused {
      walker.refuse(each)
    }
  }
}
