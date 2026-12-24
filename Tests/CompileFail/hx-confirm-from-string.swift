// error: confirm takes Words, not a String: pass along the Words the text was made as, or write Words(text) ?? "what shows when it is blank"; where a blank is a fault of the data, guard let words = Words(text) else { throw … } before the page is made, with an error of your own that names the text
import TypedHTML

let question = "Delete it?"
let hx = Hx(request: .delete("/jobs/1"), confirm: question)
