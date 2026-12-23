// error: raw takes a literal, as its text may hold a filter, which htmx runs as script: write each trigger in the source, and give what varies to the page as data (hx-vals, an attribute)
import TypedHTML

let threshold = "0.5"
let trigger = HxTrigger.raw("intersect threshold:\(threshold)")
