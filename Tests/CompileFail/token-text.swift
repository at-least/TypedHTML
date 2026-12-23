// error: write .code for a word or a mark, .literal for a string's or a regex's content, .written for a token quoted in a message
import SourceRules

let opens = lex("f {").filter { $0.text == "{" }
