// error: filter takes a literal, as htmx runs it as script: write the condition in the source, and give what varies to the page as data (hx-vals, an attribute)
import TypedHTML

let condition = "this.value!==''"
let trigger = HxTrigger(.input, filter: condition, changed: true)
