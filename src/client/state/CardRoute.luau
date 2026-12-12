--!strict
-- Where a card for something new goes: a discovery for the Codex, a rare variant's first find, or what a quest
-- unlocked. Big in the middle of the screen while playing; a short line in the notices' lane while building, so that it
-- never covers what is being built; and nowhere yet while a rare find's reveal has the screen, until it's over. Pure,
-- so the tests run it under Lune.
--   CardRoute.of({ building = true, revealing = false })  --> "lane"

export type Route = "card" | "lane" | "wait"

export type State = {
	-- Build mode is open.
	building: boolean,
	-- A rare find is being revealed across the whole screen.
	revealing: boolean,
}

local CardRoute = {}

function CardRoute.of(state: State): Route
	if state.revealing then
		return "wait"
	elseif state.building then
		return "lane"
	end
	return "card"
end

return CardRoute
