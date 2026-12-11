--!strict
-- Factories for SimDebug to build.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Grid = require(ReplicatedStorage.Shared.sim.Grid)
local Types = require(ReplicatedStorage.Shared.sim.Types)

type Layout = { Types.LayoutBuilding }

local N, E, S, W = 0, 1, 2, 3

local DebugLayouts: { [string]: Layout } = {}

local function put(layout: Layout, typeId: string, x: number, z: number, rot: number, tier: number?)
	table.insert(layout, { typeId = typeId, floor = 1, x = x, z = z, rot = rot, tier = tier })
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
	put(layout, "drill", 11, 5, N, 3)
	belts(layout, {
		{ 12, 4 },
		{ 0, 4 },
		{ 0, 3 },
		{ 22, 3 },
		{ 22, 2 },
		{ 0, 2 },
		{ 0, 1 },
		{ 22, 1 },
		{ 22, 0 },
		{ 23, 0 },
		{ 23, 21 },
		{ 13, 21 },
	}, S)
	put(layout, "drill", 4, 9, S, 3)
	put(layout, "drill", 18, 9, S, 3)
	belts(layout, { { 0, 11 }, { 21, 11 }, { 21, 12 }, { 0, 12 }, { 0, 13 }, { 21, 13 }, { 21, 14 }, { 0, 14 } }, S)
	belts(layout, { { 0, 15 }, { 0, 21 }, { 10, 21 } }, S)
	put(layout, "drill", 16, 16, N, 3)
	belts(layout, { { 17, 15 }, { 2, 15 }, { 2, 20 }, { 11, 20 }, { 11, 21 } }, S)
	DebugLayouts.load = layout
end

return DebugLayouts
