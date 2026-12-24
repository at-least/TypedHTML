// error: Span takes Phrasing children: put a Flow element beside the Span, or, where Flow may stand, write a Div in place of the Span
import TypedHTML

let label = Span(children: [Div(children: ["Jobs"])])
