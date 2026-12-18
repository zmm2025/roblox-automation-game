--!strict
-- What to point out to a new player next. It only goes by how things stand now, so doing things out of order skips
-- ahead, and there is nothing to get stuck on. No Roblox APIs, so the tests run it under Lune.

-- Whether what comes out of some buildings gets to the Core: there are none, none of it does, or some does.
export type Line = "none" | "broken" | "whole"

export type State = {
	-- The deepest layer open, and its quest that is under way.
	layer: number,
	quest: number,
	-- How much of what the quest wants is still to be sold.
	left: number,
	-- What is in the backpack, and how much fits.
	bag: number,
	bagSize: number,
	cash: number,
	-- What the next one costs. Nil when there's nowhere for another, or it isn't unlocked.
	drillPrice: number?,
	forgePrice: number?,
	-- On their own floor 1.
	isHome: boolean,
	isBuilding: boolean,
	-- The part in hand, and the screen that is open.
	part: string?,
	screen: string?,
	drills: number,
	-- Ore from the drills, and bars from the forges.
	ore: Line,
	bars: Line,
	-- How many drills have nowhere to send their ore, and how many send it to the Core as it is.
	loose: number,
	raw: number,
	-- An upgrade they can pay for, if they've never bought one.
	offer: string?,
	-- The kind of building, a drill or a forge, that a quest has let go up a Mk and that can for what they have.
	upgrade: string?,
	-- A server event is on up on the Top Rim, such as the Giant Geode, so being away from home is fine.
	rimEvent: boolean?,
	-- Up on the Top Rim.
	onRim: boolean?,
	-- The quest's target is met, and it waits for them to claim it on the quest card.
	claimable: boolean?,
}

-- Something in the world to point at: where to mine, the Core, where a drill or a forge goes, where a belt goes, a
-- building to upgrade; or for gems, a Geode rock to mine, one for a Drill, or the Geode Cracker.
export type Target =
	"ore"
	| "core"
	| "drillSpot"
	| "forgeSpot"
	| "beltPath"
	| "upgrade"
	| "geode"
	| "geodeSpot"
	| "cracker"

export type Step = {
	-- What to say: an entry in Strings.tutorial.
	id: string,
	target: Target?,
	-- The part they need in hand, if it isn't yet.
	pick: string?,
	-- The building it is about, when that isn't one to pick.
	part: string?,
	-- A part of the HUD to point at. See ui/Anchors.
	anchor: string?,
	-- Only for a player who has stopped getting anywhere.
	patient: boolean,
}

local Steps = {}

-- The layer that all of this is for.
Steps.LAYER = 1
-- More drills than this are up to them.
local ENOUGH_DRILLS = 8
-- The quests that unlock things.
local FIRST_DRILL, FIRST_FORGE, FIRST_OFFER = 2, 3, 4
-- Claiming is pointed out on the first quests. After that the card's pulse is enough.
local SHOWN_CLAIMS = 2

local function step(id: string, target: Target?, patient: boolean?): Step
	return { id = id, target = target, pick = nil, part = nil, anchor = nil, patient = patient == true }
end

-- Building something, after getting it in hand.
local function build(state: State, id: string, part: string, target: Target, patient: boolean?): Step
	local made = step(id, target, patient)
	if state.part ~= part then
		made.pick = part
	end
	return made
end

-- Getting some ore to sell. `id` is what it's for.
local function mine(state: State, id: string, patient: boolean?): Step
	if state.isBuilding then
		local made = step("leave_build", nil, patient)
		made.anchor = "done"
		return made
	end
	local isFull = state.bag >= state.bagSize
	if state.bag > 0 and (isFull or (state.quest == 1 and state.bag >= state.left)) then
		return step("first_sale", "core")
	end
	return step(id, "ore", patient)
end

-- Whether, with a Drill in hand, the way to a free rock comes before anything else the guide would say: when there is a
-- free rock but none is in view, and the guide isn't already pointing at one.
function Steps.rockFirst(hasDrill: boolean, rockInView: boolean, target: Target?): boolean
	return hasDrill and not rockInView and target ~= "drillSpot" and target ~= "geodeSpot"
end

-- The next step, or nil when the player needs no help.
function Steps.next(state: State): Step?
	if state.layer ~= Steps.LAYER then
		return nil
	elseif not state.isHome then
		if state.rimEvent then
			if state.onRim then
				-- At the event, which is the right place to be.
				return nil
			end
			-- Off to the event: the event chip has the way there.
			local made = step("join_event")
			made.anchor = "eventGo"
			return made
		end
		return step("go_home", "core")
	elseif state.claimable and state.quest <= SHOWN_CLAIMS and not state.isBuilding then
		local made = step("claim_quest")
		made.anchor = "orderClaim"
		return made
	elseif state.quest < FIRST_DRILL then
		-- With nothing left to sell, the next quest is on its way.
		return if state.left > 0 then mine(state, "mine_ore") else nil
	end

	local drillPrice, forgePrice = state.drillPrice, state.forgePrice
	local isRunning = state.ore == "whole" or state.bars == "whole"
	if state.drills == 0 then
		if drillPrice and state.cash < drillPrice then
			return mine(state, "save_drill")
		end
		return build(state, "place_drill", "drill", "drillSpot")
	elseif not isRunning then
		return build(state, "draw_belt", "belt", "beltPath")
	end

	if state.quest >= FIRST_FORGE then
		if state.bars == "broken" then
			return build(state, "join_forge", "belt", "beltPath")
		elseif state.bars == "none" and forgePrice then
			if state.cash < forgePrice then
				return mine(state, "save_forge")
			end
			return build(state, "place_forge", "forge", "forgeSpot")
		end
	end
	if state.quest >= FIRST_OFFER and state.offer then
		if state.isBuilding then
			-- The Shop's button is hidden while building.
			local leave = step("shop_from_build")
			leave.anchor = "done"
			return leave
		end
		local shop = step("open_shop")
		shop.anchor = if state.screen == "shop" then `buy_{state.offer}` else "menu"
		return shop
	elseif state.upgrade then
		local made = step("upgrade_part", "upgrade", true)
		made.part = state.upgrade
		return made
	elseif state.loose > 0 then
		return build(state, "draw_belt", "belt", "beltPath", true)
	elseif state.quest >= FIRST_FORGE and state.raw > 0 and forgePrice and state.cash >= forgePrice then
		-- A forge is enough for two drills, but these sell their ore as it is.
		return build(state, "second_forge", "forge", "forgeSpot", true)
	elseif drillPrice and state.drills < ENOUGH_DRILLS and state.cash >= drillPrice then
		return build(state, "second_drill", "drill", "drillSpot", true)
	elseif state.quest < FIRST_FORGE then
		return mine(state, "mine_more", true)
	end
	return nil
end

return Steps
