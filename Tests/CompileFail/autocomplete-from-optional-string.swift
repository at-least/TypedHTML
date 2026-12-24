// error: autocomplete takes an Autocomplete, not a String: write the field that the text names, as .field(.email), or .off; for a name made at run time, AutofillField(rawValue: text).map { .field($0) }, or, where text is a String?, text.flatMap { AutofillField(rawValue: $0) }.map { .field($0) }: nil where HTML has no such field
import TypedHTML

let field: String? = "country"
let country = Select(autocomplete: field, name: "country", options: [Option(text: "Taiwan")])
