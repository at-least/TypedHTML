// error: Table takes head: Thead(rows: [...])
import TypedHTML

let table = Table(head: Tr(cells: [Td(children: ["Ann"])]), rows: .rows([]))
