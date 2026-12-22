// error: cannot find 'Raw' in scope
// names no fix: behind the Raw SPI (decision 10): a public declaration of the same name would redeclare it
import TypedHTML

let embed = Raw(reason: "a vendor's widget", html: "<x-widget></x-widget>")
