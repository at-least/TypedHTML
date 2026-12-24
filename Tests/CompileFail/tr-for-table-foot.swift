// error: Table takes foot: Tfoot(rows: [...])
import TypedHTML

let table = Table(rows: .rows([]), foot: Tr(cells: [Td(children: ["Ann"])]))
