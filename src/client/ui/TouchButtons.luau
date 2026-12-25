--!strict
-- The round buttons that show by touch while a part is in hand, by the action each does: BuildButtons has them on
-- screen, and KeyHint draws them small in the guide's line, so that it always shows the button that is there.

local Theme = require("./Theme")

return {
	Place = { icon = "check", fill = Theme.fills.green },
	Cancel = { icon = "cross", fill = Theme.fills.red },
	Rotate = { icon = "rotate", fill = Theme.fills.blue },
} :: { [string]: { icon: string, fill: Theme.Fill } }
