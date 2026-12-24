internal import AttributeRules

/// The labels of a fragment: what each holds, read in one walk of it, and which name a control by its id. Where one may
/// stand that the walk cannot read is here too (decision 36).
struct PageLabels {
  private let firstControls: [ObjectIdentifier: CheckedElement]
  private let words: [ObjectIdentifier: LabelWords]
  /// forms.html, the label element: its for "must be the ID of a labelable element", which it labels.
  private let byID: [ByteText: LabelsOfID]
  /// The `for` of each label a `Raw` writes, which is taken to have words.
  let idsLabelledByRaw: Set<ByteText>
  /// A `Raw` leaves a label open, so a typed control after it may stand in that label.
  let mayStandAround: Bool
  /// A node type of a site's own may write a label for any id.
  let mayNameAnyID: Bool

  private struct LabelsOfID {
    let first: CheckedElement
    /// Those that give a name to any control but one around all their words.
    let naming: [LabelWords]
  }

  init(_ entries: [Entry]) {
    var firstControls: [ObjectIdentifier: CheckedElement] = [:]
    var words: [ObjectIdentifier: LabelWords] = [:]
    var byID: [ByteText: [(label: CheckedElement, words: LabelWords)]] = [:]
    var path: [CheckedElement] = []
    for entry in entries {
      let element = entry.element
      path.removeLast(path.count - entry.depth)
      if isLabelable(element) {
        for label in path where label.name == "label" {
          let id = ObjectIdentifier(label)
          if firstControls[id] == nil { firstControls[id] = element }
        }
      }
      path.append(element)
      guard element.name == "label" else { continue }
      let labelWords = LabelWords(of: element)
      words[ObjectIdentifier(element)] = labelWords
      if let id = element["for"] {
        // accname-1.2.html reads the hidden text of a label that is hidden itself, so one not rendered gives a name
        // whatever it holds.
        byID[id, default: []].append(
          (element, isRenderedAtLoad(path.reversed()) ? labelWords : .unread))
      }
    }
    self.firstControls = firstControls
    self.words = words
    self.byID = byID.compactMapValues { labels in
      labels.first.map { first in
        LabelsOfID(first: first.label, naming: labels.map(\.words).filter(\.areAny))
      }
    }
    let raws = entries.compactMap(\.element.raw)
    idsLabelledByRaw = Set(raws.flatMap(\.labelledIDs))
    mayStandAround = raws.contains(where: \.leavesALabelOpen)
    mayNameAnyID = entries.contains {
      $0.element.name != "template" && $0.element.content.isOpaque
    }
  }

  /// The one a label with no `for` labels: "the first such descendant in tree order" (forms.html).
  func firstControl(in label: CheckedElement) -> CheckedElement? {
    firstControls[ObjectIdentifier(label)]
  }

  func firstLabel(ofID id: ByteText?) -> CheckedElement? {
    id.flatMap { byID[$0] }?.first
  }

  /// Whether `label` names `control`, which it stands around.
  func words(of label: CheckedElement, name control: CheckedElement) -> Bool {
    words[ObjectIdentifier(label)]?.name(control) ?? false
  }

  /// Whether a label of the control's id names it. Each that does not stands around the control, so the search ends
  /// after no more labels than the page nests levels.
  func ofItsID(name control: CheckedElement) -> Bool {
    control["id"].flatMap { byID[$0] }?.naming.contains { $0.name(control) } ?? false
  }
}

/// html-aam-1.0.html: "the text equivalent computation of the associated label element's subtree", without the control
/// itself, whose value, options or text do not name it. One walk tells it for every control: a label's words name each
/// but one that holds them all.
private struct LabelWords {
  /// The label and then the elements around every one of its words, outermost first; nil where it has none.
  private let holders: [CheckedElement]?

  /// Of a label taken to give a name whatever it holds.
  static var unread: LabelWords { LabelWords(holders: []) }

  var areAny: Bool { holders != nil }

  func name(_ control: CheckedElement) -> Bool {
    holders.map { !$0.contains { $0 === control } } ?? false
  }

  private init(holders: [CheckedElement]?) {
    self.holders = holders
  }

  init(of label: CheckedElement) {
    guard !hasNamingAttribute(label) else {
      holders = []
      return
    }
    var common: [CheckedElement]?
    var path: [CheckedElement] = []
    var pending = [(element: label, depth: 0)]
    while let (element, depth) = pending.popLast() {
      path.removeLast(path.count - depth)
      path.append(element)
      switch depth == 0 ? nil : nameStep(element) {
      case .some(false): continue
      case .none where !element.content.hasText && !element.content.isOpaque:
        pending += element.children.map { ($0, depth + 1) }
      default:
        common =
          common.map { held in
            Array(zip(held, path).prefix { $0 === $1 }.map(\.0))
          } ?? path
        // The label alone is around them all, so nothing more it holds changes the answer.
        if common?.count == 1 {
          holders = common
          return
        }
      }
    }
    holders = common
  }
}
