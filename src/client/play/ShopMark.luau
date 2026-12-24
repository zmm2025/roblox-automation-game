--!strict
-- When the "!" on the Shop button comes up: something new is on sale, or a level can be paid for that couldn't be
-- before. Once for each level, and it stays until the Shop is opened. What the player saw in the Shop and left counts as
-- told, but the mark comes back a while after they close it if they have cash to spare for it. Pure, so the tests run it
-- under Lune. ShopWatch puts it on the button.
--   local mark = ShopMark.new()
--   if ShopMark.step(mark, { now = 0, isOpen = false, ... }) then ... end   -- it comes up now

-- An upgrade's next level, on sale.
export type Offer = { id: string, level: number, currency: "cash" | "sparks", price: number, canPay: boolean }

export type Seen = {
	now: number,
	cash: number,
	offers: { Offer },
	-- Whether the Shop is open, and whether the mark is up.
	isOpen: boolean,
	isUp: boolean,
	-- Whether it may come up now: the button is there to see, and nothing else has just drawn the eye.
	isCalm: boolean,
}

export type State = {
	-- The highest level of each upgrade the player has been told they can pay for.
	told: { [string]: number },
	-- Whether a quest has put something on sale that no mark has said yet.
	unlocked: boolean,
	-- When the Shop was last open.
	closedAt: number?,
}

local ShopMark = {}

-- How long after the Shop closes the mark may come back for something new, and for something the player left there.
ShopMark.REST_SECONDS = 20
ShopMark.AGAIN_SECONDS = 90
-- How many times the cheapest price they need in cash for the second.
ShopMark.SPARE = 2

function ShopMark.new(): State
	return { told = {}, unlocked = false, closedAt = nil }
end

-- A quest has put something on sale.
function ShopMark.unlock(state: State)
	state.unlocked = true
end

local function tell(state: State, offers: { Offer })
	state.unlocked = false
	for _, offer in offers do
		if offer.canPay then
			state.told[offer.id] = offer.level
		end
	end
end

-- Whether the player left something in the Shop that they have cash to spare for.
local function hasSpare(seen: Seen): boolean
	local cheapest = math.huge
	for _, offer in seen.offers do
		if offer.currency == "cash" then
			cheapest = math.min(cheapest, offer.price)
		end
	end
	return seen.cash >= cheapest * ShopMark.SPARE
end

-- Call this often. Returns whether the mark comes up now.
function ShopMark.step(state: State, seen: Seen): boolean
	local isNew = state.unlocked
	for _, offer in seen.offers do
		local told: number? = state.told[offer.id]
		if told and told > offer.level then
			-- A Recore took the levels back, so they are news again.
			state.told[offer.id] = nil
			told = nil
		end
		isNew = isNew or (offer.canPay and (told == nil or offer.level > told))
	end
	if seen.isOpen then
		tell(state, seen.offers)
		state.closedAt = seen.now
		return false
	elseif seen.isUp or not seen.isCalm then
		return false
	end
	local rested = if state.closedAt then seen.now - state.closedAt else math.huge
	local isLeft = state.closedAt ~= nil and rested >= ShopMark.AGAIN_SECONDS and hasSpare(seen)
	if rested < ShopMark.REST_SECONDS or not (isNew or isLeft) then
		return false
	end
	tell(state, seen.offers)
	return true
end

return ShopMark
