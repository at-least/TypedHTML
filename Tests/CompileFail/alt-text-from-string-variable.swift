// error: Alt.text takes Words, not a String: write .text(Words(text) ?? "what it shows"); where a blank is a fault of the data, guard let words = Words(text) else { throw … } before the page is made, with an error of your own that names the text
import TypedHTML

let caption = "A chart"
let chart = Img(alt: .text(caption), src: "/chart.png")
