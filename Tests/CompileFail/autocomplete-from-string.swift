// error: an Autocomplete is .on, .off or .field(…): "current-password" is .field(.currentPassword), and "section-blue shipping home tel" is .field(.tel, section: "blue", address: .shipping, contact: .home)
import TypedHTML

let email = Input(autocomplete: "emial", name: "email", type: .email)
