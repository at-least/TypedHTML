// error: a value's description may be blank: interpolate Words(String(describing: value)) ?? "what shows when it is blank"
import TypedHTML

let price = 9.5
let label: Words = "Price \(price)"
