--!strict
-- What a building's next Level costs and gives, wherever it can be bought: on the Upgrade button of the card that opens
-- when a building is tapped or rested on, and over a building in the Upgrade tool, which names the Level as well. Pure,
-- so the tests run it under Lune. The numbers are those of the building's own card, so the first is what the player gets
-- now, with an overcharge, an event and power in it, and the second what they would get now.
--   local forge = { typeId = "forge", tier = 1, speed = 1000 }
--   UpgradeOffer.of({ now = forge, levels = 3, price = 120, nextUnlocked = true, cash = 500 })
--     --> { state = "buy", price = 120, level = 2, gives = "60 → 120/min" }

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BuildingFacts = require(script.Parent.Facts)
local Lookup = require(ReplicatedStorage.Shared.rules.Lookup)
local NumberFormat = require(ReplicatedStorage.Shared.util.NumberFormat)
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Upgrades = require(ReplicatedStorage.Shared.rules.Upgrades)

export type Facts = {
	-- What it does now, at the Level it is at (see Rates), and how many Levels it has.
	now: BuildingFacts.Building,
	levels: number,
	-- What the next Level costs, or nil at the top Level (see Quote.upgrade).
	price: number?,
	-- Whether the next Level is unlocked.
	nextUnlocked: boolean,
	-- What unlocks it, when it is locked. See Unlocking.
	unlockedBy: string?,
	-- What the player can spend.
	cash: number,
}

-- "buy" can be bought now; "short" needs more cash; "locked" needs the next Level unlocked first; "top" is at the top.
export type State = "buy" | "short" | "locked" | "top"

export type Offer = {
	state: State,
	-- The price, or 0 at the top.
	price: number,
	-- The Level it would go to, or the one it is at, at the top.
	level: number,
	-- What the next Level changes, such as "30 → 60/min", or its name if it changes no number. The card says the Level
	-- it is at just above. "" at the top, where `why` says Max Level.
	gives: string,
	-- What the button says under its price when it can't be bought now, or nil.
	why: string?,
}

local UpgradeOffer = {}

local words = Strings.build.offer

local function levelName(tier: number): string
	return (Strings.tiers :: any)[tier] or Text.fill(Strings.inspect.level, { tier = tier })
end

local function isBoost(typeId: string): boolean
	local def = Lookup.buildings[typeId]
	return def ~= nil and def.kind == "generator"
end

-- What the next Level changes, or nil if it changes no number.
function UpgradeOffer.change(now: BuildingFacts.Building): string?
	local def = Lookup.buildings[now.typeId]
	if def == nil or def.tiers[now.tier + 1] == nil then
		return nil
	end
	local next = table.clone(now)
	next.tier += 1
	local from, to = BuildingFacts.output(now), BuildingFacts.output(next)
	if from == nil or to == nil or to <= from then
		return nil
	end
	local template = if isBoost(now.typeId) then Strings.selection.upgradeBoost else Strings.selection.upgradeRate
	return Text.fill(template, { from = NumberFormat.commas(from), to = NumberFormat.commas(to) })
end

-- The next Level and what it changes, for the Upgrade tool: "Level 2: 30 → 60/min", or just "Level 2".
function UpgradeOffer.gives(now: BuildingFacts.Building): string
	local change = UpgradeOffer.change(now)
	local name = levelName(now.tier + 1)
	if change == nil then
		return name
	end
	local template = if isBoost(now.typeId) then words.givesBoost else words.gives
	return Text.fill(template, { level = name, change = change })
end

-- What the Upgrade button offers, or nil where there is no button: a building with only one Level, and belts and the
-- other logistics, which get faster all together through Belt Speed in the Shop.
function UpgradeOffer.of(facts: Facts): Offer?
	local tier = facts.now.tier
	if facts.levels <= 1 or Upgrades.isLane(facts.now.typeId) then
		return nil
	end
	local price = facts.price
	if price == nil then
		return { state = "top", price = 0, level = tier, gives = "", why = words.top }
	end
	local offer: Offer = {
		state = "buy",
		price = price,
		level = tier + 1,
		gives = UpgradeOffer.change(facts.now) or levelName(tier + 1),
		why = nil,
	}
	if not facts.nextUnlocked then
		offer.state = "locked"
		offer.why = facts.unlockedBy or Strings.build.reasons.locked
	elseif price > facts.cash then
		offer.state = "short"
		offer.why = Strings.build.reasons.cantAfford
	end
	return offer
end

return UpgradeOffer
