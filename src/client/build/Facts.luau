--!strict
-- What the inspect card says about a building, a part in hand, an item or an ore rock: its name, and its real numbers
-- a minute at the speed the factory runs now. Pure, so the tests run it under Lune.
--   Facts.building({ typeId = "forge", tier = 2, speed = 1000, making = "forge_sunstone_bar" })
--     --> { title = "Forge", tag = "Level 2", lines = { "Uses 120 Sunstone a min", "Makes 120 Sun Bar a min" } }

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Content = require(ReplicatedStorage.Shared.content.Content)
local Grid = require(ReplicatedStorage.Shared.sim.Grid)
local Lookup = require(ReplicatedStorage.Shared.rules.Lookup)
local NumberFormat = require(ReplicatedStorage.Shared.util.NumberFormat)
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Types = require(ReplicatedStorage.Shared.sim.Types)

-- One line of the card. `item` puts that item's picture in front of it, and `color` is a "#rrggbb" for its words.
export type Line = { text: string, item: string?, color: string? }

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
	-- Under the lines, smaller: the keys for a part in hand.
	foot: string?,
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
-- The colours a variant's banner has: Sparkling cyan, Golden gold, Prismatic pink, Cosmic purple.
local VARIANT_COLORS: { [string]: string } =
	{ shiny = "#5fe8ff", golden = "#ffc93d", prismatic = "#ff6fd0", voidheart = "#b77bff" }

local function itemName(id: string): string
	local entry = (Strings.items :: any)[id]
	return if entry then entry.name else id
end

local function buildingName(id: string): string
	local entry = (Strings.buildings :: any)[id]
	return if entry then entry.name else id
end

-- "A", "A or B", "A, B or C".
local function either(names: { string }): string
	local text = names[1] or ""
	for i = 2, #names do
		local joiner = if i == #names then inspect["or"] else "{first}, {second}"
		text = Text.fill(joiner, { first = text, second = names[i] })
	end
	return text
end

-- How many of something a minute, for something that does it once every `ticks` at `speed` permille: whole numbers,
-- rounded down.
local function perMinute(count: number, ticks: number, speed: number): number
	return count * TICKS_PER_MINUTE * math.min(speed, MOST_SPEED) // (ticks * 1000)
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

-- What a machine uses and makes running one recipe.
local function recipeLines(recipe: Types.RecipeDef, tier: number, speed: number, lines: { Line })
	local def = Lookup.buildings[recipe.machine]
	local level = def.tiers[math.clamp(tier, 1, #def.tiers)]
	local ticks = recipe.ticks
	local times = level.speed or 1
	for _, input in recipe.inputs do
		table.insert(lines, {
			text = Text.fill(
				inspect.uses,
				{ count = perMinute(input.count * times, ticks, speed), item = itemName(input.item) }
			),
			item = input.item,
			color = nil,
		})
	end
	if recipe.weighted then
		table.insert(lines, {
			text = Text.fill(inspect.makesGems, { count = perMinute(times, ticks, speed) }),
			item = recipe.weighted[1].item,
			color = nil,
		})
	else
		for _, output in (recipe.outputs or {}) :: { { count: number, item: string } } do
			table.insert(lines, {
				text = Text.fill(
					inspect.makes,
					{ count = perMinute(output.count * times, ticks, speed), item = itemName(output.item) }
				),
				item = output.item,
				color = nil,
			})
		end
	end
end

-- What a building can make, when it hasn't made anything yet.
local function canMake(typeId: string, hasRecipe: ((string) -> boolean)?): Line?
	local names: { string } = {}
	local seen: { [string]: boolean } = {}
	for _, recipe in recipesOf(typeId, hasRecipe) do
		local made = if recipe.weighted then nil else (recipe.outputs or {})[1]
		local name = if made then itemName(made.item) else Strings.tags.gem
		if not seen[name] then
			seen[name] = true
			table.insert(names, name)
		end
	end
	if #names == 0 then
		return nil
	end
	return { text = Text.fill(inspect.canMake, { items = either(names) }), item = nil, color = nil }
end

-- The numbers that say what a building does, a minute.
local function numbers(info: Building, hasRecipe: ((string) -> boolean)?): { Line }
	local def = Lookup.buildings[info.typeId]
	local lines: { Line } = {}
	if def == nil then
		-- The Core.
		table.insert(lines, { text = inspect.sells, item = nil, color = nil })
		return lines
	end
	local level = def.tiers[math.clamp(info.tier, 1, #def.tiers)]
	if def.kind == "drill" then
		local period = level.period or 1
		if info.rich then
			period = (period + 1) // 2
		end
		local item = info.digs or "sunstone_ore"
		table.insert(lines, {
			text = Text.fill(inspect.digs, { count = perMinute(1, period, info.speed), item = itemName(item) }),
			item = item,
			color = nil,
		})
	elseif def.kind == "machine" then
		local recipe = if info.making then Lookup.recipes[info.making] else nil
		if recipe then
			table.insert(
				lines,
				{ text = Text.fill(inspect.making, { item = Facts.makes(recipe) }), item = nil, color = nil }
			)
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
		local fuels: { string } = {}
		for _, item in Content.items do
			if Content.fuels[item.id] then
				table.insert(fuels, item.id)
			end
		end
		for _, fuel in fuels do
			table.insert(lines, {
				text = Text.fill(
					inspect.burns,
					{ count = perMinute(1, Content.fuels[fuel], 1000), item = itemName(fuel) }
				),
				item = fuel,
				color = nil,
			})
		end
		table.insert(
			lines,
			{ text = Text.fill(inspect.boost, { percent = (level.boostPermille or 0) // 10 }), item = nil, color = nil }
		)
	elseif def.kind == "seller" then
		table.insert(lines, { text = inspect.sells, item = nil, color = nil })
		table.insert(lines, { text = inspect.countsForQuests, item = "trophy", color = "#ffd64a" })
	elseif level.speed then
		-- A belt, or anything else that carries items along a lane.
		table.insert(lines, {
			text = Text.fill(inspect.carries, { count = level.speed * TICKS_PER_MINUTE // Grid.SPACING }),
			item = nil,
			color = nil,
		})
	end
	return lines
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
		foot = nil,
	}
end

-- A part in hand: what it's for, where it goes, its numbers, and the keys for it.
function Facts.part(part: Part): Card
	local strings = (Strings.buildings :: any)[part.typeId] or {}
	local lines: { Line } = {}
	if strings.desc then
		table.insert(lines, { text = strings.desc, item = nil, color = nil })
	end
	if strings.how then
		table.insert(lines, { text = strings.how, item = nil, color = nil })
	end
	local info: Building = { typeId = part.typeId, tier = part.tier, speed = part.speed, making = nil }
	for _, line in numbers(info, part.hasRecipe) do
		table.insert(lines, line)
	end
	local keys = if part.typeId == "belt" then inspect.beltKeys else inspect.keys
	return {
		title = buildingName(part.typeId),
		tag = if part.asked then inspect.asked else inspect.unlocked,
		tagColor = if part.asked then "#ffd64a" else "#7dffb2",
		rarity = nil,
		icon = part.typeId,
		lines = lines,
		foot = (keys :: any)[part.input] or keys.mouse,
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
		table.insert(lines, { text = inspect.geode, item = nil, color = nil })
	elseif strings.desc then
		table.insert(lines, { text = strings.desc, item = nil, color = nil })
	end
	if def then
		local value = def.value * (if variant then variant.multiplier else 1)
		table.insert(lines, {
			text = Text.fill(inspect.sellsFor, { cash = NumberFormat.cash(value) }),
			item = nil,
			color = "#7dffb2",
		})
	end
	return {
		title = itemName(itemId),
		tag = tag,
		tagColor = tagColor,
		rarity = rarity,
		icon = itemId,
		lines = lines,
		foot = nil,
	}
end

-- An ore rock: what it gives, and whether it is rich.
function Facts.rock(itemId: string, rich: boolean): Card
	local lines: { Line } = { { text = inspect.rockDigs, item = nil, color = nil } }
	if rich then
		table.insert(lines, { text = inspect.rich, item = nil, color = "#ffd64a" })
	end
	return {
		title = itemName(itemId),
		tag = inspect.rock,
		tagColor = nil,
		rarity = nil,
		icon = itemId,
		lines = lines,
		foot = nil,
	}
end

return Facts
