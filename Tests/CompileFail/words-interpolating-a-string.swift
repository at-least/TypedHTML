// error: a String may be blank: interpolate Words(text) ?? "what shows when it is blank"; where a blank is a fault of the data, guard let words = Words(text) else { throw … } before the page is made, with an error of your own that names the text
import TypedHTML

let name = "Abbey Road"
let title: Words = "\(name)"
