// error: Table takes colgroups: [Colgroup], each Colgroup(cols: [...])
import TypedHTML

let table = Table(colgroups: [Col()], rows: .rows([Tr(cells: [Td(children: ["Ann"])])]))
