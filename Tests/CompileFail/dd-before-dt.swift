// error: cannot convert value of type 'Dd' to expected argument type 'Dt'
// plain: write a Dt where the Dd stands
import TypedHTML

let list = Dl(
  groups: .bare([
    DlGroup(term: Dd(children: ["Ann"]), detail: Dd(children: ["Bob"]))
  ]))
