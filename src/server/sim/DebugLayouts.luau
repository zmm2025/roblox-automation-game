--!strict
-- Factories for SimDebug to build.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Grid = require(ReplicatedStorage.Shared.sim.Grid)
local Settings = require(ReplicatedStorage.Shared.rules.Settings)
local Types = require(ReplicatedStorage.Shared.sim.Types)

type Layout = { Types.LayoutBuilding }

local N, E, S, W = 0, 1, 2, 3

local DebugLayouts: { [string]: Layout } = {}

local function put(
	layout: Layout,
	typeId: string,
	x: number,
	z: number,
	rot: number,
	tier: number?,
	floor: number?,
	config: number?
)
	table.insert(layout, { typeId = typeId, floor = floor or 1, x = x, z = z, rot = rot, tier = tier, config = config })
end

-- Belts from cell to cell, turning at each corner and leaving the last one in the direction `last`.
local function belts(layout: Layout, corners: { { number } }, last: number)
	for i = 1, #corners - 1 do
		local x, z = corners[i][1], corners[i][2]
		local toX, toZ = corners[i + 1][1], corners[i + 1][2]
		local rot = if toX > x then E elseif toX < x then W elseif toZ < z then N else S
		while x ~= toX or z ~= toZ do
			put(layout, "belt", x, z, rot)
			x += Grid.DX[rot + 1]
			z += Grid.DZ[rot + 1]
		end
	end
	local finish = corners[#corners]
	put(layout, "belt", finish[1], finish[2], last)
end

-- The first thing a player builds: a drill, three belts and the Core.
do
	local layout: Layout = {}
	put(layout, "drill", 11, 17, S)
	belts(layout, { { 12, 19 }, { 12, 21 } }, S)
	DebugLayouts.line = layout
end

-- Three drills, one of them through a Forge.
do
	local layout: Layout = {}
	put(layout, "drill", 11, 17, S)
	belts(layout, { { 12, 19 }, { 12, 21 } }, S)
	put(layout, "drill", 6, 16, E)
	belts(layout, { { 8, 16 }, { 10, 16 }, { 10, 21 } }, S)
	put(layout, "drill", 16, 16, S)
	put(layout, "forge", 16, 18, S)
	belts(layout, { { 17, 20 }, { 13, 20 }, { 13, 21 } }, S)
	DebugLayouts.starter = layout
end

-- About 260 buildings and 500 items, for measuring.
do
	local layout: Layout = {}
	put(layout, "drill", 12, 4, N, 3)
	belts(layout, {
		{ 13, 3 },
		{ 3, 3 },
		{ 3, 2 },
		{ 22, 2 },
		{ 22, 1 },
		{ 0, 1 },
		{ 0, 0 },
		{ 23, 0 },
		{ 23, 21 },
		{ 13, 21 },
	}, S)
	put(layout, "drill", 3, 10, S, 3)
	put(layout, "drill", 19, 7, S, 3)
	belts(layout, { { 19, 9 }, { 19, 11 } }, S)
	belts(layout, { { 21, 12 }, { 0, 12 }, { 0, 13 }, { 21, 13 }, { 21, 14 }, { 0, 14 } }, S)
	belts(layout, { { 0, 15 }, { 0, 21 }, { 10, 21 } }, S)
	put(layout, "drill", 16, 16, N, 3)
	belts(layout, { { 17, 15 }, { 2, 15 }, { 2, 20 }, { 11, 20 }, { 11, 21 } }, S)
	DebugLayouts.load = layout
end

-- Layers 4 to 6. Each of these starts at the mixed vein in front of floor 5's Core, so only one fits at a time.

-- Seven Generators at Mk 3 in a row, each fed Bolt Crystals by a Splitter on the belt above it. A Sorter takes the
-- Bolt Crystals out of a Mk 3 drill's mixed vein, and sends the Voltite to the Core. They reach the most power in about
-- 50 s, and the Bolt Crystals they have no room for go on to the Core.
do
	local layout: Layout = {}
	put(layout, "drill", 3, 10, S, 3, 5)
	for z = 12, 14 do
		put(layout, "belt", 4, z, S, nil, 5)
	end
	-- Voltite goes straight on to the Core, and the Bolt Crystals aside to the Generators.
	put(layout, "sorter", 4, 15, S, nil, 5, Settings.filterConfig("voltite_ore"))
	for z = 16, 20 do
		put(layout, "belt", 4, z, S, nil, 5)
	end
	for x = 4, 9 do
		put(layout, "belt", x, 21, E, nil, 5)
	end
	put(layout, "belt", 10, 21, S, nil, 5)
	for k = 0, 6 do
		put(layout, "splitter", 5 + 2 * k, 15, E, nil, 5)
		put(layout, "belt", 6 + 2 * k, 15, E, nil, 5)
		put(layout, "generator", 5 + 2 * k, 16, E, 3, 5)
	end
	put(layout, "belt", 19, 15, S, nil, 5)
	for z = 16, 20 do
		put(layout, "belt", 19, z, S, nil, 5)
	end
	for x = 19, 14, -1 do
		put(layout, "belt", x, 21, W, nil, 5)
	end
	put(layout, "belt", 13, 21, S, nil, 5)
	DebugLayouts.power = layout
end

-- A Sorter that sends Bolt Crystals to a Splitter beside a Generator, and the Voltite round it to the Core. Whatever
-- the Generator has no room for goes on to the Core too. With the filter changed to Voltite, the Generator gets none
-- and goes cold.
do
	local layout: Layout = {}
	put(layout, "drill", 11, 13, S, nil, 5)
	put(layout, "belt", 12, 15, S, nil, 5)
	put(layout, "belt", 12, 16, S, nil, 5)
	put(layout, "belt", 12, 17, S, nil, 5)
	put(layout, "sorter", 12, 18, S, nil, 5, Settings.filterConfig("bolt_crystal"))
	put(layout, "splitter", 12, 19, S, nil, 5)
	put(layout, "belt", 12, 20, S, nil, 5)
	put(layout, "belt", 12, 21, S, nil, 5)
	put(layout, "generator", 10, 19, S, nil, 5)
	for z = 18, 21 do
		put(layout, "belt", 13, z, S, nil, 5)
	end
	DebugLayouts.sorter = layout
end

-- A drill on floor 5 into a Tube Launcher, whose items come out of a Catcher of the same colour on floor 6 and go
-- to its Core. A second pair on another colour does the same from the other side.
do
	local layout: Layout = {}
	put(layout, "drill", 11, 13, S, nil, 5)
	put(layout, "belt", 12, 15, S, nil, 5)
	put(layout, "belt", 12, 16, S, nil, 5)
	put(layout, "tube_in", 12, 17, S, nil, 5, 3)
	put(layout, "tube_out", 12, 19, S, nil, 6, 3)
	put(layout, "belt", 12, 20, S, nil, 6)
	put(layout, "belt", 12, 21, S, nil, 6)
	put(layout, "drill", 19, 10, S, nil, 5)
	put(layout, "tube_in", 20, 12, S, nil, 5, 6)
	put(layout, "tube_out", 13, 19, S, nil, 6, 6)
	put(layout, "belt", 13, 20, S, nil, 6)
	put(layout, "belt", 13, 21, S, nil, 6)
	DebugLayouts.tubes = layout
end

-- A Crafter that makes Volt Coils two at a time from a mixed vein, once the boosted recipe is unlocked. A Sorter sends
-- it the Bolt Crystals, and a Splitter as much Voltite as it takes; the rest of the Voltite goes on to the Core. Until
-- the recipe is unlocked the Crafter can't use Bolt Crystals, and says so.
do
	local layout: Layout = {}
	put(layout, "drill", 11, 13, S, nil, 5)
	put(layout, "belt", 12, 15, S, nil, 5)
	put(layout, "belt", 12, 16, S, nil, 5)
	put(layout, "belt", 12, 17, S, nil, 5)
	put(layout, "sorter", 12, 18, S, nil, 5, Settings.filterConfig("bolt_crystal"))
	put(layout, "assembler", 11, 19, S, nil, 5)
	put(layout, "belt", 11, 18, W, nil, 5)
	put(layout, "belt", 10, 18, S, nil, 5)
	put(layout, "splitter", 10, 19, S, nil, 5)
	put(layout, "belt", 10, 20, S, nil, 5)
	put(layout, "belt", 10, 21, S, nil, 5)
	DebugLayouts.boost = layout
end

return DebugLayouts
