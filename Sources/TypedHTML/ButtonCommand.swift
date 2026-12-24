internal import AttributeRules

/// Decision 55: a button's command, form-elements.html's keywords or a custom command, which begins with "--" so no
/// keyword HTML adds later can mean it.
public enum ButtonCommand: Hashable, Sendable {
  case togglePopover
  case showPopover
  case hidePopover
  case close
  case requestClose
  case showModal
  /// "--" and the page's own name, which the button dispatches as a `command` event for a script to handle.
  case custom(String)

  var value: String {
    switch self {
    case .togglePopover: "toggle-popover"
    case .showPopover: "show-popover"
    case .hidePopover: "hide-popover"
    case .close: "close"
    case .requestClose: "request-close"
    case .showModal: "show-modal"
    case .custom(let name): name
    }
  }

  /// By what it writes and whether the page named it: a custom "close", which is refused, is not the keyword.
  public static func == (left: ButtonCommand, right: ButtonCommand) -> Bool {
    left.isCustom == right.isCustom && ByteText(left.value) == ByteText(right.value)
  }

  public func hash(into hasher: inout Hasher) {
    hasher.combine(ByteText(value))
  }

  private var isCustom: Bool {
    if case .custom = self { true } else { false }
  }

  func check(into found: inout InitRefusals) {
    guard case .custom(let name) = self else { return }
    found.require(
      name.utf8.starts(with: "--".utf8) && name.utf8.count > 2
        && !name.unicodeScalars.contains(where: \.properties.isWhitespace),
      "ButtonCommand.custom", .argument(name),
      ": a custom command begins with \"--\", as in \"--save-draft\", and holds no whitespace")
  }
}
