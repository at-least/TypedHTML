// error: Picture requires img: Img(alt:src:), shown where no source fits
import TypedHTML

let photo = Picture(sources: [ImageSource(srcset: "/a.avif")])
