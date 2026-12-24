// error: a value's description may be blank: interpolate Words(String(describing: value)) ?? "what shows when it is blank"; where a blank is a fault of the data, guard let words = Words(String(describing: value)) else { throw … } before the page is made, with an error of your own that names the text
import TypedHTML

let price = 9.5
let label: Words = "Price \(price)"
