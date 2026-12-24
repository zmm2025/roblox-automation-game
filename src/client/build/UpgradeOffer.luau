--!strict
-- What a building's next Level costs and gives, wherever it can be bought: on the Upgrade button of the card that opens
-- when a building is tapped or rested on, and over a building in the Upgrade tool, which names the Level as well. Pure,
-- so the tests run it under Lune.
--   UpgradeOffer.of({ typeId = "forge", tier = 1, levels = 3, price = 120, nextUnlocked = true, cash = 500 })
--     --> { state = "buy", price = 120, level = 2, gives = "60 → 120/min" }

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Throughput = require(ReplicatedStorage.Shared.rules.Throughput)
local Upgrades = require(ReplicatedStorage.Shared.rules.Upgrades)

export type Facts = {
	typeId: string,
	-- The Level it is at now, and how many Levels it has.
	tier: number,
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

-- What going from `tier` to the next Level changes, or nil if it changes no number.
function UpgradeOffer.change(typeId: string, tier: number): string?
	local kind, now = Throughput.of(typeId, tier)
	local _, after = Throughput.of(typeId, tier + 1)
	if kind == nil or after <= now then
		return nil
	end
	local template = if kind == "boost" then Strings.selection.upgradeBoost else Strings.selection.upgradeRate
	return Text.fill(template, { from = now, to = after })
end

-- The next Level and what it changes, for the Upgrade tool: "Level 2: 30 → 60/min", or just "Level 2".
function UpgradeOffer.gives(typeId: string, tier: number): string
	local change = UpgradeOffer.change(typeId, tier)
	local name = levelName(tier + 1)
	if change == nil then
		return name
	end
	local template = if Throughput.of(typeId, tier) == "boost" then words.givesBoost else words.gives
	return Text.fill(template, { level = name, change = change })
end

-- What the Upgrade button offers, or nil where there is no button: a building with only one Level, and belts and the
-- other logistics, which get faster all together through Belt Speed in the Shop.
function UpgradeOffer.of(facts: Facts): Offer?
	if facts.levels <= 1 or Upgrades.isLane(facts.typeId) then
		return nil
	end
	local price = facts.price
	if price == nil then
		return { state = "top", price = 0, level = facts.tier, gives = "", why = words.top }
	end
	local offer: Offer = {
		state = "buy",
		price = price,
		level = facts.tier + 1,
		gives = UpgradeOffer.change(facts.typeId, facts.tier) or levelName(facts.tier + 1),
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
