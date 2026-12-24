// error: htmx's scroll: moves no window: leave scroll: out, and write show: .windowTop
import TypedHTML

let swap = HxSwap(.innerHTML, scroll: .windowTop)
