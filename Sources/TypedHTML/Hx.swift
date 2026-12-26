internal import AttributeRules

/// htmx 2.0.11, pinned in spec/htmx/ (decision 27). What `Hx` lacks (`hx-ext`, `hx-inherit`) goes through
/// `attributes:`.
public struct Hx: Sendable {
  let storage: Storage

  /// Refuses what htmx would read otherwise than it is given (decision 27), among it a `.css` that is one id.
  public init(
    request: HxRequest? = nil,
    target: HxSelector? = nil,
    swap: HxSwap? = nil,
    trigger: [HxTrigger] = [],
    select: CSSSelector? = nil,
    vals: [String: String] = [:],
    confirm: Words? = nil,
    indicator: [HxSelector] = [],
    pushURL: HxPushURL? = nil,
    boost: Bool? = nil,
    disabledElt: [HxSelector] = [],
    include: [HxSelector] = [],
    params: HxParams? = nil,
    headers: [String: String] = [:],
    sync: HxSync? = nil,
    swapOOB: HxSwapOOB? = nil,
    disinherit: HxDisinherit? = nil,
    preserve: Bool = false,
    fileID: StaticString = #fileID,
    line: UInt = #line
  ) {
    var found = InitRefusals(CallSite(fileID: fileID, line: line))
    found.require(
      target != .inherit && sync?.element != .inherit,
      "Hx: .inherit names what an ancestor's list names, so it stands only in include, indicator or disabledElt"
    )
    // Decision 53: each as it is written, without what is refused.
    let target = target.map { writtenAlone($0, into: &found) }
    let sync = sync.map { $0.written(into: &found) }
    let indicator = written(indicator, of: "indicator", into: &found)
    let disabledElt = written(disabledElt, of: "disabledElt", into: &found)
    let include = written(include, of: "include", into: &found)
    request?.check(into: &found)
    pushURL?.check(into: &found)
    let refusedBeforeSelect = found.list.count
    select?.check(into: &found)
    let isSelectRefused = found.list.count > refusedBeforeSelect
    let refusedBeforeParams = found.list.count
    params?.check(into: &found)
    let isParamsRefused = found.list.count > refusedBeforeParams
    let swapOOB = swapOOB.map { $0.written(into: &found) }
    if let confirm {
      var asked = InitRefusals(CallSite(fileID: fileID, line: line, naming: "Hx confirm"))
      confirm.checkQuestion(into: &asked)
      found.add(asked.list)
    }
    found.add((swap.map { [$0] } ?? []).flatMap(\.refused) + trigger.flatMap(\.refused))
    disinherit?.check(into: &found)
    storage = Storage(
      request: request,
      target: target,
      swap: swap,
      trigger: trigger,
      select: isSelectRefused ? findsNothing : select,
      vals: vals,
      confirm: confirm?.questionText,
      indicator: indicator,
      pushURL: pushURL,
      boost: boost,
      disabledElt: disabledElt,
      include: include,
      // Decision 53: htmx would send a parameter that the list, read otherwise, leaves out.
      params: isParamsRefused ? .noParams : params,
      headers: headers,
      sync: sync,
      swapOOB: swapOOB,
      disinherit: disinherit,
      preserve: preserve,
      loss: nil,
      site: nil,
      refused: found.list)
  }

  /// Decision 51: this `Hx` asking `question` before its request, for a kit's part that holds the question. Refuses
  /// at `fileID` and `line` (the site's, which the part passes on) words that are empty or whitespace, and an `Hx`
  /// that already asks, whose question this one replaces (53).
  public func confirming(
    _ question: Words, fileID: StaticString = #fileID, line: UInt = #line
  ) -> Hx {
    let site = CallSite(fileID: fileID, line: line)
    var found = InitRefusals(site)
    question.checkQuestion(into: &found)
    if storage.confirm != nil {
      found.refuse(
        RefusalText(
          "Hx confirming", .argument(question.text),
          ": this Hx already asks a question: give the question once, and leave confirm: out of the Hx"
        ), at: site, of: storage.origin)
    }
    return Hx(storage: storage.confirming(question.questionText, refused: found.list))
  }

  /// Decision 51: this `Hx` swapped out of band by `swap`, for a kit's part handed out for a reply. Refuses at
  /// `fileID` and `line` (the site's, which the part passes on) what the init refuses of a `swapOOB:`, an `Hx` that
  /// already has one, whose swap this one replaces (53), and a swap by the element's own id that loses the element that
  /// this `Hx` keeps, for which `preserve: true` is left out (69). The last is told under the name that `named` gives,
  /// before this call or after it.
  public func swappingOOB(
    _ swap: HxSwapOOB, fileID: StaticString = #fileID, line: UInt = #line
  ) -> Hx {
    let site = CallSite(fileID: fileID, line: line)
    var found = InitRefusals(site)
    let swap = swap.written(into: &found)
    if storage.swapOOB != nil {
      found.refuse(
        RefusalText(
          "Hx swappingOOB: this Hx already gives a swap out of band: give the swap once, and leave swapOOB: out of the Hx"
        ), at: site, of: storage.origin)
    }
    return Hx(
      storage: storage.swappingOOB(
        swap, loss: lossOfKeptElement(by: swap).map { KeptElementLoss(rule: $0, site: site) },
        refused: found.list))
  }

  /// Decision 69: how `swap`, which a part adds, loses the element that this `Hx` keeps, and the fix for who called the
  /// part. Nil where it keeps none, or where the swap is by a selector: that hangs on the element's id (`checkPreserve`).
  private func lossOfKeptElement(by swap: HxSwapOOB) -> Wording? {
    guard storage.preserve else { return nil }
    switch swap.styleByOwnID {
    case .outerHTML:
      return
        "preserve: true in the Hx given has htmx keep the page's element, and the part that takes this Hx is swapped out of band into that element's place, by which htmx loses both: leave preserve: true out of the Hx given for the reply, and the part replaces the page's element, or leave the swapped part out of the reply, and the page's element stays"
    case .delete:
      return
        "preserve: true in the Hx given has htmx keep the page's element, and the part that takes this Hx is swapped out of band to delete that element, which htmx does: leave preserve: true out of the Hx given for the reply, and the part deletes the page's element, or leave the swapped part out of the reply, and the page's element stays"
    default: return nil
    }
  }

  /// Decision 48: this `Hx`, refused under `name` (a kit's part and parameter, as "ConsoleTableBody hx") at `fileID` and
  /// `line` (the site's, which the part passes on) for what it asks of the element that takes it: an id, and with
  /// `preserve: true` no swap that loses the element. The name stands in the place of the element's, as "Tbody's hx",
  /// which the page never wrote. What this `Hx`'s init and its values refused keeps its own line and words.
  public func named(_ name: String, fileID: StaticString = #fileID, line: UInt = #line) -> Hx {
    Hx(storage: storage.named(CallSite(fileID: fileID, line: line, naming: name)))
  }

  private init(storage: Storage) {
    self.storage = storage
  }

  /// Decision 53: what this `Hx`'s init, its values and the calls on it refused, which the element taking it keeps.
  func check(into found: inout InitRefusals) {
    found.add(storage.refused)
    if let loss = storage.loss {
      found.refuse(
        RefusalText("\(unlessNamed("Hx swappingOOB: "))\(loss.rule)"),
        at: CallSite(
          fileID: loss.site.fileID, line: loss.site.line, naming: storage.site?.naming),
        of: storage.origin)
    }
  }

  /// What this `Hx` asks of the id of the element that takes it. `element` is the type's name.
  func checkOwnID(_ id: ID?, element: StaticString, into found: inout InitRefusals) {
    checkSwapOOB(id: id, element: element, into: &found)
    checkPreserve(id: id, element: element, into: &found)
  }

  /// Decision 69: htmx keeps the page's element of the id that the reply's has, and finds its place again by "#" and that
  /// id, unescaped.
  private func checkPreserve(id: ID?, element: StaticString, into found: inout InitRefusals) {
    guard storage.preserve else { return }
    guard let id else {
      return found.refuse(
        "\(unlessNamed("\(element)'s hx gives "))preserve: true with no id: htmx keeps the page's element of the id that the reply's has, and keeps nothing without one: give \(taker(element)) its id:, the same in the page and in the reply",
        of: storage.origin
      )
    }
    // A refused id has its own refusal, and so has one made of it.
    if !id.isRefused, !isCSSIdentifier(id.value) {
      // The id is at fault, so one that a kit named is refused under that name (48), with no element of the kit's.
      found.refuse(
        id.origin?.site == nil ? "\(element)'s id" : "ID", .quoted(id.value),
        " stands beside hx: Hx(preserve: true), and CSS takes it for no name: htmx looks by \"#\" and the id as it is for the place of the element it keeps, finds none or another, and leaves the kept one after the page's body, where each later swap fails too: give an id of letters, digits, \"-\" and \"_\" that begins with a letter, as \"player-1\", the same in the page and in the reply; an id made of a row's key is (\"player-\" as ID).extended(byKey: key)",
        of: id.origin
      )
    }
    switch storage.swapOOB?.styleAtElement(of: id) {
    case .outerHTML:
      found.refuse(
        "\(unlessNamed("\(element)'s hx gives "))both preserve: true, by which htmx keeps the page's element of this id, and a swap out of band that puts this one in its place, and htmx then loses both: leave preserve: out to replace the page's; to keep the page's where it stands, leave this whole element out of the reply; only where it stands inside what the reply swaps in, leave out the swap alone, swapOOB: or the one that a kit's part adds",
        of: storage.origin
      )
    case .delete:
      found.refuse(
        "\(unlessNamed("\(element)'s hx gives "))both preserve: true, by which htmx keeps the page's element of this id, and a swap out of band that deletes it, and htmx deletes it: leave preserve: out to delete it, or leave this whole element out of the reply to keep it",
        of: storage.origin
      )
    default: break
    }
  }

  /// Decision 49: an element swapped out of band by its own id has one.
  private func checkSwapOOB(id: ID?, element: StaticString, into found: inout InitRefusals) {
    guard id == nil, let swapOOB = storage.swapOOB, let spelling = swapOOB.spellingByOwnID else {
      return
    }
    found.refuse(
      "\(unlessNamed("\(element)'s hx gives "))swapOOB: \(code: spelling) with no id: htmx swaps it for the element of the same id, and swaps nothing without one: give \(taker(element)) its id:, or name the element to swap with .bySelector",
      of: storage.origin
    )
  }

  /// `subject` where no kit named this `Hx`, whose name is written there otherwise.
  private func unlessNamed(_ subject: Wording) -> Wording {
    storage.site == nil ? subject : ""
  }

  /// What a fix calls the element that takes this `Hx`: where a kit named the `Hx`, the page never wrote an `element`.
  private func taker(_ element: StaticString) -> StaticString {
    storage.site == nil ? element : "the element"
  }

  /// `ownID` is that of the element that takes this `Hx`.
  func render<Writer: AttributeWriter & ~Copyable>(ownID: ID?, into writer: inout Writer) {
    storage.render(ownID: ownID, into: &writer)
  }

  /// Decision 69: a swap that `swappingOOB` was given and that loses the element kept. Told where the `Hx` is taken, as a
  /// kit may name the `Hx` after that call (48).
  struct KeptElementLoss {
    let rule: Wording
    /// The call's.
    let site: CallSite
  }

  /// Decision 31.
  final class Storage: ValueOrigin {
    let request: HxRequest?
    let target: HxSelector?
    let swap: HxSwap?
    let trigger: [HxTrigger]
    let select: CSSSelector?
    let vals: [String: String]
    let confirm: String?
    let indicator: [HxSelector]
    let pushURL: HxPushURL?
    let boost: Bool?
    let disabledElt: [HxSelector]
    let include: [HxSelector]
    let params: HxParams?
    let headers: [String: String]
    let sync: HxSync?
    let swapOOB: HxSwapOOB?
    let disinherit: HxDisinherit?
    let preserve: Bool
    let loss: KeptElementLoss?
    /// Decision 48: where a kit named it, and as what.
    let site: CallSite?
    /// Decision 53.
    let refused: [InitRefusal]
    /// The one that this was copied from with an attribute changed (51), under the same name.
    private let copied: Storage?

    /// By which what an element refuses of this `Hx` is one mistake for all that take it, and what was made of it (53).
    var origin: Storage { copied ?? self }

    init(
      request: HxRequest?,
      target: HxSelector?,
      swap: HxSwap?,
      trigger: [HxTrigger],
      select: CSSSelector?,
      vals: [String: String],
      confirm: String?,
      indicator: [HxSelector],
      pushURL: HxPushURL?,
      boost: Bool?,
      disabledElt: [HxSelector],
      include: [HxSelector],
      params: HxParams?,
      headers: [String: String],
      sync: HxSync?,
      swapOOB: HxSwapOOB?,
      disinherit: HxDisinherit?,
      preserve: Bool,
      loss: KeptElementLoss?,
      site: CallSite?,
      refused: [InitRefusal],
      copied: Storage? = nil
    ) {
      self.request = request
      self.target = target
      self.swap = swap
      self.trigger = trigger
      self.select = select
      self.vals = vals
      self.confirm = confirm
      self.indicator = indicator
      self.pushURL = pushURL
      self.boost = boost
      self.disabledElt = disabledElt
      self.include = include
      self.params = params
      self.headers = headers
      self.sync = sync
      self.swapOOB = swapOOB
      self.disinherit = disinherit
      self.preserve = preserve
      self.loss = loss
      self.site = site
      self.refused = refused
      self.copied = copied
    }

    func confirming(_ question: String, refused: [InitRefusal]) -> Storage {
      copy(
        confirm: question, swapOOB: swapOOB, preserve: preserve, loss: loss, site: site,
        copied: origin, addingRefused: refused)
    }

    /// Without `preserve:` where `swap` loses what it keeps (53).
    func swappingOOB(
      _ swap: HxSwapOOB, loss: KeptElementLoss?, refused: [InitRefusal]
    ) -> Storage {
      copy(
        confirm: confirm, swapOOB: swap, preserve: preserve && loss == nil,
        loss: self.loss ?? loss, site: site, copied: origin, addingRefused: refused)
    }

    /// Another value from then on, as each that a kit names.
    func named(_ site: CallSite) -> Storage {
      copy(
        confirm: confirm, swapOOB: swapOOB, preserve: preserve, loss: loss, site: site,
        copied: nil, addingRefused: [])
    }

    /// The parameters are the fields that decision 51's operations and `named` change, with no default: each gives its own
    /// new value, and the other fields as they stand.
    private func copy(
      confirm: String?, swapOOB: HxSwapOOB?, preserve: Bool, loss: KeptElementLoss?,
      site: CallSite?, copied: Storage?, addingRefused refused: [InitRefusal]
    ) -> Storage {
      Storage(
        request: request,
        target: target,
        swap: swap,
        trigger: trigger,
        select: select,
        vals: vals,
        confirm: confirm,
        indicator: indicator,
        pushURL: pushURL,
        boost: boost,
        disabledElt: disabledElt,
        include: include,
        params: params,
        headers: headers,
        sync: sync,
        swapOOB: swapOOB,
        disinherit: disinherit,
        preserve: preserve,
        loss: loss,
        site: site,
        refused: self.refused + refused,
        copied: copied)
    }

    func render<Writer: AttributeWriter & ~Copyable>(ownID: ID?, into writer: inout Writer) {
      request?.render(into: &writer)
      writer.attribute(HxAttribute.target.name, target?.text)
      writer.namedIDs(HxAttribute.target.name, target.map { $0.ids } ?? [])
      writer.attribute(HxAttribute.swap.name, swap?.text)
      writer.attribute(
        HxAttribute.trigger.name,
        trigger.allSatisfy(\.text.isEmpty)
          ? nil : trigger.map(\.text).filter { !$0.isEmpty }.joined(separator: ", "))
      writer.namedIDs(HxAttribute.trigger.name, trigger.flatMap(\.ids))
      writer.attribute(HxAttribute.select.name, select?.value)
      writer.attribute(HxAttribute.vals.name, vals.isEmpty ? nil : json(vals))
      writer.attribute(HxAttribute.confirm.name, confirm)
      writer.attribute(HxAttribute.indicator.name, commaSeparated(indicator))
      writer.namedIDs(HxAttribute.indicator.name, indicator.flatMap(\.ids))
      writer.attribute(HxAttribute.pushURL.name, pushURL?.text)
      writer.keywordPair(HxAttribute.boost.name, boost, on: "true", off: "false")
      writer.attribute(HxAttribute.disabledElt.name, commaSeparated(disabledElt))
      writer.namedIDs(HxAttribute.disabledElt.name, disabledElt.flatMap(\.ids))
      writer.attribute(HxAttribute.include.name, commaSeparated(include))
      writer.namedIDs(HxAttribute.include.name, include.flatMap(\.ids))
      writer.attribute(HxAttribute.params.name, params?.text)
      writer.attribute(HxAttribute.headers.name, headers.isEmpty ? nil : json(headers))
      writer.attribute(HxAttribute.sync.name, sync?.text)
      writer.namedIDs(HxAttribute.sync.name, sync.map { $0.element.ids } ?? [])
      writer.attribute(HxAttribute.swapOOB.name, swapOOB?.text(ownID: ownID))
      writer.attribute(HxAttribute.disinherit.name, disinherit?.text)
      writer.attribute(HxAttribute.preserve.name, isPreserved(ownID: ownID) ? "true" : nil)
    }

    /// Decision 69. Whether `hx-preserve` is written: one that `checkOwnID` refuses is not (53).
    private func isPreserved(ownID: ID?) -> Bool {
      guard preserve, let ownID, isCSSIdentifier(ownID.value) else { return false }
      let style = swapOOB?.styleAtElement(of: ownID)
      return style != .outerHTML && style != .delete
    }

    private func commaSeparated(_ selectors: [HxSelector]) -> String? {
      selectors.isEmpty ? nil : selectors.map(\.text).joined(separator: ", ")
    }
  }
}

extension Words {
  fileprivate func checkQuestion(into found: inout InitRefusals) {
    check(into: &found)
    if let refusal = hxQuestionRefusal(text) { found.refuse(refusal, of: origin) }
  }

  /// Decision 53: a refused question is asked, as the request would be sent without. An empty one and "unset" are none to
  /// htmx, and are with a space after them, which a dialog does not show.
  fileprivate var questionText: String {
    text.isEmpty || hxQuestionRefusal(text) != nil ? text + " " : text
  }
}

public enum HxRequest: Sendable {
  case get(URLValue)
  case post(URLValue)
  case put(URLValue)
  case patch(URLValue)
  case delete(URLValue)

  private var parts: (attribute: HxAttribute, url: URLValue) {
    switch self {
    case .get(let url): (.get, url)
    case .post(let url): (.post, url)
    case .put(let url): (.put, url)
    case .patch(let url): (.patch, url)
    case .delete(let url): (.delete, url)
    }
  }

  func check(into found: inout InitRefusals) {
    parts.url.check(into: &found)
  }

  func render<Writer: AttributeWriter & ~Copyable>(into writer: inout Writer) {
    let (attribute, url) = parts
    writer.url(attribute.name, url)
  }
}

public struct CSSSelector: Hashable, Sendable, ExpressibleByStringInterpolation {
  let value: String

  public static func == (left: CSSSelector, right: CSSSelector) -> Bool {
    ByteText(left.value) == ByteText(right.value)
  }

  public func hash(into hasher: inout Hasher) {
    hasher.combine(ByteText(value))
  }

  @_disfavoredOverload
  public init(stringLiteral value: String) {
    self.value = value
  }

  /// Decision 50.
  @available(
    *, unavailable,
    message: "a CSSSelector is a literal: write \"\\(text)\" for a selector made at run time"
  )
  public init(_ text: String) {
    value = text
  }

  /// Decision 50.
  @available(
    *, deprecated,
    message: "a CSSSelector is a literal: write \"\\(text)\" for a selector made at run time"
  )
  public init(stringLiteral text: some StringProtocol) {
    value = String(text)
  }

  func check(into found: inout InitRefusals) {
    found.require(
      namesElements, "CSSSelector",
      .quoted(value),
      ": give the selector, as in \"tr\"")
    found.require(
      !holdsHtmxsMarks, "CSSSelector", .quoted(value),
      ": give the CSS alone, as in \"form,fieldset\": the \"<\" before a selector and the \"/>\" after it are htmx's marks, which are written for you where the selector needs them"
    )
  }

  public init(stringInterpolation: DefaultStringInterpolation) {
    value = String(stringInterpolation: stringInterpolation)
  }

  /// Not blank, and not an id's "#" with no id.
  private var namesElements: Bool {
    let words = htmxWords(value)
    return words.count > 1 || words.first.map { !$0.hasBytes(of: "#") } ?? false
  }

  /// A selector that is `#id` alone: an element an `ID` names (decision 6).
  var namesOneID: Bool {
    value.unicodeScalars.first == "#" && value.utf8.count > 1
      && !value.unicodeScalars.contains(where: isHtmxSpace)
      && value.utf8.dropFirst().allSatisfy { $0 >= 0x80 || isCSSNameByte($0) }
  }
}

/// A selector as a trigger modifier's value, parenthesized where it holds whitespace (hx-trigger.html: "from:(form
/// input) or from:closest (form input)") or a comma, which separates triggers.
func modifierText(_ selector: String) -> String {
  needsParentheses(selector) ? "(\(selector))" : selector
}

private func needsParentheses(_ selector: String) -> Bool {
  selector.unicodeScalars.contains { isHtmxSpace($0) || $0 == "," }
}

/// Refuses a selector that htmx 2.0.11 would not read to its end, so that what it reads next is the trigger's own words
/// and never the selector's: its text may be a page's data, and a trigger of its own there has a filter that runs as
/// script. What stands before it in the list ends too: an event's name (`HxEvent.check`), a sibling in `from:`, a filter
/// and `raw`'s text (58). Judged by scalar, as `HxEvent.custom`'s name is.
private func checkModifier(_ selector: String, into found: inout InitRefusals) {
  let scalars = selector.unicodeScalars
  func refuse(_ fix: Wording) {
    found.refuse("HxTrigger selector", .quoted(selector), fix)
  }
  if let first = scalars.first, ["(", "{", "\"", "'"].contains(first) {
    refuse(
      ": begin it with an element's name, a class or an attribute selector: one that begins with \"(\" or \"{\", or with a string that holds either, htmx reads to its first \")\" or \"}\""
    )
  } else if !endsItsStrings(selector) {
    refuse(
      ": htmx starts a string at a \"/\" outside quotes and at a quote with no partner, and reads what follows as its text: name the elements by a class, or by an attribute selector with its value in quotes, such as [id=\"a/b\"]"
    )
  } else if needsParentheses(selector) && scalars.contains(where: { $0 == ")" || $0 == "}" }) {
    refuse(": \(parenthesizedSelectorRule)")
  }
}

/// Whether each string htmx's `tokenizeString` starts in the selector ends in it: a quote's at its next, but one after a
/// "\\". A "/" starts one too, and none that a selector holds outside quotes is CSS's but an escaped one (`a\/b`), so it
/// is never let start one.
private func endsItsStrings(_ selector: String) -> Bool {
  var quote: Unicode.Scalar?
  var isEscaped = false
  for scalar in selector.unicodeScalars {
    guard let open = quote else {
      if scalar == "/" { return false }
      if scalar == "\"" || scalar == "'" { quote = scalar }
      continue
    }
    if isEscaped {
      isEscaped = false
    } else if scalar == "\\" {
      isEscaped = true
    } else if scalar == open {
      quote = nil
    }
  }
  return quote == nil
}

/// Decision 53: CSS that finds nothing, written where every selector of an attribute is refused.
private let findsNothing: CSSSelector = ":not(*)"

/// A selector that is the whole of its attribute.
private func writtenAlone(_ item: HxSelector, into found: inout InitRefusals) -> HxSelector {
  isRead(item, isLast: true, into: &found) && item != .inherit ? item : .css(findsNothing)
}

/// The items of one attribute without those refused. findAttributeTargets of htmx 2.0.11 compares the whole value with
/// "this", and looks for "inherit" in the whole of it.
private func written(
  _ list: [HxSelector], of label: StaticString, into found: inout InitRefusals
) -> [HxSelector] {
  let holdsThis = list.count > 1 && list.contains(.this)
  found.require(
    !holdsThis,
    "Hx \(label): htmx takes .this alone, not in a list: give it alone or name the element")
  var kept: [HxSelector] = []
  for (index, item) in list.enumerated() {
    var isKept = isRead(item, isLast: index == list.count - 1, into: &found)
    if let selector = item.css, holdsInherit(selector.value), !selector.holdsHtmxsMarks {
      isKept = false
      found.refuse(
        item.subject, .argument(selector.value),
        ##" holds the word inherit between two commas, for which htmx adds what an ancestor's \##(label) names: give .inherit as an item of the list where that is meant, or, in a string, write a comma beside the word as CSS's escape, as in .css(#"[title='a\00002cinherit,b']"#) for the title "a,inherit,b""##
      )
    }
    if isKept && !(holdsThis && item == .this) { kept.append(item) }
  }
  return kept.isEmpty && !list.isEmpty ? [.css(findsNothing)] : kept
}

/// Checks an item of an attribute's value. False where htmx would read it otherwise than it is given: where it splits it,
/// or takes it together with the one after it, too.
private func isRead(_ item: HxSelector, isLast: Bool, into found: inout InitRefusals) -> Bool {
  let isRead = item.check(in: .attribute, into: &found)
  guard let selector = item.css, !selector.holdsHtmxsMarks, !isOneItem(item.text, isLast: isLast)
  else { return isRead }
  found.refuse(item.subject, .argument(selector.value), marksInAnHxSelector)
  return false
}

/// htmx's extended CSS selector.
public enum HxSelector: Hashable, Sendable {
  case this
  case id(ID)
  case css(CSSSelector)
  case closest(CSSSelector)
  case find(CSSSelector)
  case next(CSSSelector)
  case previous(CSSSelector)
  /// htmx's bare `next`: Swift allows no `case next` beside `case next(_:)`.
  case nextSibling
  case previousSibling
  /// Merged with the list it stands in.
  case inherit

  /// As every attribute but hx-trigger writes it.
  var text: String {
    let (keyword, selector) = parts
    return keyword + (selector.map(markedForHtmx) ?? "")
  }

  /// In a trigger's `from:`.
  var triggerText: String {
    let (keyword, selector) = parts
    return keyword + (selector.map(modifierText) ?? "")
  }

  var ids: [ID] {
    if case .id(let id) = self { [id] } else { [] }
  }

  /// htmx's word, with the space after it where a selector follows, and that selector.
  var parts: (keyword: String, selector: String?) {
    switch self {
    case .this: ("this", nil)
    case .id(let id): ("", "#" + cssIdentifier(id.value))
    case .css(let selector): ("", selector.value)
    case .closest(let selector): ("closest ", selector.value)
    case .find(let selector): ("find ", selector.value)
    case .next(let selector): ("next ", selector.value)
    case .previous(let selector): ("previous ", selector.value)
    case .nextSibling: ("next", nil)
    case .previousSibling: ("previous", nil)
    case .inherit: ("inherit", nil)
    }
  }

  /// The site's own text, which is no id's.
  var css: CSSSelector? {
    switch self {
    case .css(let selector), .closest(let selector), .find(let selector), .next(let selector),
      .previous(let selector):
      selector
    case .this, .id, .nextSibling, .previousSibling, .inherit: nil
    }
  }

  /// What a refusal of `css` begins with.
  var subject: Wording {
    let (keyword, _) = parts
    return "HxSelector.\(code: keyword.isEmpty ? "css" : String(keyword.dropLast()))"
  }

  /// False where htmx would read it otherwise than it is given. It finds the element of an id that is refused, but of a
  /// blank one, and of a `.css` that names one id.
  @discardableResult
  func check(in place: HxSelectorPlace, into found: inout InitRefusals) -> Bool {
    let refusedBefore = found.list.count
    switch self {
    case .id(let id):
      id.check(into: &found)
      return !id.value.isEmpty
    case .closest(let selector), .find(let selector), .next(let selector), .previous(let selector):
      selector.check(into: &found)
    case .css(let selector):
      selector.check(into: &found)
      if !selector.holdsHtmxsMarks, let refusal = selector.keywordRefusal(in: place) {
        found.refuse(subject, .argument(selector.value), refusal)
      }
    case .this, .nextSibling, .previousSibling, .inherit: break
    }
    if place == .triggerSource { checkPieces(into: &found) }
    let isRead = found.list.count == refusedBefore
    if case .css(let selector) = self, selector.namesOneID {
      found.refuse(
        subject, .argument(selector.value),
        " names one id: use .id with that id, the ID the element's id takes")
    }
    return isRead
  }

  /// In a trigger's `from:`, where no mark holds a comma from splitting it.
  private func checkPieces(into found: inout InitRefusals) {
    guard let selector = css, !selector.holdsHtmxsMarks else { return }
    let (keyword, _) = parts
    if keyword.isEmpty {
      guard selector.changesWhereHtmxSplitsIt else { return }
      found.refuse(
        subject, .argument(selector.value),
        " in from: is split by htmx at its commas, one in brackets or in a string too, and a piece of it is then read as another: give each selector an HxTrigger of its own, or, \(anEscapedComma)"
      )
    } else if selector.htmxPieces.count > 1 {
      found.refuse(
        subject, .argument(selector.value),
        " in from: is split by htmx at its commas, one in brackets or in a string too, and what follows one is read without \(code: String(keyword.dropLast())): name the elements by a class, or, \(anEscapedComma)"
      )
    }
  }
}

private let anEscapedComma: Wording =
  ##"where the comma stands in a string or a name, write it as CSS's escape, as in .css(#"[title='a\00002c\000020b']"#) for the title "a, b" and .css(#".a\00002c  b"#), with two spaces, for a b in an element of the class "a,""##

public struct HxSwap: Sendable {
  let text: String
  /// Decision 53.
  let refused: [InitRefusal]

  public init(
    _ style: HxSwapStyle,
    transition: Bool? = nil,
    swapDelay: Duration? = nil,
    settleDelay: Duration? = nil,
    ignoreTitle: Bool? = nil,
    scroll: HxScroll? = nil,
    show: HxShow? = nil,
    focusScroll: Bool? = nil,
    fileID: StaticString = #fileID,
    line: UInt = #line
  ) {
    var found = InitRefusals(CallSite(fileID: fileID, line: line))
    var words = [style.rawValue]
    if let transition { words.append("transition:\(transition)") }
    if let swapDelay, let delay = timing(swapDelay, into: &found) { words.append("swap:" + delay) }
    if let settleDelay, let delay = timing(settleDelay, into: &found) {
      words.append("settle:" + delay)
    }
    if let ignoreTitle { words.append("ignoreTitle:\(ignoreTitle)") }
    if let scroll,
      isRead(
        scroll.selector, of: "scroll:",
        window:
          ", and scroll: moves no window: leave scroll: out, and write show: .windowTop or show: .windowBottom",
        into: &found)
    {
      words.append("scroll:" + scroll.text)
    }
    if let show,
      isRead(
        show.selector, of: "show:", window: ": use .windowTop or .windowBottom", into: &found)
    {
      words.append("show:" + show.text)
    }
    if let focusScroll { words.append("focus-scroll:\(focusScroll)") }
    text = words.joined(separator: " ")
    refused = found.list
  }
}

/// Checks the selector of a modifier. False when it is refused, and the modifier left out (decision 53): htmx 2.0.11
/// splits `hx-swap` at whitespace and reads what follows it in a selector as a modifier it does not know, so it scrolls
/// to nothing; at a lone "#" its querySelectorAll throws. `window` is the fix for a selector that is htmx's word.
private func isRead(
  _ selector: CSSSelector?, of modifier: StaticString, window: Wording,
  into found: inout InitRefusals
) -> Bool {
  guard let selector else { return true }
  guard !selector.value.unicodeScalars.contains(where: isHtmxSpace) else {
    found.refuse(
      "HxSwap \(modifier) selector", .quoted(selector.value),
      ": htmx splits hx-swap at each space: give a selector holding none, such as the element's id (\"#results\"), a class or \"main>form\""
    )
    return false
  }
  let refusedBefore = found.list.count
  selector.checkInSwap("HxSwap \(modifier) selector", window: window, into: &found)
  return found.list.count == refusedBefore
}

/// `none` is `noSwap` (decision 26).
public enum HxSwapStyle: String, Sendable {
  case innerHTML
  case outerHTML
  case textContent
  case beforebegin
  case afterbegin
  case beforeend
  case afterend
  case delete
  case noSwap = "none"
}

/// Sets how far an element is scrolled: the one swapped in, or the one that the selector finds.
public enum HxScroll: Sendable {
  case top
  case bottom
  case topOf(CSSSelector)
  case bottomOf(CSSSelector)

  @available(
    *, unavailable,
    message: "htmx's scroll: moves no window: leave scroll: out, and write show: .windowTop"
  )
  public static var windowTop: HxScroll { fatalError("unavailable") }

  @available(
    *, unavailable,
    message: "htmx's scroll: moves no window: leave scroll: out, and write show: .windowBottom"
  )
  public static var windowBottom: HxScroll { fatalError("unavailable") }

  @available(
    *, unavailable,
    message:
      "scroll:none does nothing in htmx: leave scroll: out, or, to turn off the show:top of a boosted link or form, write show: .noScroll"
  )
  public static var noScroll: HxScroll { fatalError("unavailable") }

  var text: String {
    switch self {
    case .top: "top"
    case .bottom: "bottom"
    case .topOf(let selector): markedForHtmx(selector.value) + ":top"
    case .bottomOf(let selector): markedForHtmx(selector.value) + ":bottom"
    }
  }

  var selector: CSSSelector? {
    switch self {
    case .topOf(let selector), .bottomOf(let selector): selector
    case .top, .bottom: nil
    }
  }
}

/// Brings an element into view: the one swapped in, the one that the selector finds, or, for the window's top and bottom,
/// the page's body. `none` is `noScroll` (decision 26); it turns off the `show:top` a boosted link or form has.
public enum HxShow: Sendable {
  case top
  case bottom
  case topOf(CSSSelector)
  case bottomOf(CSSSelector)
  case windowTop
  case windowBottom
  case noScroll

  var text: String {
    switch self {
    case .top: "top"
    case .bottom: "bottom"
    case .topOf(let selector): markedForHtmx(selector.value) + ":top"
    case .bottomOf(let selector): markedForHtmx(selector.value) + ":bottom"
    case .windowTop: "window:top"
    case .windowBottom: "window:bottom"
    case .noScroll: "none"
    }
  }

  var selector: CSSSelector? {
    switch self {
    case .topOf(let selector), .bottomOf(let selector): selector
    case .top, .bottom, .windowTop, .windowBottom, .noScroll: nil
    }
  }
}

public struct HxTrigger: Sendable {
  let text: String
  let ids: [ID]
  /// Decision 53.
  let refused: [InitRefusal]

  /// Decision 58: `filter` is htmx's event filter (`input[this.value!=='']`), JavaScript htmx runs on each event, so it
  /// is a literal: no text from a page's data can reach it.
  public init(
    _ event: HxEvent,
    filter: StaticString? = nil,
    once: Bool = false,
    changed: Bool = false,
    delay: Duration? = nil,
    throttle: Duration? = nil,
    from: HxTriggerSource? = nil,
    target: CSSSelector? = nil,
    consume: Bool = false,
    queue: HxQueue? = nil,
    fileID: StaticString = #fileID,
    line: UInt = #line
  ) {
    var found = InitRefusals(CallSite(fileID: fileID, line: line))
    event.check(into: &found)
    let filterText = filter.map(\.description)
    if let filterText, let refusal = hxTriggerFilterRefusal(filterText) {
      found.refuse(refusal)
    }
    if case .element(let selector) = from {
      found.require(
        selector != .inherit,
        "HxTrigger from: .inherit names what an ancestor's list names, so it stands only in include, indicator or disabledElt"
      )
      found.require(
        selector != .this,
        "HxTrigger from: .this is to htmx an element named this, and the trigger never fires: \(leaveFromOut)"
      )
      selector.check(in: .triggerSource, into: &found)
      if let written = selector.parts.selector, selector.css?.holdsHtmxsMarks != true {
        checkModifier(written, into: &found)
      }
    }
    if let target {
      target.check(into: &found)
      if !target.holdsHtmxsMarks { checkModifier(target.value, into: &found) }
    }
    var words = [event.name + (filterText.map { "[" + $0 + "]" } ?? "")]
    if once { words.append("once") }
    if changed { words.append("changed") }
    if let delay, let text = timing(delay, into: &found) { words.append("delay:" + text) }
    if let throttle, let text = timing(throttle, into: &found) { words.append("throttle:" + text) }
    if let from { words.append("from:" + from.text) }
    if let target { words.append("target:" + modifierText(target.value)) }
    if consume { words.append("consume") }
    if let queue { words.append("queue:" + queue.rawValue) }
    // Decision 53: a refused trigger is left out, as a custom event's "[" would start a filter htmx runs as script.
    text = found.list.isEmpty ? words.joined(separator: " ") : ""
    if case .element(let selector) = from { ids = selector.ids } else { ids = [] }
    refused = found.list
  }

  @available(
    *, unavailable,
    message:
      "filter takes a literal, as htmx runs it as script: write the condition in the source, and give what varies to the page as data (hx-vals, an attribute)"
  )
  public init(
    _ event: HxEvent,
    filter: String,
    once: Bool = false,
    changed: Bool = false,
    delay: Duration? = nil,
    throttle: Duration? = nil,
    from: HxTriggerSource? = nil,
    target: CSSSelector? = nil,
    consume: Bool = false,
    queue: HxQueue? = nil,
    fileID: StaticString = #fileID,
    line: UInt = #line
  ) {
    fatalError("unavailable")
  }

  private init(text: String, refused: [InitRefusal]) {
    self.text = text
    ids = []
    self.refused = refused
  }

  public static func every(
    _ interval: Duration, fileID: StaticString = #fileID, line: UInt = #line
  ) -> HxTrigger {
    var found = InitRefusals(CallSite(fileID: fileID, line: line))
    found.require(
      interval != .zero, "HxTrigger.every", .bareArgument("\(interval)"),
      " never fires, as htmx polls at an interval above zero alone: give it one of 1 ms or more")
    let text = timing(interval, into: &found).map { "every " + $0 }
    // Decision 53: a refused trigger is left out, as htmx takes every 0s for an event named every.
    return HxTrigger(text: found.list.isEmpty ? text ?? "" : "", refused: found.list)
  }

  /// For what the parameters lack (`intersect`'s options); an event filter is `HxTrigger(_:filter:)` (decision 58). A
  /// literal as that filter is: htmx reads one in this text too, and runs it as script. Refused is a text that is no
  /// trigger, which would leave the element its default one, one that htmx reads past, into the trigger after it, one with
  /// a filter that is blank, and one with a time that a browser does not wait.
  public static func raw(
    _ text: StaticString, fileID: StaticString = #fileID, line: UInt = #line
  ) -> HxTrigger {
    var found = InitRefusals(CallSite(fileID: fileID, line: line))
    if let refusal = hxTriggerRawRefusal(text.description) { found.refuse(refusal) }
    return HxTrigger(text: found.list.isEmpty ? text.description : "", refused: found.list)
  }

  @available(
    *, unavailable,
    message:
      "raw takes a literal, as its text may hold a filter, which htmx runs as script: write each trigger in the source, and give what varies to the page as data (hx-vals, an attribute)"
  )
  public static func raw(
    _ text: String, fileID: StaticString = #fileID, line: UInt = #line
  ) -> HxTrigger {
    fatalError("unavailable")
  }
}

public enum HxEvent: Sendable {
  case click
  case dblclick
  case change
  case input
  case submit
  case keyup
  case keydown
  case focus
  case blur
  case mouseenter
  case mouseleave
  case load
  case revealed
  case intersect
  case custom(String)

  var name: String {
    switch self {
    case .click: "click"
    case .dblclick: "dblclick"
    case .change: "change"
    case .input: "input"
    case .submit: "submit"
    case .keyup: "keyup"
    case .keydown: "keydown"
    case .focus: "focus"
    case .blur: "blur"
    case .mouseenter: "mouseenter"
    case .mouseleave: "mouseleave"
    case .load: "load"
    case .revealed: "revealed"
    case .intersect: "intersect"
    case .custom(let name): name
    }
  }

  func check(into found: inout InitRefusals) {
    guard case .custom(let name) = self else { return }
    // A poll's interval ends at the next "[", in a selector after it too, and a filter starts there.
    found.require(
      !name.hasBytes(of: "every"),
      "HxEvent.custom", .argument(name),
      ": htmx reads every as a poll, not an event: write HxTrigger.every(_:), or dispatch the event under another name"
    )
    // By scalar: a "[" with a scalar that extends it is one Character, no "[" to `==`, and starts a filter for htmx.
    found.require(
      !name.isEmpty
        && !name.unicodeScalars.contains {
          isHtmxSpace($0) || [",", "[", "/", "'", "\""].contains($0)
        },
      "HxEvent.custom", .argument(name),
      ": \(eventNameRule)"
    )
  }
}

public enum HxTriggerSource: Sendable {
  case document
  case window
  case element(HxSelector)

  var text: String {
    switch self {
    case .document: "document"
    case .window: "window"
    // querySelectorAllExt of htmx 2.0.11's dist/htmx.js, no pinned page, names a sibling so too. After hx-trigger.html's
    // bare "next" its trigger parser drops a token and reads a selector, and takes the trigger's next words for one.
    case .element(.nextSibling): "nextElementSibling"
    case .element(.previousSibling): "previousElementSibling"
    case .element(let selector): selector.triggerText
    }
  }
}

/// `none` is `noQueue` (decision 26).
public enum HxQueue: String, Sendable {
  case first
  case last
  case all
  case noQueue = "none"
}

/// A refused URL is written as `false`, no push: htmx would hand `about:invalid` to `history.pushState`, which throws for a URL of
/// another origin, before it swaps the response in (decision 67).
public enum HxPushURL: Sendable {
  case `true`
  case `false`
  case url(URLValue)

  func check(into found: inout InitRefusals) {
    if case .url(let url) = self { url.checkPushed(into: &found) }
  }

  var text: String {
    switch self {
    case .true: "true"
    case .false: "false"
    case .url(let url): url.isPushed ? url.value : "false"
    }
  }
}

/// `none` is `noParams` (decision 26).
public enum HxParams: Sendable {
  case all
  case noParams
  case only([String])
  case not([String])

  var text: String {
    switch self {
    case .all: "*"
    case .noParams: "none"
    case .only(let names): names.joined(separator: ",")
    case .not(let names): "not " + names.joined(separator: ",")
    }
  }

  func check(into found: inout InitRefusals) {
    switch self {
    case .only(let names):
      found.require(!names.isEmpty, "Hx params: .only([]) includes no parameter: use .noParams")
      check(names, areOnly: true, into: &found)
    case .not(let names):
      found.require(!names.isEmpty, "Hx params: .not([]) excludes no parameter: use .all")
      check(names, areOnly: false, into: &found)
    case .all, .noParams: break
    }
  }

  private func check(_ names: [String], areOnly: Bool, into found: inout InitRefusals) {
    for (index, name) in names.enumerated() {
      if let refusal = hxParamRefusal(
        name, opensOnly: areOnly && index == 0, isAlone: names.count == 1)
      {
        found.refuse(refusal)
      }
    }
  }
}

/// hx-swap-oob.html: `true`, a swap style, or a swap style and the selector of what to swap (decision 49).
public enum HxSwapOOB: Sendable {
  /// `true`: replaces the element of this element's id.
  case replace
  /// Swaps this element's children, by the style, at the element of this element's id.
  case byID(HxSwapStyle)
  /// Swaps this element's children (itself for `.outerHTML`), by the style, at every element the selector matches.
  case bySelector(HxSwapStyle, CSSSelector)

  /// htmx finds the element of a swap by its own id by "#" and the CSS.escape of that id, which is no selector of a blank
  /// one and is split at a comma: there the element is named as an `HxSelector` names it.
  func text(ownID: ID?) -> String {
    switch self {
    case .replace: textByID(.outerHTML, ownID) ?? "true"
    case .byID(let style): textByID(style, ownID) ?? style.rawValue
    case .bySelector(let style, let selector): style.rawValue + ":" + markedForHtmx(selector.value)
    }
  }

  private func textByID(_ style: HxSwapStyle, _ id: ID?) -> String? {
    guard let id else { return nil }
    // Decision 53: a refused id.
    if id.value.isEmpty { return swapsNothing.text(ownID: id) }
    return htmxSplits(ownID: id) ? "\(style.rawValue):#\(cssIdentifier(id.value))" : nil
  }

  /// The style by which it swaps the page's element of the id `id`, that of the element that has it: by the id itself, or
  /// by a selector that is "#" and the id alone, which is refused and written. Nil by any other selector, which is not
  /// read (decision 69).
  func styleAtElement(of id: ID) -> HxSwapStyle? {
    switch self {
    case .replace, .byID: styleByOwnID
    case .bySelector(let style, let selector):
      selector.value.hasBytes(of: "#" + id.value) ? style : nil
    }
  }

  /// The style by which it swaps the page's element of this element's id, whatever that is; nil by a selector.
  var styleByOwnID: HxSwapStyle? {
    switch self {
    case .replace: .outerHTML
    case .byID(let style): style
    case .bySelector: nil
    }
  }

  /// As the site wrote it, when it names the element by this element's id.
  var spellingByOwnID: String? {
    switch self {
    case .replace: ".replace"
    case .byID(let style): ".byID(.\(style))"
    case .bySelector: nil
    }
  }

  /// Checks it. Decision 53: one by a selector that is refused, but for naming one id, swaps nothing.
  func written(into found: inout InitRefusals) -> HxSwapOOB {
    switch self {
    case .byID(.outerHTML):
      found.refuse("Hx swapOOB: .byID(.outerHTML) is htmx's true: write .replace")
    case .bySelector(let style, let selector):
      let refusedBefore = found.list.count
      selector.checkInSwap("Hx swapOOB: .bySelector's selector", into: &found)
      guard found.list.count == refusedBefore else { return swapsNothing }
      if selector.namesOneID {
        let spelling = style == .outerHTML ? ".replace" : ".byID(.\(style))"
        found.refuse(
          "Hx swapOOB: .bySelector(.\(code: "\(style)"), _:)'s selector", .escaped(selector.value),
          " names one id: give this element that id as its id:, the ID that element's id takes, and write \(code: spelling)"
        )
      }
    case .replace, .byID: break
    }
    return self
  }
}

/// Decision 53: a refused swap out of band. The style alone would have htmx look for the element's own id, and end the
/// swap of the whole reply where that is blank; at an element that it finds htmx takes out the page's `hx-preserve`d
/// elements of the ids in this one; with no attribute the element would go into the reply's own swap.
let swapsNothing = HxSwapOOB.bySelector(.noSwap, findsNothing)

/// Whether htmx, which finds the element of an out-of-band swap by "#" and the CSS.escape of its id, looks for another.
func htmxSplits(ownID id: ID) -> Bool {
  id.value.unicodeScalars.contains { $0 == "," || isHtmxSpace($0) }
}

/// hx-disinherit.html: `*` or the attributes this element's descendants do not inherit (decision 49).
public enum HxDisinherit: Sendable {
  case all
  case only([HxInherited])

  var text: String {
    switch self {
    case .all: "*"
    case .only(let attributes): attributes.map(\.attribute.name.description).joined(separator: " ")
    }
  }

  func check(into found: inout InitRefusals) {
    if case .only(let attributes) = self {
      found.require(
        !attributes.isEmpty, "Hx disinherit: .only([]) disinherits nothing: leave disinherit out")
    }
  }
}

/// The attributes `Hx` writes whose pinned page says "is inherited".
public enum HxInherited: Sendable {
  case target
  case swap
  case select
  case vals
  case confirm
  case indicator
  case pushURL
  case boost
  case disabledElt
  case include
  case params
  case headers
  case sync

  var attribute: HxAttribute {
    switch self {
    case .target: .target
    case .swap: .swap
    case .select: .select
    case .vals: .vals
    case .confirm: .confirm
    case .indicator: .indicator
    case .pushURL: .pushURL
    case .boost: .boost
    case .disabledElt: .disabledElt
    case .include: .include
    case .params: .params
    case .headers: .headers
    case .sync: .sync
    }
  }
}

public struct HxSync: Sendable {
  let element: HxSelector
  let strategy: HxSyncStrategy?

  public init(_ element: HxSelector, strategy: HxSyncStrategy? = nil) {
    self.element = element
    self.strategy = strategy
  }

  var text: String {
    element.text + (strategy.map { ":" + $0.rawValue } ?? "")
  }

  /// Checks it. Decision 53: with a refused element it is `unset`, by which htmx reads no `hx-sync`: at a selector that
  /// finds nothing it throws, and the request is not sent.
  fileprivate func written(into found: inout InitRefusals) -> HxSync {
    var isKept = writtenAlone(element, into: &found) == element
    if let refusal = element.parts.selector.flatMap(hxSyncSelectorRefusal) {
      found.refuse(refusal)
      isKept = false
    }
    if case .css(let selector) = element, !text.hasBytes(of: unsetWord),
      htmxWords(selector.value).elementsEqual([unsetWord], by: { $0.hasBytes(of: $1) })
    {
      found.refuse(
        "HxSync selector", .quoted(selector.value),
        " is to htmx an element named unset beside a strategy or a space, and where it finds none it sends no request: write HxSync(.css(\"unset\")), with no strategy, to drop an ancestor's hx-sync, or name the element whose requests this one waits for"
      )
      isKept = false
    }
    return isKept ? self : HxSync(.css("\(unsetWord)"))
  }
}

public enum HxSyncStrategy: String, Sendable {
  case drop
  case abort
  case replace
  case queue
  case queueFirst = "queue first"
  case queueLast = "queue last"
  case queueAll = "queue all"
}

func htmxWords(_ text: String) -> [String] {
  text.unicodeScalars.split(whereSeparator: isHtmxSpace).map { String($0) }
}

/// Nil when refused (decision 53): the modifier is left out, as the time written would not be the one given.
private func timing(_ duration: Duration, into found: inout InitRefusals) -> String? {
  // Compared whole first: `components` traps where the seconds pass an Int64, and a delay a page computes may be that long.
  guard duration >= .zero else {
    found.refuse("htmx timing", .bare("\(duration)"), ": give a duration of zero or more")
    return nil
  }
  guard duration <= .milliseconds(longestTimerMilliseconds) else {
    found.refuse("htmx timing", .bare("\(duration)"), ": \(timePastATimerRule)")
    return nil
  }
  let (seconds, attoseconds) = duration.components
  guard attoseconds % 1_000_000_000_000_000 == 0 else {
    found.refuse("htmx timing", .bare("\(duration)"), ": \(partOfAMillisecondRule)")
    return nil
  }
  if attoseconds == 0 { return "\(seconds)s" }
  return "\(seconds * 1000 + attoseconds / 1_000_000_000_000_000)ms"
}

/// Keys sorted, so a page writes the same bytes (decision 35), by their own bytes (68).
private func json(_ fields: [String: String]) -> String {
  "{"
    + fields.sorted { $0.key.utf8.lexicographicallyPrecedes($1.key.utf8) }.map {
      jsonString($0.key) + ":" + jsonString($0.value)
    }
    .joined(separator: ",") + "}"
}

private func jsonString(_ text: String) -> String {
  var out = "\""
  for scalar in text.unicodeScalars {
    switch scalar {
    case "\"": out += "\\\""
    case "\\": out += "\\\\"
    case "\n": out += "\\n"
    case "\r": out += "\\r"
    case "\t": out += "\\t"
    case _ where scalar.value < 0x20:
      let hex = String(scalar.value, radix: 16)
      out += "\\u" + String(repeating: "0", count: 4 - hex.count) + hex
    default: out.unicodeScalars.append(scalar)
    }
  }
  return out + "\""
}

/// `id` as a CSS identifier that holds nothing htmx reads (decision 27): what CSSOM's `CSS.escape` escapes, and whitespace
/// past ASCII, which htmx trims, each written as a "\" and six hexadecimal digits, after which CSS needs no space.
func cssIdentifier(_ id: String) -> String {
  var out = ""
  forEachScalar(of: id) { scalar, isEscaped in
    if isEscaped || isHtmxSpace(scalar) {
      out += cssEscape(scalar)
    } else {
      out.unicodeScalars.append(scalar)
    }
  }
  return out
}

/// Whether `CSS.escape` leaves `id` as it is, so that "#" and the id is the selector of its element.
func isCSSIdentifier(_ id: String) -> Bool {
  var isIdentifier = !id.isEmpty
  forEachScalar(of: id) { _, isEscaped in
    if isEscaped { isIdentifier = false }
  }
  return isIdentifier
}

/// Each scalar of `id` with whether `CSS.escape` escapes it.
private func forEachScalar(of id: String, _ body: (Unicode.Scalar, _ isEscaped: Bool) -> Void) {
  if id.hasBytes(of: "-") { return body("-", true) }
  // Where a digit would not begin or go on an identifier.
  let firstPlaces = id.unicodeScalars.first == "-" ? 0...1 : 0...0
  for (index, scalar) in id.unicodeScalars.enumerated() {
    let isDigit = scalar >= "0" && scalar <= "9"
    let isName = scalar.value >= 0x80 || isCSSNameByte(UInt8(scalar.value))
    body(scalar, !isName || isDigit && firstPlaces.contains(index))
  }
}

private func cssEscape(_ scalar: Unicode.Scalar) -> String {
  let digits = String(scalar.value, radix: 16)
  return "\\" + String(repeating: "0", count: 6 - digits.count) + digits
}

private func isCSSNameByte(_ byte: UInt8) -> Bool {
  isASCIIAlphanumeric(byte) || byte == 0x2D || byte == 0x5F
}
