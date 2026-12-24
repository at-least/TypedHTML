// error: Document takes head: Head(title: "…", children: [...])
import TypedHTML

let page = Document(lang: "en", head: Div(children: []), body: Body(children: []))
