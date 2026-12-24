// error: Words made at run time are Words(text), nil when it is blank: write Words(text) ?? "what shows when it is blank"; where a blank is a fault of the data, guard let words = Words(text) else { throw … } before the page is made, with an error of your own that names the text
import TypedHTML

let label = "Close"
let aria = ARIA(label: Words(stringLiteral: label))
