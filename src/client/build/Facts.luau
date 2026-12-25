--!strict
-- What the inspect card says about a building, a part in hand, an item or an ore rock: its name, and its real numbers
-- a minute at the speed the factory runs now, as pictures and numbers more than words: what goes in, an arrow, and
-- what comes out, each with its rate. At most one short line of words. Pure, so the tests run it under Lune.
--   Facts.building({ typeId = "forge", tier = 2, speed = 1000, making = "forge_sunstone_bar" })
--     --> { title = "Forge", tag = "Level 2",
--           lines = { { flow = { inputs = { { icon = "sunstone_ore", text = "120/min" } },
--                                outputs = { { icon = "sunstone_bar", text = "120/min" } } } } } }

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Content = require(ReplicatedStorage.Shared.content.Content)
local Grid = require(ReplicatedStorage.Shared.sim.Grid)
local Lookup = require(ReplicatedStorage.Shared.rules.Lookup)
local NumberFormat = require(ReplicatedStorage.Shared.util.NumberFormat)
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Types = require(ReplicatedStorage.Shared.sim.Types)

-- A picture with a number by it, such as an item and its rate a minute. `count` is the number in it, for the tests.
export type Rate = { icon: string, text: string, count: number? }

-- What goes in and what comes out, with an arrow between them when there are both.
export type Flow = { inputs: { Rate }, outputs: { Rate } }

-- One line of the card: words, or a flow with `text` before it if there is any. `item` puts that item's picture in
-- front of words, and `color` is a "#rrggbb" for them.
export type Line = { text: string, item: string?, color: string?, flow: Flow? }

-- A key and what it does, as a keycap and a picture: `action`, one of input/Actions, for the key that does it, or `key`
-- for what the mouse or a finger does. With neither it is just the picture, for a button on screen.
export type Key = { key: string?, action: string?, icon: string }

export type Card = {
	title: string,
	-- Beside the title: a Level, a rarity or a variant, with its colour as "#rrggbb".
	tag: string?,
	tagColor: string?,
	-- A gem's rarity id, so that its symbol shows beside its colour.
	rarity: string?,
	-- A picture for the title: an item's or a building's icon id.
	icon: string?,
	lines: { Line },
	-- With little to say, so drawn narrower: see Facts.brief.
	brief: boolean?,
	-- Under the lines: the keys for a part in hand.
	keys: { Key }?,
}

export type Building = {
	typeId: string,
	tier: number,
	-- The plot's speed for drills and machines, in permille, with power: 1000 is usual.
	speed: number,
	-- The recipe a machine is making or made last, if it has made anything.
	making: string?,
	-- What a Drill digs.
	digs: string?,
	-- Whether a Drill stands on a rich rock.
	rich: boolean?,
}

export type Part = {
	typeId: string,
	tier: number,
	speed: number,
	-- Whether the guide is asking for this part now.
	asked: boolean,
	-- "mouse", "touch" or "gamepad".
	input: string,
	-- Recipes this plot can use: a boosted one that isn't unlocked is left out.
	hasRecipe: ((recipeId: string) -> boolean)?,
}

local Facts = {}

local TICKS_PER_MINUTE = Grid.TICKS_PER_SECOND * 60
-- The speed of anything, at the most: see the simulation spec.
local MOST_SPEED = 8000
local inspect = Strings.inspect
-- The colours of a variant's words: Shiny cyan, Golden gold, Prismatic pink, Cosmic nearly white.
local VARIANT_COLORS: { [string]: string } =
	{ shiny = "#5fe8ff", golden = "#ffc93d", prismatic = "#ff6fd0", voidheart = "#ebdbff" }

local function itemName(id: string): string
	local entry = (Strings.items :: any)[id]
	return if entry then entry.name else id
end

local function buildingName(id: string): string
	local entry = (Strings.buildings :: any)[id]
	return if entry then entry.name else id
end

-- How many of something a minute, for something that does it once every `ticks` at `speed` permille: whole numbers,
-- rounded down.
local function perMinute(count: number, ticks: number, speed: number): number
	return count * TICKS_PER_MINUTE * math.min(speed, MOST_SPEED) // (ticks * 1000)
end

local function rate(icon: string, count: number): Rate
	return { icon = icon, text = Text.fill(inspect.rate, { count = NumberFormat.commas(count) }), count = count }
end

local function flowLine(inputs: { Rate }, outputs: { Rate }, text: string?, color: string?): Line
	return { text = text or "", item = nil, color = color, flow = { inputs = inputs, outputs = outputs } }
end

local function words(text: string, color: string?): Line
	return { text = text, item = nil, color = color, flow = nil }
end

local function recipesOf(typeId: string, hasRecipe: ((string) -> boolean)?): { Types.RecipeDef }
	local list = {}
	for _, recipe in Content.recipes do
		if recipe.machine == typeId and (hasRecipe == nil or hasRecipe(recipe.id)) then
			table.insert(list, recipe)
		end
	end
	return list
end

-- What a machine uses and makes running one recipe, a minute: one line, in pictures. Random Gems say so in words.
local function recipeLines(recipe: Types.RecipeDef, tier: number, speed: number, lines: { Line })
	local def = Lookup.buildings[recipe.machine]
	local level = def.tiers[math.clamp(tier, 1, #def.tiers)]
	local ticks = recipe.ticks
	local times = level.speed or 1
	local inputs: { Rate } = {}
	for _, input in recipe.inputs do
		table.insert(inputs, rate(input.item, perMinute(input.count * times, ticks, speed)))
	end
	local outputs: { Rate } = {}
	if recipe.weighted then
		table.insert(outputs, rate(recipe.weighted[1].item, perMinute(times, ticks, speed)))
	else
		for _, output in (recipe.outputs or {}) :: { { count: number, item: string } } do
			table.insert(outputs, rate(output.item, perMinute(output.count * times, ticks, speed)))
		end
	end
	table.insert(lines, flowLine(inputs, outputs, nil, nil))
	if recipe.weighted then
		table.insert(lines, words(inspect.randomGems, nil))
	end
end

-- What a building can make, when it hasn't made anything yet: their pictures, after a word.
local function canMake(typeId: string, hasRecipe: ((string) -> boolean)?): Line?
	local outputs: { Rate } = {}
	local seen: { [string]: boolean } = {}
	for _, recipe in recipesOf(typeId, hasRecipe) do
		local made = if recipe.weighted then recipe.weighted[1] else (recipe.outputs or {})[1]
		if made and not seen[made.item] then
			seen[made.item] = true
			table.insert(outputs, { icon = made.item, text = "", count = nil })
		end
	end
	if #outputs < 2 then
		return nil
	end
	return flowLine({}, outputs, inspect.canMake, nil)
end

-- The numbers that say what a building does, a minute.
local function numbers(info: Building, hasRecipe: ((string) -> boolean)?): { Line }
	local def = Lookup.buildings[info.typeId]
	local lines: { Line } = {}
	if def == nil then
		-- The Core.
		table.insert(lines, words(inspect.sells, nil))
		return lines
	end
	local level = def.tiers[math.clamp(info.tier, 1, #def.tiers)]
	if def.kind == "drill" then
		local period = level.period or 1
		if info.rich then
			period = (period + 1) // 2
		end
		local item = info.digs or "sunstone_ore"
		table.insert(lines, flowLine({}, { rate(item, perMinute(1, period, info.speed)) }, nil, nil))
		if info.rich then
			table.insert(lines, words(inspect.rich, "#ffd64a"))
		end
	elseif def.kind == "machine" then
		local recipe = if info.making then Lookup.recipes[info.making] else nil
		if recipe then
			recipeLines(recipe, info.tier, info.speed, lines)
		else
			local recipes = recipesOf(info.typeId, hasRecipe)
			local can = canMake(info.typeId, hasRecipe)
			if can then
				table.insert(lines, can)
			end
			-- Every recipe is as quick, so the first one says how fast it goes.
			if recipes[1] then
				recipeLines(recipes[1], info.tier, info.speed, lines)
			end
		end
	elseif def.kind == "generator" then
		local fuels: { Rate } = {}
		for _, item in Content.items do
			if Content.fuels[item.id] then
				table.insert(fuels, rate(item.id, perMinute(1, Content.fuels[item.id], 1000)))
			end
		end
		local percent = (level.boostPermille or 0) // 10
		local boost = { icon = "power", text = Text.fill(inspect.boost, { percent = percent }), count = percent }
		table.insert(lines, flowLine(fuels, { boost }, nil, nil))
	elseif def.kind == "seller" then
		table.insert(lines, words(inspect.sells, nil))
		-- Its sales count for quests, as the Core's do: the second playtest asked at 48:56.
		table.insert(lines, { text = inspect.countsForQuests, item = "trophy", color = "#ffd64a", flow = nil })
	elseif level.speed then
		-- A belt, or anything else that carries items along a lane.
		table.insert(
			lines,
			flowLine({}, { rate(info.typeId, level.speed * TICKS_PER_MINUTE // Grid.SPACING) }, nil, nil)
		)
	end
	return lines
end

-- The one number that says what a building does, as its card shows it: what a Drill digs or a machine makes a minute, or
-- a Generator's boost in percent. Nil for one with no such number.
function Facts.output(info: Building): number?
	for _, line in numbers(info, nil) do
		local out = if line.flow then line.flow.outputs[1] else nil
		if out and out.count then
			return out.count
		end
	end
	return nil
end

-- The same card with its numbers beside its Level and no lines under it, for where there is little room: "Level 1 ·
-- 120/min". Only for one whose lines say no more than one number, as a Sorter's and a Cargo Tube's do.
function Facts.brief(card: Card): Card
	local brief = table.clone(card)
	local flow = if card.lines[1] then card.lines[1].flow else nil
	local rates = if flow then flow.outputs[1] else nil
	if card.tag and rates then
		brief.tag = Text.fill(inspect.brief, { tag = card.tag, rate = rates.text })
	end
	brief.lines = {}
	brief.brief = true
	return brief
end

-- What a recipe makes, in words.
function Facts.makes(recipe: Types.RecipeDef): string
	if recipe.weighted then
		return Strings.tags.gem
	end
	local outputs = recipe.outputs or {}
	return if outputs[1] then itemName(outputs[1].item) else ""
end

-- A building that is built: its name, its Level and its numbers.
function Facts.building(info: Building): Card
	return {
		title = buildingName(info.typeId),
		tag = Text.fill(inspect.level, { tier = info.tier }),
		tagColor = nil,
		rarity = nil,
		icon = info.typeId,
		lines = numbers(info, nil),
		keys = nil,
	}
end

-- A part in hand: what it's for, where it goes, its numbers, and the keys for it.
function Facts.part(part: Part): Card
	local strings = (Strings.buildings :: any)[part.typeId] or {}
	local lines: { Line } = {}
	-- One short line of words: what it is for. The ghost's IN and OUT tags show which side takes what.
	if strings.desc then
		table.insert(lines, words(strings.desc, nil))
	end
	local info: Building = { typeId = part.typeId, tier = part.tier, speed = part.speed, making = nil }
	for _, line in numbers(info, part.hasRecipe) do
		if line.flow then
			table.insert(lines, line)
		end
	end
	return {
		title = buildingName(part.typeId),
		-- Only when the guide is asking for it: a part in hand is unlocked, so "Unlocked" would say nothing.
		tag = if part.asked then inspect.asked else nil,
		tagColor = if part.asked then "#ffd64a" else nil,
		rarity = nil,
		icon = part.typeId,
		lines = lines,
		keys = Facts.keys(part.typeId, part.input),
	}
end

-- The keys for a part in hand, by input: keycaps with what each does in a picture.
function Facts.keys(typeId: string, input: string): { Key }
	local caps = inspect.caps
	if typeId == "belt" then
		return {
			if input == "gamepad" then { action = "Place", icon = "belt" } else { key = caps.drag, icon = "belt" },
		}
	elseif input == "touch" then
		return { { key = caps.tap, icon = "pointer" }, { icon = "rotate" }, { icon = "check" } }
	elseif input == "gamepad" then
		return {
			{ action = "Rotate", icon = "rotate" },
			{ action = "Place", icon = "check" },
			{ action = "Cancel", icon = "cross" },
		}
	end
	return {
		{ action = "Rotate", icon = "rotate" },
		{ key = caps.click, icon = "check" },
		{ key = caps.rightClick, icon = "cross" },
	}
end

-- An item: its name, its rarity or variant, and what it sells for.
function Facts.item(itemId: string, variantId: string?): Card
	local def = Lookup.items[itemId]
	local strings = (Strings.items :: any)[itemId] or {}
	local lines: { Line } = {}
	local tag: string? = nil
	local tagColor: string? = nil
	local rarity: string? = nil
	if def and def.rarity then
		tag = Text.fill(inspect.gem, { rarity = (Strings.rarities :: any)[def.rarity] or def.rarity })
		rarity = def.rarity
	end
	local variant = if variantId and variantId ~= Lookup.PLAIN then Lookup.variants[variantId] else nil
	if variant then
		-- A variant says so first: that is what a player wants to see.
		tag = ((Strings.variants :: any)[variant.id] or {}).name or variant.id
		tagColor = VARIANT_COLORS[variant.id]
		rarity = nil
	end
	if def and def.kind == "geode" then
		table.insert(lines, words(inspect.geode, nil))
	elseif strings.desc then
		table.insert(lines, words(strings.desc, nil))
	end
	if def then
		local value = def.value * (if variant then variant.multiplier else 1)
		table.insert(
			lines,
			flowLine({}, { { icon = "coin", text = NumberFormat.cash(value), count = value } }, nil, nil)
		)
	end
	return {
		title = itemName(itemId),
		tag = tag,
		tagColor = tagColor,
		rarity = rarity,
		icon = itemId,
		lines = lines,
		keys = nil,
	}
end

-- An ore rock: what it gives, and whether it is rich.
function Facts.rock(itemId: string, rich: boolean): Card
	-- Mine it by hand, or put a Drill on it: twice as fast on a rich one.
	local lines: { Line } = {
		flowLine({}, {
			{ icon = "pickaxe", text = "", count = nil },
			{ icon = "drill", text = if rich then inspect.twice else "", count = nil },
		}, nil, if rich then "#ffd64a" else nil),
	}
	return {
		title = itemName(itemId),
		tag = if rich then inspect.rich else inspect.rock,
		tagColor = if rich then "#ffd64a" else nil,
		rarity = nil,
		icon = itemId,
		lines = lines,
		keys = nil,
	}
end

local function isAlike(a: any, b: any): boolean
	if a == b then
		return true
	elseif type(a) ~= "table" or type(b) ~= "table" then
		return false
	end
	for key, value in a do
		if not isAlike(value, b[key]) then
			return false
		end
	end
	for key in b do
		if a[key] == nil then
			return false
		end
	end
	return true
end

-- Whether two cards say the same, so that the one on screen can be left as it is.
function Facts.same(a: Card?, b: Card?): boolean
	return isAlike(a, b)
end

return Facts
