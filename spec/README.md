# Pinned sources

What `swift run generate` reads and what the code's comments cite: a page by its file's name, htmx's pages by their
folder too; nothing is fetched when `swift run generate` runs. Each page's `.date` file, one for all of htmx's, names
its URL, when it was downloaded and the date the page or its server gives. Each page that a comment of a Swift file
under `Sources` or `Tests` cites by a file's name ending in `.html`, as `popover.html`, is held here under that name:
`eachPageACommentCitesIsPinnedInSpec` (`Tests/SourceRulesTests/SourceRulesTests.swift`) fails with each that is not.
It reads no other text and no citation without such a name, so a page that DESIGN.md alone cites, or a source a
comment cites by its title, as RFC 5646, may have no file here.

`theListOfSpecsReadmeAgreesWithItsFiles` (`Tests/GenerateTests/GeneratedFileTests.swift`) fails with each pinned file
the list below does not name, and with each name in it that is a file's or a folder's by `disagreementsOfTheList` there
and is not here; its refusal says how an item names a file. What an item says of a file no test reads.

- `indices.html`: the elements table, the attributes table, and the element content categories table, which the
  generator reads for the page check's interactive (with its conditions), sectioning, heading and labelable elements
  (decision 33).
- `forms.html`: the `form` and `label` elements' content models, which the page check holds (decision 33).
- `dom.html`: the `id` attribute (unique in its tree) and custom data attributes' names, which `DataAttribute` and the
  page check hold (decisions 28 and 33).
- `input.html`: the `input` element's `type` keyword table, whose names of the states the autofill control groups use.
- `form-elements.html` and `form-control-infrastructure.html`: the form elements' sections, for what an attribute
  requires (the `meter`'s `value`) and the `input` types they link to; form-elements.html also for the content models
  of `select`, `datalist`, `optgroup`, `option`, `fieldset` and `legend`, and form-control-infrastructure.html for the
  autofill fields, what may stand beside each and the control groups, which the generator reads (decision 70).
- `grouping-content.html`: the `ol` element's `type` keyword table, which the generator reads for the keywords' state
  names, and the content models of the lists, `dl` and `figure`.
- `tables.html`, `embedded-content.html` (`picture`, `source`), `media.html` (`video`, `audio`, `track`),
  `semantics.html` (`html`, `head`), `interactive-elements.html` (`details`, `summary`), `text-level-semantics.html`
  (`ruby`), `sections.html` (`hgroup`): the content models and required attributes `Sources/generate/Structure.swift`
  follows (decision 18).
- `scripting.html`: `script`, `noscript` and `template`, and the restrictions for contents of `script` elements that
  `InlineScript` holds (decision 29).
- `html-aria.html` (ARIA in HTML): its "Rules of ARIA attribute usage by HTML element", which the generator reads for
  each element's `role:` and `aria:` (decision 25) and for the roles and `aria-*` the page check allows on each element
  (decision 33).
- `wai-aria-1.2.html`: the roles and the states and properties, with their value types and values, which the
  generator reads for `Role` and `ARIA` (decision 23), each role's supported and prohibited states and properties, for
  the page check (decision 33), and which roles require an accessible name, for the page check's name rule (decision 42),
  which `aMenuIsTheOneRoleOfAControlThatRequiresNoName` reads.
- `accname-1.2.html` and `html-aam-1.0.html`: how the accessible name of a link, a button and a form's control is
  computed, which the page check's name rule follows (decision 42).
- `syntax.html` and `parsing.html`: the raw text elements and the tokenizer, which the page check's reading of a
  `Raw`'s ids and of its labels' `for` (decision 42) approximates (decision 36); and the attributes the parser adjusts,
  which the generator reads for the refusal of a name with a capital (decision 28), beside the names of `indices.html`,
  its event handlers and its events, of `wai-aria-1.2.html` and of `htmx/reference.html`, its events with them.
- `browsing-the-web.html`: a URL's indicated part, for an `href` of `#id` (decision 36); `url.html`,
  percent-decoding, for the same, and the basic URL parser, by which a `javascript:` URL is told (decision 67).
- `interaction.html`: `hidden` and inert subtrees and what is disabled, which take no focus (decision 36);
  `semantics-other.html`: which elements are "actually disabled", for the same.
- `popover.html`: a popover is not rendered until it is shown, so the page check judges no accessible name in one
  (decision 42).
- `common-microsyntaxes.html`: the rules for parsing non-negative integers, by which the page check reads each attribute
  it needs a number of: those that `Sources/TypedHTML/PageRules.swift` gives to `nonNegativeInteger`; and an enumerated
  attribute's keyword, matched with ASCII case ignored, for a `track`'s `kind`.
- `htmx/`, its provenance and htmx's version in `htmx.date`: htmx's reference and the pages of the attributes `Hx`
  types (decision 27).
- `gomponents/`: maragu.dev/gomponents' `html` package (`html-elements.go.txt`, `html-attributes.go.txt`), as text, at
  the version `versions` names, with gomponents' MIT `LICENSE`; copied from thtml's `spec/gomponents/`. The generator
  reads the element and attribute names it emits from them (decision 38).

The WHATWG HTML Living Standard, © WHATWG (Apple, Google, Mozilla, Microsoft), is licensed under the Creative Commons
Attribution 4.0 International License (CC BY 4.0, https://creativecommons.org/licenses/by/4.0/). The W3C pages are
Copyright © World Wide Web Consortium, under the W3C Software and Document Notice and License
(https://www.w3.org/copyright/software-license-2023/). htmx's documentation is licensed with htmx under the
Zero-Clause BSD license (0BSD). gomponents' source is Copyright (c) Maragu ApS, under the MIT License in
`gomponents/LICENSE`. These copies are unmodified.
