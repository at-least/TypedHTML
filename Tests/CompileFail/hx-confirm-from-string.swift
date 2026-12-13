// error: confirm takes Words, not a String: pass along the Words the text was made as, or write Words(text) ?? "what shows when it is blank"
import TypedHTML

let question = "Delete it?"
let hx = Hx(request: .delete("/jobs/1"), confirm: question)
