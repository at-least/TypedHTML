// error: Table takes caption: Caption(children: [...])
import TypedHTML

let table = Table(caption: "Totals", rows: .rows([Tr(cells: [Td(children: ["Ann"])])]))
