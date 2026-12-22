// error: conformance of 'Td' to 'Flow' is unavailable: Td is not flow content: put it in Tr(cells:)
import TypedHTML

let box = Div(children: [Td(children: ["cell"])])
