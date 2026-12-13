// error: a ButtonCommand is a case, as .showModal or .togglePopover, or .custom("--…") for a custom command
import TypedHTML

let open = Button(command: "show-modal", commandfor: "dialog", children: ["Open"])
