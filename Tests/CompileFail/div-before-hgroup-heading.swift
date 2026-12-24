// error: Hgroup takes before: [P], each P(children: [...])
import TypedHTML

let title = Hgroup(before: [Div(children: [])], heading: H1(children: ["Jobs"]))
