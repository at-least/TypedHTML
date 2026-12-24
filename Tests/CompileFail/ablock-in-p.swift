// error: P takes Phrasing children: put a Flow element beside the P, or use Span
import TypedHTML

let page = P(children: [ABlock(href: "/", children: ["home"])])
