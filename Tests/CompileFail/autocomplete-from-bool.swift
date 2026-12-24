// error: an Autocomplete is no Bool, as a Form's autocomplete: is: write .off for false, .on for true, or .field(…) for what the browser is to fill in
import TypedHTML

let code = Input(autocomplete: false, name: "code", type: .text)
