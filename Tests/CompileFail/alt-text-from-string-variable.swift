// error: Alt.text takes Words, not a String: write .text(Words(text) ?? "what it shows")
import TypedHTML

let caption = "A chart"
let chart = Img(alt: .text(caption), src: "/chart.png")
