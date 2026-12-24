// error: Hgroup takes after: [P], each P(children: [...])
import TypedHTML

let title = Hgroup(heading: H1(children: ["Jobs"]), after: [Div(children: [])])
