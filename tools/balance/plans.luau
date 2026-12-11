--!strict
-- What the simulated player builds, in order. Each layer has its own list. The first step that is unlocked is always the
-- next one, and the player saves up for it however long that takes. Once a layer opens, its list comes first, and what
-- is left of the ones above is only for when there is nothing in it to do.
--
-- To see the floors once built: node scripts/balance.mjs layouts

local Grid = require("../../src/shared/sim/Grid")

local N, E, S, W = 0, 1, 2, 3

-- One thing the player does.
export type Op =
	{ kind: "place", typeId: string, floor: number, x: number, z: number, rot: number }
	-- Draws a line of belts.
	| { kind: "belt", floor: number, cells: { { x: number, z: number, rot: number } } }
	-- Removes everything touching these cells.
	| { kind: "clear", floor: number, x0: number, z0: number, x1: number, z1: number }
	-- Upgrades the building on a cell.
	| { kind: "tier", floor: number, x: number, z: number, tier: number }
	-- Buys the next level of an upgrade.
	| { kind: "upgrade", id: string }

export type Step = {
	id: string,
	about: string,
	-- A Core Quest that must be done first, as layer and number.
	after: { number }?,
	-- Steps that must be done first.
	needs: { string }?,
	-- Only for a player who mines by hand.
	forMiners: boolean?,
	ops: { Op },
}

local function place(typeId: string, floor: number, x: number, z: number, rot: number): Op
	return { kind = "place", typeId = typeId, floor = floor, x = x, z = z, rot = rot }
end

-- A belt through corners, given as x, z, x, z and so on. The last cell sends items the way `last` says.
local function belt(floor: number, corners: { number }, last: number): Op
	local cells = {}
	local x, z = corners[1], corners[2]
	for i = 3, #corners, 2 do
		local toX, toZ = corners[i], corners[i + 1]
		local rot = if toX > x then E elseif toX < x then W elseif toZ < z then N else S
		while x ~= toX or z ~= toZ do
			table.insert(cells, { x = x, z = z, rot = rot })
			x += Grid.DX[rot + 1]
			z += Grid.DZ[rot + 1]
		end
	end
	table.insert(cells, { x = x, z = z, rot = last })
	return { kind = "belt", floor = floor, cells = cells }
end

local function clear(floor: number, x0: number, z0: number, x1: number?, z1: number?): Op
	return { kind = "clear", floor = floor, x0 = x0, z0 = z0, x1 = x1 or x0, z1 = z1 or z0 }
end

local function tier(floor: number, x: number, z: number, level: number): Op
	return { kind = "tier", floor = floor, x = x, z = z, tier = level }
end

local function upgrade(id: string): Op
	return { kind = "upgrade", id = id }
end

-- Plans[layer] is that layer's list.
local Plans: { { Step } } = {
	-- Sunstone Caves
	{
		{
			id = "1-drill-1",
			about = "Drill on the tutorial node, with a belt to the Core",
			ops = { place("drill", 1, 11, 17, S), belt(1, { 12, 19, 12, 21 }, S) },
		},
		{
			id = "1-drill-2",
			about = "Second Drill, joining the first one's belt from the side",
			needs = { "1-drill-1" },
			ops = { place("drill", 1, 6, 16, S), belt(1, { 7, 18, 7, 20, 11, 20 }, E) },
		},
		{
			id = "1-forge-1",
			about = "First Forge, in the way of both Drills",
			needs = { "1-drill-2" },
			ops = { clear(1, 11, 20, 12, 21), place("forge", 1, 11, 20, S) },
		},
		{
			id = "1-drill-3",
			about = "Third Drill, with a Forge of its own",
			ops = { place("drill", 1, 16, 16, S), place("forge", 1, 16, 18, S), belt(1, { 16, 20, 16, 22, 14, 22 }, W) },
		},
		{
			id = "1-forge-2",
			about = "Second Forge on the first belt, in series",
			needs = { "1-forge-1" },
			ops = { clear(1, 8, 20, 9, 20), place("forge", 1, 8, 19, E) },
		},
		{
			id = "1-rich",
			about = "Drill on the rich node, with a Forge on a long belt",
			ops = {
				place("drill", 1, 11, 5, E),
				belt(1, { 13, 6, 13, 9 }, S),
				place("forge", 1, 13, 10, S),
				belt(1, { 13, 12, 13, 21 }, S),
			},
		},
		{
			id = "1-rich-forge-2",
			about = "Second Forge on the rich node's belt",
			needs = { "1-rich" },
			ops = { clear(1, 13, 14, 13, 15), place("forge", 1, 13, 14, S) },
		},
		{
			id = "1-drill-4",
			about = "Fourth Drill and a Forge, joining the first belt",
			needs = { "1-forge-2" },
			ops = { place("drill", 1, 4, 9, S), place("forge", 1, 4, 11, S), belt(1, { 5, 13, 5, 20, 6, 20 }, E) },
		},
		{
			id = "1-drill-5",
			about = "Fifth Drill and a Forge, joining the third one's belt",
			needs = { "1-drill-3" },
			ops = { place("drill", 1, 18, 9, S), place("forge", 1, 18, 11, S), belt(1, { 18, 13, 18, 22, 17, 22 }, W) },
		},
		{
			id = "1-pickaxe",
			about = "Pickaxe Power 2",
			forMiners = true,
			ops = { upgrade("pickaxe_power") },
		},
		{
			id = "1-bag",
			about = "Bigger Bag 3",
			forMiners = true,
			needs = { "1-pickaxe" },
			ops = { upgrade("bigger_bag") },
		},
	},

	-- Glowcap Hollow
	{
		{
			id = "2-drill-1",
			about = "First Drill on layer 2, selling raw ore",
			ops = { place("drill", 2, 11, 16, S), belt(2, { 12, 18, 12, 21 }, S) },
		},
		{
			id = "2-rich",
			about = "Drill on the rich node, with a Forge",
			ops = {
				place("drill", 2, 11, 9, E),
				belt(2, { 13, 10 }, S),
				place("forge", 2, 13, 11, S),
				belt(2, { 13, 13, 13, 21 }, S),
			},
		},
		{
			id = "2-forge-1",
			about = "Forge for the first Drill",
			after = { 2, 1 },
			needs = { "2-drill-1" },
			ops = { clear(2, 12, 18, 12, 19), place("forge", 2, 11, 18, S) },
		},
		{
			id = "2-rich-forge-2",
			about = "Second Forge in series on the rich node's belt",
			needs = { "2-rich" },
			ops = { clear(2, 13, 13, 13, 14), place("forge", 2, 13, 13, S) },
		},
		{
			id = "2-drill-3",
			about = "Third Drill and a Forge",
			ops = { place("drill", 2, 17, 14, S), place("forge", 2, 17, 16, S), belt(2, { 17, 18, 17, 22, 14, 22 }, W) },
		},
		{
			id = "2-drill-4",
			about = "Fourth Drill and a Forge",
			ops = { place("drill", 2, 5, 14, S), place("forge", 2, 5, 16, S), belt(2, { 6, 18, 6, 22, 9, 22 }, E) },
		},
		{
			id = "2-cracker",
			about = "Geode Drill and a Geode Cracker",
			needs = { "2-drill-4" },
			ops = { place("drill", 2, 7, 3, S), place("cracker", 2, 7, 5, S), belt(2, { 8, 7, 9, 7, 9, 21 }, S) },
		},
		{
			id = "2-drill-5",
			about = "Fifth Drill and a Forge, joining the third one's belt",
			needs = { "2-drill-3" },
			ops = { place("drill", 2, 19, 6, S), place("forge", 2, 19, 8, S), belt(2, { 20, 10, 20, 22, 18, 22 }, W) },
		},
		{
			id = "2-drill-6",
			about = "Sixth Drill and a Forge, joining the fourth one's belt",
			needs = { "2-drill-4" },
			ops = { place("drill", 2, 3, 6, S), place("forge", 2, 3, 8, S), belt(2, { 4, 10, 4, 22, 5, 22 }, E) },
		},
		{
			id = "2-rich-mk2",
			about = "Mk 2 Drill on the rich node, and two more Forges",
			needs = { "2-rich-forge-2" },
			ops = {
				tier(2, 11, 9, 2),
				clear(2, 13, 15, 13, 18),
				place("forge", 2, 13, 15, S),
				place("forge", 2, 13, 17, S),
			},
		},
		{
			id = "2-portal",
			about = "Second geode Drill and Cracker, into a Cash Portal",
			ops = { place("drill", 2, 15, 3, S), place("cracker", 2, 15, 5, S), place("cash_portal", 2, 15, 7, S) },
		},
		{
			id = "2-drill-4-mk2",
			about = "Mk 2 for the fourth Drill, and a second Forge",
			needs = { "2-drill-4" },
			ops = { tier(2, 5, 14, 2), clear(2, 6, 18, 6, 19), place("forge", 2, 5, 18, S) },
		},
		{
			id = "2-drill-1-mk2",
			about = "Mk 2 for the first Drill, and a second Forge",
			needs = { "2-forge-1" },
			ops = { tier(2, 11, 16, 2), clear(2, 12, 20, 12, 21), place("forge", 2, 11, 20, S) },
		},
		{
			id = "2-drill-3-mk2",
			about = "Mk 2 for the third Drill, and a second Forge",
			needs = { "2-drill-3" },
			ops = { tier(2, 17, 14, 2), clear(2, 17, 18, 17, 19), place("forge", 2, 17, 18, S) },
		},
		{
			id = "2-drill-5-mk2",
			about = "Mk 2 for the fifth Drill, and a second Forge",
			needs = { "2-drill-5" },
			ops = { tier(2, 19, 6, 2), clear(2, 20, 10, 20, 11), place("forge", 2, 19, 10, S) },
		},
		{
			id = "2-drill-6-mk2",
			about = "Mk 2 for the sixth Drill, and a second Forge",
			needs = { "2-drill-6" },
			ops = { tier(2, 3, 6, 2), clear(2, 4, 10, 4, 11), place("forge", 2, 3, 10, S) },
		},
		{
			id = "2-pickaxe",
			about = "Pickaxe Power 3",
			forMiners = true,
			needs = { "1-pickaxe" },
			ops = { upgrade("pickaxe_power") },
		},
		{
			id = "2-bag",
			about = "Bigger Bag 4",
			forMiners = true,
			needs = { "1-bag" },
			ops = { upgrade("bigger_bag") },
		},
	},

	-- Prism Rift
	{
		{
			id = "3-drill-1",
			about = "First Drill on layer 3, selling raw ore",
			ops = { place("drill", 3, 11, 16, S), belt(3, { 12, 18, 12, 21 }, S) },
		},
		{
			id = "3-rich",
			about = "Drill on the rich node, with two Forges in series",
			ops = {
				place("drill", 3, 11, 3, S),
				place("forge", 3, 11, 5, S),
				place("forge", 3, 11, 7, S),
				belt(3, { 12, 9, 13, 9, 13, 21 }, S),
			},
		},
		{
			id = "3-forge-1",
			about = "Forge for the first Drill",
			after = { 3, 1 },
			needs = { "3-drill-1" },
			ops = { clear(3, 12, 18, 12, 19), place("forge", 3, 11, 18, S) },
		},
		{
			id = "3-drill-2",
			about = "Drill and a Forge, joining the rich node's belt",
			needs = { "3-rich" },
			ops = { place("drill", 3, 18, 15, S), place("forge", 3, 18, 17, S), belt(3, { 18, 19, 18, 20, 14, 20 }, W) },
		},
		{
			id = "3-drill-3",
			about = "Drill and a Forge on the left",
			ops = {
				place("drill", 3, 4, 15, S),
				place("forge", 3, 4, 17, S),
				belt(3, { 5, 19, 5, 20, 10, 20, 10, 21 }, S),
			},
		},
		{
			id = "3-drill-4",
			about = "Drill and a Forge, feeding the lantern Crafter",
			needs = { "3-drill-3" },
			ops = { place("drill", 3, 6, 6, S), place("forge", 3, 6, 8, S), belt(3, { 7, 10, 7, 19 }, S) },
		},
		{
			id = "3-drill-5",
			about = "Drill and a Forge, feeding the crown Crafter",
			needs = { "3-drill-2" },
			ops = { place("drill", 3, 16, 6, S), place("forge", 3, 16, 8, S), belt(3, { 17, 10, 17, 19 }, S) },
		},
		{
			id = "3-geode-1",
			about = "Geode Drill and Cracker, into a Cash Portal",
			ops = { place("drill", 3, 20, 10, S), place("cracker", 3, 20, 12, S), place("cash_portal", 3, 20, 14, S) },
		},
		{
			id = "3-crafter-1",
			about = "Crafter making Solar Crowns, with Sun Bars down two lifts from layer 1",
			needs = { "3-drill-2", "1-rich-forge-2" },
			ops = {
				clear(3, 14, 20, 16, 20),
				place("assembler", 3, 14, 20, W),
				belt(3, { 15, 19 }, S),
				place("lift", 2, 15, 18, S),
				clear(1, 13, 16, 13, 21),
				belt(1, { 13, 16, 15, 16 }, S),
				place("lift", 1, 15, 17, S),
			},
		},
		{
			id = "3-crafter-2",
			about = "Crafter making Prism Lanterns, with Glowglass split off to a lift on layer 2",
			needs = { "3-drill-3", "2-drill-4-mk2" },
			ops = {
				clear(3, 7, 20, 9, 20),
				place("assembler", 3, 7, 20, E),
				belt(3, { 9, 18, 9, 19 }, S),
				clear(2, 6, 20),
				place("splitter", 2, 6, 20, S),
				belt(2, { 7, 20, 7, 18 }, E),
				place("lift", 2, 8, 18, E),
			},
		},
		{
			id = "3-crafter-3",
			about = "Crafter on the rich node's belt making lanterns, with a lift of Glowglass",
			needs = { "3-rich", "2-rich-mk2" },
			ops = {
				clear(3, 12, 9, 13, 12),
				belt(3, { 12, 9 }, S),
				place("assembler", 3, 11, 10, S),
				belt(3, { 16, 16, 16, 11, 14, 11 }, W),
				belt(2, { 14, 19, 16, 19, 16, 18 }, N),
				place("lift", 2, 16, 17, N),
			},
		},
		{
			id = "3-geode-2",
			about = "Second geode Drill and Cracker, into a Cash Portal",
			ops = { place("drill", 3, 2, 10, S), place("cracker", 3, 2, 12, S), place("cash_portal", 3, 2, 14, S) },
		},
		{
			id = "3-crafter-4",
			about = "Second lantern Crafter in series on the rich node's belt, with all of layer 2's rich node's Glowglass",
			needs = { "3-crafter-3" },
			ops = {
				clear(3, 13, 13, 13, 15),
				place("assembler", 3, 11, 13, S),
				clear(2, 13, 19),
			},
		},
		{
			id = "3-crafter-1-lanterns",
			about = "Switch the crown Crafter to lanterns",
			after = { 3, 3 },
			needs = { "3-crafter-1", "3-crafter-3" },
			ops = {
				-- Sun Bars go back to the Core on layer 1.
				clear(1, 13, 16, 15, 17),
				belt(1, { 13, 16, 13, 21 }, S),
				-- Glowglass takes their place.
				clear(2, 15, 18, 15, 19),
				place("splitter", 2, 15, 19, E),
				place("lift", 2, 15, 18, N),
				-- Placing it again empties out the last bars, which would stop it.
				clear(3, 14, 20),
				place("assembler", 3, 14, 20, W),
				clear(3, 15, 19),
				belt(3, { 15, 17, 14, 17, 14, 19 }, S),
			},
		},
		{
			id = "3-rich-mk2",
			about = "Mk 2 for the rich node's Drill and Forges",
			needs = { "3-rich" },
			ops = { tier(3, 11, 3, 2), tier(3, 11, 5, 2), tier(3, 11, 7, 2) },
		},
		{
			id = "3-drill-1-mk2",
			about = "Mk 2 for the first Drill and its Forge",
			needs = { "3-forge-1" },
			ops = { tier(3, 11, 16, 2), tier(3, 11, 18, 2) },
		},
		{
			id = "3-drill-2-mk2",
			about = "Mk 2 for the second Drill and its Forge",
			needs = { "3-drill-2" },
			ops = { tier(3, 18, 15, 2), tier(3, 18, 17, 2) },
		},
		{
			id = "3-drill-3-mk2",
			about = "Mk 2 for the third Drill and its Forge",
			needs = { "3-drill-3" },
			ops = { tier(3, 4, 15, 2), tier(3, 4, 17, 2) },
		},
		{
			id = "3-drill-4-mk2",
			about = "Mk 2 for the fourth Drill and its Forge",
			needs = { "3-drill-4" },
			ops = { tier(3, 6, 6, 2), tier(3, 6, 8, 2) },
		},
		{
			id = "3-drill-5-mk2",
			about = "Mk 2 for the fifth Drill and its Forge",
			needs = { "3-drill-5" },
			ops = { tier(3, 16, 6, 2), tier(3, 16, 8, 2) },
		},
	},
}

return Plans
