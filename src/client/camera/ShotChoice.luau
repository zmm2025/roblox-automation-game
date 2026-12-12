--!strict
-- Which of several places to put a camera, given how many things are in the way from each.

local ShotChoice = {}

-- The first place with nothing in the way, or else the one with the fewest things in the way, the earliest of those
-- that tie. Nil when there are none.
function ShotChoice.pick(blockers: { number }): number?
	local best: number? = nil
	for index, count in blockers do
		if count == 0 then
			return index
		end
		if best == nil or count < blockers[best] then
			best = index
		end
	end
	return best
end

return ShotChoice
