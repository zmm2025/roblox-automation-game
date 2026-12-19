--!strict
-- What to point out to a new player next. It only goes by how things stand now, so doing things out of order skips
-- ahead, and there is nothing to get stuck on. No Roblox APIs, so the tests run it under Lune.
--
-- There are two kinds of step. A lesson is the next thing a new player needs, and shows at once: the first sale, the
-- first Drill, Belt and Forge. A suggestion (`patient`) only shows once the player has stopped for a while, and goes
-- away again as soon as they do anything: it is something they might like, never something they must do. See Pace for
-- when each is shown.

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
	-- Whether there is a place for a Forge where it would do some good: on a belt that carries ore to the Core. With
	-- nowhere to show, the guide doesn't ask for one.
	forgeSpot: boolean,
	-- Whether there is a way for a belt from what goes nowhere to the Core.
	beltPath: boolean,
	-- About how long the quest will take at the rate it is going, in seconds. Nil when that isn't known yet.
	questSeconds: number?,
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
-- building to upgrade; or for gems, a Geode rock to mine, one for a Drill, where a Geode Cracker goes, the Cracker, or
-- where a belt from the Cracker goes; or a machine that holds up the Drills behind it.
export type Target =
	"ore"
	| "core"
	| "drillSpot"
	| "forgeSpot"
	| "beltPath"
	| "upgrade"
	| "geode"
	| "geodeSpot"
	| "crackerSpot"
	| "cracker"
	| "crackerPath"
	| "bottleneck"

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
	-- A suggestion, only for a player who has stopped getting anywhere.
	patient: boolean,
	-- A suggestion to spend on more of something: made at most once a quest.
	once: boolean?,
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
-- A quest that will take longer than this at the rate it's going is slow enough that another Drill is worth
-- suggesting. Layer 1's goals are meant to take up to a minute each.
Steps.SLOW_SECONDS = 60
-- Another Drill is only suggested to a player who has this many times its price, so that it never takes all they have.
Steps.SPARE_TIMES = 3

-- The building a target is a place for.
local PLACES: { [Target]: string } = {
	drillSpot = "drill",
	forgeSpot = "forge",
	beltPath = "belt",
	geodeSpot = "drill",
	crackerSpot = "cracker",
	crackerPath = "belt",
}

local function step(id: string, target: Target?, patient: boolean?): Step
	return { id = id, target = target, pick = nil, part = nil, anchor = nil, patient = patient == true }
end

-- The building a step is about putting down, if it is about one.
function Steps.partOf(made: Step): string?
	return made.pick or (if made.target then PLACES[made.target] else nil)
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
		-- Not while they are building something, which they may well be doing on purpose.
		local made = step("leave_build", nil, true)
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
-- free rock but none is in view, the guide isn't already pointing at one, and there isn't a Drill on this floor yet.
-- After the first, where the next one goes is up to the player: the guide doesn't lead them from rock to rock.
function Steps.rockFirst(hasDrill: boolean, rockInView: boolean, target: Target?, drillsHere: number): boolean
	return hasDrill and drillsHere == 0 and not rockInView and target ~= "drillSpot" and target ~= "geodeSpot"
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
		elseif state.bars == "none" and forgePrice and state.forgeSpot then
			if state.cash < forgePrice then
				return mine(state, "save_forge")
			end
			return build(state, "place_forge", "forge", "forgeSpot")
		end
	end
	if state.quest >= FIRST_OFFER and state.offer then
		if state.isBuilding then
			-- The Shop's button is hidden while building. Not while they're building something, though.
			local leave = step("shop_from_build", nil, true)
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
	elseif state.loose > 0 and state.beltPath then
		-- What they have first: a Drill that sends its ore nowhere.
		return build(state, "join_drill", "belt", "beltPath", true)
	elseif
		state.quest >= FIRST_FORGE
		and state.raw > 0
		and forgePrice
		and state.cash >= forgePrice
		and state.forgeSpot
	then
		-- A forge is enough for two drills, but these sell their ore as it is.
		local made = build(state, "second_forge", "forge", "forgeSpot", true)
		made.once = true
		return made
	elseif Steps.wantsDrill(state) then
		local made = build(state, "second_drill", "drill", "drillSpot", true)
		made.once = true
		return made
	elseif state.quest < FIRST_FORGE then
		return mine(state, "mine_more", true)
	end
	return nil
end

-- Whether another Drill is worth suggesting: everything they have is joined up, the quest is going slowly, and they can
-- easily pay for one.
function Steps.wantsDrill(state: State): boolean
	local price = state.drillPrice
	local seconds = state.questSeconds
	return price ~= nil
		and state.loose == 0
		and state.drills < ENOUGH_DRILLS
		and state.cash >= price * Steps.SPARE_TIMES
		and seconds ~= nil
		and seconds > Steps.SLOW_SECONDS
end

return Steps
