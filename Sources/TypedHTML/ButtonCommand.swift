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

  func check(into found: inout Refusals) {
    guard case .custom(let name) = self else { return }
    found.require(
      name.utf8.starts(with: "--".utf8) && name.utf8.count > 2
        && !name.unicodeScalars.contains(where: \.properties.isWhitespace),
      "ButtonCommand.custom", .argument(name),
      ": a custom command begins with \"--\", as in \"--save-draft\", and holds no whitespace")
  }
}
