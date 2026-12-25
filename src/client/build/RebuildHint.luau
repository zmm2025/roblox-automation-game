--!strict
-- Whether the guide asks for the Rebuild button now, in place of teaching a player who has done a Recore to build by hand
-- again what one press would put back. It asks once for each floor: from the second quest on, as soon as a press would
-- put back something that costs cash, and until one has. What is free alone would leave them with Belts and no Drill.
-- No Roblox APIs, so the tests run it under Lune.
--   local hint = RebuildHint.new()   -- for each new set of blueprints
--   hint:ask({ recores = 1, layer = 1, quest = 2, floor = 1, share = 0, cash = 30, plan = plan })   --> "yes"
--   hint:done(1)

local RebuildHint = {}
RebuildHint.__index = RebuildHint

export type Now = {
	recores: number,
	-- The deepest layer that is open, and the quest under way there.
	layer: number,
	quest: number,
	-- The floor they stand on, and how much of what costs cash in its blueprint is there, from 0 to 1.
	floor: number,
	share: number,
	cash: number,
	-- What a press would do there (Blueprints.rebuild), once that has been worked out.
	plan: { price: number, next: number? }?,
}

-- "wait" is for a moment, while what a press would do is worked out.
export type Answer = "yes" | "no" | "wait"

-- With this much of a floor back they have pressed it before, on another visit, or don't need it.
RebuildHint.BACK = 0.5
RebuildHint.QUEST = 2

export type RebuildHint = typeof(setmetatable({} :: { over: { [number]: boolean } }, RebuildHint))

function RebuildHint.new(): RebuildHint
	return setmetatable({ over = {} }, RebuildHint)
end

-- Whether it may still ask on a floor, so that what a press would do there has to be known.
function RebuildHint.isOpen(self: RebuildHint, recores: number, floor: number, share: number): boolean
	return recores > 0 and not self.over[floor] and share < RebuildHint.BACK
end

function RebuildHint.ask(self: RebuildHint, now: Now): Answer
	local isEarly = now.layer == 1 and now.quest < RebuildHint.QUEST
	if isEarly or not self:isOpen(now.recores, now.floor, now.share) then
		return "no"
	end
	local plan = now.plan
	if plan == nil then
		return "wait"
	end
	local spare = now.cash - plan.price
	if spare >= 0 and plan.price > 0 then
		return "yes"
	elseif spare < 0 or (plan.next and spare >= plan.next) then
		-- It was worked out for other cash.
		return "wait"
	end
	return "no"
end

-- A press has put something back on a floor, or there is nothing it could do.
function RebuildHint.done(self: RebuildHint, floor: number)
	self.over[floor] = true
end

return RebuildHint
