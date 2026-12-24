// error: scroll:none does nothing in htmx: leave scroll: out, or, to turn off the show:top of a boosted link or form, write show: .noScroll
import TypedHTML

let swap = HxSwap(.innerHTML, scroll: .noScroll)
