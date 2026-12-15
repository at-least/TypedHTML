import TypedHTML

// Three siblings of one shape, each a link in an item.
public func links() -> Ul {
  Ul(items: [
    Li(children: [A(href: "/a", children: ["a"])]),
    Li(children: [A(href: "/b", children: ["b"])]),
    Li(children: [A(href: "/c", children: ["c"])]),
  ])
}
