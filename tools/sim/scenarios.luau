--!strict
-- Factories for the benchmark and the renderer.

local Content = require("../../src/shared/content/Content")
local Grid = require("../../src/shared/sim/Grid")
local Types = require("../../src/shared/sim/Types")

local N, E, S, W = 0, 1, 2, 3

type Layout = { Types.LayoutBuilding }

export type Scenario = {
	about: string,
	content: Types.Content,
	floors: number,
	layout: Layout,
}

local scenarios: { [string]: Scenario } = {}

local function put(layout: Layout, typeId: string, floor: number, x: number, z: number, rot: number, tier: number?)
	table.insert(layout, { typeId = typeId, floor = floor, x = x, z = z, rot = rot, tier = tier })
end

-- A run of belts from one cell to another in the same row or column.
local function belts(
	layout: Layout,
	floor: number,
	fromX: number,
	fromZ: number,
	toX: number,
	toZ: number,
	tier: number?
)
	local rot = if toX > fromX then E elseif toX < fromX then W elseif toZ < fromZ then N else S
	local x, z = fromX, fromZ
	put(layout, "belt", floor, x, z, rot, tier)
	while x ~= toX or z ~= toZ do
		x += Grid.DX[rot + 1]
		z += Grid.DZ[rot + 1]
		put(layout, "belt", floor, x, z, rot, tier)
	end
end

-- The game's content on floors with an ore node at the start of every other row.
local function rowContent(floors: number): Types.Content
	local list: { Types.FloorDef } = {}
	for floor = 1, floors do
		local nodes: { Types.NodeDef } = {}
		for z = 0, 20, 2 do
			table.insert(nodes, { x = 0, z = z, item = "sunstone_ore" })
		end
		list[floor] = { nodes = nodes, blocked = {} }
	end
	local content: Types.Content = table.clone(Content) :: any
	content.floors = list
	return content
end

-- 500 buildings holding about 3,000 items, all moving. A belt only holds 2, so most of it is lifts, which hold 10.
do
	local layout: Layout = {}
	local function liftRow(floor: number, z: number)
		put(layout, "drill", floor, 0, z, E, 3)
		for x = 2, 21 do
			local down = x % 2 == 0
			table.insert(layout, {
				typeId = "lift",
				floor = if down then floor else floor + 1,
				x = x,
				z = z,
				rot = E,
				config = if down then 0 else 1,
			})
		end
		put(layout, "cash_portal", floor, 22, z, N)
	end
	for z = 0, 20, 2 do
		liftRow(1, z)
	end
	liftRow(3, 0)
	liftRow(3, 2)
	for z = 0, 18, 2 do
		put(layout, "drill", 5, 0, z, E, 3)
		belts(layout, 5, 2, z, 9, z)
		put(layout, "forge", 5, 10, z, E, 3)
		belts(layout, 5, 12, z, 21, z)
		put(layout, "cash_portal", 5, 22, z, N)
	end
	belts(layout, 5, 2, 20, 5, 20)
	scenarios.full = {
		about = "500 buildings, mostly lifts and belts, with every lane full and moving",
		content = rowContent(5),
		floors = 5,
		layout = layout,
	}
end

-- As many items on plain belts.
do
	local layout: Layout = {}
	for floor = 1, 7 do
		for z = 0, 20, 2 do
			put(layout, "drill", floor, 0, z, E, 3)
			belts(layout, floor, 2, z, 21, z)
			put(layout, "cash_portal", floor, 22, z, N)
		end
	end
	scenarios.belts = {
		about = "Seven floors of full belts",
		content = rowContent(7),
		floors = 7,
		layout = layout,
	}
end

-- The same 500 buildings with nowhere to sell, so everything backs up.
do
	local layout: Layout = {}
	for _, entry in scenarios.full.layout do
		if entry.typeId ~= "cash_portal" then
			table.insert(layout, entry)
		end
	end
	scenarios.blocked = {
		about = "The full scenario with no way out, so every lane and machine is stuck",
		content = scenarios.full.content,
		floors = 5,
		layout = layout,
	}
end

-- Layer 1 as a new player builds it.
do
	local layout: Layout = {}
	put(layout, "drill", 1, 11, 17, S)
	belts(layout, 1, 12, 19, 12, 21)
	put(layout, "drill", 1, 6, 16, E)
	belts(layout, 1, 8, 16, 9, 16)
	belts(layout, 1, 10, 16, 10, 21)
	put(layout, "drill", 1, 16, 16, S)
	put(layout, "forge", 1, 16, 18, S)
	belts(layout, 1, 17, 20, 14, 20)
	belts(layout, 1, 13, 20, 13, 21)
	scenarios.starter = {
		about = "A layer 1 starter plot: three drills, one through a Forge",
		content = Content,
		floors = 1,
		layout = layout,
	}
end

-- Layer 3, with prism lenses made on the spot, glowglass coming down from layer 2, and gems crossing a belt of ore.
do
	local layout: Layout = {}
	-- Prism ore is split between three Forges. They can't keep up, so the belt backs up to the Drill.
	put(layout, "drill", 3, 11, 3, S, 2)
	belts(layout, 3, 12, 5, 12, 5)
	put(layout, "splitter", 3, 12, 6, S)
	put(layout, "forge", 3, 12, 7, S)
	put(layout, "belt", 3, 13, 6, E)
	belts(layout, 3, 14, 6, 14, 7)
	put(layout, "forge", 3, 14, 8, S)
	put(layout, "belt", 3, 11, 6, W)
	put(layout, "belt", 3, 10, 6, S)
	put(layout, "forge", 3, 9, 7, S)

	-- Their lenses merge on the way to the Assembler.
	belts(layout, 3, 13, 9, 13, 12)
	put(layout, "belt", 3, 10, 9, S)
	belts(layout, 3, 10, 10, 12, 10)
	belts(layout, 3, 15, 10, 14, 10)
	put(layout, "assembler", 3, 12, 13, S)
	belts(layout, 3, 13, 16, 13, 21)

	-- Glowglass from layer 2.
	put(layout, "drill", 2, 17, 14, S)
	put(layout, "forge", 2, 18, 16, S)
	put(layout, "belt", 2, 19, 18, W)
	put(layout, "lift", 2, 18, 18, W)
	belts(layout, 3, 17, 18, 17, 15)
	belts(layout, 3, 17, 14, 15, 14)

	-- Gems, going under a bridge that carries ore to the Core.
	put(layout, "drill", 3, 2, 10, E)
	belts(layout, 3, 4, 10, 5, 10)
	put(layout, "cracker", 3, 6, 10, E)
	belts(layout, 3, 8, 10, 8, 14)
	put(layout, "bridge", 3, 8, 15, S)
	belts(layout, 3, 8, 16, 8, 21)
	belts(layout, 3, 8, 22, 9, 22)
	put(layout, "drill", 3, 4, 15, E)
	belts(layout, 3, 6, 15, 7, 15)
	put(layout, "belt", 3, 9, 15, E)
	belts(layout, 3, 10, 15, 10, 21)
	put(layout, "drill", 3, 11, 16, S, 2)
	belts(layout, 3, 12, 18, 12, 21)

	-- Geodes cracked on the way to the Core.
	put(layout, "drill", 3, 20, 10, W)
	put(layout, "belt", 3, 19, 11, W)
	put(layout, "cracker", 3, 17, 11, S)
	belts(layout, 3, 18, 13, 20, 13)
	belts(layout, 3, 21, 13, 21, 21)
	belts(layout, 3, 21, 22, 14, 22)
	scenarios.busy = {
		about = "Layer 3 with a splitter, machines, a lift and a bridge",
		content = Content,
		floors = 3,
		layout = layout,
	}
end

-- The game's content on one floor with drills along a belt, which runs south to row 9.
local function column(layout: Layout, drills: { { item: string, tier: number? } }, tier: number): Types.Content
	local nodes: { Types.NodeDef } = {}
	belts(layout, 1, 12, 2, 12, 9, tier)
	for index, drill in drills do
		local left = index % 2 == 1
		local x, z = if left then 10 else 13, 2 + (index - 1) // 2 * 3
		table.insert(nodes, { x = x, z = z, item = drill.item })
		put(layout, "drill", 1, x, z, if left then E else W, drill.tier)
	end
	local content: Types.Content = table.clone(Content) :: any
	content.floors = { { nodes = nodes, blocked = {} } }
	return content
end

do
	local layout: Layout = {}
	local ore = { item = "sunstone_ore" }
	local content = column(layout, { ore, ore, ore, ore }, 1)
	put(layout, "splitter", 1, 12, 10, S)
	put(layout, "forge", 1, 12, 11, S)
	belts(layout, 1, 12, 13, 12, 21)
	put(layout, "belt", 1, 11, 10, W)
	put(layout, "belt", 1, 10, 10, S)
	put(layout, "forge", 1, 9, 11, S)
	belts(layout, 1, 10, 13, 10, 21)
	scenarios.forges = {
		about = "Two Forges behind a Splitter, with ore for four",
		content = content,
		floors = 1,
		layout = layout,
	}
end

-- The nodes give finished parts, to keep it small.
do
	local layout: Layout = {}
	local bar, lens = "sunstone_bar", "prism_lens"
	local content =
		column(layout, { { item = bar, tier = 2 }, { item = bar, tier = 2 }, { item = bar }, { item = lens } }, 2)
	put(layout, "assembler", 1, 11, 10, S)
	belts(layout, 1, 12, 13, 12, 21, 2)
	scenarios.crafter = {
		about = "A Crafter on a belt with five bars for every lens, so it waits on lenses",
		content = content,
		floors = 1,
		layout = layout,
	}
end

-- The game's content, with other nodes on its first floor.
local function withNodes(nodes: { Types.NodeDef }): Types.Content
	local content: Types.Content = table.clone(Content) :: any
	content.floors = { { nodes = nodes, blocked = {} } }
	return content
end

do
	local layout: Layout = {}
	-- A Crafter's Magma Cells go from one Generator to the next, and what they don't need is sold.
	put(layout, "drill", 1, 2, 5, E, 2)
	put(layout, "assembler", 1, 4, 4, E)
	put(layout, "belt", 1, 7, 4, S)
	put(layout, "belt", 1, 7, 6, N)
	put(layout, "belt", 1, 7, 5, E)
	for tier = 1, 3 do
		local x = 5 + 3 * tier
		put(layout, "generator", 1, x, 5, E, tier)
		put(layout, "belt", 1, x + 2, 5, E)
		put(layout, "belt", 1, x + 2, 6, N)
	end
	belts(layout, 1, 17, 5, 18, 5)
	belts(layout, 1, 19, 5, 19, 21)
	belts(layout, 1, 19, 22, 14, 22)
	-- What they speed up.
	local nodes: { Types.NodeDef } = { { x = 2, z = 5, item = "ember_ore" } }
	for row, item in { "sunstone_ore", "sporeglass_ore", "prism_ore" } do
		local z = 5 + 4 * row
		table.insert(nodes, { x = 2, z = z, item = item })
		put(layout, "drill", 1, 2, z, E)
		put(layout, "forge", 1, 4, z, E)
		put(layout, "belt", 1, 6, z + 1, N)
		belts(layout, 1, 6, z, 9, z)
	end
	belts(layout, 1, 10, 9, 10, 21)
	scenarios.power = {
		about = "Three Generators in a row, one of each Mk, on Magma Cells",
		content = withNodes(nodes),
		floors = 1,
		layout = layout,
	}
end

do
	local layout: Layout = {}
	local function tube(typeId: string, x: number, z: number, rot: number, channel: number)
		table.insert(layout, { typeId = typeId, floor = 1, x = x, z = z, rot = rot, tier = 2, config = channel })
	end
	-- Two Launchers share the first channel with two Catchers.
	for z = 3, 7, 4 do
		put(layout, "drill", 1, 2, z, E, 2)
		belts(layout, 1, 4, z, 7, z, 2)
		tube("tube_in", 8, z, E, 1)
		tube("tube_out", 15, z, E, 1)
		belts(layout, 1, 16, z, 18, z, 2)
	end
	belts(layout, 1, 19, 3, 19, 22, 2)
	belts(layout, 1, 19, 23, 14, 23, 2)
	-- The second channel goes straight to the Core.
	put(layout, "drill", 1, 2, 13, E, 2)
	belts(layout, 1, 4, 13, 7, 13, 2)
	tube("tube_in", 8, 13, E, 2)
	tube("tube_out", 12, 17, S, 2)
	belts(layout, 1, 12, 18, 12, 21, 2)
	scenarios.tubes = {
		about = "Cargo Tubes: two Launchers and two Catchers on one channel, and a pair on another",
		content = withNodes({
			{ x = 2, z = 3, item = "ember_ingot" },
			{ x = 2, z = 7, item = "glow_lantern" },
			{ x = 2, z = 13, item = "prism_lens" },
		}),
		floors = 1,
		layout = layout,
	}
end

-- Layer 5's mixed veins, with the Bolt Crystals sorted from the ore.
do
	local layout: Layout = {}
	put(layout, "drill", 5, 11, 7, S, 2)
	put(layout, "belt", 5, 11, 9, E, 2)
	put(layout, "belt", 5, 12, 9, S, 2)
	table.insert(layout, {
		typeId = "sorter",
		floor = 5,
		x = 12,
		z = 10,
		rot = S,
		tier = 2,
		filter = "bolt_crystal",
	})
	-- The ore goes to a Forge on each side.
	put(layout, "belt", 5, 11, 10, W, 2)
	put(layout, "belt", 5, 10, 10, S, 2)
	put(layout, "forge", 5, 9, 11, S, 2)
	put(layout, "belt", 5, 9, 13, E, 2)
	belts(layout, 5, 10, 13, 10, 21, 2)
	put(layout, "belt", 5, 13, 10, E, 2)
	put(layout, "belt", 5, 14, 10, S, 2)
	put(layout, "forge", 5, 14, 11, S, 2)
	put(layout, "belt", 5, 15, 13, W, 2)
	belts(layout, 5, 14, 13, 14, 21, 2)
	put(layout, "belt", 5, 14, 22, W, 2)
	-- The crystals run a Generator.
	put(layout, "belt", 5, 12, 11, S, 2)
	put(layout, "generator", 5, 12, 12, S)
	put(layout, "belt", 5, 12, 14, E, 2)
	belts(layout, 5, 13, 14, 13, 21, 2)
	scenarios.vein = {
		about = "Layer 5's mixed vein, with a Sorter sending Bolt Crystals to a Generator",
		content = Content,
		floors = 5,
		layout = layout,
	}
end

return scenarios
