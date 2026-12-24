// error: reason takes Words, not a String: pass along the Words the text was made as, or write Words(text) ?? "what shows when it is blank"; where a blank is a fault of the data, guard let words = Words(text) else { throw … } before the page is made, with an error of your own that names the text
@_spi(Raw) import TypedHTML

let why = "a vendor's widget"
let embed = Raw(reason: why, html: "<x-widget></x-widget>")
