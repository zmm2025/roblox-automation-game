--!strict
-- Puts the Store's ids into words.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Content = require(ReplicatedStorage.Shared.content.Content)
local Lookup = require(ReplicatedStorage.Shared.rules.Lookup)
local NumberFormat = require(ReplicatedStorage.Shared.util.NumberFormat)
local Quests = require(ReplicatedStorage.Shared.content.Quests)
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)

local Wording = {}

-- `levels` has what each level gives, or works it out.
type Upgrade = { name: string, icon: string, levels: { string } | (level: number) -> string }

local function coreBoost(level: number): string
	local permille = Content.upgrades.core_boost[level].salePermille or 1000
	return Text.fill(Strings.shop.tracks.coreBoost, { percent = NumberFormat.commas(permille // 10 - 100) })
end

local UPGRADES: { [string]: Upgrade } = {
	pickaxe_power = { name = Strings.shop.pickaxe, icon = "pickaxe", levels = Strings.shop.tracks.pickaxe },
	bigger_bag = { name = Strings.shop.backpack, icon = "backpack", levels = Strings.shop.tracks.backpack },
	belt_speed = { name = Strings.shop.beltSpeed, icon = "belt_speed", levels = Strings.shop.tracks.beltSpeed },
	core_boost = { name = Strings.shop.coreBoost, icon = "core_boost", levels = coreBoost },
	offline_vault = { name = Strings.shop.offlineVault, icon = "clock", levels = Strings.shop.tracks.offlineVault },
}

local function lookUp(section: any, id: string): any
	return section[id] or error(`Strings has no entry for "{id}"`)
end

-- What a Generator burns, in words, and the fuels' icons: those from the layers reached so far, or the first fuel if
-- none of them is yet.
function Wording.fuels(deepest: number): (string, { string })
	local fuels: { { id: string, layer: number } } = {}
	for _, item in Content.items do
		if Content.fuels[item.id] then
			table.insert(fuels, { id = item.id, layer = item.layer })
		end
	end
	table.sort(fuels, function(a, b)
		return a.layer < b.layer
	end)
	local reached: { string } = {}
	for _, fuel in fuels do
		if fuel.layer <= deepest then
			table.insert(reached, fuel.id)
		end
	end
	if #reached == 0 and fuels[1] then
		reached = { fuels[1].id }
	end
	if #reached == 0 then
		return Strings.power.noFuel, {}
	end
	local names = Wording.many(reached[1])
	for index = 2, #reached do
		names = Text.fill(Strings.power.fuelOr, { first = names, second = Wording.many(reached[index]) })
	end
	return Text.fill(Strings.power.burns, { fuels = names }), reached
end

function Wording.building(id: string): string
	return lookUp(Strings.buildings, id).name
end

-- The names of things that go into one machine: "Prism Crystal + Glowglass".
function Wording.together(names: { string }): string
	local said = names[1] or ""
	for index = 2, #names do
		said = Text.fill(Strings.recipes.both, { first = said, second = names[index] })
	end
	return said
end

-- What some Sparks earned are said as: "+1 Spark", "+3 Sparks".
function Wording.sparks(count: number): string
	local earned = Strings.hud.earned
	return Text.fill(if count == 1 then earned.spark else earned.sparks, { count = NumberFormat.commas(count) })
end

-- What a Recore pays: "+1,250 Core Shards".
function Wording.shards(count: number): string
	return Text.fill(Strings.recore.gain, { count = NumberFormat.commas(count) })
end

-- What the quest card says where the way on is a Recore: to open the next layer, or after the finale, for the Star
-- Beacon or only the Core Shards.
function Wording.recoreTitle(order: { nextLayer: number?, recoreFor: string? }): string
	if order.recoreFor == "beacon" then
		return Strings.orders.recoreBeacon
	elseif order.recoreFor == "shards" then
		return Strings.orders.recoreShards
	end
	return Text.fill(Strings.orders.recoreTitle, { layer = order.nextLayer or 0 })
end

-- What a Rush Quest asks for, by the item's name in words: "Sell 1,350x Ember Ingot in 2:59".
function Wording.rush(count: number, name: string, secondsLeft: number): string
	local time = NumberFormat.time(secondsLeft)
	return Text.fill(Strings.orders.rush.start, { count = NumberFormat.commas(count), item = name, time = time })
end

function Wording.item(id: string): string
	return lookUp(Strings.items, id).name
end

-- More than one of an item, as a machine's badge says it: "Sun Bars", in "Can't use Sun Bars".
function Wording.many(id: string): string
	return (Strings.status.many :: any)[id] or Wording.item(id)
end

-- A building with its Level: "Drill Level 2".
function Wording.tier(id: string, tier: number): string
	return Text.fill(Strings.tiers.named, { name = Wording.building(id), tier = lookUp(Strings.tiers, tier :: any) })
end

function Wording.layer(number: number): string
	return Text.fill(Strings.hud.depthGauge.label, { layer = number })
end

-- What a quest's goal asks for: the Store's Order.
type Goal = {
	titleKey: "sell" | "sellTag" | "have" | "recore",
	itemId: string,
	goal: number,
	by: string?,
	tier: number?,
	[string]: any,
}

-- A number of a building: "1 Drill", "4 Drills".
local function buildings(id: string, count: number): string
	local name = if count == 1 then Wording.building(id) else lookUp(Strings.orders.plural, id)
	return Text.fill(Strings.orders.counted, { count = count, what = name })
end

-- The words for a goal: what to do, or with `done`, what was done.
local function goalWords(order: Goal, done: boolean): string
	local words = if done then Strings.orders.done else Strings.orders
	local count = NumberFormat.commas(order.goal)
	if order.titleKey == "sellTag" then
		return Text.fill(words.sellTag, { count = count, tag = lookUp(Strings.tags, order.itemId) })
	elseif order.titleKey == "have" then
		local tier = order.tier or 1
		local line = if tier > 1 then words.haveTier else words.have
		return Text.fill(
			line,
			{ what = buildings(order.itemId, order.goal), tier = lookUp(Strings.tiers, tier :: any) }
		)
	end
	local line = if order.by == "belt" then words.sellBelt else words.sell
	return Text.fill(line, { count = count, item = lookUp(Strings.items, order.itemId).name })
end

-- What a goal asks for: "Sell 20x Sunstone from a Drill", "Run 4 Drills", "Upgrade 2 Forges to Level 2".
function Wording.orderTitle(order: Goal): string
	return goalWords(order, false)
end

-- A goal as the quest list has it, beside its picture: "20x Sunstone", "5x any Gem", "4 Drills", "2 Forges at Level 2".
function Wording.goal(goal: any): string
	local words = Strings.questList
	local count = NumberFormat.commas(goal.count)
	if goal.tag then
		return Text.fill(words.countAny, { count = count, tag = lookUp(Strings.tags, goal.tag) })
	elseif goal.item then
		return Text.fill(words.count, { count = count, item = Wording.item(goal.item) })
	end
	local what = buildings(goal.id, goal.count)
	return if (goal.tier or 1) > 1
		then Text.fill(words.countTier, { what = what, tier = lookUp(Strings.tiers, goal.tier) })
		else what
end

-- What was done to meet a goal: "Sold 140x Prism Crystal", "4 Drills running".
function Wording.orderDone(order: Goal): string
	return goalWords(order, true)
end

-- What an upgrade is called, and its icon.
function Wording.upgrade(id: string): (string, string)
	local upgrade = UPGRADES[id] or error(`Wording has no upgrade called "{id}"`)
	return upgrade.name, upgrade.icon
end

-- What a level of an upgrade gives.
function Wording.upgradeLevel(id: string, level: number): string
	local upgrade = UPGRADES[id]
	local levels = upgrade and upgrade.levels
	if type(levels) == "function" then
		return levels(level)
	end
	return levels and levels[level] or ""
end

-- What buying the next level of an upgrade changes, beside what there is now, for the Shop. `cashPerSecond` is what the
-- plot earns now, to say what Core Boost adds in cash. Nil for an upgrade with nothing to compare.
function Wording.upgradeNext(id: string, level: number, cashPerSecond: number): string?
	local levels = Content.upgrades[id]
	local now, next = levels and levels[level], levels and levels[level + 1]
	if now == nil or next == nil then
		return nil
	end
	local words = Strings.shop.next
	if next.orePerHit and now.orePerHit then
		return Text.fill(words.pickaxe, { now = now.orePerHit, next = next.orePerHit })
	elseif next.slots and now.slots then
		return Text.fill(
			words.backpack,
			{ now = NumberFormat.commas(now.slots), next = NumberFormat.commas(next.slots) }
		)
	elseif next.beltTier then
		local lanes = Lookup.buildings.belt.tiers
		local times = (lanes[next.beltTier].speed :: number) // (lanes[1].speed :: number)
		return Text.fill(words.beltSpeed, { times = times })
	elseif next.salePermille and now.salePermille then
		local step = (next.salePermille - now.salePermille) // 10
		-- Everything earned is multiplied by the sale rate, so one more level adds its share of that.
		local more = math.floor(cashPerSecond * (next.salePermille - now.salePermille) / now.salePermille)
		if more >= 1 then
			return Text.fill(words.coreBoost, { step = step, cash = NumberFormat.cash(more) })
		end
		local percent = NumberFormat.commas(now.salePermille // 10 - 100)
		return Text.fill(words.coreBoostIdle, { step = step, percent = percent })
	end
	return nil
end

-- The key of something a quest unlocks, for Wording.reward.
function Wording.rewardKey(unlock: Quests.Unlock): string
	local entry: any = unlock
	if entry.kind == "breakthrough" then
		return `layer_{entry.layer}`
	elseif entry.kind == "codexLuck" then
		return "codex"
	elseif entry.kind == "tier" then
		return `{entry.id}_mk{entry.tier}`
	elseif entry.kind == "hyperVein" or entry.kind == "recore" or entry.kind == "finale" then
		return entry.kind
	end
	return entry.id
end

-- The icons of the unlocks that aren't buildings or upgrades.
local REWARD_ICONS: { [string]: string } = {
	hyperVein = "meteor",
	recore = "recore",
	finale = "star_beacon",
}

-- What a reward is called, and its icon.
function Wording.reward(key: string): (string, string)
	local layer = string.match(key, "^layer_(%d+)$")
	if layer then
		return Wording.layer(tonumber(layer) :: number), "core"
	end
	local building, tier = string.match(key, "^(.+)_mk(%d+)$")
	if building and tier then
		return Wording.tier(building, tonumber(tier) :: number), building
	end
	if key == "codex" then
		-- What it really unlocks: the Collection is open from the start, and this turns on the luck it gives.
		return Strings.orders.rewards.codexLuck, "codex"
	elseif UPGRADES[key] then
		return Wording.upgrade(key)
	elseif (Strings.orders.rewards :: any)[key] then
		-- The rest are boosted recipes, pictured by what they make.
		local recipe = Lookup.recipes[key]
		local made = recipe and recipe.outputs and recipe.outputs[1]
		return lookUp(Strings.orders.rewards, key), REWARD_ICONS[key] or (if made then made.item else "bolt")
	end
	return Wording.building(key), key
end

-- What a boosted recipe makes, more than one of it, to go after how many: "Solar Crowns" after "2x". The recipe's own
-- name ("Double Solar Crowns") already says how many, so it is not used there.
function Wording.made(recipe: string): string
	return (Strings.orders.made :: any)[recipe] or (Wording.reward(recipe))
end

-- The line on a quest's card that says what it unlocks: every unlock when there are two, and the first two "& more" when
-- there are more.
function Wording.unlocks(keys: { string }): string
	if #keys == 0 then
		return ""
	end
	local first = (Wording.reward(keys[1]))
	if #keys == 1 then
		return Text.fill(Strings.orders.reward, { item = first })
	end
	local second = (Wording.reward(keys[2]))
	if #keys == 2 then
		return Text.fill(Strings.orders.rewardBoth, { first = first, second = second })
	end
	return Text.fill(Strings.orders.rewardMore, { first = first, second = second })
end

-- What the card for new unlocks names, from the names of all of them: the first two, and that there are more. Its
-- pictures show every one.
function Wording.unlockCard(names: { string }): string
	local words = Strings.orders.unlockCard
	if #names < 2 then
		return names[1] or ""
	end
	return Text.fill(if #names == 2 then words.both else words.more, { first = names[1], second = names[2] })
end

-- Friend Boost on its chip: "+10%".
function Wording.friendBoost(permille: number): string
	return Text.fill(Strings.friends.chip, { percent = permille // 10 })
end

-- Shorter and shorter ways to say what a quest unlocks, longest first, for a card with little room: its picture beside
-- them says that they are something it gives.
function Wording.unlockLines(keys: { string }): { string }
	if #keys == 0 then
		return { "" }
	end
	local first = (Wording.reward(keys[1]))
	if #keys == 1 then
		return { Wording.unlocks(keys), first }
	end
	local more = Text.fill(Strings.orders.rewardFirst, { first = first })
	local lines = {}
	if #keys == 2 then
		table.insert(lines, Wording.unlocks(keys))
		table.insert(lines, Text.fill(Strings.orders.rewardPair, { first = first, second = (Wording.reward(keys[2])) }))
	end
	table.insert(lines, Text.fill(Strings.orders.reward, { item = more }))
	table.insert(lines, more)
	return lines
end

-- What the Giant Geode's crew line says for this many players hitting it: nothing until someone has.
function Wording.crew(count: number): string
	if count <= 0 then
		return ""
	end
	return Text.fill(if count == 1 then Strings.events.crewOne else Strings.events.crew, { count = count })
end

-- A meteor's label counts down its time in its last this many seconds, so it doesn't vanish without warning.
Wording.METEOR_SECONDS = 15

-- What a meteor's label says: the hits it still takes, and near its end how long it has. `endsAt` is when it goes, or 0
-- if it doesn't, and `now` is the time on the same clock.
function Wording.meteor(hits: number, endsAt: number, now: number): string
	local left = math.max(math.ceil(endsAt - now), 0)
	if endsAt <= 0 or left > Wording.METEOR_SECONDS then
		return Text.fill(Strings.events.hitsLeft, { count = hits })
	end
	return Text.fill(Strings.events.hitsLeftTimed, { count = hits, time = NumberFormat.time(left) })
end

return Wording
