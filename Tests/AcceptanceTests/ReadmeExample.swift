import TypedHTML

let email: ID = "email"

let page = Document(
  lang: "en",
  head: Head(title: "Subscribe"),
  body: Body(children: [
    Ul(items: [
      Li(children: ["One letter a month"]),
      Li(children: ["No tracking"]),
    ]),
    Form(
      action: "/subscribe", method: .post,
      children: [
        P(children: [
          Label(for: email, children: ["Email"]),
          Input(name: "email", required: true, type: .email, id: email),
        ]),
        P(children: [
          "Read the ", A(href: "/privacy", children: ["privacy note"]), " first.",
        ]),
        Button(type: .submit, children: ["Subscribe"]),
      ]),
  ]))

let html = page.render().html
