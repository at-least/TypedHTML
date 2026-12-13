// error: 'init(stringLiteral:)' is deprecated: Words made at run time are Words(text), nil when it is blank: write Words(text) ?? "what shows when it is blank"
import TypedHTML

let label = "Close"
let aria = ARIA(label: Words(stringLiteral: label))
