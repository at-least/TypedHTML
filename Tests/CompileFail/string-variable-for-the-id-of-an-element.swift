// error: id takes an ID, not a String: pass along the ID the value was made as, or write "\(text)" for a String known to be one token; an id made of a row's key is ("row-" as ID).extended(byKey: key)
import TypedHTML

func row(key: String) -> Li { Li(id: key, children: ["Side B"]) }
