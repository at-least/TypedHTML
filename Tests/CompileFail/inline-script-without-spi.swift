// error: cannot find 'InlineScript' in scope
// names no fix: behind the Raw SPI (decision 10): a public declaration of the same name would redeclare it
import TypedHTML

let setup = InlineScript(
  reason: "theme before paint", source: "document.documentElement.dataset.theme = 'dark'")
