package struct ClassLiteral: Equatable, Sendable {
  package enum Form: Equatable, Sendable {
    case name(String)
    /// A literal in `"""`, whose name is not read.
    case severalLines
    /// `Class(stringLiteral: …)` or another init under a literal protocol's label, which takes any text.
    case madeByLabel(String)
    /// `.init(stringLiteral: …)`, whose type is the place's: a `Class` as far as the declarations say.
    case madeByImplicitInit(String)

    var isOfAnyText: Bool {
      switch self {
      case .name, .severalLines: false
      case .madeByLabel, .madeByImplicitInit: true
      }
    }
  }

  package let line: Int
  package let form: Form
}

/// What the files of a run say of the places a class may stand in, gathered from one file after another, so that the
/// tokens of none are kept: each shape is by its types' names, until those of every file are known.
package struct ClassPlaces {
  fileprivate var parameters: [String: Set<ClassShape>] = [:]
  fileprivate var properties: [String: Set<ClassShape>] = [:]
  fileprivate var variadic: Set<String> = []
  fileprivate var classesGivenAnInit: Set<String> = []
  fileprivate var aliases: [String: (types: Set<ClassReader.NamedType>, shapes: Set<ClassShape>)] =
    [:]

  package init() {}

  package mutating func add(_ file: [Token]) {
    let tokens = withoutInterpolations(file)
    let declarations = ClassDeclarations(tokens, names: nil)
    for parameter in declarations.parameters {
      parameters[parameter.key, default: []].insert(parameter.shape)
      if parameter.isVariadic { variadic.insert(parameter.key) }
    }
    for property in declarations.properties {
      properties[property.key, default: []].insert(property.shape)
    }
    classesGivenAnInit.formUnion(declarations.classesGivenAnInit)
    for alias in typealiases(in: tokens) {
      aliases[alias.name, default: ([], [])].types.insert(ClassReader.NamedType(path: alias.path))
      aliases[alias.name, default: ([], [])].shapes.insert(classShape(at: alias.start, in: tokens))
    }
  }
}

/// Finds each string literal that is a `Class`. A `Class` is made from a literal alone (decision 50), so a class that a
/// constant, a sum or a switch gives is a literal where it is written, and is found there by the type declared for that
/// place. A String refused as a class would have no way out but to be written otherwise, so a place whose type the
/// declarations do not settle passes (decision 36): a parameter two functions of its name declare otherwise, a name
/// declared nowhere in the sources, a member whose type is not written (`.init(tone:)`, `.tinted(…)`).
package struct ClassReader {
  private let parameters: [String: ClassShape]
  private let variadic: Set<String>
  /// The functions, inits and methods of `parameters`.
  private let callees: Set<String>
  private let names: [String: ClassShape]
  /// The type each typealias names; one two declarations name otherwise is left out.
  private let aliases: [String: NamedType]
  private let readsClass: Bool
  /// Whether `Class.init` passed as a function may be an init the sources write.
  private let givesClassAnInit: Bool

  /// `declared` is the types the sources declare: a site's own `Class` is not TypedHTML's.
  package init(_ places: ClassPlaces, declared: Set<String>) {
    readsClass = !declared.contains("Class")
    names = aliasShapes(places.aliases.mapValues(\.shapes), readsClass: readsClass)
    aliases = places.aliases.compactMapValues { $0.types.count == 1 ? $0.types.first : nil }
    givesClassAnInit =
      places.classesGivenAnInit.contains("TypedHTML.Class")
      || names["Class"] == .classes && places.classesGivenAnInit.contains("Class")
    variadic = places.variadic
    // An init's parameter of the property's name is the one a call gives.
    let given = places.parameters.merging(places.properties) { parameter, _ in parameter }
    parameters = given.mapValues { [names] in oneShape($0, names: names) }
    callees = Set(given.keys.map { key in String(key.prefix { $0 != "#" }) })
  }

  /// What a string at a place is, and the depth of the bracket whose declaration says so.
  private struct Place {
    let shape: ClassShape
    let origin: Int
  }

  /// A type by its last name, as `parameters` has it.
  fileprivate struct NamedType: Hashable {
    let name: String
    let owner: Owner

    /// `nil` in the path is a literal, whose member is another type's.
    init(path: [String?]) {
      name = path.last.flatMap(\.self) ?? ""
      owner = path.count < 2 ? .unwritten : path == ["TypedHTML", name] ? .typedHTML : .other
    }
  }

  /// What a type is written as a member of, which says whose it is.
  fileprivate enum Owner {
    /// Nothing: a type of the sources where they declare the label, or TypedHTML's.
    case unwritten
    case typedHTML
    /// Another module, or a type it is nested in: TypedHTML's type of that name is another one.
    case other
  }

  /// What an argument of a bracket is read by.
  private enum Call {
    /// No call: a list, a body or a group.
    case none
    case tuple([ClassShape])
    /// By the callee as `parameters` has it.
    case function(String, of: Owner)
    /// `.init(`, whose type is not written: its unlabelled argument is what the place takes.
    case implicitInit
    /// An init or a method whose arguments are all of the one shape.
    case uniform
  }

  private struct Frame {
    let call: Call
    /// What the whole bracket stands for.
    let whole: Place
    /// What its argument, item or statement now read is.
    var place: Place
    /// The literals found before it, and before the expression in it now read.
    let start: Int
    var expression: Int
    /// The literals found before the list's item now read, and the conditionals of it whose `:` is still to come.
    var item: Int
    var conditionals = 0
    var isList = false
    var argument = 0
    var isLabelled = false
    var isVariadic = false

    init(_ call: Call, _ whole: Place, _ place: Place, found: Int) {
      self.call = call
      self.whole = whole
      self.place = place
      start = found
      expression = found
      item = found
    }
  }

  /// A stretch of one bracket's tokens that its place does not hold for, until something at its depth ends it.
  private struct Stretch {
    let depth: Int
    let start: Int
    var shape = ClassShape.other
  }

  package func literals(in source: [Token]) -> [ClassLiteral] {
    var pass = Pass(reader: self, tokens: withoutInterpolations(source))
    return pass.read()
  }

  /// One file read from its first token to its last.
  private struct Pass {
    let reader: ClassReader
    let tokens: [Token]
    let declarations: ClassDeclarations
    private var found: [(literal: ClassLiteral, origin: Int)] = []
    /// The file, then each bracket now open.
    private var frames: [Frame]
    // The right side of an `=`; a `case`'s pattern, to its `:`; an `if`'s, a `for`'s or a `switch`'s head, to its `{`.
    private var value: Stretch?
    private var pattern: Stretch?
    private var head: Stretch?
    /// The `value` that `head` stands in, as in `let tone: Class = if on, let kind = other { "card" }`: a comma or a
    /// binding of the head ends or replaces `value`, and the body the head opens gives it again.
    private var valueAroundHead: Stretch?

    init(reader: ClassReader, tokens: [Token]) {
      self.reader = reader
      self.tokens = tokens
      declarations = ClassDeclarations(tokens, names: reader.names)
      let file = Place(shape: .other, origin: 0)
      frames = [Frame(.none, file, file, found: 0)]
    }

    private var depth: Int { frames.count }

    private var current: Place {
      let top = frames[frames.count - 1]
      let stretch = [value, pattern, head].compactMap(\.self).filter { $0.depth == depth }
        .max { $0.start < $1.start }
      return stretch.map { Place(shape: $0.shape, origin: depth) } ?? top.place
    }

    private func code(_ index: Int) -> String? {
      tokens.indices.contains(index) ? tokens[index].code : nil
    }

    mutating func read() -> [ClassLiteral] {
      for (index, token) in tokens.enumerated() {
        if index > 0, token.line > tokens[index - 1].line,
          !continuesAStatement(at: index - 1, in: tokens),
          !startsAContinuation(at: index, in: tokens)
        {
          if value?.depth == depth { value = nil }
          startExpression()
        }
        if token.kind == .string {
          readString(at: index)
        } else if token.code != nil {
          readCode(at: index)
        }
      }
      return found.map(\.literal)
    }

    private mutating func add(_ form: ClassLiteral.Form, line: Int, origin: Int) {
      found.append((ClassLiteral(line: line, form: form), origin))
    }

    private mutating func startExpression() {
      frames[frames.count - 1].expression = found.count
    }

    /// Takes back what was found from `start` on and is what a bracket of `depth` or one around it declares: the
    /// condition of a conditional, as a comparison's sides are in a class's place, and a list whose method is called.
    /// `keepingAnyText` leaves each class made of any text and takes back each literal, one in `"""` too.
    private mutating func takeBack(
      from start: Int, declaredAt depth: Int, keepingAnyText: Bool = false
    ) {
      guard start < found.count else { return }
      found =
        found[..<start]
        + found[start...].filter {
          keepingAnyText && $0.literal.form.isOfAnyText || $0.origin > depth
        }
    }

    private mutating func readString(at index: Int) {
      let place = declarations.shapes[index].map { Place(shape: $0, origin: depth + 1) } ?? current
      // What is added to another text is a String, and so is one whose member is named.
      guard place.shape == .classes, code(index - 1) != "+", code(index + 1) != "+",
        !isDot(index + 1), let literal = tokens[index].literal
      else { return }
      let token = tokens[index]
      if literal.holdsALineEnd {
        add(.severalLines, line: token.line, origin: place.origin)
      } else if let name = token.unescapedString() {
        add(.name(name), line: token.line, origin: place.origin)
      }
    }

    private mutating func readCode(at index: Int) {
      switch code(index) {
      case let word where word != "Class" && isName(at: index, in: tokens): break
      case "(": open(call(at: index))
      case "[":
        let place = current
        if let shape = declarations.shapes[index] {
          let declared = Place(shape: shape, origin: depth + 1)
          open((.none, declared, declared))
        } else {
          let item = follows(index, in: tokens) ? Place(shape: .other, origin: depth) : place
          open((.none, item, item))
        }
        frames[frames.count - 1].isList = true
      case "{":
        let place = body(at: index)
        open((.none, place, place))
      case ")", "]", "}": close(at: index)
      case "in":
        if pattern?.depth == depth { pattern = nil }
        if let shape = declarations.shapes[index] {
          frames[frames.count - 1].place = Place(shape: shape, origin: depth)
        }
        startExpression()
      case ",":
        if value?.depth == depth { value = nil }
        startNextItem()
        startExpression()
        frames[frames.count - 1].item = found.count
        frames[frames.count - 1].conditionals = 0
      case ":":
        if pattern?.depth == depth { pattern = nil }
        if frames[frames.count - 1].conditionals > 0 {
          frames[frames.count - 1].conditionals -= 1
        } else if frames[frames.count - 1].isList {
          // What the item held so far was a dictionary's key.
          takeBack(from: frames[frames.count - 1].item, declaredAt: depth)
        }
        if ["(", ","].contains(code(index - 2)), tokens[index - 1].kind == .word,
          let label = code(index - 1)
        {
          startArgument(unquoted(label), at: index - 1)
        }
        startExpression()
      case "=", "+=":
        if pattern?.depth == depth { pattern = nil }
        value = Stretch(
          depth: depth, start: index,
          shape: declarations.shapes[index] ?? assigned(before: index) ?? .other)
        startExpression()
      case ";":
        if value?.depth == depth { value = nil }
        startExpression()
      case "return": startExpression()
      // `on ?.init(…) : …` is a conditional too, whose mark the lexer reads as one with the dot.
      case "?" where !touches(index - 1), "?." where !touches(index - 1):
        takeBack(from: frames[frames.count - 1].expression, declaredAt: depth)
        frames[frames.count - 1].conditionals += 1
        startExpression()
      case "case": pattern = Stretch(depth: depth, start: index)
      case "while" where endsARepeat(at: index, in: tokens):
        value = Stretch(depth: depth, start: index)
      case "if", "guard", "while", "switch", "for", "catch":
        head = Stretch(depth: depth, start: index)
        valueAroundHead = value
      case "Class"
      where reader.isClass(type("Class", at: index)) && code(index + 1) == "."
        && code(index + 2) == "init":
        // Class.init passed as a function makes a class of any text, where no init of the site's own may be meant.
        if code(index + 3) != "(", !reader.givesClassAnInit {
          add(.madeByLabel("init"), line: tokens[index].line, origin: depth + 1)
        }
      default: break
      }
    }

    /// Whether the token at `index` is the dot before a member's name.
    private func isDot(_ index: Int) -> Bool {
      code(index).map(memberDots.contains) ?? false
    }

    private func touches(_ index: Int) -> Bool { touchesTheNext(index, in: tokens) }

    private mutating func open(_ bracket: (call: Call, whole: Place, place: Place)) {
      frames.append(Frame(bracket.call, bracket.whole, bracket.place, found: found.count))
      if case .function(let callee, _) = bracket.call {
        frames[frames.count - 1].isVariadic = reader.variadic.contains("\(callee)#0")
      }
    }

    private mutating func close(at index: Int) {
      guard frames.count > 1 else { return }
      let closed = frames.removeLast()
      if let stretch = value, stretch.depth > depth { value = nil }
      if let stretch = pattern, stretch.depth > depth { pattern = nil }
      if let stretch = head, stretch.depth > depth { head = nil }
      if closed.whole.origin <= depth, !keepsItsItems(after: index) {
        // A list's method may give any type, and most give the items or one of them: a plain literal passes, and an
        // .init under a literal's label, which stands in a class's place, is one unless the list is only searched. That
        // is asked where there is one alone, as the answer takes a walk to the end of the chain.
        let holdsAnyText = found[closed.start...].contains { $0.literal.form.isOfAnyText }
        takeBack(
          from: closed.start, declaredAt: depth,
          keepingAnyText: holdsAnyText && !isSearched(after: index))
      }
    }

    /// Whether `contains` is among the members called on the bracket that ends at `close`: what it gives is a `Bool`,
    /// so the items are of any type. A "(" or a "[" on a later line than the token before it begins another statement.
    private func isSearched(after close: Int) -> Bool {
      var index = close + 1
      while let mark = code(index) {
        if isDot(index) {
          if code(index + 1) == "contains" { return true }
          index += 2
        } else if mark == "{" || ["(", "["].contains(mark) && !startsALine(index),
          let end = matchingClose(after: index, in: tokens)
        {
          index = end + 1
        } else {
          return false
        }
      }
      return false
    }

    private func startsALine(_ index: Int) -> Bool {
      index > 0 && tokens[index].line > tokens[index - 1].line
    }

    /// Whether the members called on the bracket that ends at `close` give a list of its own items: what
    /// `["paid", "shipped"].contains(state)` and `.map { … }` are called on is of any type.
    private func keepsItsItems(after close: Int) -> Bool {
      var index = close + 1
      while isDot(index) {
        guard let member = code(index + 1), ["(", "{"].contains(code(index + 2)),
          let end = matchingClose(after: index + 2, in: tokens)
        else { return false }
        let taken = tokens[(index + 3)..<end]
        let isItself = taken.map(\.code) == ["$0"] || taken.last?.code == "self"
        guard listMembers.contains(member) || member == "compactMap" && isItself else {
          return false
        }
        index = end + 1
      }
      return true
    }

    private mutating func body(at index: Int) -> Place {
      if head?.depth == depth {
        value = valueAroundHead
        head = nil
        return declarations.shapes[index].map { Place(shape: $0, origin: depth + 1) } ?? current
      }
      if let shape = declarations.shapes[index] { return Place(shape: shape, origin: depth + 1) }
      guard index > 0 else { return current }
      // A call's second closure after its parentheses, `} other: {`.
      if code(index - 1) == ":", code(index - 3) == "}" {
        return Place(shape: .other, origin: depth)
      }
      // A closure after a call is what the function takes it for: map's gives the items.
      var callee = index - 1
      if code(callee) == ")", let open = matchingOpen(before: callee, in: tokens) {
        callee = open - 1
      }
      guard callee >= 0, tokens[callee].kind == .word, let function = code(callee),
        !wordsBeforeABody.contains(function)
      else { return current }
      return ["map", "flatMap", "compactMap"].contains(function)
        ? current : Place(shape: .other, origin: depth)
    }

    /// The shape of the variable an `=` or a `+=` gives a value: `list`, `self.list`, `list[0]`.
    private func assigned(before index: Int) -> ClassShape? {
      var name = index - 1
      if code(name) == "]", let open = matchingOpen(before: name, in: tokens) { name = open - 1 }
      return variable(at: name)
    }

    /// The shape declared for the variable named at `index`; a member of another value is not known.
    private func variable(at index: Int) -> ClassShape? {
      guard tokens.indices.contains(index), tokens[index].kind == .word,
        !["let", "var"].contains(code(index - 1)),
        !isDot(index - 1) || code(index - 2) == "self" && !isDot(index - 3),
        let name = code(index)
      else { return nil }
      return declarations.variable(name, at: index)
    }

    /// The type of the name written at `index`, a member of whatever stands before its dot.
    private func type(_ name: String, at index: Int) -> NamedType {
      reader.type(isDot(index - 1) ? [code(index - 2), unquoted(name)] : [unquoted(name)])
    }

    private func call(at index: Int) -> (Call, Place, Place) {
      let place = current
      if let shape = declarations.shapes[index] {
        let declared = Place(shape: shape, origin: depth + 1)
        return (.uniform, declared, declared)
      }
      guard follows(index, in: tokens) else {
        guard case .parts(let parts) = place.shape else { return (.none, place, place) }
        return (
          .tuple(parts), place, Place(shape: parts.first ?? .other, origin: place.origin)
        )
      }
      let other = Place(shape: .other, origin: depth + 1)
      var name = calleeIndex(before: index, in: tokens)
      let types = declarations.types(around: index)
      var isSelf = code(name) == "Self"
      if code(name) == "init" {
        guard let owner = typeBeforeInit(at: name) else { return (.implicitInit, place, place) }
        name = owner
        isSelf = code(name) == "Self" || isSelfOfTypeAround(at: name, around: types)
      }
      guard let calleeName = code(name) else { return (.function("", of: .other), other, other) }
      let own = isSelf ? types.first : nil
      let type = own.map { reader.type([$0]) } ?? type(calleeName, at: name)
      var callee = type.name
      if reader.isClass(type) {
        let declared = Place(shape: .classes, origin: depth + 1)
        return (.uniform, declared, declared)
      }
      if ["append", "insert"].contains(callee), isDot(name - 1), let shape = variable(at: name - 2),
        shape != .other
      {
        let declared = Place(shape: shape, origin: depth + 1)
        return (.uniform, declared, declared)
      }
      if containerTypes.contains(callee) || callee == "some" { return (.uniform, place, place) }
      if callee.first?.isUppercase != true {
        // A method is known where the type that declares it is: its name, self, or a call with no owner in its body.
        guard let function = function(callee, at: name, in: types) else {
          return (.function("", of: .other), other, other)
        }
        callee = function
      }
      let first = reader.shape(of: "0", callee: callee, owner: type.owner)
      return (.function(callee, of: type.owner), other, Place(shape: first, origin: depth + 1))
    }

    /// Where the type's name before the `.init` at `index` stands: `Badge.init`, `Row<Int>.init`, on the line above it too.
    /// `nil` where none is written, as after `return`, below the condition of an `#if`, or in `a > .init(…)`, whose ">"
    /// ends no type.
    private func typeBeforeInit(at index: Int) -> Int? {
      let dot = index - 1
      // The lexer reads the end of a generic name and its dot as one mark.
      if code(dot).map({ $0.hasPrefix(">") && $0.hasSuffix(".") }) == true {
        return calleeIndex(before: index, in: tokens)
      }
      guard code(dot) == ".", dot > 0, let owner = code(dot - 1), owner != "super" else {
        return nil
      }
      if tokens[dot - 1].kind == .word {
        return touches(dot - 1) || owner.first?.isUppercase == true && !endsACondition(dot - 1)
          ? dot - 1 : nil
      }
      guard owner.hasPrefix(">") else { return nil }
      // The "<" of a type touches its name or its first argument, and one that compares touches neither.
      let name = calleeIndex(before: dot, in: tokens)
      let opensAType =
        code(name + 1)?.hasPrefix("<") == true && (touches(name) || touches(name + 1))
      return opensAType ? name : nil
    }

    /// Whether the token at `index` stands in the condition of an `#if` or an `#elseif`, which Swift takes on one line but
    /// for what stands in parentheses.
    private func endsACondition(_ index: Int) -> Bool {
      var first = index
      while first > 0, tokens[first - 1].line == tokens[first].line {
        first -= 1
        if code(first) == ")" { first = matchingOpen(before: first, in: tokens) ?? first }
      }
      return ["#if", "#elseif"].contains(code(first))
    }

    /// Whether the word at `index` is a `self` of the innermost of the types around it: one alone, or one after that
    /// type's own name. `ID.self` is the type `ID` in the body of any other. After a bracket, `(Class).self`, whose type
    /// is not read, it is taken for the type around.
    private func isSelfOfTypeAround(at index: Int, around types: [String]) -> Bool {
      guard code(index) == "self", let around = types.first else { return false }
      // The lexer reads the end of a generic name and its dot as one mark, `>.` or `>>.`.
      let isGeneric = code(index - 1).map { $0.hasPrefix(">") && $0.hasSuffix(".") } ?? false
      guard isGeneric || isDot(index - 1) else { return true }
      let name = calleeIndex(before: isGeneric ? index : index - 1, in: tokens)
      guard tokens[name].kind == .word, let written = code(name), written != "Self" else {
        return true
      }
      let (own, named) = (reader.type([around]), type(written, at: name))
      return own.name == named.name && reader.isClass(own) == reader.isClass(named)
    }

    /// The function a lowercase name calls, as `parameters` has it.
    private func function(_ callee: String, at name: Int, in types: [String]) -> String? {
      if isDot(name - 1), code(name - 2) != "self" {
        let owner = code(name - 2) == "Self" ? types.first : code(name - 2)
        return owner.map { "\(type($0, at: name - 2).name).\(callee)" }
      }
      if let method = types.lazy.map({ "\($0).\(callee)" }).first(where: reader.callees.contains) {
        return method
      }
      // One the sources declare for no type around it is inherited: never the function of its name.
      if isDot(name - 1) { return nil }
      // A closure a variable holds hides the function of its name.
      return declarations.variable(callee, at: name) == nil ? callee : nil
    }

    private mutating func startArgument(_ label: String, at index: Int) {
      var frame = frames[frames.count - 1]
      if frame.whole.shape == .classes, literalLabels.contains(label) {
        // `.init` is of the type of its place, so it is taken back as a literal there is; a type written stays.
        if case .implicitInit = frame.call {
          add(.madeByImplicitInit(label), line: tokens[index].line, origin: frame.whole.origin)
        } else {
          add(.madeByLabel(label), line: tokens[index].line, origin: depth + 1)
        }
      }
      switch frame.call {
      case .none, .tuple: return
      case .uniform:
        // Set(…), Array(repeating:count:), list.append(contentsOf:), and Dictionary(uniqueKeysWithValues:), whose
        // pairs hold keys too. The text under a literal's label is that of the class found above, and none of its own.
        let isItem = ["repeating", "contentsOf"].contains(label)
        frame.place = Place(shape: isItem ? frame.whole.shape : .other, origin: frame.place.origin)
      case .implicitInit:
        let shape: ClassShape =
          label == "repeating" ? frame.whole.shape : label == "class" ? .classes : .other
        frame.place = Place(shape: shape, origin: depth)
      case .function(let callee, let owner):
        frame.place = Place(
          shape: reader.shape(of: label, callee: callee, owner: owner), origin: depth)
        frame.isVariadic = reader.variadic.contains("\(callee)#\(label)")
        frame.isLabelled = true
      }
      frames[frames.count - 1] = frame
    }

    private mutating func startNextItem() {
      var frame = frames[frames.count - 1]
      switch frame.call {
      case .none, .uniform: return
      case .tuple(let parts):
        frame.argument += 1
        let shape = frame.argument < parts.count ? parts[frame.argument] : .other
        frame.place = Place(shape: shape, origin: frame.place.origin)
      case .implicitInit:
        frame.place = Place(shape: .other, origin: depth)
      case .function(let callee, let owner):
        if frame.isVariadic { return }
        if !frame.isLabelled { frame.argument += 1 }
        frame.isLabelled = false
        let label = String(frame.argument)
        frame.place = Place(
          shape: reader.shape(of: label, callee: callee, owner: owner), origin: depth)
        frame.isVariadic = reader.variadic.contains("\(callee)#\(label)")
      }
      frames[frames.count - 1] = frame
    }
  }

  /// The type a path of names stands for, through a typealias of the last; TypedHTML's own, written so, stands for
  /// itself, as no typealias of the sources is a member of that module.
  private func type(_ path: [String?]) -> NamedType {
    let written = NamedType(path: path)
    return written.owner == .typedHTML ? written : aliases[written.name] ?? written
  }

  /// Whether the type is TypedHTML's `Class`.
  private func isClass(_ type: NamedType) -> Bool {
    type.name == "Class" && (type.owner == .typedHTML || type.owner == .unwritten && readsClass)
  }

  private func shape(of label: String, callee: String, owner: Owner) -> ClassShape {
    let declared = parameters["\(callee)#\(label)"]
    let generated = (literalParameters[callee]?[label]).map { value -> ClassShape in
      value == .classList ? .classes : .other
    }
    return switch owner {
    case .unwritten: declared ?? generated ?? .other
    case .typedHTML: generated ?? declared ?? .other
    case .other: declared ?? .other
    }
  }
}

/// The one shape all of them are, by what the names stand for; `.other` where they are of two.
private func oneShape(
  _ shapes: some Sequence<ClassShape>, names: [String: ClassShape]
) -> ClassShape {
  let resolved = Set(shapes.map { $0.resolved(by: names) })
  return resolved.count == 1 ? resolved.first ?? .other : .other
}

/// What each typealias of the files names, with `Class` itself; one two declarations give two shapes is `.other`.
private func aliasShapes(
  _ given: [String: Set<ClassShape>], readsClass: Bool
) -> [String: ClassShape] {
  let start: [String: ClassShape] = readsClass ? ["Class": .classes] : [:]
  var names = start
  // A typealias of a typealias is known once the one it names is.
  for _ in 0...given.count {
    let next = start.merging(
      given.map { name, shapes in
        (name, oneShape(shapes.union(start[name].map { [$0] } ?? []), names: names))
      }
    ) { $1 }
    if next == names { break }
    names = next
  }
  return names
}

/// The name called by the `(` at `open`, its generic arguments passed over: `List` of `List<Item>(`.
func calleeIndex(before open: Int, in tokens: [Token]) -> Int {
  var depth = 0
  for index in stride(from: open - 1, through: 1, by: -1) {
    let mark = tokens[index].kind == .symbol ? tokens[index].code : nil
    depth -= angles(tokens[index])
    if depth <= 0 { return mark?.contains("<") == true ? index - 1 : index }
  }
  return open - 1
}

/// The labels of the literal protocols' inits, under which a `Class` takes any text (decision 50).
private let literalLabels: Set<String> = [
  "stringLiteral", "unicodeScalarLiteral", "extendedGraphemeClusterLiteral",
]

/// A collection's methods that give its own items.
private let listMembers: Set<String> = [
  "filter", "sorted", "reversed", "shuffled", "prefix", "suffix", "dropFirst", "dropLast", "union",
  "intersection", "subtracting",
]

/// The words a body stands right after, where any other is a function given a closure.
private let wordsBeforeABody: Set<String> = [
  "else", "do", "repeat", "catch", "get", "in", "return", "try", "await",
]

/// An interpolation's tokens stand inside their string's range: what they write is in the string, no place of its own.
func withoutInterpolations(_ source: [Token]) -> [Token] {
  var tokens: [Token] = []
  for token in source where token.range.lowerBound >= (tokens.last?.range.upperBound ?? 0) {
    tokens.append(token)
  }
  return tokens
}

/// Whether the token at `index`, the last of its line, has the next line go on with its statement: an operator between
/// two values, an opened bracket, a comma, or a word that an expression or a type stands after, as `try` and `as?`. A
/// mark that touches what stands before it ends a value or a type, as the `?` of `Class?` and the ">" of `Set<Class>`,
/// but for those that Swift writes so between two parts.
private func continuesAStatement(at index: Int, in tokens: [Token]) -> Bool {
  guard let code = tokens[index].code else { return false }
  if tokens[index].kind == .word {
    return
      (keywordsBeforeAnExpression.contains(code) || ["as", "is", "any", "some"].contains(code))
      && !isName(at: index, in: tokens)
  }
  guard tokens[index].kind == .symbol, ![")", "]", "}", ";"].contains(code) else { return false }
  return !touchesTheNext(index - 1, in: tokens)
    || ["(", "[", "{", "<", ",", ":", "."].contains(code)
    || ["?", "!"].contains(code) && ["as", "try"].contains(tokens[index - 1].code)
}

/// Whether the token at `index`, the first of its line, goes on with the statement above it.
private func startsAContinuation(at index: Int, in tokens: [Token]) -> Bool {
  let token = tokens[index]
  if token.kind == .word { return ["else", "as", "is"].contains(token.code) }
  // A "{" is the closure of the call above it, or the body of what it declares.
  return token.kind == .symbol && !["(", "[", "}", "]", ")", ";"].contains(token.code)
    && !isPrefix(at: index, in: tokens)
}

/// Whether the mark at `index`, the first of its line, is a prefix operator or a key path's "\", which begins an
/// expression: one that touches what follows it. The dot of a member, the "{" of a closure and the marks between two
/// parts of an expression or a type touch it too, and are none.
private func isPrefix(at index: Int, in tokens: [Token]) -> Bool {
  guard touchesTheNext(index, in: tokens), let mark = tokens[index].code else { return false }
  return !mark.hasPrefix(">") && !["{", "<", ".", "?.", "?", ":", ",", "=", "->"].contains(mark)
}

/// Whether the token at `index` ends where the next one starts.
private func touchesTheNext(_ index: Int, in tokens: [Token]) -> Bool {
  tokens.indices.contains(index) && tokens.indices.contains(index + 1)
    && tokens[index].range.upperBound == tokens[index + 1].range.lowerBound
}
