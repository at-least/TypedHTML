// error: Picture takes img: Img(alt:src:), shown where no source fits
import TypedHTML

let photo = Picture(sources: [], img: Div(children: []))
