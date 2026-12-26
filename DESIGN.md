# TypedHTML: decisions and their reasons

## What it is for

Agents write the sites; a person rarely reads or writes this code. TypedHTML is judged by how early a mistake an agent
makes is refused, how plainly the refusal names the fix, and whether there is exactly one way to write each thing.
Brevity for a typist is not a goal. Its priorities, highest first: correctness (a page TypedHTML writes is the page the
caller meant, valid where it can say so); observability (a refusal names where it was written, decision 32); how fast
an agent's mistake is reported, with its fix (at compile time, else at the first render in a test, else by the page
check); then performance, which none of the three is traded for.

Evidence that shaped it: the owner's Go sites, 2026-12-10, about 5,660 lines of HTML-rendering code. Their history holds
13 markup fixes: a class on the wrong element or one the stylesheet lacks, 4; a kit's markup written by hand beside the
kit's own, 5; a child the kit's CSS does not accept, 1; a duplicate id, 1; an id referred to under another spelling, 1;
an empty required value, 1; a heading level chosen by the caller, 1. 101 of their 119 untyped attributes were htmx's.

Measurements below are Swift 6.4.2 on this Mac (arm64, macOS 27.2), 2026-12-10, unless they say otherwise. A type
check time is `xcrun swiftc -swift-version 6 -typecheck -I <the build's Modules> -F <the platform's
Developer/Library/Frameworks> -plugin-path <the toolchain's lib/swift/host/plugins/testing> -Xfrontend
-debug-time-function-bodies` on the page the decision names, the fastest of several runs, alternated with a worktree
of the commit compared where it compares two; constraint scopes are `-stats-output-dir`'s `Sema.NumConstraintScopes`;
a debug frame is `scripts/frame-sizes.sh`'s. A measurement of `LargePageTests`' pages is of each written as one
expression (interactive 393 elements, large 361, structured 322), a body decision 40's limit refuses (31).

## Decisions

1. **One way to write each thing.** An element is its `init` with labeled arguments: no modifiers, no result builder,
   no second overload for the same markup. A parameter has a default only when the value may be absent (`nil`, an
   empty list); a required one has none, so leaving it out does not compile. Children are an array literal, not a
   result builder: a page of 40 sections, 361 elements and 320 strings typechecks in 67 ms as arrays, 315 ms through
   a builder of `buildExpression` and a variadic `buildBlock`, 672 ms with `buildPartialBlock` (fastest of three);
   the builder's misplaced child is reported no better than the array's (an unavailable `buildExpression(_: any
   Flow)` names the fix as decision 5's overload does), so it buys nothing an agent needs.
2. **Content categories are protocols**: `Metadata`, `Flow`, `PhrasingOrHeading: Flow`, `Phrasing: PhrasingOrHeading`,
   `Heading: PhrasingOrHeading` (`h1` to `h6`). An element's children are typed by the category its specification
   allows (`P(children: [any Phrasing])`), so a `div` in a `p` does not compile.
3. **Structure is fields, not children.** An element whose children are fixed kinds takes them by name, in document
   order: `Ul(items: [Li])`, `Table(caption:colgroups:head:rows:foot:)`, `Picture(sources:img:)`,
   `Document(lang:head:body:)`. Decision 18 says how they are built.
4. **A transparent element is two types**: `A` takes and is `Phrasing`; `ABlock` takes `Flow` and is `Flow` alone; so
   for `Ins` and `Del`. One generic `A<Child>` conforming to `Phrasing` when `Child == any Phrasing` and to `Flow`
   when `Child == any Flow` does not compile ("'Phrasing' requires the types 'any Phrasing' and 'any Flow' be
   equivalent"), and with `Flow` unconditional, a block child in an inline `A` is reported at the `A`'s initializer,
   not at the child. With two types the error points at the child ("cannot convert value of type 'Div' to expected
   element type … 'any Phrasing'").
5. **A refusal names its fix.** Where the compiler's own words do not, an `@available(*, unavailable, message:)`
   overload says it: `P(children:)` given flow content reports "P takes Phrasing children: put a Flow element beside
   the P, or use Span", with the valid calls unaffected. It never names what was written: a `Span`'s says to write a
   `Div` in place of the `Span`, where flow may stand (`noRefusalOfAnElementNamesTheElementItselfAsTheFix`). An
   element that stands only in a parent's field has an unavailable `Flow` conformance saying where it goes (decision
   18). Decision 45 makes it a rule for every common mistake.
6. **Attribute values are typed.** An enumerated attribute is an enum with no string conversion (`InputType.email`);
   an id is `ID`, and an attribute that refers to an element (`for`, `aria-describedby`, `form`, `list`, htmx's
   targets) takes `ID`, never `String`, so a reference and its target are spelled by one value. An element ARIA in
   HTML allows no `aria-*` attribute takes no `aria:`; which ones an element and its role allow is decision 25. A URL
   is `URLValue`, as Foundation's `URL` would collide (13); it takes `init(_: String)` beside a literal, as a computed
   URL is ordinary, and the element that takes it refuses the scheme `javascript` (67).
7. **A choice the markup requires is a required enum**: an `Img`'s `alt` is `.text(Words)` or `.decorative`.
8. **Absence and repetition are `Optional` and `Array`**: each is a node of its element's category, writing nothing
   or its elements in order. They are the one way to leave a child out or repeat one; there is no fragment type.
9. **A component is a part**: a type conforming to `FlowPart` or `PhrasingPart` gives its `content`, a list
   (`[any Flow]`, `[any Phrasing]`), and stands where that category does; the page check walks each of it (33). What
   the part writes itself is not a parameter of its `init`, so a caller cannot set it. A list, not one associated
   element type: a field's label, input and help line, or a skip link and its nav, are one part the check sees into,
   and a part choosing `<a>` or `<button>` at run time needs no type parameter; a part of one element gives a list of
   one, so there is no second protocol. One protocol per category, as Swift cannot refine `Flow` or `Phrasing`
   conditionally on an associated type and `[any Flow]` is not itself `Flow`. Measured: a 613-node page written as a
   part's `[any Flow]` of one `Main` against the same `Main` returned by a function, 105 against 107 ms of type check
   (fastest of five) and 20,160 against 20,144 bytes of debug frame.
10. **Raw markup is behind SPI**: `Raw(reason:html:)` is visible only to a file that writes `@_spi(Raw) import
    TypedHTML`, and takes its reason, so every use is found by a search and explained where it stands. The reason is
    `Words` (42), as `InlineScript`'s is, so an empty one is refused at the caller's line (53) and a `String` one is refused
    naming the fix (45): a `String` let `Raw(reason: "")` stand unexplained. It is the one way to write markup
    into a page: `attributes:` refuses `srcdoc` (28), and every other value is escaped (12), but the sources of a `Style`
    and an `InlineScript`, which are refused when they would end their element or a `noscript` around it (29).
11. **Rules over a whole page are checked in tests**: `Document.check()` walks the typed tree and returns refusals for
    what no type can hold, each with the node's path and its fix (decision 33).
12. **Output is UTF-8 bytes** written by `HTMLWriter`, whose initializer and methods are internal: only TypedHTML's
    own types write, so nothing reaches the output unescaped but through `Raw` and the raw text of `InlineScript` and
    `Style`, refused when it would end its element or a `noscript` around it (decision 29). Text has `&`, `<` and `>`
    escaped, and an attribute's value those and `"`, as parsing.html's "Escaping a string" has it (a U+00A0 is left as
    it is, which the parser reads the same). Its quotes hold a value in its tag wherever the parser reads tags; it reads
    none in a `noscript` where scripting is on ("in body"), whose content is raw text to the first `</noscript`, inside
    a quoted value too. The parser gives `<` and `>` back, so they are escaped in every attribute, and the writer need
    not know whether it stands in a `noscript`. No other element built here has children read as raw text: a
    `textarea`'s and a `title`'s are escaped text, which the parser gives back, and an `iframe` has none. Rendering
    cannot fail and throws nothing.

    The parser drops one newline that comes right after the start tag of a `textarea` or a `pre` (parsing.html, "in
    body"), so a stored text lost one at each save of its form. Where the first text of either begins with `\n` or `\r`,
    which the parser reads as a newline too, the writer writes one `\n` before it, as syntax.html requires; no other
    page has a byte more. It marks where the element's content starts and decides as it writes a text there, which a
    part or a `Raw` in the `pre` may hold; one behind a tag, as in `<pre><code>`, is not the token the parser drops. A
    `Raw` that begins with a newline written as a reference (`&#10;`) still loses it. `FirstNewlineTests` holds it.
13. **No Foundation, no environment.** The library uses the standard library alone, so its names never collide with a
    site's imports and it builds fast on Linux; decision 35's source rules refuse any `import` under
    `Sources/TypedHTML` but `internal import AttributeRules`, a target of this package and no product, itself with no
    `import` at all: the name rules and their texts the library shares with decision 40's lint, the names `Hx`
    writes (27), and infra's ASCII bytes. Internal, so a consumer builds it but never imports it or sees its names.
    Nor does the library call a function of libm, which the compiler writes for `Double`'s `rounded()` and the like with
    no import to see: on Linux libm is a library apart, and only a program that imports Foundation or Glibc links it, so
    one that imported TypedHTML alone failed at `undefined reference to symbol 'round@@GLIBC_2.2.5'`. The suite never
    met it, as Testing links Foundation. `scripts/link.sh` links and runs such a program, `Tests/LinkFixture`. A
    linker setting for libm in `Package.swift` links it too, but the library needs none of libm, and the setting would
    go to every program that takes it.
14. **Elements are generated** from the WHATWG HTML index, ARIA in HTML and WAI-ARIA, pinned with their dates
    (`spec/`); a test compares the generated files with what the generator writes. Names are the specification's in
    UpperCamelCase; a name Foundation declares takes the suffix `Element` (`DataElement`, `ProgressElement`), found by
    typechecking each bare name beside `import Foundation`. A standard-library name takes none: TypedHTML's `Span`
    shadows the standard library's with no ambiguity, which is `Swift.Span` in a file importing TypedHTML.
15. **What TypedHTML refuses at compile time is tested**: each `Tests/CompileFail/*.swift` must fail to typecheck
    against the built modules, its first error the text its first line gives, whole but for what the compiler writes before
    a refusal of the library's, so a fix lost from it or left out of the line is refused (`scripts/compile-fail.sh`, in
    the gate). Warnings are errors there, as in a consuming package's build (46), so a deprecated overload naming its fix
    is a refusal (42).
16. **An attribute's keywords are one enum per keyword list**, named for the attribute (`Dir`, `Loading`); with its
    element's name in front when another row of the attributes table defines the same name (`InputType` and
    `ButtonType`) or when Foundation has the bare name (`FormMethod`: `Method` is the Objective-C
    runtime's, which Foundation re-exports). Attributes with one list share the enum of the shortest-named
    (`formmethod` takes `FormMethod`, `formenctype` `Enctype`), so an enum belongs to no element to nest in, and
    `Input.Type` would be the metatype. "The empty string", which the index lists beside the keyword it stands for,
    is no case; a list the index leaves open (`script`'s `type`) is `String`, but for `button`'s `command` (55).
17. **Where the index is not followed exactly yet**, each a simplification a later stage may lift: the transparent
    elements but `a`, `ins` and `del` (`canvas`, `object`, `slot`) take and are `Phrasing`; a starred category,
    which holds under a condition (`link` and `meta` are phrasing only in the body), is not typed; `hidden` is a `Bool`
    (its `until-found` is not typed); a value the index gives no keywords or number for (`rel`, `srcset`, `sizes`,
    `referrerpolicy`, every floating-point number) is `String`; `img`'s `src`
    is optional, as embedded-content.html requires `src` or `srcset`, which no parameter's type holds yet.
18. **Decision 3's elements are generated from a table of fields.** `Sources/generate/Structure.swift` gives each its
    fields in document order, beside each entry the pinned section it follows, so each element is in one place,
    `Elements.generated.swift`. What a field holds that is not an element is hand-written in
    `Sources/TypedHTML/Structure.swift`. An element of no category (`Li`, `Td`, `Option`) conforms to `Node` alone, so
    it stands only in its parent's field, and has an unavailable `Flow` conformance whose message names those parents
    and their field (decision 5): `Div(children: ["x", Td(…)])` reports "Td is not flow content: put it in
    Tr(cells:)", where the compiler alone said "cannot convert value of type 'Td' to expected element type … 'any
    Flow'". An unavailable `Div(children: [Td])` overload would not catch a `Td` in an array of mixed elements; the
    conformance does.
19. **The document.** The `html` element is `Document(lang:head:body:)`, which writes `<!DOCTYPE html>` before its
    tag; there is no `Html`, as nothing else holds one. `lang` is required: a page that does not give its language
    is read aloud in the reader's own (WCAG 2, success criterion 3.1.1). It is a `LanguageTag`, as every element's
    `lang` is: made from a literal, interpolated or not, as `ID` is, so a `String` variable does not stand for one,
    and checked where the element takes it, refused at that line (32, 53) on what RFC 5646's syntax refuses short of
    its registry: a literal's init cannot name its caller's line, the element's can. `lang=""`, a language unknown, is
    refused too: no site needs it. `Head(title:children:)` writes `<meta charset="utf-8">` first, then a `title`:
    semantics.html requires exactly one title outside an iframe's `srcdoc`, and a page without one is announced by
    its address (WCAG 2, 2.4.2). So there is no `Title` type and `Meta` takes no `charset`, each a second way to write
    what `Head` writes. `Head` and `Body` stay types of their own, as each takes its element's attributes. `Document`
    and `Head` take no global `title` attribute, which would read as the page's title.
20. **One of several kinds is a protocol; one of several shapes is an enum.** A field that takes any of a few
    elements takes a protocol they conform to, as decision 2's categories do: `Tr(cells: [any TableCell])`,
    `Select(options: [any SelectOption])`, `Hgroup(heading: any Heading)`. An enum of the kinds would make each cell
    `.td(Td(…))`, a second word for what the type already says. A field whose content model is one of two shapes is
    an enum: `Table(rows:)` is `.bodies([Tbody])` or `.rows([Tr])`; `Video(resource:)` `.src(URLValue)` or
    `.sources([MediaSource])`, as a media element with a `src` takes no `source`. An element whose requirements
    differ by parent is one type per parent, named from the index's description: `ImageSource`, in a `Picture`,
    requires `srcset`; `MediaSource` requires `src`. So `div` is two types: `Div`, flow content, and `DlDiv`, one group
    of a `dl` (grouping-content.html: "one or more dt elements followed by one or more dd elements"). A `Dl`'s groups
    are one shape for the whole list, `.bare([DlGroup])` or `.divs([DlDiv])`, as the specification allows either form
    but not both in one `dl`; `DlDiv`'s need: ciderui's dl.css lays out rows by `dl > div > dt`.
21. **One way where the specification has two.** "One or more" is a required first and a defaulted list of the
    others: `DlGroup(term:otherTerms:detail:otherDetails:)`, so a group lacking a term or a detail does not compile;
    an array checked at run time would refuse in a test what the type refuses at compile time. A `Colgroup` takes
    `cols` and no `span` (`<colgroup span=2>` is `<colgroup><col span=2></colgroup>`). An `Option`'s text is its
    label, so it takes no `label` attribute. A `Ruby` is one base and one annotation: text-level-semantics.html writes
    a ruby of several segments and several rubies of one each as the other.
22. **Where the content models are not followed exactly yet**, each a simplification a later stage may lift:
    script-supporting elements (`Script`, `Template`) where a list, a table or a `select` takes them; a `select`'s
    `button` (with its `selectedcontent`), `div` and `noscript`, an `optgroup`'s `legend` (so its `label` is required,
    as the specification requires without one), an `option`'s content beyond text, a `datalist`'s phrasing-content
    form; a nested ruby, or several annotations on one base. `video` and `audio`, transparent, take and are
    `Phrasing`, as decision 17's transparent elements do. What no field's type can hold is the page check's (33).
23. **ARIA is one `ARIA` struct, generated** from WAI-ARIA 1.2: a field per state and property, named without the
    prefix, typed from its "Value:" row: true/false a `Bool` whose false writes nothing; true/false/undefined a
    `Bool?` (`expanded: false` writes `aria-expanded="false"`, a collapsed control); number `String?` (decision 17).
    The value marked "(default)" is absence, so it is no case. The deprecated `aria-grabbed` and `aria-dropeffect` are
    not taken. One struct, not a struct per role: which states a role supports depends on the `role` an element is
    given at run time, and the role's implicit one on the element and its attributes, so per-role types would make
    the caller name the role twice; that check is the page check's (25). `ARIA` and `Hx` (27) hold their fields in
    one reference, as elements do (31): as structs holding their fields (`ARIA`'s 46), each defaulted `aria:` was a
    416-byte `ARIA?` in the caller's debug frame, and `LargePageTests`' pages took 590,032, 587,088 and 540,192 bytes
    (476,320, 481,648 and 429,760 with the elements already one reference), over a test thread's 512 KB stack:
    SIGBUS in debug, where release builds reuse stack slots and passed.
24. **The global attributes** typed are the index's but `omittedGlobalAttributes` in `Sources/generate/Spec.swift`,
    each with its reason there, which a site writes through `attributes:` (decision 28). Event handler attributes
    (`onclick`) are not taken: they run inline script; htmx and a `Script` file take their place, and `attributes:`
    refuses them. A keyword list of a state and its negation, `"true"` and `"false"` (`draggable`, `spellcheck`), `"on"`
    and `"off"` (`autocorrect`, a `form`'s `autocomplete`) or `"yes"` and `"no"` (`translate`), is a `Bool?` written
    as the keyword, as absent and off differ (an `input` with no `autocorrect` takes its form's, interaction.html). As
    enums, the on/off list would be one enum for the form's `autocomplete` and every element's `autocorrect` (16),
    named for one and read wrong at the other; a `Bool` belongs to neither, and reads as `spellcheck:` beside it.
    `autocorrect` is typed for the serial number field of a server that uses TypedHTML (`autocorrect="off"` beside
    `spellcheck` and `autocapitalize`), which ciderui's Swift kit's `TextField` wrote through `attributes:`.
25. **`role` is one `Role` enum and the page check judges it per element.** `Role` holds WAI-ARIA 1.2's roles an
    author may write (not abstract, not deprecated). An element takes `role:` when a row of ARIA in HTML's table
    allows a role other than its implicit one, and `aria:` and `hx:` when a row allows any `aria-*`; an element with
    several rows (`a` with and without `href`, `input` by type) takes what any row allows, as which row holds is a
    value set at run time. A role enum per element is not generated: the table's allowed roles hang on conditions (an
    `a`'s `href`, an `input`'s `type`, a `td`'s table's role, an `li`'s list's), so a per-element enum would be wrong
    for some rows; what a row allows beyond that is the page check's.
26. **A keyword `none` is never a case named `none`**: Swift reads `.none` given where an optional is taken as
    `Optional.none` and only warns, so `Video(preload: .none)` wrote nothing. Its case is `no` and the enum's name
    (`Preload.noPreload`); a hand-written enum the same way (`Paint.noPaint`, `HxSwapStyle.noSwap`). `Role` has no
    `none`: it is `presentation`'s synonym, which `Role` has.
27. **htmx is `Hx`**, the `hx:` of every HTML element that takes `aria:` (no SVG element's, 30), from htmx's pinned
    pages (`spec/htmx/`). One request at most, so the verb and URL are one value, `request: .post("/x")`. An element
    named by htmx's extended selector is an `HxSelector`: `.id(ID)` writes `#id`, the element's own value, in which each
    character that CSS escapes and each space that htmx trims is a `\` and six hexadecimal digits (`a,b` is
    `#a\00002cb`), so nothing that htmx splits a value at or starts a string at stands in it, and an id from a page's
    data is read whole in a list, in `sync:` and in `from:`; six digits need no space after them; htmx's bare `next` and
    `previous` are `.nextSibling` and `.previousSibling`, as Swift refuses `case next` beside `case next(_:)` ("invalid
    redeclaration"); in a trigger's `from:` they write `nextElementSibling` and `previousElementSibling`, which htmx's
    code takes as well, as its trigger parser takes what follows a bare `next` for that word's selector. Timings are the
    standard library's `Duration`.
    `vals` and `headers` are `[String: String]` written as JSON in the order of their keys' bytes (68), so no value is spliced into JSON by
    hand. What the pages leave open stays `String`: a `CSSSelector`'s text, a `Paint.color`. What `hx-trigger` and `hx-swap` split is
    judged as htmx reads it, by UTF-16 unit and JavaScript's `\s` (U+FEFF among it), so by scalar and never by `Character`: a `[`
    with a scalar that extends it is one `Character` that equals no `[`, and starts a filter all the same. A custom event's
    name holds none of what ends it there (whitespace, a comma, `[`) or starts a string (`/`, a quote), and is not `every`,
    which htmx reads as a poll whose filter starts at the next `[`. The selector of a
    trigger's `from:` or `target:` is one that htmx reads to its end, in parentheses where it holds whitespace or a
    comma, and what stands before it in the list ends too (a filter and `raw`'s text by 58), so its text never becomes a
    modifier, a filter or a trigger of its own; refused are one that needs the parentheses and holds a `)` or a `}`, at
    which they end, one with a `/` outside quotes or a quote with no partner, and one that begins with `(`, `{` or a
    quote.
    What else htmx splits, as its code has it (`dist/htmx.js`), is written so that it reads what was given, or is
    refused with its fix, and then written as 53 says.

    **A selector** (`Sources/TypedHTML/HxSelectorText.swift`) is split by `querySelectorAllExt` at each comma, one in
    CSS's brackets or strings too, before it looks for a keyword in each piece: `closest :is(form,fieldset)` is `closest
    :is(form`, which throws, and `fieldset)`. It is split at none between a `<` and a `/>`, which htmx takes off. So the
    page gives the CSS alone, and one that holds a comma is written between the two marks wherever htmx splits it, but
    in `hx-trigger`; one given with them is refused, so that a selector has one spelling. Refused is what the marks do
    not cover: a `<` or a `/>` in a string, which htmx counts too, where the item is then split, or where it leaves a
    mark open and another item follows. htmx takes the two for one piece then, and loses the second where that begins
    with a keyword, or throws where that has marks of its own; else both are found, as by a list of CSS's own. The
    second is not looked at: the rule is simpler for it, the escape is right in every list, and a list that passes does
    not come to be refused when the item after is changed. The last item of a list is taken. Refused too is, in
    `include:`, `indicator:` and `disabledElt:`, the word `inherit` between two commas, which htmx looks for in the
    whole attribute (beside an `.inherit` too, where it does no harm, as no page needs both). In a trigger's `from:`,
    whose parser starts a string at the `/`, no mark can stand, and refused is what htmx reads otherwise in pieces: a
    comma after a keyword, and in a `.css` a later piece that is a word of its own (`isOfHtmxsWords`) or loses what
    stands in a string, the space after a comma of a name (`.a\, b`), or that comma
    itself at the end (`.a\,`), as htmx drops the empty piece after it. `form, body` is refused there too, where the
    word is the same element, as one rule holds for all.

    A `.css` that starts with a word of htmx's (`htmxKeywords`) is refused with the case that says it, and so is a
    selector of a swap's `scroll:` and `show:` and of `.bySelector`, where htmx looks for its words too. Taken are
    `body`, the same element to htmx and to CSS, and `unset`, by which a page drops an ancestor's (hx-select.html).
    `window` in `scroll:` moves the element swapped in, not the window, which `show:` alone does, so `HxShow` has the
    window's two cases and `HxScroll` has neither, nor `none`, by which `scroll:` does nothing. `.this` is a word only
    as the whole value, so it is refused in a list, and in `from:`, as a trigger listens on its own element without. An
    escape that a fix gives is Swift source, which `EscapeFixTests` reads out of the message.

    **An out-of-band swap by the element's own id** (49) finds it by `#` and the `CSS.escape` of that id, a selector as
    any other: `true` for the id `a,body` replaced the page's body. So beside an id that holds a comma, or whitespace
    past ASCII, which htmx trims, the swap names the element as `.id` does, `outerHTML:#a\00002cbody` for `true`, which
    does the same to that element alone. In the `attributes:` of an element with no `hx:` the value is the page's own
    text, and is refused beside such an id with the value to write, in the style that stands there.

    **`sync:` and `params:`** (`Sources/AttributeRules/HtmxLists.swift`). `hx-sync` is split at each `:` and its first
    two pieces are the selector and the strategy, so its selector holds none, but an id's, written as an escape. The
    selector `unset` drops an ancestor's only as the whole attribute, so it is refused with a strategy. `hx-params` is
    split at each comma and each piece trimmed, so a name holds no comma and no whitespace at its ends and is not blank;
    and the whole value is first compared with htmx's own words (`HxParamsWord`), so `.only` is none of them alone and
    does not begin with `not `. In `.not`, and beside another name in `.only`, htmx reads those as names, and they are
    taken. A list that is refused would send what it leaves out: `not a,b` sends the parameter `a,b`, and an empty
    `hx-params` every one.

    **`unset`** is what `getClosestAttributeValue` reads as no attribute, for each that is inherited. A page's data
    brings it in `params:`, in `confirm:`, whose request would be sent unasked, and in `pushURL:`, as an address
    relative to the page's, beside htmx's other two words there, `true` and `false`. An empty `hx-confirm` asks nothing
    either, and an empty `hx-push-url` pushes an ancestor's or the request's address. To ask nothing under an ancestor
    that asks takes an element between the two whose `Hx` has `disinherit:`: the ancestor's own would take the question
    from every other element under it.

    **The htmx to serve** is the pinned one, which README.md names, held to `spec/htmx.date` by
    `readmeNamesTheHtmxThatSpecPins`. A site that serves an older one reads there what it meets, from `dist/htmx.js` of
    2.0.3 to 2.0.11 compared, and each difference below run in Chromium 156. 2.0.5 is the oldest that reads all that
    `Hx` writes: before it `inherit` in a list is no word of htmx's and is looked for as a tag, and a swap out of band
    by the element's own id looks for `#` and the id with no `CSS.escape`, so an id with a `:` or a `.` finds nothing;
    before 2.0.4 a list is not split, so one that begins with a word of htmx's is that word's one selector, one with a
    `<…/>` beside another item throws, and `nextElementSibling` in `from:` finds nothing. Later ones read the attributes
    alike, with three faults. 2.0.9 and 2.0.10 take `hx-push-url="false"` for no attribute, so a boosted request's
    address is pushed. Before 2.0.9 `hx-disabled-elt` takes `disabled` off after the request from a control that had it
    before. 2.0.5 and 2.0.6 judge a click by the innermost element clicked, so one on an icon in a form's submit button
    with a request of its own submits the form too, and in 2.0.5 one in a link with a request of its own follows the
    link; a boosted link is not met by it. `Hx` writes nothing round these, as serving the pinned version mends each.

    `hx-on*` is not taken (inline script): `attributes:` refuses it, and `dataset:` `data-hx-on*`, as an event
    handler, its fix a Script file, which `hx:` is not, and the listener the file adds, the attribute's event read
    as hx-on.html writes it (`hx-on::after-request` names `addEventListener("htmx:after-request", …)`). The htmx
    attributes `Hx` lacks (`hx-ext`, `hx-inherit`, …) go through `attributes:`, but the two more whose value htmx evaluates
    as script: `hx-vars`, always, which `vals:` stands for and, for a value computed in the
    browser, a Script file's `htmx:configRequest` listener, and `hx-request`, where it begins with `js:` or `javascript:`,
    which such a listener stands for. What `vals:` and `headers:` write begins with `{`, so
    htmx reads it as JSON. The names `Hx` writes are
    `AttributeRules`' `HxAttribute` (13), which its render writes and the refusals of 28 and 40 read.
28. **Two escape hatches, neither a second way.** `attributes: [Attribute]` writes an attribute TypedHTML does not type,
    after the typed ones: its name a `StaticString`, so a literal. Every element but `SVGTitle` takes it, and its init
    refuses (53) a name a parameter writes or a decision leaves out (`Option`'s `label`, `Video`'s `src`), any `aria-*` or
    `role`, a name `Hx` writes, any `data-*`, an event handler, a name whose value htmx evaluates (27, in `dataset:` too), a URL of the scheme `javascript` under a name that holds one (67, in `dataset:` too),
    `srcdoc`, whose value is a whole document that the parser runs (`Iframe(src:)` gives it a page of its own), a name given
    twice, or a name with a capital or a character a name cannot hold. Each rule but the repeat, with its text, is a function of `AttributeRules` (13) over
    its table the generator writes, one row an element type, which decision 40's lint calls on a literal too. A name a
    parameter writes or a decision leaves out is refused naming its fix in the init's own words, which the generator writes
    per element: the parameter's label (`http-equiv` names `httpEquiv:`), the other type that takes it (`InlineScript`'s
    `src` names `Script(src:)`), or what writes it instead (`Video`'s `src` names `resource: .src(…)`); the generator
    stops at a refused name it has no fix for. On an element that takes no `aria:` or no `hx:`, a role, `aria-*` or htmx
    name (in `dataset:` too; `hx-swap-oob` and `hx-preserve` excepted, 49, 69) is refused saying so, naming no parameter the element lacks: `Col's attributes give hx-get, but
    Col takes no htmx attributes`, and for role and `aria-*` the reason the generator writes per element, ARIA in HTML's
    for HTML's and the subset's for SVG's (30). An element that takes `aria:` and no `role:` (`Body`, 25) has `role` in its
    own row, whose fix is to leave it out. A name with a capital
    is judged as the attribute it stands for, its value with it, and where the element refuses that too the refusal is
    that one, of the name as written, so that no fix leads to a second refusal: `onClick` is refused as an event handler,
    and `HRef` with a `javascript:` value as what `href:` takes on an `A` or as `href` on a `Div`, and for the value beside
    it, but where the element takes no such attribute (an htmx name on a `Col`), as there is no value to put right then. It
    is said once, by the element that takes the attribute, as only it knows which parameters it has: `HX-Get` is `hx: Hx(…)` on a `Div`
    and refused on a `Col`, which takes no htmx attributes. `Attribute`'s init and a literal whose element the lint does
    not read say in one step what every element answers alike: of a `data-*`, an `hx-on*`, `srcDoc` and a name each element
    types, as `className`. A `data-*` that `Hx` writes, `dataHxGet`, is said in one step too, `pass it as hx: Hx(…)`, though
    a `Col` says that it takes no htmx attributes, as every element refuses the name. Of any other that some element refuses they say the name in lowercase, and that the element says
    what to write there, as elements differ: a `Col` takes no `aria:` and no `hx:`, and an event handler is told of `hx:`
    where that is taken (`aNameIsToldInTwoStepsOnlyWhereElementsDifferInIt`); that is what `check()` returns where a `KitRefusal` holds the attribute
    (53). Which attribute a name stands for is looked up, never put together: the name without its "-", ":" and capitals
    is the key (`attributeNameKey`) of one name in `knownAttributeNames`, which the generator takes from the HTML index
    with its event handlers, ARIA's states and properties, htmx's reference, what an element's row types and the
    parser's own tables (parsing.html). A "-" before each capital was a rule tried, and sent `ariaLabelledBy` to
    `aria-labelled-by` and `strokeLineCap` to `stroke-line-cap`, which pass and which no browser reads. No two of the
    names have one key today, and the generator stops where two come to have one. By hand are the properties whose
    attribute has another name: `className`, `htmlFor`, and those that begin with `default`, each on the elements that have
    it alone, as `defaultValue` is an `Input`'s `value`, a `Textarea`'s text and nothing on a `Div`. A name that is not
    found is not guessed: the refusal says what the parser makes of it and that TypedHTML does not know that, and, but on
    an element of HTML's, that a name of SVG's in two words has a spelling of its own, as SVG's names with a "-" are in no
    pinned page. The event of an `hx-on*` is looked up so too, among the HTML index's and htmx's, for the listener its
    refusal writes out; one with a capital that neither has may be a browser's own, in lowercase then as most are, or the page's, so
    the refusal says both and writes out none. As the "-" is left out of an event's key too, one the page fires itself as
    `drag-end` is taken for the browser's `dragend`. `theFixOfANameWithACapitalIsOneItsElementTakes` follows each fix on each
    element, and holds that a name to write is one that is known.
    A capital is refused on SVG's elements too, its fix the name in
    lowercase: the tokenizer lowers every attribute name and gives an SVG element's back its capitals (parsing.html,
    "adjust SVG attributes"), so the lowercase spelling is the same attribute and the one way; an SVG element compares
    its typed names without case, so `preserveaspectratio` on an `SVG` is refused naming `preserveAspectRatio:`. Accepting
    SVG's own capitals instead would give each such name two spellings. `dataset:
    [DataAttribute]` writes `data-*`; not `data:`, the name of `object`'s own `data` attribute, and refused when htmx
    would read it as an `Hx` attribute (`data-hx-post`). A run-time refusal, not a compile error, as a literal's text is not
    checked at compile time without a macro (32): `check()` returns it in the page's test, and the render leaves out an
    attribute whose name could end its tag (53). `Raw`
    (decision 10) stays the one way to write markup.
29. **Raw text elements.** A `script` with a `src` and one with its source require different things
    (scripting.html), so they are two types (decision 20): `Script(src:…)`, `src` required; `InlineScript(type:…,
    reason:, source:)`, behind the Raw SPI with a reason as `Raw` is, because its source runs as code, as dangerous as
    raw markup. `Style(source:)` is public: CSS runs no code. Each init refuses what would end or change its element, which the render does not write (53),
    ASCII case-insensitively: in a script `<!--`, `<script` and `</script`, which scripting.html's "Restrictions for
    contents of script elements" says to escape; in a style `</style`; in both `</noscript`, which ends a `noscript`
    around the element where scripting is on (12), and is refused wherever the element stands, as its init does not know
    where that is. A script's `<!--` is refused though
    scripting.html allows it when a `-->` follows: escaping it is what that section calls "the easiest and safest way",
    and the refusal names it. `Template(children: [any Node])` takes any node, as its contents are a fragment of their
    own. `Noscript` is flow content: in `head`, where it holds metadata, it is not built (a page's styles do not depend
    on scripting being off).
30. **SVG is a subset chosen by hand**, as no pinned index lists SVG's elements: what sites draw and icon sets use.
    `Sources/generate/SVGTable.swift` lists its elements, each with its own parameters (a label that is the SVG
    attribute it writes, so decision 28's capital rule reads it, and an `SVGValue` type), the order it writes them where
    that is not label order (`SVG`'s `width`, `height`, `viewBox`, `preserveAspectRatio`), which shared parameters it
    takes, each shared attribute it leaves out with its fix, and the elements that hold it. The generator emits them
    into `SVG.generated.swift` as it emits HTML's (31's `Storage`, 32's line, 45's value refusals) and gives the lint
    their names and refused attributes from the same table, so it reads no hand-written Swift for SVG. The table is
    Swift in `Sources/generate`, as decision 18's structure table is, not a file under `spec/`, which holds pinned
    upstream pages only; an `SVGValue` case is what a parameter may be, so a type the emitter cannot write does not
    compile. The value types (`Paint`, `ViewBox`, `SVGLength`, `PreserveAspectRatio`, the stroke keywords) are
    hand-written in `Sources/TypedHTML/SVG.swift`, each beside its text and its check. ARIA in HTML has no rule for
    SVG's shapes: role and `aria-*` are taken by `SVG` alone, the subset's choice, and `attributes:` refuses them on
    another element saying the element takes none (`Path takes no role or aria-* attribute`). No SVG element takes `hx:`
    (27). Lucide needs nothing else: its files draw with `path`, `circle`, `rect`, `line`, `ellipse`, `polyline` and
    `polygon` and the attributes the subset types (lucide-static 1.61.0's `icon-nodes.json`).
    Numbers are `Double` written without `.0` (`r: 10`), unlike decision 17's HTML numbers: each is a plain number in
    SVG's grammar, as in the source an icon is copied from; one not finite is refused naming its element and parameter (`Rect
    width nan`). A common attribute an element takes no parameter for is refused through `attributes:` saying why (`Line`'s
    `fill`: a line has no inside). An `SVG`'s `width` and `height` and a `Line`'s ends are an `SVGLength`,
    `.number(_:)`, `.em(_:)` or `.percent(_:)`: every Lucide icon is `width="1em"`, ciderui's field error glyph
    `1.171em`, and ciderui's console chart draws its grid as `line`s across a box of no `viewBox`, `x2="100%"`. The
    other shapes' coordinates stay numbers until a site needs one otherwise. No `.px` (a plain number is CSS pixels
    already). No available literal conformance, so `width: 16` does not compile and a size says its unit (an unavailable
    one names the cases, decision 45): measured on `LargePageTests`' 48 SVGs written so, 92,524 constraint scopes to
    92,719 and the interactive page 433 to 469 ms (fastest of five, near noise). `SVG(preserveAspectRatio:)` is
    `.noAlignment` (SVG's `none`, decision 26) or `.align(SVGAlignment, SVGMeetOrSlice)`, the attribute's grammar whole,
    as decision 16 types a keyword list whole; its need: ciderui's chart stretches its bars with
    `preserveAspectRatio="none"`. The other presentation attributes (`opacity`, `transform`, `fill-rule`) go through
    `attributes:`; a shape's own `title` child is not built.

31. **An element is one reference.** Each element, HTML's or SVG's, and `ARIA`, `Hx` and `Autocomplete`, is a struct
    holding one internal `final class Storage: Sendable` of `let`s, which renders it: a value outside, one reference inside, as
    `Array` and `String` hold a buffer. A public class was the alternative for `ARIA` and `Hx` (one reference too), and
    is not taken: every public type stays a struct, so a caller never meets identity. Root cause: a debug build keeps
    every value a one-expression page builds in that function's stack frame, each element and each argument its init is
    given, defaulted ones included, and a test runs on a secondary thread with a 512 KB stack, as a site's handler does
    on Dispatch's threads. Measured by `scripts/frame-sizes.sh` (the sum of a function's `sub sp, sp, #…` in `objdump
    -d` of the debug test binary), the interactive, large and structured pages of `LargePageTests`: with elements
    holding their fields, `Div` and `P` 288 bytes, `Input` 680, `Table` 1,168, the frames 155,440, 133,664 and 129,280
    bytes, about 260 bytes a node; with `Storage`, each 8 bytes and the frames 38,752, 19,552 and 18,880. Decision 40's
    limit refuses such a body; `LargePageTests` writes the same pages as parts of 20 elements at most, rendering the
    same bytes, whose debug
    frames are 3,248 bytes (a product card), 2,080 (a section) and 1,072 (a table), and the gate fails each over about
    twice that, and each other part of the file over a budget of `one-gate.json`'s too, as an element's fields back in
    its struct would put some 260 bytes a node there. Rendering each page
    1,000 times in release, the best of two runs of three: 22.3, 14.5 and 87.1 ms with fields, 22.4, 16.0 and 78.0 ms
    with `Storage`. Not taken, for performance alone: children held in the struct beside an attributes `Storage` that is
    `nil` when every attribute is at its default, so a bare element fits an existential's 24-byte inline buffer and
    costs no allocation; every element keeps where it was written instead (32).

    The 512 KB: `pthread_attr_getstacksize` of a new attribute gives 524,288 bytes, and `pthread_get_stacksize_np` of
    the current thread gives 536,576 inside a Swift Testing test (synchronous and `async`), a Foundation `Thread` and
    a `DispatchQueue.global()` block, against 8,372,224 on the main thread, which is what `ulimit -s` (8,176 KB)
    sets (printed by a test and a program built for it). So **a site writes a page as parts**: a part's content is
    its own function (`FlowPart.content`, evaluated when the render or the check reaches the part), and a page
    function composes parts, so a frame holds one part's elements.

    On Linux (arm64, a program printing `pthread_attr_getstacksize` of a new attribute and of `pthread_getattr_np`
    inside a new pthread, a `DispatchQueue.global()` block and a `Task.detached`): in the `swift:6.4.2` image, glibc,
    all four 8,388,608 bytes, glibc's default being `ulimit -s` (8,192 KB there); built with the Static Linux SDK 0.1.0
    (musl 1.2.5) and run in `alpine:3` and `ubuntu:24.04`, a new attribute 131,072 and each thread 133,736: **128 KB,
    the smallest** a site may run on, so the cap below and the frame budgets above are set by it. A site has it where it
    deploys by that SDK, as it may and most need not. Such a site raises it at link time, `swift build -Xlinker
    -z -Xlinker stack-size=1048576` (or `linkerSettings: [.unsafeFlags(["-Xlinker", "-z", "-Xlinker",
    "stack-size=1048576"])]` in its executable), which musl reads as the default of every new thread: each form seen
    giving all three 1,051,240 bytes. `StackTests` runs its pages on a thread made with 128 KB, so the claim holds in
    a debug build on either platform. The Static Linux SDK has no Swift Testing module, so the suite itself runs
    under glibc (decision 34).

    **Nesting depth costs heap, not stack.** The render and the page check are loops over a stack of steps of their own
    (`HTMLWriter`'s and `PageWalker`'s, decision 35's accumulators): an element writes its start tag and attributes at
    once, gives each child to `child` or `visit`, and what it writes after its first child (its end tag, a field after
    its children) waits on that stack behind them. The check's tree holds its children as the node tree does, and its
    rules run in one pass over the elements in document order, the ancestors and the path's segments
    kept on stacks and a path's text joined only for a refusal. A walk recursing once per element held 250
    (render) and 100 (check) levels on a 128 KB thread in debug on macOS, 200 and 75 under glibc. Release, each page of
    `LargePageTests` (interactive, large, structured) 1,000 renders and 100 checks, the best of three runs alternated
    with the recursive walk: render 80.1, 22.4 and 14.5 ms recursive, 106.3, 42.8 and 28.8 as a loop (each element a
    step and its end tag another); check 104.2, 66.9 and 63.0 ms recursive, 71.5, 42.0 and 34.0 as a loop (a visit had
    copied its ancestors and its path's text). Taken for correctness, which the priorities above put before
    performance: a deep page does not kill a handler's thread while it renders or is checked.

    What stays bounded by the stack: freeing a tree. A `Storage`'s release frees its children within it, one nesting per
    level, and so does a check's element (`CheckedElement`), freed when `check()` returns. In debug on macOS
    (2026-12-11; the stack asked of `Thread`, which gives 24,576 bytes more, found in 4 KB steps), `check()` alone of a
    tree at the cap built on another thread needs 53,248 bytes, as building, rendering, checking and freeing it on one
    thread does: the check's free goes as deep as the node tree's and no deeper, so the cap's margin below holds for
    both (a flat array owning the check's elements needed 20,480, and bought nothing the node tree's free does not
    already spend); musl is not measured. In debug on a 128 KB thread, a `Div` chain built, rendered and dropped: on
    macOS 295 levels freed and 300 died of SIGBUS; under glibc in the `swift:6.4.2` image 205 freed and 210 died of
    SIGSEGV; under musl (the Static Linux SDK's binary on its own default thread in `alpine:3`) 210 freed in 10 runs of
    10, 215 died in 6 of 10, and past that a run sometimes passed, the overflow landing in memory that was mapped.
    Freeing children in a loop needs a `deinit` that takes them out of a stored `var`, which decision 35 refuses in a
    class, or a queue of releases outside the node, a cost on every element of every page; instead each element's
    init bounds the tree below it (53): it records the levels its fields hold, and keeps none of its children when
    they hold 128, so no tree is taller than the cap but by the level or few that fields add (a `Details` over a
    `Summary` at the cap, a `Table` over a cell), a tree of elements from data of any depth included.

    **A part that holds nodes already built is not counted through.** It is a site's own type, whose nodes an init
    cannot see, so it is one level to the element that takes it, and a chain of such parts, each in the next, is as tall
    as the site builds it. The render and the check stop at the cap; freeing the chain recurses, and ends the process
    where the stack ends. The parts freed, on Linux x86-64 under glibc (2026-12-24), debug and then release: with an
    element between each two, as a loop of `Div(children: [Card(children: [node])])` has it, 276 and 339 on a thread of
    128 KB, 1,152 and 1,404 on 512 KB; with none, `Card(children: [node])`, 864 and 876, 3,584 and 3,600. A function
    that calls itself for each level dies of its own frames first in debug (at 107 and 171 levels on 128 KB); in release
    it builds 824 with an element between, more than are freed. So a site makes no such chain: a part that nests by data
    keeps its row and makes the next level in its `content`, as README.md shows, and the cap bounds it
    (`aLongChainOfRowsIsCutAndFreedOnMuslsThreadStack`); a part that stores nodes is for a slot.

    Weighed and not taken: a public type in which a part keeps its nodes, which counts their levels as it is made and
    is cut at the cap as an element's children are, with a protocol by which an element asks a part for it. It bounded
    both chains in a prototype. But it holds only where every part that stores nodes uses it, a second way to write a
    slot that a lint would have to hold in every kit; it makes building an element around a part take two to three times
    as long; and it does not reach what else recurses with such a chain, the frames of the function that builds it and
    the freeing of the site's own nested rows, which takes as much stack as a chain of parts with no element between.
    Nor were these: a list of releases outside the node, for an element's children or in such a type, needs state of
    each thread's own, kept outside every value, and nodes taken out of a class while it is freed, both of which
    decision 35 refuses, and an element's alone does not reach a chain with no element between.

    **So the render and the check stop at 128 levels**, an element and a part each a level (`nestingLimit`). Real
    pages are far below: ciderui's 74 example fragments nest at most 8 deep (console-table/selected, footer/directory),
    so a whole page is some 15 to 20; and the deepest tree accepted is one a 128 KB thread frees with about 40% of the
    stack left to the handler's own frames below it (128 of musl's 210). Without the cap, a part that contains itself
    grew the walk's heap until the process was killed, and a part whose content is itself looped forever. Past the cap
    the render and the check's walk enter no part's content, which ends a part that contains itself once; one that
    contains itself more than once ends by decision 53's rule. A built element is written and walked whole, as it ends
    (53); `check()` returns one refusal for the first level past it, beside the others, at the recorded line of the
    deepest open element, naming the levels' first
    three and last four, each element with its line, and the parts met more than once on the path: `<site>: main
    (Site.swift:9) > Comments > div (Comments.swift:4) > … > Comments > div (Comments.swift:4): nested deeper than 128
    elements and parts: Comments contains itself; give its content a case that holds no Comments`, or `A and B contain
    each other` for two. A part records no line (it is a site's own type), so for a part whose content is itself, with
    no element between, the refusal names the part where a file stands, at line 0. The check's walk counts every
    element it enters, so an empty element one level past the cap, below a part, is refused; a built tree alone
    reaches it only by the level or few its fields add, as its inits cut it at the cap (53); a site's own node that renders elements the walk cannot see is
    written whole and refused nothing (36). The count cost
    nothing measured: 1,000 renders 103.9, 41.5 and 28.3 ms against 105.9, 41.8 and 27.7, 100 checks 71.7, 43.2 and 34.5
    against 74.3, 43.6 and 34.1 (best of two runs of three, alternated).

32. **Every refusal names the caller's line.** Every init that can refuse, and every element's, ends with `fileID:
    StaticString = #fileID, line: UInt = #line`, after the children; an element keeps them in its `Storage`, so the page
    check names the line of the element a refusal is about, and a value with an init of its own (an `Hx`, a
    `DataAttribute`) or that a kit named (48) names its own. What a refusal does is decision 53's; it was a trap through
    `fatalError(_:file:line:)`, until data reached one and ended a server. `ID`, `Class`, `CSSSelector`, `LanguageTag`,
    `Words` and `FormName` are literals, whose init cannot take its caller's line, and checking a literal's text at
    compile time needs a macro, whose swift-syntax dependency decisions 35 and 40 refuse; so they are checked where an
    element, `ARIA` or `Hx` takes them and refused naming that line.

    The place is kept in release builds too, unlike Flutter's track-widget-creation, Jetpack Compose's source
    information and React's `__source` and owner stacks, which keep it in development builds only: a refusal `check()`
    returns in a release build names the caller's line as a test's does, and keeping it measured no cost (the three
    large pages' debug frames 37,632, 20,176 and 19,792 bytes against 38,752, 19,552 and 18,880 without it, their
    release render 21.7, 14.9 and 74.9 ms against 22.4, 16.0 and 78.0, within noise).
33. **The page check.** `check() -> [Refusal]` on any node walks the typed tree, never the rendered string: each
    element's generated `walk` enters its name with the attributes its render writes (one `AttributeWriter` writes
    them for both), the place it was written (32), then its children in document order. A `Refusal`'s
    `description` is one line, `<fileID>:<line>: <path>: <problem>: <fix>`. First for each element come what its init refused and
    what the values it took refused, each at its own line (53). A whole `Document` is judged for
    references to ids too; any other node is a fragment, whose references may point outside it. A `template`'s
    contents are a fragment of their own. `Raw` (but the ids and the labels its markup writes, decision 36), the source of
    `InlineScript` and `Style`, and a node type of a site's own that is not a part are opaque: what they hold is not
    judged. Every node type of the library's is a `WalkedNode`, so none is opaque by omission:
    `everyNodeTypeOfTheLibraryIsWalked` (`SourceRulesTests`) reads each declaration of `Sources/TypedHTML` that conforms
    to a node protocol, unavailable ones aside.

    Generated from the pinned pages where they are tables: indices.html's content categories, ARIA in HTML's rules table
    and WAI-ARIA 1.2's role characteristics. The generator keys each row of the rules table by what reads it (an
    element's name, an `input`'s type, or a constant for a row a condition chooses, `a` without `href`), and stops on a
    row it cannot key, so the page check names no row id. Hand-written in `PageRules.swift`, each citing its section:
    the rules the specifications give in prose (refused descendants, ids, `aria-hidden` on what is focusable, …).

    A check takes a time that grows as the page does, so a list of any length is tested: what an element is judged by
    beside others is counted once for them all, and not searched by each: its place among its siblings, the first control
    and the words of a label (`PageLabels`), the columns of a table and the rows of a row group (`ColumnGroups`, whose
    walk of the rows goes no further than the columns the table's groups have, and keeps a row for no column past those
    that the row group's cells cover, as a table of 1,000 `Col(span: 1000)` and 1,000 row groups has a million columns
    for each). `checkTakesATimeThatGrowsAsThePageDoes` holds a page of each such kind, by the way of `Growth` (68).
    Before, 10,000 siblings took 1.2 s in a release build. The first column that no cell above covers is found in a tree
    of the rows that the columns are covered to (`CoveredColumns`), as each row below cells whose `rowspan` covers many
    columns passed them one by one.

    Not judged, each by a reason: interactive content in `summary` (its content model, phrasing and headings,
    restricts none); ARIA in HTML's rows whose roles hang on what the walk does not model (`li`, `td`, `th`, `tr`
    by their table's or list's role, `label`, `figure`, `div`, `summary`, custom elements); its prose rules outside
    the table (`aria-checked` on a checkbox `input`). A focusable element is decision 36's approximation of
    html-aria.html's definition, which hangs on the browser.

34. **Linux is proven by the gate, on Linux.** The gate's steps run there as they do on macOS: the build, the body
    sizes, the whole suite and the lint plugin, under glibc. Two more steps are Linux's alone: `link` (13), and
    `static-linux`, whose `scripts/static-linux.sh` builds the library for `x86_64` and `aarch64` with the Static Linux
    SDK, into `.build/static-linux`, apart from the build the tests run. A site may deploy a static binary and most need
    not: the step is for those that do. It builds debug: the library has no condition on the configuration, so release
    would add the optimizer's own faults alone, and it took 74 and 100 s where debug took 15 and 20 (both processors,
    from nothing, on a loaded machine of 24 cores, 2026-12-24). An SDK builds only
    with the compiler of its own release, so the script takes the SDK of the `swift` it finds, not of a release it
    names, which would fail once GitHub's machine has a newer one. Not run on Linux: the compile-fail snippets and the
    frame sizes, which read the Xcode toolchain's output, and the tests on `aarch64`, as GitHub's machine is `x86_64`.
    For `aarch64` the static build compiles the library, the suite runs on arm64 on macOS, and no source of the library
    holds a condition on a processor or a system.

35. **A value never changes, and a render or a check reads nothing but the node.** So a page writes the same bytes
    and the same refusals in every run, and a value is safe to share across threads without a lock. Held three
    ways:
    - `Tests/SourceRulesTests` reads every file of `Sources/TypedHTML` and `Sources/AttributeRules` (13) and refuses
      what can change a value or reach outside the node (`@unchecked`, `nonisolated(unsafe)`, a stored `var`, a public
      class, any `import` but 13's, and the names `impureNames` lists with what each reaches). The rules are
      `sourceFindings` in the `SourceRules` product, with the small lexer decision 40's tool shares (not swift-syntax,
      which a consumer would download and build for one test), so a package building parts on TypedHTML applies them to
      its own library from its tests, naming the modules it may import and adding its own rules over the same tokens
      (any bytes lex, and any tokens are read by the rules, without a trap: strings nested in one another's interpolations,
      and elements in one another's lists, wait in a list of the reader's own, not on the thread's stack, and are read in
      a time that grows as they do; bodies, `{` in `{`, thousands deep take the square of their depth). Such a rule asks which mark, keyword or name a token is by `Token.code`, reads
      what a string or a regex holds by `Token.literal`, and quotes a token by `Token.written`, whose comments say what
      each gives: the string `"{"` is never taken for the brace. `Token.text`, one name for the three, is unavailable
      and names them (45). `code` is `nil` for a literal and not `""`, which a comparison can meet by mistake; and an
      optional joined, or put into a message under warnings as errors, does not compile. `literal` is as written and not
      the value it stands for: a string with an interpolation has none, nor one with an escape Swift does not define,
      and a regex's escapes are its own syntax; `Token.literalSegments` decodes a string's text. Not taken: `written`
      and `literal` alone. `written == "{"` is right too, as a literal's `written` begins with its delimiter, but a
      search in it (`hasPrefix("#")`, `contains("<")`) meets a literal. The lexer, those rules and decision 63's init
      reader are the product's public surface, which `thePublicSurfaceIsTheLexerTheRulesAndTheInitReader` holds; what
      only `typedhtml-lint` and this package's tests use is `package`, so it can change with them. No compile-time check
      was found: the compiler accepts a stored `var` in a `Sendable` struct. Swift 6 already refuses a stored `static
      var`, so that rule only says why earlier.
    - The one exception is by shape, not by name: a stored `var` stands in a struct whose own inheritance clause is `~Copyable` (not a generic
      parameter's), whose one owner is
      the only one to see it change. Those are the accumulators of one pass (`HTMLWriter`, the page check's walker);
      what they gather comes out as `let`s.
    - `Package.swift` makes the compiler's `ExplicitSendable` warning an error for each target another package may take
      (`TypedHTML`, `SourceRules` and the `AttributeRules` both depend on): a public type that does not say whether it
      is `Sendable` does not compile, and the conformance it states is checked. Without it the type compiles here and
      is first refused in the package that shares it.
    `DeterminismTests` renders and checks each page of the suite twice and compares, within one process: a
    `Dictionary`'s or `Set`'s order differs between processes, which exact outputs in the tests hold.

36. **The page check refuses no valid markup it can read; what it cannot read, it lets pass.** A refusal of valid
    markup is a correctness bug, as it sends an agent to "fix" a correct page; a refusal missed is recorded and may
    stay. Each false refusal found has a test in `PageCheckValidMarkupTests`. What stays approximate:
    - The ids a `Raw` writes, and the `for` of its labels (42), are read by `rawMarkup` (`RawMarkup.swift`), an
      approximation of parsing.html's tokenizer. Named character references in an id other than `&amp;`, `&lt;`, `&gt;`,
      `&quot;`, `&apos;` are kept as written, so an id spelled `&eacute;` in `Raw` and `é` in a typed reference is
      reported missing, and a `Raw` label whose `for` is spelled so does not name its typed control: false refusals
      left, as a named reference in an id is rare and named-characters.html is not pinned. Markup a `Raw` leaves open or
      closes is not matched with the typed tree, but where one leaves a `<label>` open, a control or a button of the
      document that stands in no typed label passes (42); the references `Raw`'s own markup makes are not judged.
    - Focusable: `iframe`, `embed` and `audio`/`video` with `controls` count as focusable; an element hidden by CSS
      does not.
    - An element hidden by a stylesheet or its `style` is judged for its name as if it were shown (42), a false refusal
      left where it needs none, as a file input a script opens: a class's rules are not read, and to let each element
      with a class pass would end the rule. `hidden: true` says it in the markup, which the check reads, and the refusal of
      a control that has no label names it beside the label and the `aria-label`.
    - A button with no content in a fragment is refused, though a label outside the fragment may name it (42).

37. **An absent optional parameter defaults to `nil`, though `.none` typechecks faster.** A call to an init of 40
    `Int?` parameters defaulted to `nil`, given one argument, costs the caller's type check about 83 constraint
    scopes, the same when left out; `= .none` 7, `= Int?.none` 4; 40 parameters `= 0`, `= false` or `= []` about 5 in
    all. Written `.none` everywhere, `LargePageTests.swift` fell from 93,036 scopes to 45,826 and its pages typechecked
    in 394, 96 and 97 ms from 455, 113 and 106 (interactive, large, structured; fastest of five). Not taken: the debug
    frames grew fourfold, the interactive page's from 37,632 bytes to 151,344, the large and structured pages' to
    61,024 and 57,936, and `StackTests`' 128 KB thread died of SIGBUS. A `nil` default is the compiler's nil-literal
    default, made inline at the call; any other default is a value the call keeps a debug stack slot for, one per
    parameter of every element (decision 31's cause again). Why `nil` costs more scopes is a guess, not read in the
    compiler's source (a `nil` default seems to enter each call's constraint system as a literal). Correctness ranks
    above how fast an error is reported, so decision 35's `sourceFindings` refuses a parameter defaulted to `.none`.

    Why the interactive page took four times the others: a one-expression page is one constraint system, and its
    cost grows faster than its size. The same page with 6, 12 and 24 of its cards typechecks in 38, 110 and 394 ms
    (with `.none` defaults; the scopes grow linearly, the time per scope with the system), and its cards carry more
    arguments than the other pages' elements: an `ARIA`, an `Hx`, two `SVG`s with a `ViewBox`, numbers and paints,
    each argument more type variables in the one system. 48 `SVG`s left empty took 213 ms, with their arguments but
    no children 361. Number literals were not it (`16.0` for `16`: 378 ms), nor the implicit members (`Paint.noPaint`
    for `.noPaint`: 432). Written as decision 31's parts, each card its own function, the page and its 24 cards
    typecheck in 87 ms in all, against 455 as one expression: a site that writes a page as parts gets its type
    errors five times sooner, beside the smaller frames.

38. **An element or attribute is emitted when gomponents offers it or a site needed it.** The generator writes an
    element of the index, and an attribute on each element whose row of the index lists it, only when
    maragu.dev/gomponents' `html` package (`spec/gomponents/`) has the name, or when it is a row of
    `Sources/generate/Additions.swift` naming the site or part that needs it. The set is a choice of what to offer,
    not a shape: gomponents' list is a curated set many real sites use, the owner's five among them, so it is the
    evidence of need; how each name is written (its type, its parameter, its keyword enum) is this library's own,
    from the index and the decisions above, never from the Go source. `GenerateTests` holds every emitted name to
    gomponents' lists or an addition and refuses an addition with an empty need, one gomponents has or one no pinned
    table lists. What is not emitted (`swift run generate` prints it): an element (`bdi`, `bdo`, `map`, `math`) goes
    through `Raw` until an addition brings one, and an attribute of an element built through `attributes:`, which
    refuses only what a parameter writes or a decision leaves out (28); the page check's rules that read such an
    attribute (a track's `srclang`, a source's `media`, an `img`'s `usemap`) read it the same from `attributes:`. The
    content models stay the whole index's, and so do the page check's tables: an element left out is written only
    through `Raw`, so no typed child of it can be. The rule is taken for what each name rests on, not for size: every
    typed name has a site behind it, and a new one comes with its need.

39. **A kit's part derives its values from the page's.** A part builds its element from the page's attributes and its
    own (ciderui's decision 80), so it may need to read or extend them; each operation comes with that need, and
    goes when the need does.
    - No `ARIA.joined(with:)`: no part takes the page's `ARIA` beside ARIA it wires itself; one that would takes the
      properties it does not wire as parameters of its own, so a conflict does not compile.
    - `Class.name` is public: ciderui's Swift kit cannot refuse a site's class in its own namespace (`cui-`) without
      reading it. `URLValue` stays unreadable: a URL is compared with `==`, and `isBlank` says whether it leads anywhere
      (67), which is all a kit does with one.
    - `ID.extended(by:)` is the page's id followed by the kit's suffix (`email` and `"-error"` give `email-error`),
      refused at the caller's line (32, 53) when either part is not an id's one token, or under the page's name (48),
      which the longer id keeps. Its need: ciderui's Swift parts
      build their lines' ids from the page's, so they take the page's `ID`, the one value its `Label(for:)` and
      references spell. Not a public getter, as `Class.name` is: the text would come back as an `ID` only by
      interpolation, `"\(id.value)-error"`, a second way to build one, with the suffix unchecked at the kit's line;
      nothing the kit does needs to read an id, only to derive one, and `ID` is `Equatable`. A control's name from the
      same `ID` is `FormName(id)` (43).
    - `ID.extended(byKey:)` is the id followed by the key of a row, any text of a page's data. An id has to be one
      token, and beside `Hx(preserve: true)` a name in CSS (69), and two rows may not share one; the library holds both
      rules, so it holds the encoding: a site's own that wrote "-" for each other byte gave two rows one id. ASCII's
      letters and digits stand as they are, every other byte of the key's UTF-8 is "_" and two lowercase hexadecimal
      digits, and an empty key is "_" alone: `("card-" as ID).extended(byKey: "Side B")` is `card-Side_20B`. "_" is so
      written too, as "_5f", so after one and the same id two keys that differ in a byte never give one id; and what is
      written holds nothing that CSS escapes, so the id is a name in CSS where its base is. "-" is written "_2d", so a
      key as it is written never holds "-", and what follows a key begins with "-" to stand apart from it, as
      `extended(by: "-error")`: the row `a`'s `card-a-error` is then never the id of the row whose key is `a-error`,
      which is `card-a_2derror`. The suffix "0" would make of the row `a`'s id that of the row `a0`. The id of a row of
      two keys is `base.extended(byKey: album).extended(by: "-").extended(byKey: track)`: with nothing between them, "1"
      and "12" give the id that "11" and "2" do. Rows of one key and rows of two take different bases, as the row `a`'s
      id with "-error" is also that of the keys "a" and "error". No refusal says any of this: an `ID` holds its text,
      and not where a key ends in it. Nothing of a key is refused; the base is, as by `extended(by:)`, with its name and
      as one mistake (48, 53). The label says what is given: `by:` takes an `ID`, a part that the kit spells and that is
      refused when it is no token, and `byKey:` a `String`, which is data. No getter comes with it: a server tells the
      row of a request by the header HX-Target as `("\(header)" as ID) == base.extended(byKey: key)`, and the id is
      ASCII wherever its base is, so the header holds it as it stands. Nor does one come for a test of that server: a
      browser sends the id of the element that `hx-target` selects, so the test reads it from the markup that the server
      answered with, the button's `hx-target` without the "#", or the element's own `id` where that one is escaped (27)
      or the target is no `.id`. So read, it holds however a key is spelled and fails where the button names another row
      (`aServerTellsTheRowOfARequestByTheTargetOfItsButton`); a getter would compare the library's spelling with itself,
      and be the way back to a `String`. The refusals of an id that is not one token and of one that is no name in CSS
      name it, the lint's of a literal too, and so do the messages of `ID(text)` and `id:` of a `String` (50).
      `KeyedIDTests` holds it.
    - `Words.isBlank` is public, for a part whose fix of a blank text is another spelling of its own (48). The text stays
      unreadable (42).
    - `DataAttribute` stays unreadable. A part that writes `data-*` takes no `dataset:`; page data a kit needs is a type
      of the kit's own (ciderui's Swift kit's `ConsoleButton.ScriptData(name:value:)`), which refuses a name the part
      writes on that value's line. A getter here would let the kit read the page's attributes after the fact and refuse
      at the part's line, not the value's; and `dataset:` already refuses a name given twice.

40. **One body builds at most 100 elements**, held by `typedhtml-lint`, which a consuming package runs as the
    `TypedHTMLLint` build plugin on each target that builds pages (47 refuses a target without it), so the build itself
    refuses (no swift-syntax, which a consumer would download and build). It counts, in each body, the inits it calls of
    TypedHTML's elements (`ElementNames.generated.swift`) and of the types the scanned files declare `FlowPart` or
    `PhrasingPart` (a part's init builds its content where it is called). A closure is a body of its own, as it is its
    own frame. Part names are gathered over all the paths of one run and the files of `--parts-from`, so a part a target
    calls from a module it depends on counts too; so are the type names they declare, which the consumer rules below
    read as the site's own, so neither it nor `--parts-from-list` ever names TypedHTML.

    Its need: decisions 31 and 37 measured that a one-expression page costs a debug frame and a type check that grow
    with its size, the type check faster than linearly, and that parts are the remedy; nothing refused the large
    body before a 128 KB thread overflowed or a type error took seconds to come. Measured: `func page() -> Main`, one
    expression of a `Main` and a `Section` holding k of `LargePageTests`' interactive cards (an `Article` with `ARIA`,
    `Hx`, two `SVG`s: 16 elements a card, the heaviest arguments of the suite) or k of its large page's sections (20
    plain elements each), counted by the tool; type check fastest of three; debug frame by `swiftc -Onone -c` and
    decision 31's sum of `sub sp`:

    | elements (cards) | type check | frame | elements (sections) | type check | frame |
    |---|---|---|---|---|---|
    | 18 | 8 ms | 2,464 | 41 | 8 ms | 3,056 |
    | 34 | 15 ms | 4,240 | 81 | 15 ms | 5,200 |
    | 50 | 20 ms | 5,728 | 161 | 34 ms | 9,488 |
    | 66 | 28 ms | 7,200 | 241 | 70 ms | 13,776 |
    | 98 | 43 ms | 10,160 | 321 | 102 ms | 18,064 |
    | 130 | 93 ms | 13,120 | 481 | 211 ms | 26,640 |
    | 194 | 154 ms | 19,056 | 641 | 299 ms | 35,216 |
    | 258 | 312 ms | 24,976 | | | |
    | 386 | 476 ms | 36,816 | | | |

    The frame grows linearly, about 93 bytes an element with the cards' arguments and 54 with the sections'; the type
    check passes 100 ms near 130 cards' elements, where its curve bends. So the type check sets the limit: 100 elements
    cost at most about 45 ms and 10 KB of frame with the heaviest arguments measured, half the time and under a twelfth
    of a 128 KB thread (31), leaving room for heavier elements than the suite has. A closure is its own frame but not
    its own type check: Swift solves a closure in an expression with that expression (SE-0326), so 12 cards each in a
    closure of their own took 120 ms against 140 ms as one expression (decision 37: 24 cards as functions, 87 ms in
    all). So a part is a function, as the fix says, and a page of closures each under the limit is left to the backstop
    below.

    The backstop: the targets no product holds (the tests and `generate`) build with `-Xfrontend
    -warn-long-expression-type-checking=500`, an error as every warning is. A time depends on the machine's load
    (`LargePageTests`' interactive page took 421 to 441 ms alone and 628 to 640 ms in the gate's parallel build), so it
    is no rule, only a catch for an expression some ten times over the limit's that the count misses (closures, or no
    elements at all): a body at the limit costs at most about 45 ms, and the slowest expression of the gated targets
    takes 31 ms (`-debug-time-expression-type-checking`), their slowest part 21. A consumer adds it the same way to its
    own targets no product holds, as a package used by URL refuses unsafe flags in what it builds.

    **A refusal names the cut.** The tool builds each body's tree of calls from how their argument lists nest, and an
    over-limit body's refusal names the subtree to move: `<file>:<line>: error: <name> builds <n> elements in one body
    (limit <m>): move the <Element> at line <l> (<k> elements, class "<c>") into a part, e.g. <PartName>`. Only an
    element of a `children:` list is named: a typed field (`items: [Li]`, `summary:`) takes no part. Moving k elements
    leaves the part's one call, so the subtree named brings the body to the limit (n - k + 1 <= m) and is itself within
    it; of those, the one nearest the body's top, then the smaller. When none is enough, the largest within the limit,
    which shrinks the body most, and the next run names the next. A single element is no cut, its part's call counting
    as much, so a body of single elements keeps "split it into parts, each its own function". The name comes from the
    first class literal inside the subtree (a class names a kind, as a part does), else the first id, in UpperCamelCase,
    with `Part` after it when an element or a counted part has that name (class "header" gives HeaderPart); `class` and
    `e.g.` are left out when there is none.

    **Siblings of one shape are refused**: three or more calls side by side in one list whose trees of element names
    match, each of two elements or more: `<file>:<line>: error: <k> siblings at lines <a>–<b> have one shape (<shape>):
    write one part and map an array of their values`, the shape written `Li(A)`, and `at line <a>` for a run on one
    line. A refusal, not a note, as nothing it names was valid to leave: on TypedHTML's sources and tests and
    ciderui's Swift kit's at af7c919 it names nothing, and on `LargePageTests` five runs, each a list written out by
    hand for the measurements (18 sections, 30 rows, 30 links, 4 groups of options, 24 cards). Counting single elements
    would name 9 runs here and 1,225 in ciderui's Swift kit (icons' paths, a row's cells, a list of badges), which
    differ in their text alone; so two elements at least.

    A body's or a shape's refusal ends `(see <file>:<line>)`, the first `FlowPart` or `PhrasingPart` declaration the
    run finds, in the files it scans by path, excluded ones left out, else in those of `--parts-from`; with none, no
    `(see …)`. Found, not named in an option, so there is no path to keep in step with a moved file: a part's shape is
    the consumer's kit's, and the target or the module it depends on holds one wherever it has parts.

    **A node of the site's own is refused**: a declaration (`struct`, `enum`, `class`, `actor`, `extension` or
    `protocol`) whose inheritance clause names one of TypedHTML's public protocols refining `Node` but `FlowPart` and
    `PhrasingPart` (`nodeProtocolNames`, generated from its sources: `Node`, `Metadata`, `Flow`,
    `PhrasingOrHeading`, `Phrasing`, `Heading`, `TableCell`, `SelectOption`, `SVGContent`), bare or as
    `TypedHTML.<name>`: `<file>:<line>: error: <name> conforms to <Protocol>, whose content check() cannot see:
    <fix>` (`refines` for a protocol, as each type conforming to it would be a node), at the keyword's line. Its
    `render(into:)` writes what the page check cannot walk, which decision 36 lets pass. The fix is the one way that
    protocol's content is written: a part's content for `Node`, `Flow`, `PhrasingOrHeading` and `Phrasing`
    (`conform to FlowPart (or PhrasingPart) and give its content`); for the rest, which no part conforms to, a
    function returning the elements, given to the field that takes them (`Head(children:)` for `Metadata`, the
    `H1`…`H6` for `Heading`, `Tr(cells:)`, `Select(options:)`, `SVG(children:)` or `G(children:)`). A test holds a
    fix for each generated name, so a protocol TypedHTML adds is refused only once its fix is written. The part
    protocols themselves are one list, the generator's `partProtocolNames`, written into the same generated file for
    the part finder; the generator stops when the library no longer declares one refining `Node`. The part
    finder reads the same inheritance clause, after the name and its generic parameters and before `where` or `{`:
    a generic parameter's constraint (`List<Item: Flow>: FlowPart`) and a `where` clause are not the type's
    conformance.

    **A literal `check()` would refuse is refused** at its line with the library's text: an argument of a library init
    whose label takes `Words` (55), `ID`, `LanguageTag`, `FormName` or `URLValue` (67), or an item of a label's `[ID]`
    or `[Class]` list, read by the generator from each type's inits (`literalParameters`, leaving out a label another
    init of the type takes as another type, a `String` among them), so `Label(for:)`, `Button(commandfor:)` and
    `ARIA(labelledby: [`'s items are judged as `id:` is; a blank literal in `Alt.text("…")`; a script's URL in
    `URLValue("…")`, in a case that takes one (`MediaResource.src`, `HxRequest`'s, `HxPushURL.url`) and as the `value:`
    of an `Attribute` or a `DataAttribute` that names a URL (67), judged with the name, so refused once; an
    `HxTrigger(_:filter:)` filter and an `HxTrigger.raw("…")` text htmx would not read to its end (58); a `:` in an
    `HxSync`'s selector, and a name of an `HxParams`' list, an address of `HxPushURL.url` and a question of `Hx`'s
    `confirm:` that htmx would read otherwise (27), each where its type is written or `Hx`'s label says it; an
    `Attribute(name:` the init refuses (`attributeNameRefusal`), and one the element's `attributes:` refuses where the
    call is an item of an element's `attributes: [` (the names it types,
    `Sources/AttributeRules/AttributeNames.generated.swift`, from the generator's tables, and `HxAttribute`'s, with
    whether the element takes `aria:` and `hx:` and the words its refusal says when not; `aria-*` and `role`; htmx's
    typed names and those it evaluates; `data-*`; an event handler; `srcdoc`); out of an element's list, only what every
    element refuses (so neither `hx-swap-oob`, 49, nor `hx-preserve`, 69), in the library's words with `an element's
    attributes` for the element's and `id` or `class` decided `for every element`; a `DataAttribute(name:` its init
    refuses (`data-` written for it) and one an element's `dataset: [` refuses (`Hx`'s names, `hx-on*`, `hx-vars`,
    `hx-request`). Only a literal of one line with no interpolation, its escapes decoded as Swift does (raw strings by
    their `#` count: `Token.literalSegments`, which a kit's lint reads too), followed by the argument's `,` or `)` (`]`
    for a list item) is read; anything else passes, as the check lets pass what it cannot read (36). The check's refusal
    is at a line in a test run; the build's is the same line before any run.

    A name the run's files or those of `--parts-from` declare as a type or protocol (a site's own `Node`, its own
    `Attribute`) is the site's when written bare, so neither rule reads it as TypedHTML's; written
    `TypedHTML.<name>`, it is TypedHTML's. Both rules judge a consumer's sources, so they apply in a run given
    `--target`, which the plugin always gives, and a run's passing summary ends `consumer rules off: no --target`
    without one; the gate's run on `Sources/TypedHTML` and `Tests/AcceptanceTests` gives none, as the library declares
    those conformances itself and its tests declare a node of a site's own (`PageCheckTests`' `Badge`, `StackTests`'
    `Opaque`) and write refused literals (`AttributeTests`) to hold its fallback and its refusals. Not an import rule:
    the tests import TypedHTML as a consumer does. The literal rule and the library's refusals call one set of functions
    with their texts, the `AttributeRules` target below both (`idRefusal`, `classRefusal`, `languageTagRefusal`,
    `formNameRefusal`, `wordsRefusal`, `urlRefusal`, `hxTriggerFilterRefusal`, `hxTriggerRawRefusal`,
    `hxQuestionRefusal`, `hxPushURLRefusal`, `hxSyncSelectorRefusal`, `hxParamRefusal`, `attributeNameRefusal`,
    `dataAttributeNameRefusal`, `attributeRefusal`, with the element's row of the generated table, and the element's
    `datasetRefusal`), so the build's refusal is the check's (a test runs both on one literal), and the
    plugin builds that target without TypedHTML (a clean build of the tool takes about 5 s; `scripts/plugin.sh`
    fails when building it builds TypedHTML).

    **The plugin.** A SwiftPM build tool plugin runs `typedhtml-lint` over the target's Swift files as one build
    command, each source file of the modules it depends on named in the file `--parts-from-list` gives but TypedHTML's
    (it declares no part, and its names read from a module would be the site's own; by file, as a manifest's `exclude:`
    leaves files out of a module's folder, whose names are not the site's); each refusal is a line `<file>:<line>: error: <message>`, which the build
    prints as the compiler's errors are, and its exit status fails the build. The command's inputs are those files, so
    it runs again when one changes and not on a build that changed none (seen: no run on a second `swift build`, one
    after a `touch`). The tool reads the files one after another and keeps of each its names alone (the parts, the types,
    and where a class may stand, by the names of its types, as what those stand for is known once all are read), then
    reads the target's own again, one by one, to judge them: its memory is that of the largest file and the names, not of
    the target and the modules it depends on (`aRunsMemoryDoesNotFollowWhatItReads`). The largest file is bounded too: each
    file the lint reads, of any kind, is read whole up to the one size `fileLimit` names, and one past it is refused, a
    stylesheet (66) at the line that names it and any other by its path, with what its reader can do of a file of its use
    (`FileUse`). `fileLimit` says how much memory a file's text comes to: one source at the limit, of code alone, took
    967 MB in the debug tool, and no run holds two. A target's own
    file may be written between its two reads, and is then judged by the names it had before: the build, whose input it is,
    runs the command again. A build tool plugin on the command line asks no permission; macOS runs it in a sandbox that may
    read files, one outside the package too. Its one option is a file, `typedhtml-lint.txt` beside the manifest
    `--manifest` names, read when it is there: a line each, `--exclude <path>=<reason>`, decision 47's
    `--unlinted <target>: <reason>` or decision 66's `--stylesheet` and `--unstyled`, paths from its folder, compared
    with a scanned path with `.`, `..` and repeated `/` resolved as written (`--manifest ./Package.swift` and a scan of
    `Sources` name one file). A file and not the manifest, as a build tool plugin takes no arguments from its use site;
    and not a command-line option too, so a file left out is said in one place. The plugin declares it an input when it
    is there (an input that is not fails the build), so an edit runs the command again. A line naming no file or a
    folder is refused at that line, as written, and so is the second of two for one file (or, 47, one target); an excluded file the run does not scan is left to the run that does, as
    the plugin runs once a target. What the run cannot read is refused by its path, and never taken for what is not
    there: a file or a folder the system keeps from it, with each link that led there, a source or a manifest that is not
    UTF-8, a path under which no Swift file is, whose run would pass with nothing judged, and in a folder it reads a link
    that leads nowhere, whatever its name, as what it led to may have been a folder of sources. Links that lead round in
    a circle are told as a circle, since what each leads to is there. On a failure SwiftPM also prints the command line it ran, the sandbox profile
    included, below the refusals. `scripts/plugin.sh` builds `Tests/testdata/PluginFixture`, a package depending on this
    one by path, and expects each refusal and each pass its files plant, on macOS and on Linux. The executable stays,
    for the gates that run it on paths (this package's own, as its library target holds no plugin: a consumer building
    TypedHTML would run it on TypedHTML) and for `--counts`.

    The limit stays where the type check's measured cost is: the largest body in the paths TypedHTML's gate scans, which
    the summary of that run names, is far below it, as ciderui's Swift kit's is (20 elements at af7c919), and a lower
    limit has no measured harm behind it.

41. **A `String` is text.** `String` conforms to `Phrasing`, writing itself escaped, so a child that is text is the
    string: `P(children: ["Read ", A(href: "/x", children: ["the note"]), "."])`, and an optional `String` writes
    nothing when `nil` (8). A wrapper type (`Text("…")`) would be a second way, whose only reason is a language whose
    string type cannot satisfy the library's interface; the library's own protocol lets the standard library's type
    conform (not a retroactive conformance). `Text` stays as an unavailable type, itself phrasing so the compiler
    reports it before any conversion, so `Text("x")` written from habit names its fix. A `Substring`, a number or a
    `Character` is no text, so it does not compile (`P(children: [3])`); `Int`, `Double` and `Substring` have an
    unavailable `Phrasing` conformance naming the fix (decision 45). Measured against the wrapper (fastest of
    fifteen): `LargePageTests`' large and structured pages, mostly text, typecheck in 71 and 66 ms against 111 and
    107, the interactive page in 403 against 460; debug frames unchanged (a `String` and `Text` are both 16 bytes,
    inside an existential's inline buffer).

42. **Text a name requires is `Words`; a link, a button or a form's control with no name is refused.** `Words` is
    text that names or stands for something: made from a literal, interpolated or not, as `ID` is, or from text made at
    run time by `Words(text)`, `nil` when it is blank (52), and refused where an element or `ARIA` takes it, at that line
    (32, 53), when it is blank (57). It is the type of each
    parameter whose specification gives the text no meaning empty: `ARIA(label:)` (accname-1.2.html skips an
    aria-label that is empty "when trimmed of whitespace") and `roledescription:` (wai-aria-1.2.html: not exposed
    when "empty or contains only whitespace characters"), `Alt.text` (`alt=""` is `.decorative`, so an empty `.text`
    was its second spelling), `Head(title:)` (semantics.html: "Text that is not inter-element whitespace"),
    `SVGTitle(text:)`, `input`'s `alt` ("must contain a non-empty string"), `track`'s `label` ("must not be the empty
    string"), `optgroup`'s `label` (the group's name), `Raw`'s and `InlineScript`'s `reason` (10), and every element's
    `title`. dom.html gives `title=""` a
    meaning, "no advisory information", hiding an ancestor's; it is not written, as decision 19 does not write
    `lang=""`: no site needs it. `Words` is `Phrasing` too, so a kit's label stands as a child (`Button(children:
    [label])`), and every element's init checks the `Words` among its children, those in a list or an optional that
    stands as one child (8) too; a `String` child stays text that may be empty. The rest of the strings stay `String`: their empty value is no name (`aria-placeholder`,
    `aria-valuetext`, `value`, `placeholder`). Not checked: `Words` standing bare in a part's content, outside any
    element, as no init takes it there and a part has no line; the page check below catches its usual harm.

    `checkWords` asks each child that is no `Words` whether it is a list, at run time, by a conformance most children do
    not have. It stays, as `Array` is the one list there is (8: it and `Optional` are the one way to repeat a child or
    leave it out, and there is no fragment type): one conformance beside `checkWords` says so, and no other type has
    anything to answer. Not taken: a requirement on `Node` by which each type says whether it can hold words, which puts
    one more public name on every element for the time below; nor skipping a `String` first, one more special case, with
    no gain on the large and the interactive page. Either way, a list type added later that does not say it is one would
    let blank words through unsaid. The question costs 0.02 to 0.10 ms of a page built and rendered, over the four pages
    measured: version 0.17.0, measured once, on one Linux machine in a release build, and not kept up. A page on which
    building takes a share of the request that somebody can measure would open it again.

    Words join into Words: `Words`' interpolation takes `Words` and integers (52), so `"\(title) - \(wordmark)"`
    is `Words`, and `Words` inside it that are empty or whitespace are refused where
    the whole is taken, as they would alone, though the rest has text (`" - Acme"`); those that a kit named are refused
    under their name in the place of the whole, and so once with the same words standing alone (53). An `ID`, a
    `URLValue` or an optional does not interpolate, as it would write its debug form. `DataAttribute(name:value:)` takes `Words` too,
    refused at its line on empty words; a literal stays a `String`, which may be empty (`data-stack=""`). `Words` in
    a `String`'s interpolation is deprecated, naming the fix, so an error under warnings as errors (15): a `String`
    carries the words past every check, and without the overload it wrote `Words(text: …)`. Not unavailable: overload
    resolution passes an unavailable overload over the standard library's generic `appendInterpolation`, so the
    interpolation compiled with no error. An `ID` or `URLValue` in `Words`' own interpolation is unavailable, naming
    the fix, as there it is the one overload that fits. Its need: ciderui's Swift kit's
    `ConsolePage` writes `<title>` as the content's title and the sidebar's wordmark ("Jobs - Acme"), and its stacked
    table cell repeats the column's label in `data-label`; each took a `String` it made `Words` of, so a `String`
    variable compiled where the kit's other words do not. Not taken: a public `text`, as `Class.name` is, nor `Words:
    CustomStringConvertible`, the same getter as `description`: the kit joins and writes words, asks at most whether
    they are blank (48), and never reads them, and a getter is a way back to a `String` no check sees. With this and
    decision 24's `autocorrect`, against the commit before (fastest of five, alternated): `LargePageTests`' pages
    typecheck in 73, 70 and 373 ms against 71, 64 and 369.

    A name can also come out empty from parts that are each fine: a link of an icon alone. So the page check refuses an
    `a` with `href`, a `button`, and an `input`, a `select` or a `textarea` whose accessible name computes empty:
    wai-aria-1.2.html gives the roles they have "Accessible Name Required: True". The types ARIA in HTML gives no role
    (`password`, `date`, `color`, `file` and the like) are judged as the others: the ground there is WCAG 2's success
    criterion 4.1.2, whose failure F68 is a control with no name. html-aam-1.0.html computes the name from `aria-label`
    or `aria-labelledby`, the associated `label`s of a button or a control, the subtree of a link or a button
    (accname-1.2.html's Name From Content), `title`, and for the text types of its 4.1.1 and a `textarea` the
    `placeholder`, then `aria-placeholder`; a blank placeholder is none (a kit writes `placeholder: " "` for its
    stylesheet). A `label` names by its own `aria-label`, `aria-labelledby` or `title`, or by its words, read as a
    link's subtree is, without the control itself, whose value, options or text do not name it. Of what stands in a
    link, a button or a label, a range's `aria-valuetext` or `aria-valuenow` is a name only where the user adjusts it,
    the roles `slider` and `spinbutton` (accname-1.2.html's Embedded Control step): a progress bar's names nothing. The
    need for the controls: ciderui's `ConsoleCheckbox(label: "")` wrote a box that nothing names. Where a control has a
    label, the refusal gives that label's line and says to give it text, as an agent told to write a label would write a
    second one. A control in the label of another is refused for that alone.

    A name that was given and refused is not refused again as missing. Where what is read for the name holds blank
    `Words`, which an init refused already (a child, an `Img`'s `alt`, an `SVGTitle`, an `aria-label`), the element is
    not refused for its name; nor where a `KitRefusal` that refuses something stands in the content read: in the link or
    the button, or in the label around the control or of its id. So a kit whose own rule refuses a label puts the
    `KitRefusal` inside the `Label`, in the label's place (44, 53), and gives the control no name that is not one. A
    blank `String` was refused by nothing, and neither were words that stand bare in a part's content, so there the name
    is missing still; so it is beside a `KitRefusal` that stands next to the label and not in it, beside one in what is
    hidden, and where a class or an `Hx` is refused. The page is refused in either case. What it costs: a name that is
    missing for a second reason too is told of only once the first is mended. `RefusedNameTests` holds it.

    Under decision 36, what it cannot read passes: a `Raw` or a site's own node in the subtree, the text an
    `aria-labelledby` names (not computed), CSS generated content (a name only there fails WCAG 2's F87 anyway), and a
    label that is itself not rendered, whose hidden text accname-1.2.html reads. A control's label may also stand where
    the walk does not see it. In a fragment the page around it may hold a label for the control's id, or the label the
    fragment is put into, so only a control with no id in a `label` of the fragment is judged, which holds a kit's test
    of one part. In a document a label a `Raw` writes for its id names it, whatever that label holds, and a control or a
    button passes where a node type of a site's own may write that label (it has an id) or a `Raw` leaves a label open
    (it stands in no typed one). A `button` is judged in a fragment too, as its name is nearly always its content.

    Not judged: an element not rendered when the page loads, which a script may fill before it is shown (in or under
    `hidden`, `inert`, `aria-hidden="true"` or `popover`, in a `dialog` without `open`, in a closed `details` outside
    its `summary`, in a `template`), as ciderui's Swift kit's `ConsoleButton(action:id:)` is written empty for the
    page's script to name before its dialog opens; an `input` of type `hidden`, and of `submit`, `reset`, `button` and
    `image`, which html-aam-1.0.html names by their `value`, their `alt` or the browser's own word (one of type `button`
    with no `value` has no name and is missed); a `select` of role `menu`, the one role ARIA in HTML allows on a control
    of which wai-aria-1.2.html requires no name (`aMenuIsTheOneRoleOfAControlThatRequiresNoName` holds that to the
    pinned pages); other elements whose role requires a name. The rule for links and buttons, measured against the
    commit before it (fastest of five): `LargePageTests`' pages typecheck in 72, 67 and 374 ms against 71, 65 and 397,
    debug frames unchanged.

43. **A form control's name is a `FormName`, one value with its id.** `name` on `button`, `fieldset`, `input`,
    `output`, `select` and `textarea` (the index's row "Name of the element to use for form submission") is a
    `FormName`: a literal, interpolated or not, or `FormName(id)`, the name an `ID` spells. It is refused where the element
    takes it, at that line (32, 53), on the empty string and `isindex`, which form-control-infrastructure.html refuses.
    `FormName(id)` keeps the name that a kit gave the id (48), and of a blank id it tells the id's refusal in the place of
    its own, one mistake with it (53). "isindex" is an id and no name, so its refusal is the `FormName`'s, one mistake for
    each `FormName` that is made of that one id (53); an id with a
    space is a name, and `FormName` says nothing of it (`aFormNameOfAnIDWithASpaceIsTaken`).
    A name may hold what an id may not (`user[first name]`), so the conversion runs one way, `ID` to `FormName`; `ID`
    still has no getter (39). Its need: a part takes the page's `ID` and writes `Input(name: FormName(id), id: id)`,
    where a `String` name it made its id from left the page no `ID` for its `Label(for:)` and references. Not taken:
    `ID.formName`, a property on the id for one consumer of it (the API guidelines make a value-preserving conversion
    the target's unlabeled init); an `Input(nameAndID:)`, a second way to write `id`. The other `name`s (a `form`'s, a
    `details` group's, an `iframe`'s, `meta`'s) mean other things and stay `String`, no site having needed more.

44. **A kit's rule is its part's init, not the page check's.** `check()` takes no kit's rules (two tabs of one
    `href`): a rule over what one part is given belongs in that part's init, which sees all of it (the tabs are one
    call's arguments), and puts what it refuses in its content as `KitRefusal` (53), which `check()` returns at the
    caller's line (32) on the element it stands in, and which in a name's place stands for the name (42). Rules passed to `check()` would be a check that runs only when a test
    remembers to pass them, and a protocol a kit conforms to would make the walk's internal tree public API. The rules
    only a whole page shows are the specifications', which `check()` judges. A rule over the site's own markup (a
    kit's `cui-` class on an element the site builds itself) cannot be held this way, as the walked tree cannot tell
    a kit's element from a site's (a part passes the site's line to the elements it builds), so such a rule is a
    source rule, `typedhtml-lint`'s kind (40), built when a site needs it.

    Not taken: `Class.refused(_:rule:)` and `URLValue.refused(_:)`, which ciderui asked for: a value a kit's rule refused,
    which the element taking it leaves out and whose refusal it returns. It would be a second way to write a kit's
    refusal (1) beside `KitRefusal` in the part's content, which a rule over several values (the two tabs) needs all the
    same. A value no element takes would lose its refusal, as a part that forgets to write its list of them does: the
    hole moves and does not close. A `URLValue` also stands where nothing can be left out (a `Script`'s required `src:`,
    an `HxRequest`'s verb), so a kit's refused one would need a text written in its place, which the kit's rule cannot
    know: TypedHTML writes one for the scheme it refuses itself (67), and a kit's rule over a URL has `KitRefusal`. A class of a kit's own in a site's sources can be refused before any page is built: a `Class` is a
    literal (50, 66), which the kit's lint plugin, applied by each target that reaches the kit (60), reads. A rule at run
    time repeats it.

45. **Every common mistake's first compile error names its fix.** Decision 5 made a rule: each
    mistake an agent makes writing pages (a prototype's 8, then each structure field given the wrong kind, a `String`
    where a value made from a literal is taken, an enum given a literal, a required parameter left out, habits from
    other libraries, a `Raw` reason from a `String`), or writing a rule over tokens (`Token.text`, 35), is a fixture of
    `Tests/CompileFail`, which holds its code and its first error (15) and is the one list of them. An error names the
    fix when it says what to write, or when the change is plain from it alone: wrap a value in a list, unwrap an
    optional, drop an argument, take a label it names, write the type it names as the given one is written. A fixture
    whose error is the compiler's own says on its second line that change (`// plain: `), or why the error names no fix
    (`// names no fix: `). Of the texts the generator writes, `eachRefusalOfAFieldOrARequiredParameterHasAFixture` says
    which have a fixture each, and which one fixture stands for, and holds it, as an overload added elsewhere may make the
    compiler give another error first. Before the rule 27 of 137 first errors named the fix, and with it
    130. A misspelled type or label has no fixture, as it tests Swift: the compiler names no candidate, and no
    declaration can stand for every misspelling. Each fix is an unavailable declaration (decision 50's are
    deprecated, for its reason), so none is a second way to write anything:
    - Beside each element's init, generated (`Sources/generate/Refusals.swift`): an init with one parameter typed as the
      mistake, required, so it matches only a call that makes it. A `String` for an `ID`, `[ID]`, `[Class]`, `Words`,
      `LanguageTag`, `URLValue` or `FormName` (on `ARIA` too), a `String` or a `String?` for an `Autocomplete`, and a
      `Double` for an `SVGLength` (SVG's elements, 30, take these value refusals alone); a field given another kind of
      node (`[any Node]` for `[Li]`, `any Node` for `Summary`) and flow content in one of phrasing and headings; an init
      without each required parameter, naming how one is written (a `String` one excepted: the compiler's "missing
      argument for parameter 'text'" names it plainly; a type with no phrase stops the generator); `src:` on `Audio` and
      `Video`, HTML's own name for what their `resource:` takes (20), a `URLValue` or a `String`, which drew "extra
      argument 'src' in call", the message for a `String` naming `URLValue(text)` too; and one unlabeled `any Node` or
      more (not none, which would catch a call of no arguments first), as `P("Hello")` and `Button("Save")` drew
      "missing argument label 'id:'" and "'command:'", the first defaulted label, which sent the agent the wrong way. A
      not-flow conformance names the parent's field (`Tr(cells:)`, `Dl(groups: .divs)`).
    - An enum a literal is written for, or a struct written as one (`Autocomplete`, 70), has an unavailable literal
      conformance naming its cases: each keyword enum (generated) and `Role`, `Alt`, `ButtonCommand`, `Autocomplete`,
      `Paint`, `PreserveAspectRatio`, `SVGAlignment`, `SVGMeetOrSlice`, `StrokeLinecap`, `StrokeLinejoin`, `SVGLength`
      (integer and float), `FigureCaption`, the `Hx` enums (`HxSwapOOB` a Boolean literal too, `HxDisinherit` an array
      literal), `DlGroups`, `TableRows` and `MediaResource` (an array literal). An enum case given the wrong payload has
      an unavailable static function of its name (`TableRows.rows(_: [any Node])`, `Alt.text(_: String)`,
      `HxSelector.id(_: String)`), and a case of `AutofillField` written where an `Autocomplete` stands an unavailable
      property of its name (generated). `Attribute` and `DataAttribute` take an unavailable `String` name.
    - A property that a rule over tokens would read for three things is an unavailable property, whose message names the
      property for each: `Token.text` (35).
    - A type of HTML or of habit with no type here is an unavailable type: `Text` (41), `Title`, `Html`. The compiler
      reports an unavailable type only once its call typechecks, so each takes the calls a habit writes. `Int`,
      `Double` and `Substring` have an unavailable `Phrasing` conformance.

    Unavailable, not deprecated: an error in every build, where a deprecation is one only under warnings as errors
    (decision 42's and decision 50's, which overload resolution would pass over as unavailable, and 46). The
    compiler ranks an unavailable overload below an available one, so a valid call is unchanged: every test and page
    compiles as before, and a misspelled label still gets "incorrect argument label … expected 'class:children:'". A
    call making two of these mistakes matches no refused init and gets the compiler's own error. Not taken: an overload
    where the compiler's error already says the fix (`Div(children: P(…))`: "… to expected argument type '[any Flow]'").

    Cost, measured against the commit before (alternated, on a machine other sessions loaded): 716 unavailable
    declarations in `Elements.generated.swift` (67 before; it grows from 16,847 lines to 36,776), 20 in `ARIA`, 30 in
    SVG's. Constraint scopes barely move (`LargePageTests` 37,197 to 37,266; its one-expression pages 62,461 to
    63,299); what grows is deserialization, as a file loads every init of each element type it names
    (`Sema.NumDeclsDeserialized` 7,796 to 15,876 on `LargePageTests`). So a page file pays once, not per call: its
    parts typecheck in about 34 ms against 30, and the whole file in 138 ms against 130 (`swiftc -typecheck` wall
    time, fastest of 15), 5 of which an empty file importing TypedHTML pays too (105 against 100; the swiftmodule is
    6.1 MB against 2.2). The one-expression pages typecheck faster, 573 ms against 665 wall (fastest of 7; why is not
    known). The library's debug build takes 4.2 s against 2.8 (`-wmo`, fastest of 3), once per clean build. Weighed:
    about 10% of a page file's own type check, a few milliseconds, against a write-check-fix round for each mistake
    whose error did not say the fix; taken.

46. **A target the lint plugin builds builds with warnings as errors.** Decision 42 refuses `Words` in a `String`
    interpolation only by a deprecation (an unavailable overload is passed over for the standard library's generic one),
    an error only under warnings as errors; a consumer's target without them compiled it with a warning, carrying the
    words past every check. So the `TypedHTMLLint` plugin passes its package's `Package.swift` and the target's name
    (`--manifest`, `--target`), and `typedhtml-lint` refuses the target unless the manifest gives it
    `.treatAllWarnings(as: .error)`, `.treatWarning("DeprecatedDeclaration", as: .error)` or `-warnings-as-errors`:
    `<path>/Package.swift:<line>: error: target <T> must build with warnings as errors (swiftSettings:
    [.treatAllWarnings(as: .error)]): some of TypedHTML's refusals (a Words in a String interpolation) are only
    warnings`, at the target's `name:`. Read from the manifest's text (`Sources/SourceRules/Manifest.swift`), as
    SwiftPM's `PackagePlugin` gives a target's compilation conditions and none of its other settings (Swift 6.4.2's
    plugin API); not from `swift package dump-package`, which a build command cannot run inside the build it is part of.
    Whether the settings hold one is read by the reader, and answered with the one of three answers, that decision 47
    says of its `plugins:`: a target is refused only where its settings are read whole and hold none, and what is not
    followed (settings a function builds, a `?:` of which one branch alone gives it, a `var`) lets the target pass (36).
    A passing run's summary line says which it was, of its own target alone: `target <T> builds with warnings as
    errors`, or `target <T>'s settings not read (<path>): swiftSettings: not followed at line <n>: <what>`. So a pass is
    told from a skip without a rerun. A setting under a `.when(…)` is none, as the other builds would only warn; one
    whose condition is written in another way (a constant, a `?:`) is not followed; and any `as: .warning` for every
    warning or the deprecation's, under a condition too, and `-no-warnings-as-errors` take the others back, as the
    reader does not judge which of two settings the compiler takes last. Not read: a `Package@swift-<version>.swift`
    SwiftPM would choose over `Package.swift`. The manifest is an input of the build command, so an edit to it runs the
    check again.

47. **Every target of a consumer's manifest applies the lint plugin, or is named as building no page.** (Decision 59: every target whose dependencies reach TypedHTML.) Decision 40's
    rules run on a target only when its manifest declares the plugin on it, so a target building pages skipped them by
    leaving the plugin out, with nothing said. So
    `typedhtml-lint`, given `--manifest` and `--target`, reads each `.target(`, `.executableTarget(` and `.testTarget(`
    of the manifest (`manifestTargets`, `Sources/SourceRules/Manifest.swift`) and whether its `plugins:` give it. It refuses
    each that does not, at its `name:` line: `<path>/Package.swift:<line>: error: target <T> builds without the TypedHTMLLint
    plugin: add .plugin(name: "TypedHTMLLint", package: "<P>") to its plugins:, or name it in
    typedhtml-lint.txt as --unlinted <T>: <why it builds no page>`. `<P>` is the `package:` that the manifest gives the
    plugin of the target whose run judges, as SwiftPM has just taken that word: it is the end of the address the
    dependency is taken from, or the `name:` the manifest gives it, so a word fixed in the tool, or the package's id in the
    build, is one SwiftPM refuses in some manifests. The refusal gives no word, but the target
    whose plugin has it, that target's line and the places to look, where the reader does not follow that `package:` (a
    function's result, a sum, a constant declared more than once, a `var`) and where two calls give two words (a `?:`).
    A target that builds no page (a generator, the lint's
    own tests) is a line of `typedhtml-lint.txt`, `--unlinted <target>: <reason>`, refused at its line without a reason, naming no `.target`, `.executableTarget` or
    `.testTarget` that the reader finds (a target removed, or a `.binaryTarget`, which is not checked; taken when SwiftPM
    says that a target of that name reaches TypedHTML, or a target's name is not read, as it may be that one), or naming one that applies the plugin (a line no longer true); a passing
    run's summary adds `; <n> unlinted (<T>: <reason>; …)`, as it does the excluded files.

    Only one run judges the others: the plugin runs once a target, and the same refusal printed by each run would be
    read as several. It is the run of the first target in manifest order that applies the plugin and is no
    `.testTarget`, as a plain `swift build` builds no test target; of the first test target applying it when no other
    does; and of one that SwiftPM names as reaching TypedHTML, a test target too, before any it does not, as a manifest
    may declare a target for some builds alone. Another run says of this rule only whose it is, `; targets judged for
    the plugin by the run of target <T>`, or of a test target, `which a plain swift build does not run`. Where SwiftPM
    names none of the targets read as applying the plugin, the judge is one that builds no page, whose run refuses the
    others all the same (`aTargetThatBuildsNoPageRefusesTheTargetsWithoutThePlugin`), or one that the manifest declares
    for other builds, which has no run. The other runs cannot tell which: they name it `where this build has that
    target` and say themselves which targets are not judged. The rule holds once one target is read as applying the
    plugin: with none, no run refuses another target, for a kit's plugin (60) either, and each run's passing summary
    names every target as not judged, one that lacks the plugin too.

    The reader has three answers for a target's `plugins:`, and the same for its `swiftSettings:` (46): it has the item,
    it lacks it, or it is not followed. It follows a short list, and everything else is not followed, whether that gives
    the item or takes it away:
    - a list that is an array written out, `nil`, a sum of lists with `+`, or a `let` that is the only declaration of its
      name and names it first (a name after a "," in one `let` is declared and its value not read), by itself or through
      its type (`Settings.strict`); an `as`, brackets, and a `?:`, an `if` or a `??` whose every
      way gives one answer;
    - in it, `.plugin(…)` or the plugin's name, and SwiftPM's own settings, under a name that the manifest declares for
      nothing else;
    - a `.target(…)`, `.executableTarget(…)` or `.testTarget(…)` that is an item of a list, the value of a constant or the
      result of a function, with nothing done to it on the way into `Package(…)`, an `append` or an `insert`: no member
      called on it, on that list or on that name, and no other call given it, as each may make another target of it. The
      list that a `for` goes over gives its targets to the loop's one variable, which is held to the same. None
      is followed that stands under `#if`, nor any of a kind that the manifest declares a function of the name of;
    - a use of `targets` that is an argument's label, `+=`, `append` or `insert`, the whole list that a `for` goes over
      (`for <t> in package.targets [where …]`), or a name that the manifest itself declares, where it is only read. At any
      other, `package.targets.removeAll()`, `replace(&targets)` in an extension of `Package` or a mere
      `package.targets.count`, no target of the manifest is followed, as each may be replaced there;
    - `<t>.plugins = …` in a loop `for <t> in package.targets [where …]` at the top level of the file, whose `where`
      compares `<t>.type` or `<t>.name` with `==` or `!=`, joined by `&&`, whose body is never left early, and after which
      no target is added. The assignment is then what the target has, and keeps what it had where it names
      `<t>.plugins`.

    Any other use of `plugins` in the manifest that is no argument's label and no name the manifest declares leaves the
    `plugins:` of every target not followed, and one of `swiftSettings` the settings: a method that assigns it, a loop
    under an `if`, a key path. A mere read does too, at the cost of a line in a summary, as telling a read from a change
    takes rules of its own, each of which can be wrong. A constant of the manifest's own of that name is
    told from the property where it is only read, which it is not in brackets that are assigned to (`(plugins, path) =
    …`). A list has the plugin where one item gives it, whatever stands
    beside it; it holds warnings as errors only where all of it is followed, as another setting may take them back. What
    is not followed is never refused and never judges the others (36): the judging run's passing summary names each
    target reaching TypedHTML that it found to apply the plugin, `; <n> targets judged for the plugin (<T>, <T>)`, and
    each it could not judge, those of one reason together, `; <n> targets not judged (<T>, <T>: plugins: not followed at
    line <n>: <what>; …)`, but one named `--unlinted`, which is listed as unlinted, and ends with what can be done about
    it. A kit's own plugin (60) is told only where it could not be judged. So a manifest followed whole is told from a
    run that judges no other target. `eachShapeOfAManifestIsReadWholeOrToldAsNotFollowed` and
    `whatMayGiveAnItemOrTakeItAwayIsTold` have a row for each shape met.

    A target is read where a call gives it a name that is a literal or a `let` of one value that is one. A `.target(`
    with a `name:` alone, or with a `condition:`, may be a dependency, so it is read as a target only in the list the
    package's `targets:` are given. The targets that reach TypedHTML (59) are SwiftPM's, so one of them that no call
    read has the name of is told: as one that may be a dependency, with the line, where such a `.target(name:)` has its
    name, and else as declared where the reader does not follow, with the lines of the names it does not read. A run
    given no `--uses-typedhtml`, as one by hand may be, judges no other target and says, whichever target it is of, `;
    no other target judged for the plugin: no --uses-typedhtml`. What a target depends on is never read from the
    manifest, so a `dependencies:` of any shape is judged. `.plugin(`, `.macro(`, `.binaryTarget(` and `.systemLibrary(`
    targets build no page and are not read, and the plugin names no macro as reaching TypedHTML, nor a snippet, as
    SwiftPM makes a target of each file in `Snippets/` and no manifest declares one (`Tests/testdata/PluginSnippets`).

48. **A kit checks a value it was given under its own parameter's name.** A value made from a literal is checked where an
    element takes it (32), at the line a part passes on: the site's call of the part. A part taking several values of
    one type (five `Words`) left the site's agent a refusal it could not place. `Words`, `ID`, `Class`, `FormName`,
    `LanguageTag`, `URLValue`, `Alt`, `Autocomplete` and `Hx` each have `named(_:fileID:line:)`, the value carrying the
    name the kit gives and the line it passes (53), so the element taking it refuses it at that line, its rule after the name
    (`GlobalNav skipLabel: Words are empty or whitespace: …`, the value apart, 61). It is the same check under a name, not
    a second rule: the text and the rule stay in one place. Equality and hashing read the value alone. A refusal of an
    `Autocomplete` begins with what takes it, "Input's autocomplete: …", an element that a page calling a part never
    wrote, so there the name stands in its place: `Field autocomplete: .field(.email) on type: .number: …`
    (`anAutocompleteAKitNamesIsRefusedNamingItsParameterInPlaceOfTheElement`).

    An id made of a named one by `extended(by:)` or `extended(byKey:)` (39) keeps the name, for what an element alone
    refuses of it too (69), so a kit names the page's id once and makes the rest of it. `named` on the longer id gives
    it that name instead. Where a part of it was refused, that alone is told: the page's id under its own name where
    it has one, and else, once the whole is named, the whole under that, `Field help: ID "a b-help"`; where the whole
    reads as one token, as of a blank id and "-help", the part's text stands under the whole's name. A suffix is the
    kit's, so one that is refused, or that alone makes of the page's id no name in CSS, is told at the kit's line and
    never under the page's name (`aRefusedPartAndItsWholeAreToldAsOne`,
    `theFaultOfAKitsSuffixIsToldAtTheKitsLineAndNotUnderThePagesName`,
    `anIDMadeOfANamedOneKeepsItsNameForWhatAnElementAloneRefuses`).

    So it is of an `Hx`, for what an element refuses of it, as the element alone sees the id: a swap out of band with no
    `id:` (49), `preserve: true` with none, and a swap that loses the element that it keeps (69). "Tbody's hx gives
    preserve: true with no id: …" is `ConsoleTableBody hx: preserve: true with no id: …`, and its fix says "give the
    element its id:", as the page never wrote a `Tbody`
    (`anHxAKitNamesIsRefusedNamingItsParameterInPlaceOfTheElement`). What the `Hx`'s init and its values refused keeps
    its line and its words, as that line is the page's already. The name goes along through `confirming` and
    `swappingOOB` (51), in whichever order a kit calls the three: a swap that loses the element kept (69) is refused at
    the line of the call that adds it, and its words are made where the `Hx` is taken, with the name that it has by then
    (`theNameOfAnHxGoesAlongInWhicheverOrderAKitAddsToIt`). `KitRefusal(refusing:)` of a named `Hx` refuses what
    that of the unnamed one does, all of which has a line of its own: what hangs on an element's id is refused by an
    element alone.

    `named` is for a value whose rule and fix are the library's. Where the fix is the kit's own, another spelling of its
    part ("a box whose words stand elsewhere is ConsoleCheckbox(ariaLabel:name:)"), the library knows no such spelling,
    and neither `named` nor `KitRefusal(refusing:)` can say it: a kit asked by making `Words` of the rendered text again.
    So `Words.isBlank` is public, as `URLValue.isBlank` is (39, 67): the kit asks the library's own rule (57) and refuses
    with `KitRefusal` in its own words. The text stays unreadable (42). Words that join a blank part to others,
    `"\(blank) - Acme"`, are not blank: the library refuses them for that part, with another fix, so a part that refuses
    what is blank and passes on the rest has one refusal of each
    (`aPartThatAsksWhetherItsWordsAreBlankHasOneRefusalOfEach`).

    So is `Autocomplete.isAppropriate(forInputOf:)`, for the same reason: the refusal of a field that HTML does not have
    for an `Input`'s type (70) says `type: .text`, `inputmode:` or `.hidden`, which a kit's part may spell otherwise or
    not have. The init and the question read one function, so they cannot differ
    (`anAutocompleteIsAppropriateForTheInputsThatDoNotRefuseItForTheirType` holds it for each field on each type). It
    says nothing of a bad `section:` or `contact:`: each is wrong on every type, with a fix that is the same in a kit,
    so a part that was told no for one would refuse it by the words it has for the type. A part that refuses what is not
    appropriate with `KitRefusal` and passes on the rest has one refusal of each; one that then hands the value to no
    `Input` puts `KitRefusal(refusing:)` beside its own, which refuses those two alone
    (`aPartThatAsksWhetherAnAutocompleteIsAppropriateHasOneRefusalOfEach`). A `Select` and a `Textarea` take every
    field, so there is no such question of them; `webauthn:` on a `Select` has the one fix, to leave it out.
49. **An out-of-band swap and what descendants do not inherit are `Hx`'s.** `hx-swap-oob` and `hx-disinherit` went
    through `attributes:`, text no check read: that server's pages (24) wrote the first seven times and the second
    naming two attributes the `Hx` beside it wrote. `swapOOB:` is hx-swap-oob.html's three forms: `.replace` (`true`),
    `.byID(HxSwapStyle)` and `.bySelector(HxSwapStyle, CSSSelector)`; `.byID(.outerHTML)`, the page's other spelling of
    `true`, is refused naming `.replace`. htmx finds the element to swap by the swapped element's own id unless a
    selector is given, and swaps nothing without one, so each element's init refuses `.replace` or `.byID` with no
    `id:`, naming both fixes, a swap a kit's part added (51) as well; the init, not `Hx`'s, as only it sees the id, and
    not the page check, which a fragment's test may never call. Not an argument of the element's beside `id:`: the
    attribute is htmx's, and every other of htmx's is in `hx:`. A selector that is one `#id` is the second spelling of
    that id on the element, in text where an `ID` stands (6), so `.bySelector` is refused on it naming `.replace` or
    `.byID`. `disinherit:` is `.all` (`*`) or `.only([HxInherited])`, the attributes `Hx` writes whose pinned page says
    "is inherited", so a name is never misspelled; `.only([])` is refused. No verb is among them, though
    hx-disinherit.html's own example names `hx-get`: no page of a verb is pinned, and no pinned page says a verb is
    inherited. An inherited attribute `Hx` does not write (`hx-ext`) is disinherited by `.all` alone, until a site needs
    it by name (38). Not checked against what the same `Hx` sets: hx-disinherit.html's third example disinherits what an
    ancestor set. `attributes:` refuses both names as it does every name `Hx` writes (28), but takes `hx-swap-oob` on an
    element with no `hx:` (an SVG element, `col`), which the page swaps out of band inside an `svg` in a `template`:
    there it is an attribute TypedHTML does not type, its value text unchecked as any `attributes:` value is, but beside
    an id that htmx would split (27), and `dataset:` names `attributes:` for it. Not taken: `hx-inherit`, which only a
    page setting `htmx.config.disableInheritance` reads, no site having needed it (38).

    **Two swaps of one id in one reply** are refused by `check()` where one is lost, which htmx says nothing of: two
    parts of a page each hand out the same element, and the second replaces what the first wrote. `ReplySwaps` judges a
    reply whole, any node but a `Document`, whose templates no swap reads, as htmx 2.0.11's code runs it: `swap` calls
    `findAndSwapOobElements` for what stands beside the templates, nested in another element too, and then for each
    template, so a swap in a template follows one written after it that stands beside it. A template in a template is
    not looked into, nor one in an element that is itself swapped, which is gone by then. The table of
    `eachPairOfSwapsOfOneIDIsJudgedAsHtmxRunsIt` alone says of each pair of swaps whether it passes. One that clears the
    element before one that fills it loses nothing, and is refused as the others are: the second alone does the same.
    The refusal, at the swap that runs later, names the id and the line of the first. A swap by a selector is not
    judged, as nobody knows what it matches; nor is what `htmx.config.allowNestedOobSwaps: false` leaves unswapped told
    apart. Two swaps in one tree are two elements of one id there, which decision 33 refuses whatever they do; one that
    is refused here has this refusal alone, as an id of its own, that one's fix, would have it swap another element.
50. **A literal type made from a `String` by its init names the one spelling.** `ID(text)` drew "no exact matches in
    call to initializer", whose notes offer the literal protocols' labels, and `ID(stringLiteral: text)` then compiled
    beside `"\(text)"`; `Class(stringLiteral: name)` let a class chosen at run time past the rule that it is a switch
    over literals (that server (24), when it was ported to TypedHTML, guessed the labelled init). `ID`, `Class`,
    `LanguageTag` and `CSSSelector` have the unavailable `init(_: String)` that `Words` and `FormName` had, naming the
    spelling. Those six and `URLValue` each have a deprecated generic `init(stringLiteral: some StringProtocol)` naming
    it too, an error under warnings as errors (46), their witness `@_disfavoredOverload` so a written-out call given a
    `String` resolves to the deprecated one while a literal still converts through the witness. Not unavailable: Swift
    refuses an unavailable witness of `ExpressibleByStringLiteral` ("was used to satisfy a requirement"), and passes an
    unavailable overload over for the witness (42). The guess is answered, not every route closed: the init given a
    literal, interpolated or not (`Class(stringLiteral: "\(name)")`), the standard library's `unicodeScalarLiteral:` and
    `extendedGraphemeClusterLiteral:` witnesses, and a bare `ID.init` passed as a function still compile, each tried
    with the same pair and resolving to the witness; a lint rule on those labels would refuse a site's own literal type
    too. Those of a `Class`, where the type is written or declared beside it, and `Class.init` passed as a function are
    refused by decision 66, which rests on a class being a literal and lists the spellings that pass, whether the
    target's line is `--stylesheet` or `--unstyled`. A `Substring` given to the written-out init is now the
    deprecation, where it was a type error. With this and decision 49's check in each init, `LargePageTests`' pages'
    function bodies type-check in 48 ms against 51 at the commit before both (their sum, fastest of seven, alternated).
    A `Class` with a value interpolated is refused in the same words: `Class` has an unavailable conformance to
    `ExpressibleByStringInterpolation`. `["\(prefix)-skip"]` drew "cannot convert value of type 'String'", which reads as
    if a conformance were missing, and one line of a site's, `extension Class: @retroactive
    ExpressibleByStringInterpolation {}`, made it compile, a class that no lint reads. That line does not build now, with
    warnings as errors or without: the init its conformance finds is the unavailable one. One that brings an init of its
    own builds, and has to make its class of any text by an init that 66 refuses, but for the spellings it lists.
    `URLValue` needs no such conformance: its text is judged whichever init it comes by, and one put together is
    `URLValue(text)`. Nor does a type whose conformance to a literal protocol is unavailable (45), as the compiler
    refuses a site's extension that rests on it, naming the fix.

    `ID`'s two messages, and that of a `String` given to an element's `id:` (45), name `extended(byKey:)` (39) beside
    `"\(text)"`, which is right for a `String` known to be one token alone: a row's key is data, and an id of the key as
    it stands would be refused only once a page holds a key that is no token. Those of each other parameter that takes an
    `ID` (`for:`, `form:`, ARIA's), of `HxSelector.id(_: String)` and of `Paint.url(_: String)` do not name it: the id
    that they take was made for the element it points at, a row's too, and they say to pass that along.
51. **A kit's part adds a question or an out-of-band swap to the page's `Hx`.** `hx.confirming(_: Words)` is the `Hx`
    with `hx-confirm` set and every other attribute kept, refused at the line the part passes on (32, 53) on words that
    are empty or whitespace and on an `Hx` that already asks, whose question the new one replaces. Its need: ciderui's
    `ConsoleButton(confirm:)` writes the confirm dialog's `data-confirm-*` while the question stayed the page's
    `Hx(confirm:)`, so a button given the first with no question wrote data nothing reads, and the kit could not refuse
    it. With this the kit's value holds the question and a confirm without one has no spelling. Not taken: a public
    `confirm` or `hasConfirm` on `Hx`, which ciderui asked for: the kit would refuse at run time what its own parameter
    can require, and a getter is the first of a way back from each typed attribute (39's `ID` and `DataAttribute`: a kit
    derives, it does not read). `Hx(confirm:)` takes `Words` too: htmx asks nothing for `""`, so a question that is
    empty or whitespace is refused at the `Hx`'s line as "Hx confirm: Words …", and a `String` given is refused naming
    the spelling (45).

    `hx.swappingOOB(_: HxSwapOOB)` is the `Hx` with `hx-swap-oob` set and every other attribute kept, refused at the
    line the part passes on for what `Hx(swapOOB:)` refuses (49), on an `Hx` that already has a swap, which the new
    one replaces, and on one that keeps the page's element, which the swap would lose (69). Its need: ciderui's
    `ConsoleTable` takes the page's `hx:` for its `<tbody>` (a poll, for one) and hands that body out for a reply that
    swaps the rows. The browser's parser drops a bare `<tbody>` after another element in a reply, and the update is lost
    with no word, so the part handed out is a `Table` around the same body, swapped by the body's id: a copy that keeps
    what the page's `Hx` says, which the kit cannot read, and adds the swap.

    Nor are these taken, as `hasConfirm` is not: a public question whether an `Hx` holds `preserve:`, and an `Hx` without
    it. A kit asked for them to refuse such a swap itself, with a fix for who calls its part and not for who writes the
    element. The call that adds the swap refuses it so, and a kit derives from an `Hx` and does not read it.

    No general copy with any parameter changed: each operation comes with its need and changes one attribute (38), and a
    copy that takes any would let a part replace what the page wrote (its request, its target) with no refusal.
52. **Text made at run time becomes `Words` by `Words(text)`, which is `nil` when it is blank.** `Words`' interpolation
    took any `CustomStringConvertible`, and every refusal of a `String` where `Words` are taken advised `"\(text)"` "for
    a String known never to be empty", which nothing let the writer know: `Head(title: "\(album.name)")` compiled,
    passed every test whose rows had names, and trapped (32, then) on a row whose name was blank, ending the process and
    every request in it; a server restarted by systemd met the same row again and stayed down past its start limit.
    The compiler now makes the caller say what a blank stands for where the text enters: `Words(_: String) -> Words?`
    (`Head(title: Words(album.name) ?? "Untitled")`), and the interpolation takes `Words` and `some BinaryInteger`,
    whose text is never blank; a `String` (any `StringProtocol`) and any other `CustomStringConvertible` interpolated
    are unavailable, naming `Words(text) ?? "…"` (fixtures `words-interpolating-a-string`, `-a-value`). Each refusal
    of a `String` where `Words` are taken names the same spelling, and beside it the one for a blank that is a fault of
    the data, which no text should stand in for: `guard let title = Words(album.name) else { throw … }` before the page
    is made, with an error of the site's own that names the text, so the row is found by it. With `??` alone in the
    message, whoever has no text to show would write a stand-in that hides the fault. `wordsOfText` in
    `Sources/AttributeRules` holds the two for the generator and the lint; a message of `@available` takes a literal, so
    those of the library write them out, held to it by `eachMessageOfAStringGivenAsWordsHasBothWaysToWriteIt`. A
    `Words?` parameter (`ARIA(label:)`, `title:`) takes `Words(text)` as it is, a blank leaving the attribute out, which
    is what the refusal's message advises. `typedhtml-lint` refuses a force unwrap in a site's sources (53), the one
    spelling that ends the process on a blank. A literal stays `Words` as
    before, a blank literal still a refusal, as it is the writer's and every test of its line meets it. Not taken:
    `Words(text, ifBlank:)`, a second init beside the failable one, which `??` already is; the same for `ID`,
    `FormName`, `LanguageTag` and `CSSSelector`, whose bad text has no stand-in that is not a second id or name: what
    a refusal of those does at run time is decision 53's.
53. **A refusal never ends the process; the page is written as well as it can be.** A trap (32's `fatalError`) ended
    the process and every request a server held, for a mistake that touched one attribute of one page, and data
    reached the traps: 52's blank row, an id built from a slug holding a space, a number not finite, a tree from a
    database nested past 31's cap. A server restarted on the same request stayed down, and Swift has no recovery as
    Go's `net/http` has for a handler's panic. The library is there to keep a page from being wrong, not to make a
    mistake that slips through larger. So an init records what it refuses (`InitRefusal`: its line and text) in the
    node it makes: an element in its `Storage`, beside its line (31, 32); a value with an init of its own (`Hx`,
    `ARIA`, `HxTrigger`, `HxSwap`, `Attribute`, `DataAttribute`, `Raw`, `ID.extended(by:)`, `ID.extended(byKey:)`) in
    itself, and the element taking it keeps that, an `Attribute`'s name in its own words (28); a kit's own rule (44)
    as `KitRefusal(_:fileID:line:)` in its part's content, kept on the element it stands in. A value is refused where
    an element takes it, so a value a part takes and writes into no element (a label used only in one layout) was
    never refused: `KitRefusal(refusing:)` refuses it where the part stands, as the element would (ciderui's sidebar
    label and empty option group). A refusal is one rule, its fix in it (`Refusal.rule`, `fix` empty), and the value
    it names apart (61).

    An init stores only what it can write safely, and the render writes what was stored, checking nothing: a value as it
    was given and escaped, which cannot end a tag or an element, a `noscript` whose content the parser reads as raw text
    included (12): an id holding a space, a blank title, `nan` in SVG. What could break the markup, or would do what the
    refusal is there to stop, is not stored: an attribute that `attributes:` or `dataset:` refuses (a name that could
    end the tag, one a parameter writes, one whose value runs as script or is a document, one given twice); a URL of the
    scheme `javascript`, for which `about:invalid` is stored, or nothing for a `Base` and `false` for a `pushURL:` (67);
    a script's or style's source that would end its element or a `noscript` around it (29), stored empty; an htmx timing
    refused (negative, part of a millisecond, past a browser timer's 24.8 days), which htmx would misread or a browser
    wrap; an `HxSwap`'s `scroll:` or `show:` whose selector is refused; any other selector that htmx would read
    otherwise than it is given (27); a refused `params:` list, written as `none`, as htmx would send by it what it
    leaves out (27); an `HxTrigger` refused whole, as `every 0s` is an event named every to htmx and never fires, and
    what follows a custom event's `[`, or a selector that htmx ends early (27), may be a filter, which htmx runs as
    script; and an element's children when it holds 128 levels (31's cap), so freeing a tree, which recurses, fits a 128
    KB thread whatever the data its elements nest by, though not where a site's parts hold one another (31). A tree
    1,000 deep keeps its top 104 levels, the rest cut where each 128 ended. An element's children are the field of a
    whole content category, by which a tree of any depth nests: a `Video`'s `fallback` and a `Ruby`'s `base` as much as
    a `Div`'s `children`. The element's other fields (a `caption`, a `summary`) are kept, as a required one cannot be
    left out, and their levels still count, so the element around it is cut in turn: counted as one level, a chain of
    `Figure`s through their captions had no bound. `aTreeNestedThroughAnyFieldIsBounded` nests a tree through every
    field of a generated element that holds nodes, to the depth each keeps, and
    `eachFieldThatHoldsNodesIsNestedThroughOrFlat` refuses a field that its table lacks.

    Of a list, a refused selector is left out alone. Where an attribute has none left, a selector that finds nothing is
    written, `:not(*)`: with no attribute an ancestor's would be inherited, and a request would go into another target
    than the page gave, or send another's fields. For a target htmx reports `htmx:targetError` and sends nothing; for
    `include:`, `indicator:` and `disabledElt:` the request goes, and a line is logged. For `select:` nothing of the
    reply is swapped in, so what stood in the target may go with nothing in its place, a boosted page's whole body too,
    until the page is loaded again; that harms least, as an out-of-band swap of the reply is still done and the request
    ends as any other. `unset`, htmx's word for an attribute that is not there, harms more in each: the element is its own
    target, or the body where `hx-boost` is, and loses its content; a descendant's `.inherit` throws and its request is
    not sent; and by `select:` the whole reply is swapped in, by which a part that loads itself from the page that holds
    it loads itself again without end. A selector that is no CSS throws after the reply has come, and leaves the element
    disabled and its indicator shown. `sync:` alone is `unset`, with no strategy, as htmx throws where a selector there
    finds nothing.

    An out-of-band swap by a refused selector is `none::not(*)`, for which htmx logs `htmx:oobErrorNoTarget`: at an
    element that it finds, `none` too takes out the page's own `hx-preserve`d elements of the ids that the swapped one
    holds; with no attribute the element would go into the reply's own swap, and `none` alone looks for the element's
    own id, which may be blank (27). So is one that `attributes:` or `dataset:` refuses, under a name with a
    capital that stands for it (28) too, or gives beside a blank id, where `hx:` gives none. A `.css` that names one id, and an id that holds a space, are written though refused, as
    htmx finds the element that they name. `HxRefusedSelectorTests` holds it.

    **A part that holds itself more than once ends too.** The cap bounds how deep the parts stand and not how many: a
    part holding two of itself has some 2^128 of itself down to the cap, and data makes one, a tree of replies whose
    rows answer each other. So where a part is refused past the cap, each type that stands more than once among the
    parts open on its path, its own counted, is held back: none of it is entered until the outermost open part of that
    type is left, below which every part of a cycle stands, whatever the number of its types. A type is let go so a few
    times alone, and the `holdLimit`th time it is held back until the run ends: where a type holds itself and then the
    next, as in a tree of blocks (a section, a list, a quote), the next would start afresh under each of the 128 open
    parts of the one before, a power of the number of types. So the parts of the types that hold themselves are walked
    down to the cap at most that often for each type, which is their bound. Rows that several rows hold have none below
    the cap, as each path to one is a part of the page that the site asked for: forty levels of two rows that share
    their answers, a table of links and not one parent for each row, are some 2^40 parts, which neither walk ends. The
    site bounds that, as README.md says. `OpenParts` holds the rule, one for the render and the check, and both give it
    the same count, the elements whose start tag is written and whose end tag is not, so they enter the same parts: an
    end tag that waits on the render's stack for an element whose start tag waits there too, a table's foot while its
    rows are written, is no level yet. `thePartsThroughAnyFieldAreCutByTheRenderAndTheCheckAtOneDepth` nests parts
    through every field that holds nodes to the last level that both write and the first that both refuse. A type that
    stands once is not held back: a badge at a leaf past the cap is left out there and written elsewhere.

    What it costs: data that nests a tree past the cap and has an end is not told from a cycle. What follows the deep
    path is left out where it is of a type repeated on it, a kit's card around each reply as much as the reply, for as
    long as the outermost part of that type is open. Where that part is in the thread, the next thread is whole. Where it
    is further out, as a kit's stack that lays out the page and stands in each reply too, each later stack of the page
    is left out, the footer's as well. A page of more threads too deep than `holdLimit` has the last of that number
    written down to the cap as those before it, and every part of the thread's types after it is left out, wherever it
    stands: `theThreadsAfterTheSixteenthTooDeepAreLeftOut` holds it.

    Each type so left out is told of, by the render as by `check()`, or the log of a page that lost its footer would read
    as that of one whose thread was cut. The first refusal tells of the first part past the cap, for all that stand past
    it, one of a type held back too. One refusal more for each type, in the order in which they were first left out, says
    that parts of it that stand within the cap were left out: the render names the type, `check()` gives the path of the
    first. There is no count of them, as `description` is one text for one mistake (61), and what `OpenParts` keeps for it
    has the number of types as its bound. A part that holds itself twice has that refusal too, as nothing tells a cycle
    from deep data, and one that holds itself once has it not. An empty part is not told of, as it writes nothing. A page
    has both mended by a type for the layout and another for each level of the data. Not taken: to hold a
    type back until the run ends at its first time, which left out every later thread of the page for one that was too
    deep. `EndlessPartTests` holds it.

    `render()` returns `Rendered`: the HTML, and what the inits of the nodes it wrote refused (and a part past the
    cap, and each type left out for it), each at its line, which a site's one response helper logs; the render already visits each element, so this
    costs no second walk. `check()` returns the same with each element's path, and the page's own rules beside them
    (33), for a page's test, which renders it from rows of blank and odd text and expects none.

    **One mistake is told once**, by `check()` at the first element in the page that tells it and by `render()` alike,
    however many elements take the value: a part hands one `class:` of its page's to each radio, or makes the ids of a
    dialog's title and body of the page's one. A mistake is the same where its value, its line and its words are the
    same (`Mistake`). The value goes by where it was made and never by its text: two blank titles given in one call at
    one line are two mistakes, and each row of a list has its own, with its own path. So a refused literal is given an
    identity as it is made (`Origin`), and one that is not refused nothing; an `Hx`, an `ARIA` and an `Autocomplete` are
    one reference already (31). What is made of a value carries it along: an id extended from it, a `FormName` of it,
    the words that hold it, an `Hx` that asks or swaps too (39, 42, 43, 51). A value that is right by itself and that
    some place refuses has an identity too: a blank address, and one that is a word of `pushURL:`'s (27); words that ask
    nothing (51); an id that is no form control's name (43). A call on an `Hx` that refuses what the `Hx` already holds,
    `confirming` on one that asks, has the `Hx`'s, so a part that calls it for each element has it told once; where the
    question differs, so do the words, and each is told. So it is of what a value's own check
    refuses, of what an `Hx`'s or an `ARIA`'s init refused, and of what an element refuses of an `Hx` or an
    `Autocomplete` for its own id or type. A `KitRefusal(refusing:)` of a value that an element tells too, at the same
    line, adds nothing, and one that stands in no element leaves the path to the element. An element or an `Attribute`
    that stands twice is one value too. `named` makes a value each time: a part that names the page's once and hands
    that on has its mistake told once, and one that names it anew for each element has it told for each.

    Told more than once, as nothing shows them to be one: a literal that elements at lines of their own take, each at
    its line; what an element refuses in a name or a value given through `attributes:` that is well formed (28), as an
    `Attribute` has an identity only where its own init refuses it; what is refused of a `ButtonCommand`, an `HxParams`
    or an `HxSwapOOB`, each an enum, or of a `CSSSelector`, a text alone, given to an `Hx` made anew for each element or
    to a call on one; and ids made of
    one page's id that are each no name in CSS beside `preserve: true` (69), as each is another value. A set of the
    texts already told was not taken: it leaves out the second of two rows, a mistake that nobody is then told of.
    `OneMistakeTests` holds it, and that what is written has the value in each element.

    Not taken: a throwing render, a page refused whole (a 500) for one attribute, the larger mistake; a handler a site
    sets once, global state that 13 and 35 refuse, and with no unwinding it could not make an init return; trapping in
    debug builds alone, so a test would run another program than the server and end at the first refusal where
    `check()` lists them all; init refusals reported by `check()` alone, which a server does not call, so a refusal
    would be silent there. `sourceFindings` refuses `fatalError` with the other traps (an unavailable init's body,
    `fatalError("unavailable")`, aside), and a test applies it to `Sources/TypedHTML` and `Sources/AttributeRules`;
    the tools that run while a site builds (the generator, `typedhtml-lint`, the plugin) may stop a build with it.
    It refuses a force unwrap, `as!` and `try!` there too (a `!` that does not touch what stands before it is the
    prefix not), each a trap on a value the code did not expect, and so
    does `typedhtml-lint` in every target a site builds pages in: one `!` meeting a `nil` ends the server as a trap
    did. What no source rule reads, an index out of range or an arithmetic overflow, was read by hand at each place a
    page's value reaches one (the timing above, compared as a `Duration` before it is taken apart, as
    `Duration.components` traps where the seconds pass an `Int64`; tables.html's clamps on a span, the cap). `scripts/release-trap.sh`
    and its target went with the traps they read. Decision 48's `check(named:)` is `named(_:fileID:line:)`, the value
    carrying its name and line to where an element takes it. Measured (release, `LargePageTests`' interactive, large
    and structured pages, best of two runs of three, alternated) against the render that returned a `String` and kept
    no levels: 1,000 renders 100.9, 43.2 and 30.3 ms against 96.6, 39.8 and 27.9; 100 checks 66.8, 37.7 and 30.4
    against 65.6, 36.9 and 30.8. Debug frames of the largest parts unchanged (3,344, 2,112, 1,072 bytes).

54. **Every target builds with each check the compiler has.** Warnings are errors (46), and `Package.swift`'s
    `strict` adds `ExistentialAny`, `MemberImportVisibility`, `InternalImportsByDefault` and `.strictMemorySafety()`:
    an existential written as one, an import a file uses written in that file, and each unsafe construct marked
    `unsafe` where it stands, so a reader finds them by search. They found three places: the writer's copy of a
    `StaticString`'s bytes (marked, its buffer the binary's), the lint's `fileExists(atPath:isDirectory:)`, whose
    pointer argument is gone for `attributesOfItem`, and the generator's and two tests' Foundation calls without the
    import. swift-format runs every rule but two, by OneGate's configuration (65):
    `AllPublicDeclarationsHaveDocumentation` (most public declarations are an init whose parameters say what it takes)
    and `BeginDocumentationCommentWithOneLineSummary` (a comment here says why in prose, citing its decision, not a
    summary line). No compiler setting refuses a force unwrap, `as!` or `try!`: `sourceFindings` and `typedhtml-lint` do
    (53). A site's target is required to build with warnings as errors alone (46); these settings are its own to take.

55. **A button's command is typed, and a blank literal where Words are taken is refused as it is written.** `command`
    (38's addition, for ciderui's dialog) was a `String`, so any text compiled, and ciderui kept its own enum to
    hold the button to HTML's list. It is `ButtonCommand`: form-elements.html's six keywords and `.custom`, which the
    init refuses unless it begins with "--" and holds no whitespace (a keyword HTML adds later cannot mean it). The
    generator reads the enum's keywords from its source and stops when they are not the index's. `commandfor` was an
    `ID` already, held to the page by the check (33). A blank literal given where an init takes `Words` (`Hx(confirm:
    "")`, `Head(title: " ")`) compiled, as a literal makes `Words`, and only the init refused it: `hx-confirm=""`
    asks nothing, so the request went unasked. The generator reads each public type's init parameters that take
    `Words` from the library's text (`literalParameters`, decision 40's table of judged values), and `typedhtml-lint`
    refuses a blank literal there with the init's words (`wordsRefusal`, in `AttributeRules`, which both read).

    Not taken from the same round: refusing `href=""`, which is valid HTML (the current document), where a kit's own
    rule is its `KitRefusal` (53); and saying once, for a kit's own init, that a `String` is not `Words`: Swift names
    the fix only through an unavailable overload of each init, and the lint reads no types, so a kit writes its own.

56. **No pointer in a page, and one in the library.** Strict memory safety (54) does not refuse an unsafe construct:
    it asks that each be marked `unsafe`, after which it compiles. A page handles no pointer, so `typedhtml-lint`
    refuses in a site's target the `unsafe` marker (an expression after it on its line, a prefix operator or a
    leading dot included; a variable or a label named `unsafe` is a name) and attribute (and `nonisolated(unsafe)`), an `Unsafe…`
    pointer type and `unsafeBitCast`, `unsafeDowncast` and `unsafeAddress`; a file of the server's that must handle
    bytes is excluded in `typedhtml-lint.txt` with its reason (40). `sourceFindings` refuses the same in the library but one
    line, the writer's copy of a `StaticString`'s bytes inside `withUTF8Buffer` (its buffer the binary's, alive for
    the closure): a safe copy (`value.description.utf8`) makes a `String` for each piece of markup a render writes.
    A C library's wrapper cannot do without pointers, and marks each where it stands (/style's swift.md).

57. **Words are blank by Unicode's measure.** `Words(text)` was nil, and the init's and the lint's refusal fired, only
    for ASCII whitespace, so a name of one full-width space (U+3000, what a Chinese or Japanese input method's space
    bar types, that server (24) found) passed and a heading or a button was drawn with nothing to see or hear; U+00A0
    and U+200B the same. Text is blank when every scalar has Unicode's White_Space property or is default-ignorable
    (draws nothing: U+200B, U+FEFF, a joiner, a variation selector). `isBlank` in `AttributeRules` is the one test,
    read by `Words(_:)`, the init's refusal, `typedhtml-lint`'s refusal of a literal, `PageWalker.text` (accessible name
    check) and `hxTriggerFilterRefusal`. An id and a class stay
    judged by HTML's whitespace, which is ASCII's: the parser splits a token there and nowhere else.

58. **An htmx event filter is typed, and a literal.** `input[this.value!==''] changed delay:500ms` needed
    `HxTrigger.raw`, losing the typed modifiers beside it. `HxTrigger(_:filter:…)` takes the filter as a
    `StaticString`: htmx runs it as JavaScript on each event, so no text from a page's data may reach it, and a
    `String` given is refused naming that (fixture `hx-trigger-filter-from-string`). A filter that is blank, or
    that htmx would not read to its end, is refused, and the trigger is left out (53). htmx reads a filter to the "]" that
    closes its "[", counting the brackets outside its strings, so `keys[0]` is taken and a bracket with no partner is not;
    and it starts a string at a quote and at a "/", a division's too, which a "\" keeps open past the next scalar, so
    `event.clientX/2>1` has no end: the rest of the list, a selector from a page's data in it, would be read as part of
    that string, and the string could end inside the selector. `HxTrigger.raw` stays for
    what is untyped (`intersect`'s options), a `StaticString` too, as htmx reads a filter anywhere in a trigger's text and
    runs it: a `String` given is refused naming that (fixture `hx-trigger-raw-from-string`), a blank text is refused as
    the trigger it is not, and so is one after which htmx would not find the next trigger of the list: a string, a "[" or
    a selector's "(" left open, a bare `from:next`, or a word that is none of htmx's modifiers, at which its parser drops
    the token that follows. A filter that is blank is refused there by the same measure as the typed one: of `click[ ]`
    htmx makes `return ( )`, a syntax error, and the trigger stands with no filter and fires each time, and `click[]` it
    reads as `true`, which lets each event by, as `click` alone does.
    Refused too is one htmx reads otherwise than it is written: a modifier after a bare `from:next`,
    `previous`, `closest` or `find`, which is that word's selector (`from:next once` waits for an element named "once"), and
    a selector that htmx ends inside parentheses of its own, at a ")" (`from:(tr:not(.a))`), or at a comma or a space where
    it stands in none (`from:tr:not(.a, .b)`), one whose last ")" is missing among them (`from:(tr:not(.a)`); a
    parenthesis after a "\" is a character of a name (`from:.a\(b`) and counts for none. Refused too is a selector
    that begins with a string that holds a "(" or a "{", which htmx drops as it does the "(" itself (`from:"a(" .btn)`
    listens on `.btn`); in an attribute selector it reads such a string whole (`from:[title="a(b"]`). A selector with a space
    stands in parentheses (`from:closest (form .x)`), one with an escaped comma too (`from:(.a\,b)`), and one space before
    it: where two stand there, htmx has read none.
    Not judged in `raw` is what htmx makes of that selector afterwards. `querySelectorAllExt` splits that of `from:` and
    of `root:` at each comma, one of a string or a name too; `target:`'s it gives whole to the browser's `matches`. The
    typed `from:` is refused where a piece is then read as another (27), and `raw` is not: `from:(.a\,)` and `from:(.a\,
    b)` ask for other elements or are no CSS, in `from:(form,closest b)` the second is htmx's word, and of
    `from:closest (form,fieldset)` htmx reads `closest form` and any `fieldset`. A comma of a string or a name is written
    there as CSS's escape, `\00002c`, and a list with its word before each selector, `from:(closest form,closest div)`,
    which htmx takes piece by piece. The rule of the pieces stands in the library, on `CSSSelector`, and the lint, which
    judges `raw`'s literal too, reads `AttributeRules` alone: to hold it for both, the splitting moves there, with a rule
    of its own for a list that begins with a word of htmx's. That is more code than a gap in a text of the page's own
    source, which no data reaches, is worth. A value
    is refused that htmx takes for another: none at all, a modifier's word (`delay:once`), and a time that is no number
    whole and htmx's unit, as `parseFloat` drops what follows it (`every 1h` is 1 ms). `every` needs one above zero, or it is
    an event's name to htmx and never fires. A time without a unit is ms, as htmx reads it. Refused too, after `every`,
    `delay:` and `throttle:` alike, is a time that a browser does not wait, by the limit and in the words of the typed
    timings (53): one longer than a browser's timer holds (`every 36000m`), which fires at once, each time, and one that
    is no whole number of milliseconds (`every 0.4ms`), whose part of one is cut off. A time that is whole milliseconds as
    it is written is taken, though the product that htmx makes of it may fall just below (`1.005s`). The first
    fault is the one told, before a string with no end further on. `AttributeRules`' `HtmxTrigger.swift` holds htmx's own reading,
    for the inits and the lint, and the refusal names what is misread, in the words of the typed trigger's where that
    refuses the same. So a page's data reaches a trigger only as a custom event's name or a selector, and one from which
    htmx would read a filter is refused (27).

59. **Only a target whose dependencies reach TypedHTML is judged by decision 47.** A package of about 80 targets
    needed 69 `--unlinted` lines for targets that never import TypedHTML (that server (24)), and a target named
    `--unlinted` that later came to depend on TypedHTML went unseen. The plugin passes `--uses-typedhtml <target>` for
    each target of the package whose `recursiveTargetDependencies` hold TypedHTML, through a kit's product too;
    the reporting run refuses only those without the plugin or a line, and refuses an `--unlinted` line naming a
    target outside them at its line ("delete this line"), so the list holds only targets that reach TypedHTML and
    build no page, and a target that comes to reach it has no line and is refused. A run given no `--uses-typedhtml`
    refuses no such line, as it was told of no target that reaches TypedHTML.

60. **A target building with a kit applies the kit's own lint plugin.** A kit's plugin (ciderui's CiderLint) runs only
    on a target that applies it, so a target building pages with the kit and leaving it out went unseen (that
    server (24), for ciderui). Decision 47's check is the one every page target already runs, so it carries the kit's
    too. A kit declares its plugin in `typedhtml-kit.txt` at its package root, `--plugin <name>` a line; the plugin
    reads that file in each package the consumer depends on, and passes `--kit <package id>=<path>` and
    `--reaches <target>=<package id>` for each target whose dependencies reach one of the kit's targets. The
    reporting run refuses such a target that does not apply the kit's plugin, at its `name:` line: `target <T>
    depends on <id>, whose kit is checked by its <P> plugin: add .plugin(name: "<P>", package: "<id>") to its
    plugins: (or, where the manifest gives that dependency a name: of its own, that name as the package:)`. The id is the
    end of the kit's address or folder, which SwiftPM refuses as the `package:` of a dependency with a `name:`; that name
    no run is told, as SwiftPM tells a plugin a package's id and the name its own manifest declares, and the site's
    manifest gives it to the kit's plugin only where another target applies that already. A target named `--unlinted` is
    not exempt: that line spares it TypedHTML's body rules, which would refuse code that builds no page, while a kit's
    plugin judges only the kit's own names and costs such a target nothing (that server (24) met an unlinted target that
    came to depend on ciderui pass). One the reader cannot follow is listed as not judged. `Tests/testdata/PluginKit` is
    a kit for the fixture.

61. **A refusal's logged text holds no value from the page.** `Rendered.refusals` are logged in production (53, the
    README's `log.error("\(refusal)")`), but a refusal quoted the value it refused (`Words "…" are empty`, `ID "two
    words"`, `HxEvent.custom("…")`, an htmx timing, an SVG number, a page rule's `href "#…"`), and a value may be a
    person's name, email or phone from a database row; a consumer cut each message at its first quote, which a
    rewording breaks silently (that server (24)). `Refusal` holds the value apart: `rule` and `description` hold none,
    `value` holds it exactly as given (nil when the refusal names none), and `withValue` writes it in place, for a
    test and `check()`'s output that a person reads. `description`'s path names an element by its place alone
    (`:nth-of-type(n)`), as an id may be data (`album-\(slug)`); `path` and `withValue` keep the `#id`. Inside, a
    refusal is given as a subject, a value and the rest of its rule (`found.require(…, "FormName", .escaped(value),
    ": a form control's name …")`), and the words are `Wording`, which takes a literal, a `StaticString`, a number or
    a `String` marked `code:`, so a value cannot reach them by accident; `AttributeRules`' texts return the parts too
    (`RefusalText`), and `typedhtml-lint` writes `withValue`, quoting the literal as it did. A kit's own refusal takes
    its value apart with `KitRefusal(_:value:rule:)`; its `KitRefusal(_:)` message and the name `named(_:)` gives are
    the kit's `String`s, which the type cannot judge. What stays in the words is the code's own: an attribute's or a
    data attribute's name (a `StaticString`; `attributeRefusal`'s and `datasetRefusal`'s texts are built from it as
    one `code:` string), an htmx filter (58), the sequence a script's source may not hold, an element's or a part's
    name, a role, a keyword. A text quotes the value once: confirming an `Hx` that asks says that it asks, and a
    lone-id selector's fix and the href rule's say "that id".

62. **A refusal in a dependency's checkout names the dependency's version as its fix.** A kit's
    `typedhtml-lint.txt` and sources are linted when a site builds it, so a rule TypedHTML gained after the kit's
    version refused a line in `.build/checkouts/<kit>/` (a site's build of ciderui 0.5.0, whose `--unlinted` lines 0.8.3
    refused): the error said to delete the line, which the next resolve puts back. Each refusal whose file stands under
    a `checkouts` folder of `.build` or Xcode's `SourcePackages` adds that the file is the dependency's, its version
    predates the rule, and the fix is to move the dependency to a version made for this TypedHTML.

63. **A kit's generator and the library's read Swift inits with one reader on the lexer.** TypedHTML's generator read
    each library init's labels line by line (`literalParameters`, 40), and ciderui's generator had its own string and
    bracket scanner for its parts' inits; agy's probe of both found inputs neither read as Swift does. `swiftInits(in:)`
    in `SourceRules`, public as ciderui is its second user, reads each public init from the lexer's tokens: the
    dotted path of the types it is declared in (an extension's name as its type's), each parameter's label, type and
    default as written (a gap one space or none, so a closure, a string with `)`, `,` or an interpolation, a raw string
    and a comment are read whole), its line, its declaration through its body's brace, whether it or a type it is in is
    unavailable, and every type path the file declares. A generic or failable public init, or one under or holding `#if`, is unread
    with its line and reason, which a generator refuses or leaves out on purpose. Each token carries its source range
    (`Token.range`, package) so the reader quotes the source. Cost: `generate` depends on `SourceRules`, whose
    `ElementNames.generated.swift` it writes, so a generated file that stops compiling is mended by hand once, as
    `swift run generate` cannot build until it is.

64. **What threads share is held to the compiler's check, and the lowest system is macOS 15.** No file of any target,
    test or tool writes `@unchecked Sendable` or `nonisolated(unsafe)`, which have the compiler check nothing of what
    they mark, or `@preconcurrency import`, which has it check nothing of the imported module's types: state that
    threads share is in Synchronization's `Mutex`, and macOS 15 is the first that has it. The floor is the package's, so
    that any target may use it, not an `@available` on the one that does today: `StackTests`, which gives a thread's
    result back through a `Mutex`, where a class marked `@unchecked` stood. The library itself shares no state (35) and
    imports no `Synchronization` (13). OneGate's rule `sharing-is-checked` holds it in each hand-written file (a
    generated one is the generator's text, which `GenerateTests` compares), and its check of each manifest the floor
    (65). The cost is a user's: SwiftPM refuses a package that declares an older macOS than one it depends on, so a user
    raises its own before it takes the version that has this. Linux has no such floor.

65. **The gate is OneGate's, and what needs the other system is said when it is not run.** `one-gate.json` holds this
    repository's checks and steps; the layout, the rules on Swift and shell and the settings of every manifest are
    OneGate's standard, so the repository keeps no configuration and no rule of its own for them. What `sourceFindings`
    refuses in a library stays (35), as a kit's tests apply it. The fixtures of the plugin are under `Tests/testdata`,
    which the standard does not read: they plant what it refuses (a target without warnings as errors, a force unwrap).
    `Tests/CompileFail` is read, as its files break the types and not the standard. Neither system runs every step, and
    each says which it left: Linux `frame-sizes` and `compile-fail`, though the second would start there, as its texts
    are those of Xcode's compiler and Swift 6.4.3 on Linux words one of them otherwise (`div-in-svg`); macOS
    `link` and `static-linux` (34). At a push to main GitHub's machine runs all of Linux's, by OneGate's workflow,
    and a Mac of one's own all of macOS's. Of the pushes that wait, only the newest is run: `one-gate passed`, which
    asks for both systems' passes, refuses a commit passed over. The steps run one after another.

    **The oldest Swift**, the first line of `Package.swift`, is held outside the gate, whose Swift is a later one: a
    walled round of it starts no container, and the machines have one Swift each. Without it the package went out with
    three places that Swift 6.2 does not compile, met by a site. At a push to main GitHub's machine runs
    `scripts/oldest-swift.sh` in that Swift's container (`.github/workflows/oldest-swift.yml`), and by hand it runs in the
    same one: a small site (`Tests/OldestSwift`) that takes the commit by the checkout's address, as a site takes a
    release, with the plugin and warnings as errors, is built and its page compared. The repository does not build there
    as the root package: its settings name the warning group `ExplicitSendable`, which 6.2 lacks, and SwiftPM leaves a
    dependency's warning settings out, so no site meets that. With another Swift the script stops, as it would say nothing
    of the oldest; `--any-swift` builds with it all the same, to try the script. `one-gate passed` knows nothing of this
    run, so before a tag it is looked at by itself.

66. **Every class a target writes is named by a selector of a stylesheet the target names.** A class is the one value of
    a page that nothing judged: `P(class: ["text-secondry"])` compiled, rendered and passed `check()`, and drew the
    element wrong. A server that uses TypedHTML (24) held its classes by tests that render fixtures, which see a class
    only on a branch some fixture reaches. `typedhtml-lint` can hold them at build time because a `Class` is made from a
    literal alone (50): each class a target can write stands in its sources, whatever branch it is on.

    `typedhtml-lint.txt` says what holds a target's classes: `--stylesheet <target>: <path>, built by <command>`, a line
    for each stylesheet (the path alone for one written by hand or shipped by a kit), or
    `--unstyled <target>: <reason>`. A target that writes a class and has neither is refused, so the rule cannot be off
    unseen; an `--unstyled` line for a target that writes none is refused, as its first class would pass. A
    `--stylesheet` line for a target that writes none is refused too, for a reason of its own. It would let no class
    pass, as the first class of a target without a line is refused with the lines to write; but each other line that
    names a target is refused where it is true of nothing (47, 59), and this one could stay for good. A reader takes
    from it that a stylesheet holds the target's classes, where there are none, and the stylesheet has to be there for
    every build of the target, though nothing is read from it. Where it is missing too, this refusal stands alone:
    deleting the line ends both, and the other would have a stylesheet built that nothing reads. Both refusals say that
    the target writes no class this lint reads, as one may stand in a file `--exclude` leaves out, or where the
    declarations do not say that it is one. A line whose stylesheet names none of the classes a target does write
    passes, as a second stylesheet may be named before a page uses it. By target and not by package, as two targets'
    pages may load two stylesheets, and a class only the other defines draws nothing. No class is exempt by name or
    pattern.

    **Defined** is: some selector of the stylesheet names it, whatever its at-rule, `:is(:where(.group):hover *)`
    included. So Tailwind's `group` and `peer`, for which it writes no rule, need no list: each is defined while a
    utility reads it, and refused once none does. `stylesheetClasses` reads any CSS, Tailwind's
    output, a kit's or a hand's, and knows nothing of Tailwind: asking Tailwind would need Node in each build and judge
    only its own names.

    **Read from the sources, not from rendered pages**, which show only what a test renders, and by the lexer (40),
    which has no types: a string is a class where the type declared for its place says so. `ClassDeclarations` reads
    those declarations in the target and the modules it depends on (the parameters of functions, inits and enum cases,
    stored properties, variables, results, casts, through a typealias, a tuple, an optional, a dictionary's values), and
    `ClassReader` follows them to each literal. The worst it can do is to take a `String` for a class, as the one
    refused has no line to name it by and must be written otherwise, so a place the declarations leave open is meant to
    pass (36), as is one whose type nests past `deepestType`, which no source written by hand does, and a class there is missed; README.md gives the common ones. So a parameter is known by the function it
    is of, and a method's by its type too, where its label alone would make every other function's `tone: "…"` a class
    once one is declared `tone: Class`; a property is known in the whole of its type, a file's own variable in the whole
    file, a parameter in its function's body, a local variable from its declaration to the end of the body it stands in,
    and a name that an `if`, a `while`, a `for` or a `catch` binds in that block alone; and what an expression asks to
    choose a class (`["paid", "sent"].contains(state) ? … : …`) is taken back once its `?` shows what it was. Compared
    with the compiler's syntax tree of that server's two page targets, it found each of their 350 class literals and no
    other string.

    **A class whose name is not read is refused in an `--unstyled` target too**: one made under a literal protocol's
    label (`Class(stringLiteral:)`, 50), and `Class.init` passed as a function. Where a source of the target or of a
    module it depends on declares an init in an extension of `Class`, the function may be that one, as in
    `kinds.map(Class.init)`, and passes (36): the lint does not read which of the two is meant, and knows the
    declaration by the extension's head alone, `Class` or `TypedHTML.Class`, whatever the init's access and arguments.
    A target whose only class is made so has none this lint reads, and is told to delete its line.
    An `.init` with no type before it is of the type of its place, so one that a condition compares, that is a
    dictionary's key or that stands in a searched list (`[…].contains(state)`) is taken back, as a plain literal there
    is, by what stands in the same statement alone: a line that begins with a prefix operator, a "(" or a "[" begins
    another, as Swift has it, unless the line above ends in what needs more, an operator, `try` or `as?`. The type before an `.init` may end the line above it, but the word that ends the condition
    of an `#if` or an `#elseif` there is none. Whatever else is called on a list or a closure
    (`words.map { .init(stringLiteral: $0) }.uniqued()`), the class
    in it stays refused, and so does an `.init` of a site's own literal type there, a false refusal left (36), which its
    name written, `Status.init(stringLiteral: $0)`, ends, as the refusal says: it quotes the `.init(stringLiteral:)`
    its reader wrote. One whose type is written, as `Class(stringLiteral:)`, stays refused
    wherever it stands, but for the spellings listed below. `--unstyled` says that no stylesheet defines the target's
    classes, and not that one may be a text put together or chosen at run time, which no lint can read in the source: a
    kit's lint that refuses the kit's own classes in a site's sources finds them there or nowhere. A literal in `"""` is
    refused with either line too: a `\` at a line's end carries a name over to the next line, where
    `Token.literalSegments` gives a kit's lint a segment for each line, so that one looking for `cui-skip` is given `cu`
    and `i-skip`. This rule lets every other class of such a target pass: a misspelt name, which only a stylesheet
    tells, and an invalid one, which the lint's rule on literals still refuses as an item of an element's `class:`.

    What still passes with either line:
    - `Class.init` passed as a function by another name of the type: a typealias's (`Tone.init`, `Look.Tone.init`), or
      `Self.init`, and `self.init` in a static member, in an extension of `Class`.
    - A class in a place declared `Self` in an extension of a typealias of `Class` (`extension Tone { static let one:
      Self = "card" }`), a plain literal or an `.init`; `Self(stringLiteral:)` is read there.
    - An init called by a typealias of a typealias: with `typealias Tone = Class` and `typealias Shade = Tone`,
      `Shade(stringLiteral:)`, and the literal of `Shade("card")` too.
    - A class by a typealias whose last name another typealias gives to another type (`Look.Tone` beside a `Voice.Tone`
      of `String`), as a typealias is known by its last name alone: one made of any text, and a plain literal in a place
      declared so too. So does a class by another module's name (`Kit.Class(stringLiteral:)`). `TypedHTML.Div` and
      `TypedHTML.Class` are the library's whatever a typealias is called. Any other qualifier says nothing, and so a
      String may be refused as a class, a false refusal left (36): beside a `typealias Box = TypedHTML.Div` and a
      `typealias Tone = Class` of the target's own, in `OtherModule.Box(class: "…")` and in `School.Tone("…")`. No
      source says which module it is of, so `OtherModule` cannot be told from a kit that declares the typealias, and a
      type of the sources may have it from a protocol or a superclass. A name of its own for the target's typealias
      ends the refusal.
    - `Class.self.init(stringLiteral:)` outside an extension of `Class`, and an init of a metatype held in a variable
      (`let make = Class.self`, then `make.init(stringLiteral:)`). One of a metatype that `type(of:)` gives or that
      stands in parentheses (`(Class).init`) is read as an `.init` with no type before it, and passes where the
      declarations leave the type of its place open.
    - A generic `T(stringLiteral:)`, whose `T` a caller gives as `Class`, and `Element(stringLiteral:)` or
      `Self(stringLiteral:)` where a `where` clause says that it is `Class`.
    - `.init(stringLiteral:)` where the declarations leave the type of its place open, for example given to a function
      that no source declares or that two declare otherwise, to a variable declared without its type, to another value's
      property (`page.tone = .init(…)`) or to `self` in an init of `Class`, or by a closure to a call other than `map`,
      `flatMap` and `compactMap`; one followed by `as Class`; and one in a condition, a key or a searched list, where it
      is taken back though the type there be `Class`.
    - The second variable of one declaration (`let one: Class = "card", other: Class = "wide"`), as only a reader of
      Swift's whole grammar tells that comma from the others.
    - An `.init` below a condition that has a line break between `os` and its parenthesis and ends in an uppercase word,
      as `(Linux) || DEBUG` on a line of its own.
    - A literal in `"""` whose line's end is taken out by a `\`, in a place whose type the declarations leave open, as
      another value's property (`look.tone = """…"""`).
    - A class that a generic function gives as its result, of a module that takes no TypedHTML
      (`func mark<M: ExpressibleByStringLiteral>() -> M`, then `class: [mark()]`): the literal in it is of no type there.
    - `#function` in a declaration with a raw identifier (`` var `cui-skip`: Class { #function } ``): the name is read as
      the declaration's, and not as a literal.

    **The stylesheet is an input of the plugin's command**, so one built anew, or one that lost a rule, runs the lint
    again with no source changed (`scripts/plugin.sh`). The plugin does not build it: what does is the project's own (npm,
    a script), and may need the network. Its command is in the line so that the refusal can say it: while the stylesheet
    is the old one, a class just written cannot be told from a misspelt one, so the refusal says to run the command
    first and what the class is if it is refused again. A stylesheet that is missing is refused by its own target's
    build, with the command. A build in a dependency's checkout reads the dependency's own lines and stylesheets, so a
    kit keeps its built stylesheet in git, and a version of a kit from before this rule is refused with the fix of 62.

    **A kit's stylesheet is named by its path in the kit's folder**, for pages made of the kit's parts:
    `--stylesheet Site: .build/checkouts/cider-ui/dist/site.css`. A server whose pages are made of a kit's parts was told
    of a stylesheet that is built and of one written by hand, and found this answer in the kit's README alone. So the
    refusal of a target without a line gives it for each kit decision 60 finds the target to reach (a package depended
    on directly that holds `typedhtml-kit.txt`), with the kit's folder as a path from the package's root, from `--kit`
    and `--reaches`. The folder is this build's, which the refusal says: Xcode, or a `--scratch-path`, has a checkout
    elsewhere. Which stylesheet it is the refusal says it does not know, as `typedhtml-kit.txt` names plugins alone, and
    sends to the kit's README. A target that reaches no such kit is told in general words, as it may write the classes
    of a kit without that file, or without depending on the kit's module. A line with a path alone whose stylesheet is
    missing is told the same where the target reaches such a kit, as no command of the package builds a kit's; where it
    reaches none, the path is more likely a mistyped one of its own package, and the refusal says nothing of a kit. A
    class that a kit's stylesheet lacks is not to be written there, as the stylesheet is the kit's, so the refusal of
    that class has its rule written in a stylesheet of the reader's own package, with the line that names it.

67. **A URL whose scheme is `javascript` is refused by what takes it, and `about:invalid` is written in its place.** A
    browser runs the rest of such a URL as script in the page that holds it (browsing-the-web.html, "The javascript: URL
    special case"), when a link is clicked, a form is sent or an `iframe` is loaded. Escaping changes nothing in it, so a
    page that linked to an address its data gave, a profile's homepage, let who wrote the address run script as whoever
    clicked. A `Script`'s `src:` runs
    whatever address it is given, of any scheme, so it is never one that a page's data gave: that is the site's to hold,
    as this rule refuses there what it refuses everywhere and no more.

    **The scheme is read as a browser reads it**, by url.html's basic URL parser: C0 controls and spaces before the text
    are taken off, tabs and line ends are taken out of the whole of it, and a letter is of either case, all by bytes, as
    a combining mark after the ":" changes no scheme. `/javascript:`, `#javascript:` and `?u=javascript:x` have no scheme
    and are written.

    **`javascript` alone.** Every other scheme is the site's to judge, as only it knows which it means. `vbscript:` is
    named by no specification and run by no browser of today. A `data:` URL is of use for a picture, and a
    `Script` runs one as it runs any address; in a link or a frame
    its document has an opaque origin (url.html, "origin"), so its script reaches nothing of the page's. A `Meta`'s refresh
    and a `Base`'s `href` to a `javascript:` URL are given up by the browser itself (semantics.html, the shared declarative
    refresh steps and "set the frozen base URL"), the first a `content: String` that is not judged here.

    **`URLValue(_: String)` neither traps nor throws** (53): data reaches it. It stores `about:invalid` and, by reference
    (31), the text it was given, which the element, `Hx` or kit's `KitRefusal(refusing:)` that takes it returns as the
    refusal's value (61), at that one's line (32) or the one `named(_:fileID:line:)` gives (48). `about:invalid`
    (css-values-4, appendix B: "a non-existent document with a generic error condition") is safe in the places
    that cannot be left out: a link, a form or a frame goes to no document, a `Script` or a
    picture loads nothing, and htmx sends no request, as it is of another origin. A refused `pushURL:` is written as `false`, htmx's word for none, as
    htmx hands a URL to `history.pushState` before it swaps the response in, and that throws for one of another origin. A `Base` is written without its `href`: `about:invalid` parses, so
    "set the frozen base URL" would keep it, and no relative address of the page would resolve; with none the document's own
    address is the base, as it is where the browser gives up the text itself. Not `""` or `"#"`, which are the page
    itself: a form refused would be sent to it, and a frame would load it within itself. Two refused texts are two
    `URLValue`s: `==` and the hash read the bytes given, as a kit compares a link with the page's address (39).

    **The other ways a URL is written.** `attributes:` refuses the same under each name the HTML index gives a URL or a list of
    them (`urlAttributeNames`, from the generator: `Object`'s `data`, which no parameter writes, and `ping`, each URL of
    it), under `xlink:href` and under `hx-replace-url`. `dataset:` refuses it under `hx-replace-url`,
    which htmx reads as `data-hx-replace-url` too; the other names htmx reads there are refused whole (27); and
    `attributes:` refuses it under `data-hx-replace-url`, whose own refusal would lead to `dataset:`. An attribute has one
    refusal: under a name that is refused, the value is not judged, as it is where the fix leads, but for a name with a
    capital, whose refusal says both (28). `Raw`
    is the site's own markup (10). A literal is refused by `typedhtml-lint` (40) with the same words.

    **A blank URL** is `isBlank`: every byte is 0x20 or below. url.html's basic URL parser takes each C0 control and space
    off both ends, so `""` and `" "` are one link, to the page itself, which `==` tells apart; a kit that shows a card with
    no link where a row has no address asks it. It is legal in a link (`A`, `Area`), a `Base` and a `cite:`, and htmx sends a
    request to the page's own address, so each takes one. Where indices.html's table says "Valid non-empty URL potentially
    surrounded by spaces" it is an error of the page, and the element's init refuses it, by the generator (`filledURL`;
    `MediaResource.src` for the `src` that `Audio` and `Video` write by hand (20)): the `src` of a picture, a script, a
    frame, an embed, a track, a source and an image button, a `poster`, a `Link`'s `href`, and `action` and `formaction`.
    It is written as given (53). The standard gives up on the empty string alone: `" "` is parsed to the page's own
    address, which a script, a picture, a poster or a media source then fetches and reads as what it is not (Chromium
    does for `Audio` and `Video`), and a form is sent there by either. The fix says what to leave out, the parameter, or
    the element that needs its address (an image button's `src` "must be present", as input.html says), and what that
    means: with no `action:` a form is sent to the page itself, and with no `formaction:` to its own `action:`, so a
    button that is to send its form to the page itself gives the page's address. SVG's `Use` is not judged, as no pinned
    table lists its `href`; nor is a
    literal by `typedhtml-lint`, which reads a parameter's type and not the table.

    **Asking before the page is built**: a page that wants to show something else for such an address judges the text
    before it makes the `URLValue`, letting pass the schemes it means, which is more than this refusal does; whether
    TypedHTML would refuse a value it holds, `KitRefusal(refusing: url).check().isEmpty` says.

68. **A text known at run time is compared, sorted and walked by its bytes or its scalars.** Swift takes two spellings of
    one accent as equal, so `==`, `<`, a hash, a `Dictionary`'s or a `Set`'s lookup and a `Character`'s comparison bring
    each text to one Unicode form first, which sorts a run of combining marks in the square of its length. A name of 1 MB
    from a page's data, a letter and such marks, held a server's processor for half a minute at each comparison, a
    selector's with a keyword of htmx's or a form control's name with `isindex` (a release build, by a 16th of the text).
    The library sets no bound on a text's length, so each init and the render take a time that grows as the text does:
    `hasBytes(of:)` compares, `lexicographicallyPrecedes` of two `utf8` sorts, and a scalar is what a specification's
    whitespace or "[" is judged as (27). It is the right reading too: HTML and htmx compare code points, so an id written
    with U+00E9 and one with an `e` and U+0301 are two, and a label's `for` of the one names no control of the other.
    So is a generated enum's `init?(rawValue:)`, by which a site makes a keyword from a name known at run time, as the
    refusal of a `String` given as `autocomplete:` says to (70): the compiler's own compares by the one form, so the
    generator writes it out, over the list of the cases (`keywordEnumSource`). The enums written by hand (`HxSwapStyle`,
    `StrokeLinecap`) keep the compiler's, as nothing says to make one so.
    `ByteText`, a text equal to one of the same UTF-8 bytes alone, is the one way: `==` and the hash of each public
    value that is compared by a text go through it, an element reads its attributes' values as one in `check()`, and the
    tables there are keyed by it. What HTML compares with ASCII case ignored is lowercased by its bytes first.
    `CodePointTests` holds each value, each attribute whose reference `check()` judges, and the time of `check()`.

    `LongTextTests` builds and renders each place that takes a text with such a one, of two lengths, and compares the two
    times (`Growth`). A time is the thread's own of the processor, so it counts none that another program had, though
    one beside it slows the thread through the caches they share, and a processor may have cores of a fast and a slow
    kind. So each time is the least of several, the two lengths walked in turn, and the bound of the ratio stands more
    than four times from a walk's and from a square's, so that a core up to four times slower than another changes no
    answer.

    Outside the rule: a text the library or the site's source writes (an element's or a type's name), which is short;
    and the key of `vals:` and `headers:`, which the site's own `Dictionary` hashes before the library is given it, so a
    page makes no key of a text from its data.
69. **An element that htmx keeps across a swap is `Hx(preserve: true)`, refused where htmx would lose it.** Where a
    reply holds an element with `hx-preserve`, htmx leaves the page's element of that id where it is to stand, and the
    reply's goes. A kit's part wrote the attribute through `attributes:`, where nothing said that with no id it does
    nothing. It is a `Bool`, `false` writing nothing: htmx asks for the attribute alone, so `hx-preserve="false"` keeps
    the element too. It is not inherited (hx-preserve.html), so `HxInherited` has no case of it. `attributes:` and
    `dataset:` refuse the name by the table of the names `Hx` writes (28). On an element with no `hx:` `attributes:`
    takes it and `dataset:` names `attributes:`, as of `hx-swap-oob` (49): a `Link`, a `Script` or a `Style` in the head
    is kept by htmx's head-support extension where the value is `true`, with no id, and an SVG shape by htmx and its id.
    Its value, its id and a swap out of band beside it are not judged there. What follows is htmx 2.0.11's code,
    `handlePreservedElements` and `restorePreservedElements`, run in Chromium 156. The element's init refuses, as it
    alone sees the id and the `Hx` whole (49):
    - no `id:`, by which nothing is kept;
    - an id that `CSS.escape` would change (`isCSSIdentifier`). Where the browser has `moveBefore`, htmx puts the page's
      element aside, in one after the body, and finds the place for it by "#" and the id as it stands. For `2026` or `a.b`
      that throws after the reply is in: the element is left where it was put aside, what came in is not made ready, and
      each later swap of the page throws at the same element, until the page is loaded again; for `a,body` it takes out
      the page's body. A browser without `moveBefore` keeps the element under any id, so some browsers alone show it.
      The id is at fault here, so one that a kit named is refused under that name and at its line, as `Toast id: ID
      "2026" stands beside …`, and not as the element's (48), one made of it too; an `Hx`'s name changes nothing of it. The other three have
      no value at fault and name the element, or the `Hx` as a kit named it (48);
    - a swap out of band that replaces the element of the same id, `.replace`: the page's element is put in place of the
      reply's and then swapped for itself, and none is left. The refusal says first to leave the whole element out of
      the reply: without the swap alone it is a part of the reply's own swap, by which htmx takes the page's from where
      it stood into the target, which is right only where it stands inside what the reply swaps in;
    - a swap out of band that deletes it, `.byID(.delete)`: htmx deletes the page's element. A swap of what the element
      holds, as `.byID(.beforeend)`, reads no `hx-preserve` of the element's own, and one by a selector puts the page's
      element at another place, which hx-preserve.html describes; both are taken. A `.bySelector` of either style is
      refused where its selector is "#" and the element's id alone. `div#log`, `[id=log]` or a list that holds `#log`
      finds the same element and loses it, and passes: it is not read, as no selector's meaning is.

    A swap that a kit's part adds (51) is refused by the call that adds it where that knows the loss without the id, of
    `.replace` and `.byID(.delete)`: `hx.swappingOOB(_:)`, at the line that the part passes on and under the name of the
    `Hx` (48). The page that called the part wrote no swap, so the fix is told in the part's terms: leave `preserve: true`
    out of the `Hx` given for the reply, or leave the swapped part out of it. The `Hx` is then without `preserve:`, so the
    element says nothing more of it (`swappingOutOfBandAnElementThatTheHxKeepsIsRefusedOnceAtTheCall`). By a selector the
    swap hangs on the element's id, and the element refuses it whoever added it. `Hx(swapOOB:, preserve: true)`, which
    one writer gives together, stays the element's too, and is not refused by the `Hx`'s init: the element needs the
    rule for the selector all the same, the init would be a second place for it, and its fix is another than the call's.

    An id made of a row's key by `extended(byKey:)` (39) is a name in CSS where the id before the key is one, and the
    refusal of an id that is none names it. `HxSelector.id` takes an id that is none, `.id("2026")`, and rightly: where
    htmx reads a selector the library writes it, and escapes the id as CSS does (27). For a kept element there is no
    selector to write: htmx makes "#" and the id by itself, unescaped. So one id may be taken by `target:` and refused
    beside `preserve:`.

    A refused one is not written (53): the element is then the reply's, as in any swap. An id that stands twice is
    refused by `check()` whatever its elements do (33). Not judged, as it hangs on what one reply or one page does not
    show: a page without the element, where the reply's own is put in, as at the first load; a reply without it, or with
    it but not marked, by which the page's goes; a swap of the style `none` or `delete`, which loses it; one of
    `textContent`, which never reads `hx-preserve`, so that the element goes where it stands in the target, and only
    there; a swap that replaces the kept element itself (`outerHTML` at its id), or something inside it, which loses
    both as `.replace` does; and one marked element in another, of which, where the browser has `moveBefore`, the outer
    comes back empty and the inner is lost, and both are kept where it has not.
70. **A control's `autocomplete:` is an `Autocomplete`, which can write the standard's whole grammar and no more.** It was
    a `String`, so `"emial"` compiled, passed `check()` and filled nothing. It is `.on`, `.off` or `.field(…)`, whose
    `section:`, `address:`, `contact:` and `webauthn:` are written in the order that form-control-infrastructure.html's
    "autofill detail tokens" have, as a browser reads nothing of a list in another; what is left out has a default, so
    most are `.field(.email)`. The field is a case inside `.field`, not of `Autocomplete` itself, as only a field takes
    those four. A form's `autocomplete` is on or off alone and stays a `Bool` (24). The three are static members of a
    struct and no enum's cases, which have no room beside them for the name that a kit gives the value (48). They are
    written the same; what is lost is a `switch` over an `Autocomplete`, which nothing needs: a kit makes one, hands on the
    page's or asks whether an `Input` of its type takes it (48).

    `AutofillField`, `AutofillAddress` and `AutofillContact` are generated (`Sources/generate/Autofill.swift`) from the
    lists of those tokens, and what each field may stand with from the table after them and the control groups under it.
    The generator stops where a list, a row or a group is not as it reads it, and where the lists and the table do not
    name the same fields.

    The init of the control refuses, as it alone sees the type and the value: a `contact:` with a field that takes none;
    a `webauthn:` on a `Select`, "only valid for input and textarea elements"; `.on` and `.off` on a type of `hidden`,
    where the attribute says what the value is; a field that the page calls "inappropriate for the control", of an
    `Input`'s type outside the field's control group, a `Select` and a `Textarea` being in each; and a `section:` that is
    not one word. The page's grammar takes the token `section-` alone, which `section: ""` would write: it is refused all
    the same, as it names no group, and leaving `section:` out says that. A refused one is written as it was given (53),
    as a browser reads nothing of it, or a field that it may still fill.

    The refusal of a field names what takes it by that table, so that what it says to write passes `check()`
    (`whatARefusedFieldIsToldToWritePasses`): the types, with `.hidden` last and as what it is, as nobody can type
    there; for a `.number` or a `.tel` a `.text` with the `inputmode:` of the same keypad, as the page's own example of
    `cc-number` has it; for a type that no field has, to leave `autocomplete:` out; and for `.streetAddress`, of more
    than one line, a `Textarea` or `.addressLine1`. A `Select` is not named beside `webauthn:`, which it refuses. A
    `Bool`, as `Form` takes, is refused by the compiler with `.off` and `.on`, a literal with the case that writes it, and
    a `String` variable, a `String?` too, with `.field(.email)` and what makes a field of a name known at run time, nil
    where HTML has no such field (`aFieldNamedAtRunTimeIsWrittenAsItsRefusalSaysAndLeftOutWhereHTMLHasNone`).

    Not judged: `.on` and `.off` on a type that the attribute does not apply to (input.html), such as a checkbox. A field
    is refused there, as no control group has the type.
