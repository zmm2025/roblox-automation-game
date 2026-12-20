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
		expect(has(card, "Making Sun Bar")).toBe(true)
		expect(has(card, "Uses 120 Sunstone a min")).toBe(true)
		expect(has(card, "Makes 120 Sun Bar a min")).toBe(true)
	end)

	it("matches what the simulation does", function()
		for tier = 1, 2 do
			local card = Facts.building({ typeId = "forge", tier = tier, speed = 1000, making = "forge_sunstone_bar" })
			local said = 0
			for _, text in texts(card) do
				local count = string.match(text, "^Makes (%d+)")
				if count then
					said = tonumber(count) :: number
				end
			end
			local measured = measuredForge(tier)
			expect(math.abs(measured - said) <= 1).toBe(true)
		end
	end)

	it("counts both of a Crafter's inputs and the speed of the factory", function()
		local card = Facts.building({ typeId = "assembler", tier = 1, speed = 2000, making = "assemble_sun_prism" })
		expect(has(card, `Uses 120 {Strings.items.prism_ore.name} a min`)).toBe(true)
		expect(has(card, `Uses 120 {Strings.items.prism_lens.name} a min`)).toBe(true)
		expect(has(card, `Makes 120 {Strings.items.sun_prism.name} a min`)).toBe(true)
	end)

	it("says what a machine can make before it has made anything", function()
		local card = Facts.building({ typeId = "cracker", tier = 1, speed = 1000 })
		expect(has(card, "Makes 60 random Gems a min")).toBe(true)
		expect(has(card, "Uses 60 Geode a min")).toBe(true)
	end)

	it("gives a Drill's rate, halved on a rich rock", function()
		local plain = Facts.building({ typeId = "drill", tier = 1, speed = 1000, digs = "sunstone_ore" })
		expect(has(plain, "Digs 30 Sunstone a min")).toBe(true)
		local rich = Facts.building({ typeId = "drill", tier = 1, speed = 1000, digs = "sunstone_ore", rich = true })
		expect(has(rich, "Digs 60 Sunstone a min")).toBe(true)
	end)

	it("gives what a belt carries, a Generator burns and a seller does", function()
		expect(has(Facts.building({ typeId = "belt", tier = 1, speed = 1000 }), "Carries 120 items a min")).toBe(true)
		expect(has(Facts.building({ typeId = "belt", tier = 3, speed = 1000 }), "Carries 480 items a min")).toBe(true)
		local generator = Facts.building({ typeId = "generator", tier = 2, speed = 1000 })
		expect(has(generator, "Speeds up your factory +10%")).toBe(true)
		expect(has(generator, `Burns 3 {Strings.items.magma_cell.name} a min`)).toBe(true)
		expect(has(Facts.building({ typeId = "core", tier = 1, speed = 1000 }), Strings.inspect.sells)).toBe(true)
	end)
end)

describe("Facts.part", function()
	it("says what a part is for, where it goes, and its keys", function()
		local card = Facts.part({ typeId = "cash_portal", tier = 1, speed = 1000, asked = false, input = "mouse" })
		expect(card.title).toBe(Strings.buildings.cash_portal.name)
		expect(card.tag).toBe(Strings.inspect.unlocked)
		expect(has(card, Strings.buildings.cash_portal.desc)).toBe(true)
		expect(has(card, Strings.buildings.cash_portal.how)).toBe(true)
		-- Its sales count for quests, as the Core's do: the second playtest asked at 48:56.
		expect(has(card, Strings.inspect.countsForQuests)).toBe(true)
		expect(card.foot).toBe(Strings.inspect.keys.mouse)
	end)

	it("tells an order from an unlock, and gives each input its keys", function()
		local asked = Facts.part({ typeId = "belt", tier = 1, speed = 1000, asked = true, input = "touch" })
		expect(asked.tag).toBe(Strings.inspect.asked)
		expect(asked.foot).toBe(Strings.inspect.beltKeys.touch)
	end)

	it("has a placement line for every building", function()
		for _, def in Content.buildings do
			expect(type((Strings.buildings :: any)[def.id].how)).toBe("string")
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
		expect(has(card, "Worth $1K")).toBe(true)
	end)
end)

describe("Facts.rock", function()
	it("says a rich rock digs faster", function()
		expect(has(Facts.rock("sunstone_ore", true), Strings.inspect.rich)).toBe(true)
		expect(has(Facts.rock("sunstone_ore", false), Strings.inspect.rich)).toBe(false)
	end)
end)
