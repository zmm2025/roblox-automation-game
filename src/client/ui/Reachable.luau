--!strict
-- Whether the guide's hand may point at a button: only one that is on the screen and can be pressed there. Pure, so
-- the tests run it under Lune.

export type Box = { x0: number, y0: number, x1: number, y1: number }

export type Facts = {
	-- Its middle, in pixels.
	x: number,
	y: number,
	-- The screen, and every frame around it that clips what it holds, such as a scrolling list.
	screen: Box,
	clips: { Box },
	-- Whether it's in one of the screens that open over the game, whether one is open, and whether something is
	-- waiting for an answer over everything.
	inScreen: boolean,
	screenOpen: boolean,
	answering: boolean,
}

local Reachable = {}

local function inside(box: Box, x: number, y: number): boolean
	return x > box.x0 and y > box.y0 and x < box.x1 and y < box.y1
end

function Reachable.check(facts: Facts): boolean
	if facts.answering or facts.inScreen ~= facts.screenOpen then
		-- Behind an open screen, or in one that isn't open.
		return false
	end
	if not inside(facts.screen, facts.x, facts.y) then
		return false
	end
	for _, clip in facts.clips do
		if not inside(clip, facts.x, facts.y) then
			-- Scrolled out of sight.
			return false
		end
	end
	return true
end

return Reachable
