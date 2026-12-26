# TypedHTML

Agents write TypedHTML entirely; it is fully optimized for agent vibe coding and debugging.

TypedHTML writes HTML from Swift values, typed so that markup the HTML specification refuses does not compile:
a `div` inside a `p`, a string where an enumerated attribute's value belongs, a reference to an id spelled apart from
the id. It needs Swift 6.2 and the standard library alone, on macOS 15 or later and Linux.

```swift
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
```

`html` is `<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><title>Subscribe</title></head><body><ul>
<li>One letter a month</li>…</ul><form action="/subscribe" method="post">…</form></body></html>`, on one line. A
`Div` in the `P` does not compile, and the compiler says why: "P takes Phrasing children: put a Flow element beside the
P, or use Span". Nor does an `Li` outside a list ("Li is not flow content: put it in Ol(items:), Ul(items:) or
Menu(items:)"), a `Head` without its title, or a `Div` among a `Ul`'s items: an element whose children are fixed kinds
(a list, a table, a `select`, the document) takes them by named fields. Each common mistake's first error names its
fix: `Tests/CompileFail` holds each mistake with its error.

A site's `Package.swift` takes TypedHTML from its address, and each `package:` names it by the last part of that
address, `typed-html`:

```swift
// swift-tools-version: 6.2
import PackageDescription

let package = Package(
  name: "site",
  platforms: [.macOS(.v15)],
  dependencies: [
    .package(url: "https://github.com/at-least/typed-html", .upToNextMinor(from: "<newest tag>"))
  ],
  targets: [
    .executableTarget(
      name: "Site",
      dependencies: [.product(name: "TypedHTML", package: "typed-html")],
      swiftSettings: [.treatAllWarnings(as: .error)],
      plugins: [.plugin(name: "TypedHTMLLint", package: "typed-html")])
  ])
```

For `<newest tag>` write the first version that this lists, which is the newest:

```
git ls-remote --tags --refs --sort=-version:refname https://github.com/at-least/typed-html 'refs/tags/[0-9]*'
```

The manifest's `.package(` line says `.upToNextMinor`, as a new minor version may refuse what the one before it took.

A control's `autocomplete:` says what a browser fills it with: `.field(.email)`, `.field(.currentPassword)`, a case for
each field name of HTML's, with `address: .shipping`, `contact: .work`, `section: "blue"` or `webauthn: true` beside it
where the form needs them, else `.on` or `.off`. A field that HTML does not have for that type of `Input` is refused
with what to write in its place (for `.streetAddress` a `Textarea`). `Form(autocomplete:)` is a `Bool`.

The id of an element made for a row of data takes the row's key by `extended(byKey:)`, whatever text the key is: after
one and the same id, two keys never give one id. Each may stand in a selector, and beside `Hx(preserve: true)` where the
id before the key begins with a letter and holds only ASCII letters, digits, "-" and "_", as `album-` does. An id's text
is not read back; the row that a request is for is the one whose id equals the header's:

```swift
import TypedHTML

struct Album: Sendable {
  /// Any text: "Side B", "7/1", "曲".
  let key: String
  let title: String
}

func albumID(_ album: Album) -> ID {
  ("album-" as ID).extended(byKey: album.key)
}

func albumRow(_ album: Album) -> Li {
  Li(
    id: albumID(album),
    children: [
      album.title,
      Button(
        type: .button,
        hx: Hx(
          request: .post("/albums/play"), target: .id(albumID(album)), swap: HxSwap(.outerHTML)),
        children: ["Play"]),
    ])
}

/// The album whose row a request is for: htmx sends the id of its target in the header HX-Target.
func albumOfTarget(_ header: String, in albums: [Album]) -> Album? {
  albums.first { ("\(header)" as ID) == albumID($0) }
}
```

A browser sends the id of the element that `hx-target` selects, so a test of that server spells no id: it reads the text
to send from the markup that the server answered with, the `hx-target` of the button it presses, without the `#`. That
is the id as it stands where the id is ASCII and a name in CSS, as every `extended(byKey:)` after such an id is; another
ASCII id (`2026`, `a.b`) is escaped there and not in the header, so the text to send is the element's own `id`, its
character references read, and for a target that is no `.id(…)` (`.this`, `.closest("li")`) it is the `id` of the element
that the target finds.

htmx's attributes are typed too (`hx: Hx(request: .post("/subscribe"), target: .id(email))`), as are ARIA's
(`aria: ARIA(label: "Close")`, only where ARIA in HTML allows them) and the SVG icon sets draw.

`Hx` writes what htmx 2.0.11 reads, which is the version to serve; 2.0.5 is the oldest that reads all of it. A site that
stays on one between meets that version's faults: 2.0.9 and 2.0.10 push a boosted request's address though
`pushURL: .false` says not to; up to 2.0.8 a control that the page itself had disabled, and `disabledElt:` names, is
enabled after the request; and in 2.0.5 and 2.0.6 a click on the icon in a submit button with a `request:` of its own
submits the form as well (in 2.0.5 one on the icon in a link with a `request:` follows the link).

An htmx trigger's `filter:` and `HxTrigger.raw`, which htmx may run as script, take a literal alone, never a page's
data. A selector is given as CSS alone (`.closest("form,fieldset")`, the nearest of either), and is written so that htmx
splits it at no comma of its own. An element that is to outlive a swap around it, a message or a map that a script drew,
is given in the page and in each reply under one id, in the reply with `hx: Hx(preserve: true)`, by which htmx keeps the
page's own; it is refused with no id, and with an id that is no name in CSS (`2026`, `a.b`), by which htmx loses its
place and fails at each later swap; `("player-" as ID).extended(byKey: key)` makes one of any key. What htmx would still
take for other values than were given is refused with its fix: a `:` in the selector of an `HxSync`, a comma in a name
of `params:`. What TypedHTML does not type is written through `attributes:`, which refuses what it does type and a name
whose value runs as script or is a document (`onclick`, `hx-on:click`, `hx-vars`, `srcdoc`), and a `javascript:` address
under the name of a URL (`data`, `ping`, `xlink:href`), or through `Raw` and `InlineScript`, which a file sees only with
`@_spi(Raw) import TypedHTML`.

A `URLValue` of the scheme `javascript:`, which a browser runs as script, is refused where an element takes it, and
`about:invalid` is written in its place, but for a `Base`, which is written with no `href`, and a `pushURL:`, which is
written as `false`. Every other scheme is the site's to judge: a page that links to an address from
its data lets pass the schemes it means (`https:`, `http:`, `mailto:`) before it makes the `URLValue`, and there writes
something else for the rest, such as the address as text. A `Script`'s `src:` runs whatever address it is given, so it is
never one from data. A blank address (`""`, `" "`) is a link to the page itself, and `url.isBlank` tells it; where HTML
takes none, as in the `src:` of an `Img` or a form's `action:`, it is refused, with what to leave out.

Text that names something is `Words` (an `aria-label`, a `title`, an image's alt text, the page's title, a kit's
label), never empty: `ARIA(label: "")` is refused at its line. A text that the program itself holds is declared as
`Words`, and goes into a `Words` with others by interpolation. It needs no `Words(text) ?? "…"`, whose fallback nobody
could ever see:

```swift
import TypedHTML

let copyLabel: Words = "Copy link"

func copyButton(for title: Words) -> Button {
  Button(type: .button, aria: ARIA(label: "\(copyLabel) to \(title)"), children: [copyLabel])
}
```

Text made at run time, a `String`, becomes Words by `Words(text)`, which is `nil` when the text is blank, so the page
says what stands in: `Head(title: Words(album.name) ?? "Untitled")`.
Where a blank name is a fault of the data, and nothing should stand in for it, write
`guard let title = Words(album.name) else { throw BlankName(album: album.id) }` before the page is made, with an error
of your own that names the text. Words join into Words, `"\(title) - \(site)"` or `"Page \(number)"`, and are a `data-*`
value, `DataAttribute(name: "label", value: label)`. A form control's `name` is a `FormName`, from a literal or from its
id, `Input(name: FormName(email), id: email)`. A kit names a value it was given, `label.named("Card label", fileID:
fileID, line: line)`, so a refusal names which parameter was wrong and the site's line, and names it once, before it
hands it to several elements or makes other ids of it with `id.extended(by: "-help")`, so that one mistake is told once;
the page's `Hx` too, `hx.named("Card hx", fileID: fileID, line: line)`, which is otherwise refused as that of an element
the page never wrote. It asks `label.isBlank` where its fix of a blank one is its own, another spelling of the part, and
`autocomplete.isAppropriate(forInputOf: .number)` where its fix of a field that HTML does not have for that type of
`Input` is, and refuses what its own rules refuse with
`KitRefusal("Tabs: two tabs link to /jobs: give each its own page", fileID: fileID, line: line)` in its part's content;
one of a label stands inside the `Label`, so that the control is not refused as well for having no accessible name.
A kit's part that holds a request's question adds it to the page's `Hx` with `hx.confirming(question)`, and one that
hands out an element for a reply to swap out of band adds the swap with `hx.swappingOOB(.replace)`, which refuses an
`Hx(preserve: true)` at the site's line, as htmx would lose the element that it keeps.

A component is a part: a type conforming to `FlowPart` or `PhrasingPart` whose `content` is the list of nodes it
writes, one element or siblings of different ones (a field's label, input and help line), each chosen at run time.

What no type can hold, a page's test checks. `page.check()` walks the typed page, never its text, and returns one
line per rule the page breaks, naming where the element was written, its path and the fix:

```
Pages/Jobs.swift:42: body > main > form > button > a: interactive content inside <button>: move the <a> out of the <button>
```

It judges content models a type cannot hold (an `a` in a `button`), ids written twice and references to an id no
element has, the roles and `aria-*` ARIA in HTML allows, and a link, a button or a form's control (`input`, `select`,
`textarea`) with no accessible name; for this page it returns `[]`. It returns too, at their lines, what an element's
init refused: words that are empty, an id that is not one token, a `javascript:` URL, an attribute name the syntax
refuses. A mistake in one value is told once, at the first of the elements that take it. Of a reply to an htmx request, `reply.check()` says too where two elements are swapped out of band to one id and
the second takes out what the first wrote.

Text is written with its `&`, `<` and `>` escaped, and an attribute's value with those and `"`, so neither can end a tag
or an element, a `noscript` included, whose content a browser reads as raw text. A newline that begins the text of a
`Textarea` or a `Pre` is written twice, as a browser drops the first: a stored text would lose one at each save of its
form, and a listing its first blank line.

A mistake never stops the server: `render()` writes the page as well as it can, each value as it was given and escaped,
leaving out only what could break the markup or run what was refused (an attribute `attributes:` refuses, a
`javascript:` URL, a script's or a style's source that would end its element or a `noscript` around it, an htmx trigger
or timing that is refused, the children of an element nested past 128 levels, a part nested past them and each later part
of a type repeated on its path). A selector that htmx would read otherwise
than it is given is left out of its list, or one that finds nothing stands in its place, so no other element is taken
for the one that was meant; one refused for its spelling alone, as `.css("#list")` or an id with a space, is written. It
returns with the HTML what the inits refused, each at its line, for the server to log; a refusal's description
(`"\(refusal)"`) names no value it refused (an empty name, an id holding a space), which a page's data may have given:
`refusal.value` holds it, and `refusal.withValue` and `refusal.path` (which names an element by its id) are for a test,
not a log:

```swift
let page = signup.render()
for refusal in page.refusals { log.error("\(refusal)") }
respond(page.html)
```

A part that nests by a page's data, a reply and the replies to it, keeps its row and makes the next level in its
`content`:

```swift
import TypedHTML

struct ReplyRow: Sendable {
  let id: Int
  let text: String
}

struct ReplyThread: FlowPart {
  let reply: ReplyRow
  /// The rows that answer each, by its id.
  let answers: [Int: [ReplyRow]]

  var content: [any Flow] {
    [
      Article(children: [
        P(children: [reply.text]),
        (answers[reply.id] ?? []).map { ReplyThread(reply: $0, answers: answers) },
      ])
    ]
  }
}
```

The next level is made as the render reaches it, so no chain of built nodes stands in memory, and the 128 levels bound
how deep it is written, whatever the rows hold: a thread nested past them, one whose rows answer each other too, is cut
there and refused, and each later part of a type repeated on that path is left out with it, of which one refusal more
for each such type tells: the later answers of that thread, and, where one layout part stands around the page and in each
reply too, all that the page lays out with it after the thread, a reply form or a footer. So the part that lays out the page and the
one in each level of the data are of two types. On a page of many threads nested so deep, every thread after them is left
out too, a short one as well, and the same refusal tells of it. The levels do not bound how much is
written: a row that answers several rows is written under each, and forty levels of two rows that share their answers
are some 2^40 parts, which no render ends. So the site gives each row one parent, as a column of its table does, or
writes each row once.

A part that stores nodes (`let children: [any Flow]`) is for a slot: what a card or a page's layout is given to hold. The
128 levels are not counted through it, so a site that nests such a part once for each item of its data, by a loop or by a
function that calls itself, bounds the depth itself. Freeing the chain goes as deep as it does and ends the process where
the thread's stack ends: on one of 128 KB past 276 to 339 such parts with an element between each two (a debug and a
release build), and past some 860 with none.

A page's test renders it from rows of blank and odd text, as data can hold, and expects `check()` to return `[]`.

A page built in one function body costs a debug stack frame and a type check that grow with it, so a page is written
as parts, each its own function. The `TypedHTMLLint` build plugin, declared on a target by the `plugins:` line of the
manifest above, fails the build of a body that builds more than 100 elements, naming its line and the subtree to move
into a part:

```
/work/site/Sources/Site/Jobs.swift:12: error: jobsPage builds 141 elements in one body (limit 100): move the Section at line 15 (88 elements, class "job-list") into a part, e.g. JobList
```

It refuses three or more siblings of one shape too, each of two or more elements, which one part mapped over an array
writes once; both refusals end
with the first part it finds in the target or the modules it depends on, `(see <file>:<line>)`. It refuses a type or
protocol of the site's own declared `Flow`, `Phrasing`, `TableCell` or another of TypedHTML's node protocols directly,
whose content the page check cannot see (a `FlowPart`, `PhrasingPart` or a function returning the elements gives it),
and a literal `check()` would refuse: an element's `id:` or `class:` item empty or holding whitespace, a `javascript:`
URL, an `Attribute` name TypedHTML refuses (`aria-label`, `hx-get`, `onclick`), a `DataAttribute` name written with `data-`. A
name the site declares itself (its own `Node` or `Attribute`) is its own, unless written `TypedHTML.<name>`. A
`typedhtml-lint.txt` beside the package's `Package.swift` takes `--exclude <path>=<reason>`, a line per file left out.
`swift run typedhtml-lint --counts <path>...` prints each body's count. The plugin also refuses a target that does not
build with warnings as errors (the `swiftSettings:` line of the manifest above), as some refusals (`Words` written into
a `String`, `ID(stringLiteral: text)`) are only warnings, and a target of the package's manifest whose dependencies
reach TypedHTML (directly or through a kit) that does not declare the plugin, so a target building pages cannot skip
these rules by leaving it out; such a target that builds no page (a generator, a tool's tests) is named in
`typedhtml-lint.txt` as `--unlinted <target>: <reason>`, and a target that does not reach TypedHTML needs no line. A kit with a lint plugin of its own declares it in a
`typedhtml-kit.txt` at its package root (`--plugin <name>`), and a target whose dependencies reach the kit is refused
until it applies that plugin too, an `--unlinted` one as well. That check is made by
the build of the first target applying the plugin (a test target only when no other does), so it holds once one target
does. The check refuses only what it can follow: lists written out in the manifest, `let` constants and `+`; whatever
else gives a target its `name:`, `plugins:` or `swiftSettings:` is let pass, and the last line of that build's lint names
the targets it judged, and each it did not with the line of the manifest and what was not followed there; the lint of
any other target names the one whose build judges them.

A target that writes a class names the stylesheet that defines it, in `typedhtml-lint.txt`, with the path from that
file's folder and the command that builds it:

```
--stylesheet Site: public/site.css, built by npm run css
--unstyled SiteTests: the classes are the tests' own, drawn by nothing
```

A second stylesheet is a second line, one written by hand has its path alone, and `--unstyled` is for a target whose
classes no stylesheet defines, with the reason. A class whose name the plugin does not read (`Class(stringLiteral: …)`,
`Class.init` passed as a function, a literal in `"""`) is refused with either line. A stylesheet a kit ships, for pages
made of the kit's parts, has its path alone too, in the folder the build has the kit in, as
`--stylesheet Site: .build/checkouts/cider-ui/dist/site.css`; the kit's README says which of its stylesheets a page
loads. Then each class the target's sources write has to be named by a selector of one of its stylesheets, so a misspelt
one fails the build:

```
/work/site/Sources/Site/Jobs.swift:14: error: Class "text-secondry": no selector of public/site.css names it: if it is new, run npm run css and build again; if it is refused again, it is misspelt (the nearest there is "text-secondary"), or a mark no rule reads: delete it, or write what a script or a test finds the element by as an id: or a dataset: attribute; a class a script styles has its rule in a stylesheet typedhtml-lint.txt names
```

The build reads the stylesheet and does not build it: a class just written is refused until the command has run, and so is
every build while the file is missing, so a checkout builds its stylesheet first or keeps it in git, as a kit has to.
Tailwind's `group` and `peer` (`group/card` too) are defined while a utility reads them (`group-hover:underline`). The
classes are read from the Swift of the target and the declarations of the modules it depends on, whatever branch they are
on and whether or not a test renders it.

It does not catch:

- a class that is in the stylesheet and not the one meant (`mt-40` for `mt-4` while some page uses it);
- a class in the HTML of a `Raw`, or one a script sets;
- a class written where the declarations do not say that it is one. The plugin reads them without the compiler's types,
  and lets pass what they leave open, for example what is given to a name whose type is not written (`.init(tone: …)`,
  `.tinted("card")`), to a function, a method or a type that shares its name with one that takes a `String` there, to a
  closure after a call, or to a method of the system's (`names.union(["card"])`); what is given to a variable declared
  without its type, or to another value's property; and the keys of a dictionary;
- a class made of any text in some spellings, for example by `Tone.init` of a typealias passed as a function, by a
  metatype in a variable, or by a generic `T(stringLiteral: …)`.

A class in a file that a stylesheet takes by `@import` is in that file alone: name it with a line of its own.

`DESIGN.md` holds the decisions and their reasons.
