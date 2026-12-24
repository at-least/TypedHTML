// error: extra argument 'aria' in call
// plain: drop the argument
import TypedHTML

let viewport = Meta(name: "viewport", content: "width=device-width", aria: ARIA(label: "viewport"))
