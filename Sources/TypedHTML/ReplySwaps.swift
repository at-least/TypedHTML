internal import AttributeRules

/// Decision 49: the swaps by an element's own id in one reply, given in the order that htmx 2.0.11's `swap` runs them
/// (`findAndSwapOobElements` of its dist/htmx.js): those beside the templates, then each template's. Noncopyable, so what
/// it gathers has one owner (decision 35).
struct ReplySwaps: ~Copyable {
  /// Of each id swapped: the first swap whose content stands in the element, and the first that deleted it.
  private var byID: [ByteText: (written: CallSite?, deleted: CallSite?)] = [:]

  /// The refusal of `element` where its swap loses an earlier one's or finds no element left.
  mutating func judge(_ element: CheckedElement) -> Broken? {
    guard let id = element["id"], let value = element[swapOOBName],
      let swap = SwapEffect(style(of: value, ownID: id))
    else { return nil }
    let before = byID[id] ?? (written: nil, deleted: nil)
    if let deleted = before.deleted {
      return Broken(
        "id", .quoted(id.text),
        " is swapped in one reply after the swap at \(code: deleted.description) deleted the element, so htmx finds none",
        fix: "leave one of the two out: .replace alone puts a new element in its place")
    }
    let written = before.written ?? (swap.putsContentIn ? element.site : nil)
    byID[id] = (written: written, deleted: swap == .delete ? element.site : nil)
    guard swap.takesOutWhatStands, let lost = before.written else { return nil }
    return Broken(
      "id", .quoted(id.text),
      " is swapped again in one reply, and this swap takes out all that the swap at \(code: lost.description) left in the element",
      fix:
        "swap the element once, with all that it is to hold, or let the one that adds to it, as .byID(.beforeend), run last: htmx runs those in a template after those beside it"
    )
  }
}

let swapOOBName = HxAttribute.swapOOB.name.description

/// The value of `hx-swap-oob` without the selector that names the element's own id (`HxSwapOOB.text(ownID:)`).
private func style(of value: ByteText, ownID id: ByteText) -> ByteText {
  let selector = ":#" + cssIdentifier(id.text)
  return value.text.utf8.reversed().starts(with: selector.utf8.reversed())
    ? ByteText(String(decoding: value.text.utf8.dropLast(selector.utf8.count), as: UTF8.self))
    : value
}

/// What `swapWithStyle` does to the element that has the id.
private enum SwapEffect {
  /// The element or its children: a `textContent` too, which htmx swaps out of band as its default, `innerHTML`.
  case replace
  case delete
  case addWithin
  case addBeside

  /// nil for one that is not judged: `none`, which swaps nothing, one by a selector, as nobody knows what it matches, and
  /// a style that is not htmx's own, which `attributes:` may give.
  init?(_ value: ByteText) {
    switch value {
    case "true", "outerHTML", "innerHTML", "textContent": self = .replace
    case "delete": self = .delete
    case "afterbegin", "beforeend": self = .addWithin
    case "beforebegin", "afterend": self = .addBeside
    default: return nil
    }
  }

  var putsContentIn: Bool { self == .replace || self == .addWithin }
  var takesOutWhatStands: Bool { self == .replace || self == .delete }
}
