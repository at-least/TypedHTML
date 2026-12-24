// error: Tfoot takes rows: [Tr], each Tr(cells: [...])
import TypedHTML

let foot = Tfoot(rows: [Td(children: ["cell"])])
