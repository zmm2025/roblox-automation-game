--!strict
-- What a tool's key or button does: the same for Move, Upgrade, Remove and Clear. With a building picked, whose card and tool
-- buttons are about it, it acts on that building. Otherwise it turns the tool on, or off if it is the one that is on.
-- Pointing at a building with the mouse never makes a key act on it: a click does that, once the tool is on. Pure, so
-- the tests run it under Lune.
--   ToolKeys.decide({ tool = "place", key = "upgrade", target = nil })  --> "on"

export type Facts = {
	-- The build tool in use: "place", "move", "upgrade", "remove" or "clear".
	tool: string,
	-- The tool whose key or button was pressed.
	key: string,
	-- The building picked, if one is.
	target: number?,
}

-- "act" uses the tool on the picked building; "on" and "off" turn the tool on or off.
export type Decision = "act" | "on" | "off"

local ToolKeys = {}

function ToolKeys.decide(facts: Facts): Decision
	if facts.target then
		return "act"
	end
	return if facts.tool == facts.key then "off" else "on"
end

return ToolKeys
