--!strict
-- Whether the guide asks for the Rebuild button now, in place of teaching a player who has done a Recore to build by hand
-- again what one press would put back. On each floor, until half of it is back:
--   - First from the second quest on, as soon as a press would put back something that costs cash, whatever the quest's own
--     step is. What is free alone would leave them with Belts and no Drill.
--   - After such a press, only in place of a step to place or upgrade something by hand, while a press can pay for
--     something. It then stays put for a while, so that the line doesn't go back and forth as cash trickles in.
-- No Roblox APIs, so the tests run it under Lune.
--   local hint = RebuildHint.new()   -- for each new set of blueprints
--   hint:first({ recores = 1, layer = 1, quest = 2, floor = 1, share = 0, cash = 30, plan = plan })   --> "yes"
--   hint:pressed(1)
--   hint:again(now, { byHand = true, at = os.clock(), change = "1 3 12" })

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

-- The quest's own step. `change` is another one once the player builds something or is on another quest.
export type Own = { byHand: boolean, at: number, change: string }

-- "wait" is for a moment, while what a press would do is worked out.
export type Answer = "yes" | "no" | "wait"

-- With this much of a floor back they have pressed it before, on another visit, or don't need it.
RebuildHint.BACK = 0.5
RebuildHint.QUEST = 2
-- How long either step stays before the other takes its place, without a press or a change.
RebuildHint.HOLD_SECONDS = 5

export type RebuildHint = typeof(setmetatable(
	{} :: {
		-- The floors that a press has put something back on, and those where there is nothing it could do.
		back: { [number]: boolean },
		over: { [number]: boolean },
		-- Whether it matters now what a press would do on a floor of `back`.
		isWanted: boolean,
		-- The floor it asks for again, since when the quest's step has not been one by hand, and until when it doesn't ask.
		asked: number?,
		wantedAt: number,
		quietUntil: number,
		-- Whether the quest's step by hand is the one on screen.
		isOwn: boolean,
		change: string?,
	},
	RebuildHint
))

function RebuildHint.new(): RebuildHint
	return setmetatable({
		back = {},
		over = {},
		isWanted = false,
		asked = nil :: number?,
		wantedAt = -math.huge,
		quietUntil = -math.huge,
		isOwn = false,
		change = nil :: string?,
	}, RebuildHint)
end

-- Whether it may ask on a floor now, so that what a press would do there has to be known.
function RebuildHint.isOpen(self: RebuildHint, recores: number, floor: number, share: number): boolean
	return recores > 0 and share < RebuildHint.BACK and not self.over[floor] and (self.isWanted or not self.back[floor])
end

-- Whether a press would put back something that costs cash.
local function pays(self: RebuildHint, now: Now): Answer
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

-- Whether it comes before all of the quest's own steps.
function RebuildHint.first(self: RebuildHint, now: Now): Answer
	return if self.back[now.floor] then "no" else pays(self, now)
end

local function settle(self: RebuildHint)
	self.asked = nil
	self.isOwn = false
	self.quietUntil = -math.huge
end

-- Whether it takes the place of the quest's own step, on a floor where a press has put something back before.
function RebuildHint.again(self: RebuildHint, now: Now, own: Own): Answer
	if own.change ~= self.change or (self.asked and self.asked ~= now.floor) then
		self.change = own.change
		settle(self)
	end
	self.isWanted = self.back[now.floor] == true and (own.byHand or self.asked ~= nil)
	local answer = if self.isWanted then pays(self, now) else "no"
	if answer == "wait" then
		return "wait"
	elseif answer == "yes" and self.asked then
		if own.byHand then
			self.wantedAt = own.at
		elseif own.at - self.wantedAt >= RebuildHint.HOLD_SECONDS then
			settle(self)
			self.quietUntil = own.at + RebuildHint.HOLD_SECONDS
			return "no"
		end
		return "yes"
	elseif answer == "yes" and own.at >= self.quietUntil then
		self.asked, self.wantedAt, self.isOwn = now.floor, own.at, false
		return "yes"
	end
	-- The quest's own step is on screen.
	self.asked = nil
	if own.byHand and not self.isOwn then
		self.quietUntil = math.max(self.quietUntil, own.at + RebuildHint.HOLD_SECONDS)
	end
	self.isOwn = own.byHand
	return "no"
end

-- A press has put something that costs cash back on a floor.
function RebuildHint.pressed(self: RebuildHint, floor: number)
	self.back[floor] = true
	settle(self)
end

-- There is nothing that a press could do on a floor.
function RebuildHint.stop(self: RebuildHint, floor: number)
	self.over[floor] = true
	settle(self)
end

return RebuildHint
