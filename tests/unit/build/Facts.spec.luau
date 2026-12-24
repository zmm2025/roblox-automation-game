--!strict
-- What the inspect card says, and that its numbers are the simulation's.

local harness = require("../../harness")
local place = require("../../place")

local Content = place.load("src/shared/content/Content")
local Facts = place.load("src/client/build/Facts")
local Sim = place.load("src/shared/sim/Sim")
local Strings = place.load("src/shared/content/Strings")

local describe, it, expect = harness.describe, harness.it, harness.expect

local function texts(card: any): { string }
	local list = {}
	for _, line in card.lines do
		table.insert(list, line.text)
	end
	return list
end

local function has(card: any, text: string): boolean
	return table.find(texts(card), text) ~= nil
end

-- The number by a picture on the card, going in or coming out: nil when that picture isn't there.
local function rate(card: any, side: "inputs" | "outputs", icon: string): number?
	for _, line in card.lines do
		for _, one in (if line.flow then line.flow[side] else {}) :: { any } do
			if one.icon == icon then
				return one.count
			end
		end
	end
	return nil
end

-- How many lines of words a card has. A word before a line of pictures, such as "Makes", doesn't count.
local function wordLines(card: any): number
	local count = 0
	for _, line in card.lines do
		if line.flow == nil then
			count += 1
		end
	end
	return count
end

-- How many Sun Bars a Forge of a Level sells a minute, fed by enough Drills, measured by running the simulation.
local function measuredForge(tier: number): number
	local content = table.clone(Content)
	content.floors = table.clone(Content.floors)
	content.floors[1] = table.clone(Content.floors[1])
	local nodes = {}
	for i = 0, 3 do
		local node = table.clone(Content.floors[1].nodes[1])
		node.x, node.z, node.item, node.cycle, node.rich = i * 2, 0, "sunstone_ore", nil, nil
		table.insert(nodes, node)
	end
	content.floors[1].nodes = nodes
	local world = Sim.new(content)
	world:addPlot(1, 1)
	local commands: { any } = {}
	for i = 0, 3 do
		table.insert(commands, { kind = "Place", typeId = "drill", floor = 1, x = i * 2, z = 0, rot = 2, tier = 3 })
		table.insert(commands, { kind = "Place", typeId = "belt", floor = 1, x = i * 2, z = 2, rot = 1, tier = 3 })
		table.insert(commands, { kind = "Place", typeId = "belt", floor = 1, x = i * 2 + 1, z = 2, rot = 1, tier = 3 })
	end
	table.insert(commands, { kind = "Place", typeId = "forge", floor = 1, x = 8, z = 2, rot = 1, tier = tier })
	table.insert(commands, { kind = "Place", typeId = "belt", floor = 1, x = 10, z = 2, rot = 1, tier = 3 })
	table.insert(commands, { kind = "Place", typeId = "cash_portal", floor = 1, x = 11, z = 2, rot = 1 })
	for _, command in commands do
		world:apply(1, command)
	end
	local made = 0
	for tick = 1, 1800 do
		world:step()
		local stats = world:drainStats(1)
		if tick > 600 then
			for _, n in stats.soldCount.sunstone_bar or {} do
				made += n
			end
		end
	end
	-- Two minutes counted.
	return made // 2
end

describe("Facts.building", function()
	it("gives a machine's name, Level and real rates a minute", function()
		local card = Facts.building({ typeId = "forge", tier = 2, speed = 1000, making = "forge_sunstone_bar" })
		expect(card.title).toBe("Forge")
		expect(card.tag).toBe("Level 2")
		expect(rate(card, "inputs", "sunstone_ore")).toBe(120)
		expect(rate(card, "outputs", "sunstone_bar")).toBe(120)
		expect(card.lines[1].flow.outputs[1].text).toBe("120/min")
		expect(wordLines(card)).toBe(0)
	end)

	it("matches what the simulation does", function()
		for tier = 1, 2 do
			local card = Facts.building({ typeId = "forge", tier = tier, speed = 1000, making = "forge_sunstone_bar" })
			local said = rate(card, "outputs", "sunstone_bar") :: number
			local measured = measuredForge(tier)
			expect(math.abs(measured - said) <= 1).toBe(true)
		end
	end)

	it("counts both of a Crafter's inputs and the speed of the factory", function()
		local card = Facts.building({ typeId = "assembler", tier = 1, speed = 2000, making = "assemble_sun_prism" })
		expect(rate(card, "inputs", "prism_ore")).toBe(120)
		expect(rate(card, "inputs", "prism_lens")).toBe(120)
		expect(rate(card, "outputs", "sun_prism")).toBe(120)
	end)

	it("says what a machine can make before it has made anything", function()
		local card = Facts.building({ typeId = "cracker", tier = 1, speed = 1000 })
		expect(rate(card, "outputs", "gem_common")).toBe(60)
		expect(has(card, Strings.inspect.randomGems)).toBe(true)
		expect(rate(card, "inputs", "geode")).toBe(60)
		expect(wordLines(card)).toBe(1)
	end)

	it("gives a Drill's rate, halved on a rich rock", function()
		local plain = Facts.building({ typeId = "drill", tier = 1, speed = 1000, digs = "sunstone_ore" })
		expect(rate(plain, "outputs", "sunstone_ore")).toBe(30)
		local rich = Facts.building({ typeId = "drill", tier = 1, speed = 1000, digs = "sunstone_ore", rich = true })
		expect(rate(rich, "outputs", "sunstone_ore")).toBe(60)
	end)

	it("says a Sorter's and a Cargo Tube's Level and rate on one line, in brief", function()
		for _, typeId in { "sorter", "tube_in", "tube_out" } do
			local card = Facts.building({ typeId = typeId, tier = 1, speed = 1000 })
			-- All that its lines say.
			expect(#card.lines).toBe(1)
			local brief = Facts.brief(card)
			expect(brief.title).toBe(card.title)
			expect(brief.tag).toBe(`Level 1 · {(card.lines[1].flow :: any).outputs[1].text}`)
			expect(#brief.lines).toBe(0)
		end
	end)

	it("gives what a belt carries, a Generator burns and a seller does", function()
		expect(rate(Facts.building({ typeId = "belt", tier = 1, speed = 1000 }), "outputs", "belt")).toBe(120)
		expect(rate(Facts.building({ typeId = "belt", tier = 3, speed = 1000 }), "outputs", "belt")).toBe(480)
		local generator = Facts.building({ typeId = "generator", tier = 2, speed = 1000 })
		expect(rate(generator, "outputs", "power")).toBe(10)
		expect(rate(generator, "inputs", "magma_cell")).toBe(3)
		expect(has(Facts.building({ typeId = "core", tier = 1, speed = 1000 }), Strings.inspect.sells)).toBe(true)
		-- A Cash Portal's sales count for quests, as the Core's do: the second playtest asked at 48:56.
		local portal = Facts.building({ typeId = "cash_portal", tier = 1, speed = 1000 })
		expect(has(portal, Strings.inspect.countsForQuests)).toBe(true)
	end)
end)

describe("Facts.part", function()
	it("says what a part is for in one line, with its rates and keys in pictures", function()
		local card = Facts.part({ typeId = "forge", tier = 1, speed = 1000, asked = false, input = "mouse" })
		expect(card.title).toBe(Strings.buildings.forge.name)
		-- A part in hand is unlocked, so it has no tag saying so.
		expect(card.tag).toBe(nil)
		expect(has(card, Strings.buildings.forge.desc)).toBe(true)
		expect(wordLines(card)).toBe(1)
		-- Its first recipe's rates, as pictures with numbers.
		local recipe = card.lines[#card.lines].flow
		expect(recipe.inputs[1].count > 0).toBe(true)
		expect(recipe.outputs[1].count > 0).toBe(true)
		expect(card.keys[1].key).toBe(Strings.inspect.caps.r)
		expect(card.keys[1].icon).toBe("rotate")
	end)

	it("tells an order from an unlock, and gives each input its keys", function()
		local asked = Facts.part({ typeId = "belt", tier = 1, speed = 1000, asked = true, input = "touch" })
		expect(asked.tag).toBe(Strings.inspect.asked)
		expect(asked.keys[1].key).toBe(Strings.inspect.caps.drag)
		for _, input in { "mouse", "touch", "gamepad" } do
			expect(#Facts.keys("forge", input) > 0).toBe(true)
		end
	end)
end)

describe("Facts.item", function()
	it("tells a Geode from a gem, with the gem's rarity", function()
		local geode = Facts.item("geode", "none")
		expect(geode.tag).toBe(nil)
		expect(has(geode, Strings.inspect.geode)).toBe(true)
		local gem = Facts.item("gem_epic", "none")
		expect(gem.tag).toBe(`{Strings.rarities.epic} Gem`)
		expect(gem.rarity).toBe("epic")
	end)

	it("puts a variant first, and what it sells for", function()
		local card = Facts.item("sunstone_ore", "prismatic")
		expect(card.tag).toBe(Strings.variants.prismatic.name)
		expect(rate(card, "outputs", "coin")).toBe(1000)
		expect(card.lines[#card.lines].flow.outputs[1].text).toBe("$1K")
	end)
end)

describe("Facts.rock", function()
	it("says a rich rock digs faster", function()
		expect(Facts.rock("sunstone_ore", true).tag).toBe(Strings.inspect.rich)
		expect(Facts.rock("sunstone_ore", false).tag).toBe(Strings.inspect.rock)
		expect(Facts.rock("sunstone_ore", true).lines[1].flow.outputs[2].text).toBe(Strings.inspect.twice)
	end)
end)

describe("Facts.same", function()
	local function forge(tier: number, speed: number): any
		return Facts.building({ typeId = "forge", tier = tier, speed = speed, making = "forge_sunstone_bar" })
	end

	it("knows a card that was worked out again and says the same", function()
		expect(Facts.same(forge(2, 1000), forge(2, 1000))).toBe(true)
		expect(Facts.same(Facts.item("gem_epic", "none"), Facts.item("gem_epic", "none"))).toBe(true)
		expect(Facts.same(nil, nil)).toBe(true)
	end)

	it("tells cards apart by anything they say", function()
		expect(Facts.same(forge(2, 1000), forge(3, 1000))).toBe(false)
		-- Only a number in a line.
		expect(Facts.same(forge(2, 1000), forge(2, 2000))).toBe(false)
		-- Only something more on one of them.
		local tagged = forge(2, 1000)
		tagged.tagColor = "#ffd64a"
		expect(Facts.same(forge(2, 1000), tagged)).toBe(false)
		expect(Facts.same(tagged, forge(2, 1000))).toBe(false)
		expect(Facts.same(nil, forge(2, 1000))).toBe(false)
		expect(Facts.same(forge(2, 1000), nil)).toBe(false)
	end)
end)
