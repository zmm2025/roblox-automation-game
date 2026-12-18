--!strict
-- What the simulated player builds, in order. Each layer has its own list. The first step that is unlocked is always the
-- next one, and the player saves up for it however long that takes. Once a layer opens, its list comes first, and what
-- is left of the ones above is only for when there is nothing in it to do. The upgrades bought for the whole plot aren't
-- here: the player weighs those up as they go.
--
-- To see the floors once built: node scripts/balance.mjs layouts

local Grid = require("../../src/shared/sim/Grid")

local N, E, S, W = 0, 1, 2, 3

-- One thing the player does.
export type Op =
	{
		kind: "place",
		typeId: string,
		floor: number,
		x: number,
		z: number,
		rot: number,
		filter: string?,
		config: number?,
	}
	-- Draws a line of belts.
	| { kind: "belt", floor: number, cells: { { x: number, z: number, rot: number } } }
	-- Removes everything touching these cells.
	| { kind: "clear", floor: number, x0: number, z0: number, x1: number, z1: number }
	-- Upgrades the building on a cell.
	| { kind: "tier", floor: number, x: number, z: number, tier: number }

export type Step = {
	id: string,
	about: string,
	-- A Core Quest that must be done first, as layer and number.
	after: { number }?,
	-- Only after a Recore, or only just before one.
	recore: ("after" | "before")?,
	-- Steps that must be done first.
	needs: { string }?,
	ops: { Op },
}

-- `filter` is what a Sorter sends straight on.
local function place(typeId: string, floor: number, x: number, z: number, rot: number, filter: string?): Op
	return { kind = "place", typeId = typeId, floor = floor, x = x, z = z, rot = rot, filter = filter }
end

-- One end of a Cargo Tube, on one of its channels.
local function tube(typeId: string, channel: number, floor: number, x: number, z: number, rot: number): Op
	return { kind = "place", typeId = typeId, floor = floor, x = x, z = z, rot = rot, config = channel }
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

local function splice(list: { Step }, more: { Step })
	for _, step in more do
		table.insert(list, step)
	end
end

-- A step that upgrades one building.
local function mk(level: number, id: string, what: string, floor: number, x: number, z: number, ...: string): Step
	return {
		id = `{id}-mk{level}`,
		about = `Mk {level} for the {what}`,
		needs = { ... },
		ops = { tier(floor, x, z, level) },
	}
end

-- A drill, the belt that takes its ore away and the forge along that, for the deeper layers.
type Line = {
	id: string,
	what: string,
	-- x, z and which way it faces.
	drill: { number },
	belt: { number },
	last: number,
	-- Where its forge goes, if it has one.
	forge: { number }?,
	-- Whether the forge gets as much ore as two drills dig, so that it needs each Mk as soon as they do.
	busy: boolean?,
	needs: { string }?,
	-- On a vein that gives more than one thing: a Sorter in front of the drill that sends the ore straight on, to the
	-- forge, at x, z and facing. A forge can't use anything else.
	sort: { at: { number }, ore: string }?,
	-- What else goes with the drill, such as what takes away what the Sorter sends aside.
	extra: { Op }?,
}

-- The step that places a line's drill and belt.
local function drillStep(floor: number, from: Line): Step
	local ops = { place("drill", floor, from.drill[1], from.drill[2], from.drill[3]) }
	local sort = from.sort
	if sort then
		table.insert(ops, place("sorter", floor, sort.at[1], sort.at[2], sort.at[3], sort.ore))
	end
	local extra = from.extra or {}
	table.move(extra, 1, #extra, #ops + 1, ops)
	table.insert(ops, belt(floor, from.belt, from.last))
	return {
		id = `{floor}-{from.id}`,
		about = `Drill on the {from.what} node on layer {floor}`,
		needs = from.needs,
		ops = ops,
	}
end

-- The step that puts a forge in the way of a line's belt.
local function forgeStep(floor: number, from: Line, after: { number }?): Step
	local at = from.forge :: { number }
	local x, z, rot = at[1], at[2], at[3]
	return {
		id = `{floor}-{from.id}-forge`,
		about = `Forge for the {from.what} node on layer {floor}`,
		after = after,
		needs = { `{floor}-{from.id}` },
		ops = { clear(floor, x, z, x + 1, z + 1), place("forge", floor, x, z, rot) },
	}
end

-- The steps that upgrade a line's drill, and its forge so that it keeps up.
local function lineTier(floor: number, from: Line, level: number): { Step }
	local function earlier(id: string, reached: number): string
		return if reached == 1 then id else `{id}-mk{reached}`
	end
	local id = `{floor}-{from.id}`
	local list: { Step } = {
		{
			id = `{id}-mk{level}`,
			about = `Mk {level} for the {from.what} Drill on layer {floor}`,
			needs = { earlier(id, level - 1) },
			ops = { tier(floor, from.drill[1], from.drill[2], level) },
		},
	}
	local at = from.forge
	local needed = if from.busy then level else level - 1
	if at and needed > 1 then
		local forge = `{id}-forge`
		local what = `{from.what} Forge on layer {floor}`
		table.insert(list, 1, mk(needed, forge, what, floor, at[1], at[2], earlier(forge, needed - 1)))
	end
	return list
end

-- A geode node with a cracker and a portal of its own, in a row: where each goes, and which way they all face.
local function geodeSteps(floor: number, id: string, rot: number, spots: { { number } }): { Step }
	local drill, cracker, portal = spots[1], spots[2], spots[3]
	local base = `{floor}-{id}`
	return {
		{
			id = base,
			about = `Drill, Geode Cracker and Cash Portal on a geode node on layer {floor}`,
			ops = {
				place("cash_portal", floor, portal[1], portal[2], rot),
				place("cracker", floor, cracker[1], cracker[2], rot),
				place("drill", floor, drill[1], drill[2], rot),
			},
		},
	}
end

-- The steps that upgrade those.
local function geodeTier(floor: number, id: string, spots: { { number } }, level: number): { Step }
	local drill, cracker = spots[1], spots[2]
	local base = `{floor}-{id}`
	local function earlier(what: string): string
		return if level == 2 then base else `{base}-{what}-mk{level - 1}`
	end
	local crackerId, drillId = `{base}-cracker`, `{base}-drill`
	return {
		mk(level, crackerId, `Geode Cracker on layer {floor}`, floor, cracker[1], cracker[2], earlier("cracker")),
		mk(level, drillId, `geode Drill on layer {floor}`, floor, drill[1], drill[2], earlier("drill")),
	}
end

-- Plans[layer] is that layer's list.
local Plans: { { Step } } = {
	-- Sunstone Caves
	{
		{
			id = "1-middle",
			about = "Drill on the tutorial node, with a belt to the Core",
			ops = { place("drill", 1, 11, 17, S), belt(1, { 12, 19, 12, 21 }, S) },
		},
		{
			id = "1-middle-forge",
			about = "Forge for the first Drill",
			needs = { "1-middle" },
			ops = { clear(1, 11, 20, 12, 21), place("forge", 1, 11, 20, S) },
		},
		{
			id = "1-left",
			about = "Drill on the left node, into the first Forge",
			needs = { "1-middle-forge" },
			ops = { place("drill", 1, 6, 16, S), belt(1, { 7, 18, 7, 20, 10, 20 }, E) },
		},
		{
			id = "1-right",
			about = "Drill on the right node",
			ops = { place("drill", 1, 16, 16, S), belt(1, { 16, 18, 16, 22, 14, 22 }, W) },
		},
		{
			id = "1-right-forge",
			about = "Forge for the right Drills",
			needs = { "1-right" },
			ops = { clear(1, 15, 22, 16, 22), place("forge", 1, 15, 22, W) },
		},
		{
			id = "1-far-left",
			about = "Drill on the far left node, joining the left belt",
			needs = { "1-left" },
			ops = { place("drill", 1, 4, 9, S), belt(1, { 5, 11, 5, 20, 6, 20 }, E) },
		},
		{
			id = "1-far-right",
			about = "Drill on the far right node, into the right Forge",
			needs = { "1-right-forge" },
			ops = { place("drill", 1, 18, 9, S), belt(1, { 18, 11, 18, 22, 17, 22 }, W) },
		},
		{
			id = "1-rich",
			about = "Drill on the rich node",
			ops = { place("drill", 1, 11, 5, E), belt(1, { 13, 6, 13, 21 }, S) },
		},
		{
			id = "1-rich-forge",
			about = "Forge for the rich node",
			needs = { "1-rich" },
			ops = { clear(1, 13, 10, 13, 11), place("forge", 1, 13, 10, S) },
		},
		{
			id = "1-corner-right",
			about = "Drill on the back right node, into the right Forge",
			needs = { "1-right-forge" },
			ops = { place("drill", 1, 20, 5, S), belt(1, { 20, 7, 20, 23, 17, 23 }, W) },
		},
		{
			id = "1-corner-left",
			about = "Drill on the back left node",
			ops = { place("drill", 1, 2, 5, S), belt(1, { 3, 7, 3, 23, 9, 23 }, E) },
		},
		{
			id = "1-corner-left-forge",
			about = "Forge for the back left Drill",
			needs = { "1-corner-left" },
			ops = { clear(1, 3, 7, 3, 8), place("forge", 1, 2, 7, S) },
		},
		mk(2, "1-middle-forge", "middle Forge on layer 1", 1, 11, 20, "1-middle-forge"),
		mk(2, "1-right-forge", "right Forge on layer 1", 1, 15, 22, "1-right-forge"),
		mk(2, "1-rich-forge", "rich Forge on layer 1", 1, 13, 10, "1-rich-forge"),
		mk(2, "1-rich-drill", "rich Drill on layer 1", 1, 11, 5, "1-rich"),
		mk(2, "1-middle-drill", "middle Drill on layer 1", 1, 11, 17, "1-middle"),
		mk(2, "1-right-drill", "right Drill on layer 1", 1, 16, 16, "1-right"),
		mk(2, "1-left-drill", "left Drill on layer 1", 1, 6, 16, "1-left"),
		mk(2, "1-far-left-drill", "far left Drill on layer 1", 1, 4, 9, "1-far-left"),
		mk(2, "1-far-right-drill", "far right Drill on layer 1", 1, 18, 9, "1-far-right"),
		mk(2, "1-corner-left-drill", "corner left Drill on layer 1", 1, 2, 5, "1-corner-left"),
		mk(2, "1-corner-right-drill", "corner right Drill on layer 1", 1, 20, 5, "1-corner-right"),
		mk(2, "1-corner-left-forge", "corner left Forge on layer 1", 1, 2, 7, "1-corner-left-forge"),
	},

	-- Glowcap Hollow
	{
		{
			id = "2-middle",
			about = "Drill on the middle node, selling raw ore",
			ops = { place("drill", 2, 11, 16, S), belt(2, { 12, 18, 12, 21 }, S) },
		},
		{
			id = "2-rich",
			about = "Drill on the rich node",
			ops = { place("drill", 2, 11, 9, E), belt(2, { 13, 10, 13, 21 }, S) },
		},
		{
			id = "2-rich-forge",
			about = "Forge for the rich node",
			needs = { "2-rich" },
			ops = { clear(2, 13, 13, 13, 14), place("forge", 2, 13, 13, S) },
		},
		{
			id = "2-middle-forge",
			about = "Forge for the middle Drill",
			after = { 2, 1 },
			needs = { "2-middle" },
			ops = { clear(2, 12, 18, 12, 19), place("forge", 2, 11, 18, S) },
		},
		{
			id = "2-left",
			about = "Drill on the left node",
			ops = { place("drill", 2, 5, 14, S), belt(2, { 6, 16, 6, 22, 9, 22 }, E) },
		},
		{
			id = "2-left-forge",
			about = "Forge for the left Drills",
			needs = { "2-left" },
			ops = { clear(2, 6, 16, 6, 17), place("forge", 2, 5, 16, S) },
		},
		{
			id = "2-geode-left",
			about = "Drill on the left geode node",
			after = { 2, 2 },
			ops = { place("drill", 2, 7, 3, S), belt(2, { 8, 5, 8, 7, 9, 7, 9, 21, 10, 21 }, S) },
		},
		{
			id = "2-geode-left-cracker",
			about = "Geode Cracker for the left geode Drill",
			needs = { "2-geode-left" },
			ops = { clear(2, 8, 5, 8, 6), place("cracker", 2, 7, 5, S) },
		},
		{
			id = "2-right",
			about = "Drill on the right node",
			ops = { place("drill", 2, 17, 14, S), belt(2, { 17, 16, 17, 22, 14, 22 }, W) },
		},
		{
			id = "2-right-forge",
			about = "Forge for the right Drills",
			needs = { "2-right" },
			ops = { clear(2, 17, 16, 17, 17), place("forge", 2, 17, 16, S) },
		},
		{
			id = "2-geode-right",
			about = "Drill on the right geode node, into a Cash Portal",
			after = { 2, 4 },
			ops = { place("cash_portal", 2, 15, 7, S), place("drill", 2, 15, 3, S), belt(2, { 15, 5, 15, 6 }, S) },
		},
		{
			id = "2-geode-right-cracker",
			about = "Geode Cracker for the right geode Drill",
			needs = { "2-geode-right" },
			ops = { clear(2, 15, 5, 15, 6), place("cracker", 2, 15, 5, S) },
		},
		{
			id = "2-geode-middle",
			about = "Drill on the middle geode node, into a Cash Portal",
			after = { 2, 4 },
			ops = { place("cash_portal", 2, 11, 7, S), place("drill", 2, 11, 3, S), belt(2, { 11, 5, 11, 6 }, S) },
		},
		{
			id = "2-geode-middle-cracker",
			about = "Geode Cracker for the middle geode Drill",
			needs = { "2-geode-middle" },
			ops = { clear(2, 11, 5, 11, 6), place("cracker", 2, 11, 5, S) },
		},
		{
			id = "2-far-left",
			about = "Drill on the far left node, into the left Forge",
			needs = { "2-left-forge" },
			ops = { place("drill", 2, 3, 6, S), belt(2, { 4, 8, 4, 16 }, E) },
		},
		{
			id = "2-far-right",
			about = "Drill on the far right node, into the right Forge",
			needs = { "2-right-forge" },
			ops = { place("drill", 2, 19, 6, S), belt(2, { 20, 8, 20, 16, 19, 16 }, W) },
		},
		{
			id = "2-edge-left",
			about = "Drill on the left edge node",
			ops = { place("drill", 2, 1, 14, S), belt(2, { 2, 16, 2, 23, 9, 23 }, E) },
		},
		{
			id = "2-edge-left-forge",
			about = "Forge for the left edge Drill",
			needs = { "2-edge-left" },
			ops = { clear(2, 2, 16, 2, 17), place("forge", 2, 1, 16, S) },
		},
		{
			id = "2-edge-right",
			about = "Drill on the right edge node",
			ops = { place("drill", 2, 21, 14, S), belt(2, { 21, 16, 21, 23, 14, 23 }, W) },
		},
		{
			id = "2-edge-right-forge",
			about = "Forge for the right edge Drill",
			needs = { "2-edge-right" },
			ops = { clear(2, 21, 16, 21, 17), place("forge", 2, 21, 16, S) },
		},
		mk(2, "2-rich-drill", "rich Drill on layer 2", 2, 11, 9, "2-rich"),
		mk(2, "2-rich-forge", "rich Forge on layer 2", 2, 13, 13, "2-rich-forge"),
		mk(2, "2-middle-drill", "middle Drill on layer 2", 2, 11, 16, "2-middle"),
		mk(2, "2-middle-forge", "middle Forge on layer 2", 2, 11, 18, "2-middle-forge"),
		mk(2, "2-left-drill", "left Drill on layer 2", 2, 5, 14, "2-left"),
		mk(2, "2-left-forge", "left Forge on layer 2", 2, 5, 16, "2-left-forge"),
		mk(2, "2-right-drill", "right Drill on layer 2", 2, 17, 14, "2-right"),
		mk(2, "2-right-forge", "right Forge on layer 2", 2, 17, 16, "2-right-forge"),
		mk(2, "2-far-left-drill", "far left Drill on layer 2", 2, 3, 6, "2-far-left"),
		mk(2, "2-far-right-drill", "far right Drill on layer 2", 2, 19, 6, "2-far-right"),
		mk(2, "2-edge-left-drill", "edge left Drill on layer 2", 2, 1, 14, "2-edge-left"),
		mk(2, "2-edge-left-forge", "edge left Forge on layer 2", 2, 1, 16, "2-edge-left-forge"),
		mk(2, "2-edge-right-drill", "edge right Drill on layer 2", 2, 21, 14, "2-edge-right"),
		mk(2, "2-edge-right-forge", "edge right Forge on layer 2", 2, 21, 16, "2-edge-right-forge"),
		mk(2, "2-geode-left-cracker", "left Geode Cracker", 2, 7, 5, "2-geode-left-cracker"),
		mk(2, "2-geode-left-drill", "left geode Drill on layer 2", 2, 7, 3, "2-geode-left"),
		mk(2, "2-geode-right-cracker", "right Geode Cracker", 2, 15, 5, "2-geode-right-cracker"),
		mk(2, "2-geode-right-drill", "right geode Drill on layer 2", 2, 15, 3, "2-geode-right"),
		mk(2, "2-geode-middle-cracker", "middle Geode Cracker", 2, 11, 5, "2-geode-middle-cracker"),
		mk(2, "2-geode-middle-drill", "middle geode Drill on layer 2", 2, 11, 3, "2-geode-middle"),
	},

	-- Prism Rift
	{
		{
			id = "3-middle",
			about = "Drill on the middle node, selling raw ore",
			ops = { place("drill", 3, 11, 16, S), belt(3, { 12, 18, 12, 21 }, S) },
		},
		{
			id = "3-rich",
			about = "Drill on the rich node",
			ops = { place("drill", 3, 11, 3, S), belt(3, { 12, 5, 12, 9, 13, 9, 13, 21 }, S) },
		},
		{
			id = "3-rich-forge",
			about = "Forge for the rich node",
			needs = { "3-rich" },
			ops = { clear(3, 12, 5, 12, 6), place("forge", 3, 11, 5, S) },
		},
		{
			id = "3-middle-forge",
			about = "Forge for the middle Drill",
			after = { 3, 1 },
			needs = { "3-middle" },
			ops = { clear(3, 12, 18, 12, 19), place("forge", 3, 11, 18, S) },
		},
		{
			id = "3-left",
			about = "Drill on the left node",
			ops = { place("drill", 3, 4, 15, S), belt(3, { 5, 17, 5, 20, 10, 20, 10, 21 }, S) },
		},
		{
			id = "3-left-forge",
			about = "Forge for the left Drill",
			needs = { "3-left" },
			ops = { clear(3, 5, 17, 5, 18), place("forge", 3, 4, 17, S) },
		},
		{
			id = "3-right",
			about = "Drill on the right node, joining the rich node's belt",
			needs = { "3-rich" },
			ops = { place("drill", 3, 18, 15, S), belt(3, { 18, 17, 18, 20, 14, 20 }, W) },
		},
		{
			id = "3-right-forge",
			about = "Forge for the right Drill",
			needs = { "3-right" },
			ops = { clear(3, 18, 17, 18, 18), place("forge", 3, 18, 17, S) },
		},
		{
			id = "3-crown",
			about = "Crafter making Solar Crowns, with Sun Bars down two lifts from layer 1",
			needs = { "3-right-forge", "1-rich-forge" },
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
			-- With its Forge at once, as its belt can lead to a Crafter, which can't use ore.
			id = "3-back-left",
			about = "Drill and Forge on the back left node, joining the left belt",
			needs = { "3-left" },
			ops = { place("drill", 3, 6, 6, S), place("forge", 3, 6, 8, S), belt(3, { 7, 10, 7, 19 }, S) },
		},
		{
			id = "3-lantern-1",
			about = "Crafter making Prism Lanterns, with Glowglass split off to a lift on layer 2",
			needs = { "3-left-forge", "2-left-forge" },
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
		mk(
			2,
			"3-crown",
			"crown Crafter, and more Sun Bars for it",
			3,
			14,
			20,
			"3-crown",
			"1-rich-drill-mk2",
			"1-rich-forge-mk2"
		),
		{
			-- With its Forge at once, as its belt can lead to a Crafter, which can't use ore.
			id = "3-back-right",
			about = "Drill and Forge on the back right node, joining the right belt",
			needs = { "3-right" },
			ops = { place("drill", 3, 16, 6, S), place("forge", 3, 16, 8, S), belt(3, { 17, 10, 17, 19 }, S) },
		},
		{
			id = "3-lantern-2",
			about = "Second lantern Crafter, on the rich node's belt",
			needs = { "3-rich-forge", "2-rich-forge" },
			ops = {
				clear(3, 12, 9, 13, 12),
				belt(3, { 12, 9 }, S),
				place("assembler", 3, 11, 10, S),
				belt(3, { 15, 13, 15, 11, 14, 11 }, W),
				belt(2, { 14, 15, 15, 15 }, N),
				place("lift", 2, 15, 14, N),
			},
		},
		mk(2, "3-lantern-1", "first lantern Crafter", 3, 7, 20, "3-lantern-1"),
		{
			-- Beside the second, with Splitters taking it Prism Crystals and Glowglass of its own. A Crafter after
			-- another gets only its lanterns. The two feeds cross on a Bridge, and its lanterns join the second's.
			id = "3-lantern-3",
			about = "Third lantern Crafter, beside the second, with all of layer 2's rich node's Glowglass",
			needs = { "3-lantern-2" },
			ops = {
				clear(3, 12, 8),
				place("splitter", 3, 12, 8, S),
				belt(3, { 11, 8, 9, 8, 9, 9 }, S),
				clear(3, 15, 11),
				place("splitter", 3, 15, 11, N),
				belt(3, { 15, 10, 15, 9, 13, 9 }, W),
				belt(3, { 11, 9, 10, 9 }, S),
				clear(3, 12, 9),
				place("bridge", 3, 12, 9, S),
				place("assembler", 3, 8, 10, S),
				belt(3, { 10, 13, 12, 13 }, E),
				clear(2, 13, 15),
			},
		},
		mk(2, "3-lantern-2", "second lantern Crafter", 3, 11, 10, "3-lantern-2"),
		mk(2, "3-lantern-3", "third lantern Crafter", 3, 8, 10, "3-lantern-3"),
		{
			id = "3-crown-lanterns",
			about = "Switch the crown Crafter to lanterns",
			after = { 3, 5 },
			needs = { "3-crown", "3-lantern-2", "2-right" },
			ops = {
				clear(1, 13, 16, 15, 17),
				belt(1, { 13, 16, 13, 21 }, S),
				clear(2, 15, 18),
				clear(2, 17, 20),
				place("splitter", 2, 17, 20, S),
				belt(2, { 16, 20, 15, 20, 15, 19 }, N),
				place("lift", 2, 15, 18, N),
				clear(3, 15, 19),
				belt(3, { 15, 17, 14, 17, 14, 19 }, S),
			},
		},
		{
			id = "3-crown-again",
			about = "Switch a lantern Crafter back to crowns, as the quests will ask for them again",
			recore = "before",
			needs = { "3-crown-lanterns" },
			ops = {
				clear(2, 15, 18, 15, 20),
				place("lift", 2, 15, 18, S),
				clear(1, 13, 16, 13, 21),
				belt(1, { 13, 16, 15, 16 }, S),
				place("lift", 1, 15, 17, S),
				clear(3, 14, 17, 14, 19),
				clear(3, 15, 17),
				belt(3, { 15, 19 }, S),
			},
		},
		{
			id = "3-lanterns-again",
			about = "Switch the crown Crafter to lanterns again",
			after = { 3, 5 },
			recore = "after",
			needs = { "3-crown-again" },
			ops = {
				clear(1, 13, 16, 15, 17),
				belt(1, { 13, 16, 13, 21 }, S),
				clear(2, 15, 18),
				belt(2, { 15, 20, 15, 19 }, N),
				place("lift", 2, 15, 18, N),
				clear(3, 15, 19),
				belt(3, { 15, 17, 14, 17, 14, 19 }, S),
			},
		},
		{
			id = "3-edge-left",
			about = "Drill on the left edge node",
			ops = { place("drill", 3, 1, 17, S), belt(3, { 2, 19, 2, 23, 9, 23 }, E) },
		},
		{
			id = "3-edge-left-forge",
			about = "Forge for the left edge Drill",
			needs = { "3-edge-left" },
			ops = { clear(3, 2, 19, 2, 20), place("forge", 3, 1, 19, S) },
		},
		{
			id = "3-edge-right",
			about = "Drill on the right edge node",
			ops = { place("drill", 3, 21, 17, S), belt(3, { 21, 19, 21, 23, 14, 23 }, W) },
		},
		{
			id = "3-edge-right-forge",
			about = "Forge for the right edge Drill",
			needs = { "3-edge-right" },
			ops = { clear(3, 21, 19, 21, 20), place("forge", 3, 21, 19, S) },
		},
		{
			id = "3-geode-right",
			about = "Drill on the right geode node, into a Cash Portal",
			ops = { place("cash_portal", 3, 20, 14, S), place("drill", 3, 20, 10, S), belt(3, { 20, 12, 20, 13 }, S) },
		},
		{
			id = "3-geode-right-cracker",
			about = "Geode Cracker for the right geode Drill",
			needs = { "3-geode-right" },
			ops = { clear(3, 20, 12, 20, 13), place("cracker", 3, 20, 12, S) },
		},
		{
			id = "3-geode-left",
			about = "Drill on the left geode node, into a Cash Portal",
			ops = { place("cash_portal", 3, 2, 14, S), place("drill", 3, 2, 10, S), belt(3, { 3, 12, 3, 13 }, S) },
		},
		{
			id = "3-geode-left-cracker",
			about = "Geode Cracker for the left geode Drill",
			needs = { "3-geode-left" },
			ops = { clear(3, 3, 12, 3, 13), place("cracker", 3, 2, 12, S) },
		},
		{
			id = "3-corner-left",
			about = "Drill on the far left corner node, into the back left Forge",
			needs = { "3-back-left" },
			ops = { place("drill", 3, 2, 3, S), belt(3, { 3, 5, 3, 8, 5, 8 }, E) },
		},
		{
			id = "3-corner-right",
			about = "Drill on the far right corner node, into the back right Forge",
			needs = { "3-back-right" },
			ops = { place("drill", 3, 20, 3, S), belt(3, { 20, 5, 20, 8, 18, 8 }, W) },
		},
		mk(2, "3-rich-drill", "rich Drill", 3, 11, 3, "3-rich"),
		mk(2, "3-rich-forge", "rich Forge", 3, 11, 5, "3-rich-forge"),
		mk(2, "3-middle-drill", "middle Drill", 3, 11, 16, "3-middle"),
		mk(2, "3-middle-forge", "middle Forge", 3, 11, 18, "3-middle-forge"),
		mk(2, "3-left-drill", "left Drill", 3, 4, 15, "3-left"),
		mk(2, "3-left-forge", "left Forge", 3, 4, 17, "3-left-forge"),
		mk(2, "3-right-drill", "right Drill", 3, 18, 15, "3-right"),
		mk(2, "3-right-forge", "right Forge", 3, 18, 17, "3-right-forge"),
		mk(2, "3-back-left-drill", "back left Drill", 3, 6, 6, "3-back-left"),
		mk(2, "3-back-left-forge", "back left Forge", 3, 6, 8, "3-back-left"),
		mk(2, "3-back-right-drill", "back right Drill", 3, 16, 6, "3-back-right"),
		mk(2, "3-back-right-forge", "back right Forge", 3, 16, 8, "3-back-right"),
		mk(2, "3-edge-left-drill", "edge left Drill", 3, 1, 17, "3-edge-left"),
		mk(2, "3-edge-left-forge", "edge left Forge", 3, 1, 19, "3-edge-left-forge"),
		mk(2, "3-edge-right-drill", "edge right Drill", 3, 21, 17, "3-edge-right"),
		mk(2, "3-edge-right-forge", "edge right Forge", 3, 21, 19, "3-edge-right-forge"),
		mk(2, "3-corner-left-drill", "corner left Drill", 3, 2, 3, "3-corner-left"),
		mk(2, "3-corner-right-drill", "corner right Drill", 3, 20, 3, "3-corner-right"),
		mk(2, "3-geode-right-cracker", "right Geode Cracker", 3, 20, 12, "3-geode-right-cracker"),
		mk(2, "3-geode-right-drill", "right geode Drill", 3, 20, 10, "3-geode-right"),
		mk(2, "3-geode-left-cracker", "left Geode Cracker", 3, 2, 12, "3-geode-left-cracker"),
		mk(2, "3-geode-left-drill", "left geode Drill", 3, 2, 10, "3-geode-left"),
		mk(3, "3-rich-drill", "rich Drill", 3, 11, 3, "3-rich-drill-mk2"),
		mk(3, "3-rich-forge", "rich Forge", 3, 11, 5, "3-rich-forge-mk2"),
		mk(3, "3-middle-drill", "middle Drill", 3, 11, 16, "3-middle-drill-mk2"),
		mk(3, "3-left-drill", "left Drill", 3, 4, 15, "3-left-drill-mk2"),
		mk(3, "3-right-drill", "right Drill", 3, 18, 15, "3-right-drill-mk2"),
		mk(3, "3-back-left-drill", "back left Drill", 3, 6, 6, "3-back-left-drill-mk2"),
		mk(3, "3-back-left-forge", "back left Forge", 3, 6, 8, "3-back-left-forge-mk2"),
		mk(3, "3-back-right-drill", "back right Drill", 3, 16, 6, "3-back-right-drill-mk2"),
		mk(3, "3-back-right-forge", "back right Forge", 3, 16, 8, "3-back-right-forge-mk2"),
		mk(3, "3-edge-left-drill", "edge left Drill", 3, 1, 17, "3-edge-left-drill-mk2"),
		mk(3, "3-edge-right-drill", "edge right Drill", 3, 21, 17, "3-edge-right-drill-mk2"),
		mk(3, "3-corner-left-drill", "corner left Drill", 3, 2, 3, "3-corner-left-drill-mk2"),
		mk(3, "3-corner-right-drill", "corner right Drill", 3, 20, 3, "3-corner-right-drill-mk2"),
		mk(3, "3-geode-right-drill", "right geode Drill", 3, 20, 10, "3-geode-right-drill-mk2"),
		mk(3, "3-geode-left-drill", "left geode Drill", 3, 2, 10, "3-geode-left-drill-mk2"),
		mk(3, "2-rich-drill", "rich Drill on layer 2", 2, 11, 9, "2-rich-drill-mk2"),
		mk(3, "2-rich-forge", "rich Forge on layer 2", 2, 13, 13, "2-rich-forge-mk2"),
		mk(3, "2-middle-drill", "middle Drill on layer 2", 2, 11, 16, "2-middle-drill-mk2"),
		mk(3, "2-left-drill", "left Drill on layer 2", 2, 5, 14, "2-left-drill-mk2"),
		mk(3, "2-left-forge", "left Forge on layer 2", 2, 5, 16, "2-left-forge-mk2"),
		mk(3, "2-right-drill", "right Drill on layer 2", 2, 17, 14, "2-right-drill-mk2"),
		mk(3, "2-right-forge", "right Forge on layer 2", 2, 17, 16, "2-right-forge-mk2"),
		mk(3, "2-far-left-drill", "far left Drill on layer 2", 2, 3, 6, "2-far-left-drill-mk2"),
		mk(3, "2-far-right-drill", "far right Drill on layer 2", 2, 19, 6, "2-far-right-drill-mk2"),
		mk(3, "2-edge-left-drill", "edge left Drill on layer 2", 2, 1, 14, "2-edge-left-drill-mk2"),
		mk(3, "2-edge-right-drill", "edge right Drill on layer 2", 2, 21, 14, "2-edge-right-drill-mk2"),
	},
}

-- Magma Falls -----------------------------------------------------------------------------------------------------

local FOUR: { [string]: Line } = {
	middle = {
		id = "middle",
		what = "middle",
		drill = { 11, 14, S },
		belt = { 12, 16, 12, 21 },
		last = S,
		forge = { 11, 16, S },
		-- Feeds the engine Crafter, which can't take ore.
		busy = true,
	},
	rich = {
		id = "rich",
		what = "rich",
		drill = { 11, 8, W },
		belt = { 10, 8, 10, 21 },
		last = S,
		forge = { 10, 10, S },
		busy = true,
	},
	left = {
		id = "left",
		what = "left",
		drill = { 5, 14, S },
		belt = { 6, 16, 6, 18, 7, 18, 7, 22, 9, 22 },
		last = E,
		forge = { 5, 16, S },
	},
	right = {
		id = "right",
		what = "right",
		drill = { 17, 14, S },
		belt = { 17, 16, 17, 18, 16, 18, 16, 22, 14, 22 },
		last = W,
		forge = { 17, 16, S },
	},
	backLeft = {
		id = "back-left",
		what = "back left",
		drill = { 6, 6, S },
		belt = { 7, 8, 7, 17 },
		last = S,
		forge = { 6, 8, S },
		needs = { "4-left" },
	},
	backRight = {
		id = "back-right",
		what = "back right",
		drill = { 16, 6, S },
		belt = { 16, 8, 16, 17 },
		last = S,
		forge = { 16, 8, S },
		busy = true,
		needs = { "4-right" },
	},
	edgeLeft = {
		id = "edge-left",
		what = "left edge",
		drill = { 1, 16, S },
		belt = { 2, 18, 2, 23, 9, 23 },
		last = E,
		forge = { 1, 18, S },
	},
	edgeRight = {
		id = "edge-right",
		what = "right edge",
		drill = { 21, 16, S },
		belt = { 21, 18, 21, 23, 14, 23 },
		last = W,
		forge = { 21, 18, S },
	},
	cornerRight = {
		id = "corner-right",
		what = "right corner",
		drill = { 20, 5, S },
		belt = { 20, 7, 20, 8, 18, 8 },
		last = W,
		needs = { "4-back-right-forge" },
	},
}
local FOUR_LINES = {
	FOUR.rich,
	FOUR.middle,
	FOUR.left,
	FOUR.right,
	FOUR.backLeft,
	FOUR.backRight,
	FOUR.edgeLeft,
	FOUR.edgeRight,
	FOUR.cornerRight,
}

local GENERATORS = 7

-- Where Generators go along the back, with the belt of Magma Cells in front of them: x, and z is 0.
local function generatorX(index: number): number
	return 4 + 2 * index
end

-- A Generator along the back, and the Splitter that takes it Magma Cells from the belt in front. A Generator takes only
-- fuel and keeps it, so each needs a Splitter of its own.
local function generatorStep(index: number): Step
	local x = generatorX(index)
	return {
		id = `4-generator-{index}`,
		about = `Generator {index}`,
		needs = { if index == 2 then "4-power" else `4-generator-{index - 1}` },
		ops = { place("generator", 4, x, 0, E), clear(4, x, 2), place("splitter", 4, x, 2, E) },
	}
end

local FOUR_GEODES = {
	{ id = "geode-left", rot = E, spots = { { 1, 12 }, { 3, 12 }, { 5, 12 } } },
	{ id = "geode-right", rot = W, spots = { { 21, 12 }, { 19, 12 }, { 17, 12 } } },
}

local four: { Step } = {
	drillStep(4, FOUR.middle),
	drillStep(4, FOUR.rich),
	forgeStep(4, FOUR.rich),
	forgeStep(4, FOUR.middle, { 4, 1 }),
	{
		id = "4-power",
		about = "Generator, with a Drill and Crafter of its own making Magma Cells",
		after = { 4, 1 },
		ops = {
			place("drill", 4, 2, 5, N),
			place("assembler", 4, 2, 2, N),
			belt(4, { 2, 1, 5, 1, 5, 2 }, E),
			belt(4, { 6, 2, 19, 2 }, E),
			place("generator", 4, generatorX(1), 0, E),
			clear(4, generatorX(1), 2),
			place("splitter", 4, generatorX(1), 2, E),
		},
	},
	drillStep(4, FOUR.left),
	forgeStep(4, FOUR.left),
	drillStep(4, FOUR.right),
	forgeStep(4, FOUR.right),
	generatorStep(2),
	{
		id = "4-engine",
		about = "Crafter making Blaze Engines, with Prism Lanterns down a lift from layer 3",
		after = { 4, 1 },
		needs = { "4-middle-forge", "4-rich-forge", "3-lantern-3" },
		ops = {
			clear(3, 13, 16),
			place("lift", 3, 13, 16, S),
			belt(4, { 13, 17, 13, 18 }, W),
			clear(4, 10, 18, 12, 20),
			place("assembler", 4, 10, 18, S),
			belt(4, { 11, 21 }, S),
		},
	},
	drillStep(4, FOUR.backLeft),
	forgeStep(4, FOUR.backLeft),
	drillStep(4, FOUR.backRight),
	forgeStep(4, FOUR.backRight),
	mk(2, "4-engine", "engine Crafter", 4, 10, 18, "4-engine"),
	generatorStep(3),
	drillStep(4, FOUR.edgeLeft),
	forgeStep(4, FOUR.edgeLeft),
	drillStep(4, FOUR.edgeRight),
	forgeStep(4, FOUR.edgeRight),
	drillStep(4, FOUR.cornerRight),
	generatorStep(4),
	mk(3, "3-lantern-2", "second lantern Crafter", 3, 11, 10, "3-lantern-2-mk2"),
	mk(3, "3-lantern-3", "third lantern Crafter", 3, 8, 10, "3-lantern-3-mk2"),
	{
		-- South of the lift's belt, which a Splitter shares between the two. It sends its engines straight into the
		-- Core.
		id = "4-engine-2",
		about = "Second engine Crafter, with ingots from the right and half the lanterns",
		needs = { "4-engine-mk2", "4-right-forge", "4-back-right-forge" },
		ops = {
			clear(4, 13, 18, 15, 21),
			place("splitter", 4, 13, 18, S),
			place("assembler", 4, 13, 19, S),
			clear(4, 16, 19),
			place("splitter", 4, 16, 19, S),
		},
	},
	mk(2, "4-engine-2", "second engine Crafter", 4, 13, 19, "4-engine-2"),
	generatorStep(5),
	generatorStep(6),
	generatorStep(7),
}
for _, geode in FOUR_GEODES do
	splice(four, geodeSteps(4, geode.id, geode.rot, geode.spots))
end

for level = 2, 3 do
	for _, from in FOUR_LINES do
		splice(four, lineTier(4, from, level))
	end
	for _, geode in FOUR_GEODES do
		splice(four, geodeTier(4, geode.id, geode.spots, level))
	end
	if level == 2 then
		splice(four, {
			mk(3, "4-engine", "engine Crafter", 4, 10, 18, "4-engine-mk2"),
			mk(3, "4-engine-2", "second engine Crafter", 4, 13, 19, "4-engine-2-mk2"),
		})
	end
end
table.insert(four, mk(2, "4-power-drill", "Drill that fuels the Generators", 4, 2, 5, "4-power"))
for level = 2, 3 do
	for index = 1, GENERATORS do
		local id = if index == 1 then "4-power" else `4-generator-{index}`
		local earlier = if level == 2 then id else `{id}-power-mk{level - 1}`
		table.insert(four, mk(level, `{id}-power`, `Generator {index}`, 4, generatorX(index), 0, earlier))
	end
end
Plans[4] = four

-- Storm Vault -----------------------------------------------------------------------------------------------------

-- Every node here gives a Bolt Crystal for every three Voltite. A Sorter in front of each Forge sends the Bolt Crystals
-- aside, to a Cash Portal or around the Forge, as a Forge can't use them.
local VOLTITE = "voltite_ore"
local FIVE: { [string]: Line } = {
	middle = {
		id = "middle",
		what = "middle",
		drill = { 11, 15, S },
		-- Clear of the cell under the lift that brings Blaze Engines up.
		belt = { 12, 18, 12, 20, 11, 20, 11, 21 },
		last = S,
		forge = { 11, 18, S },
		sort = { at = { 12, 17, S }, ore = VOLTITE },
		extra = { place("cash_portal", 5, 13, 17, S) },
	},
	rich = {
		id = "rich",
		what = "rich",
		drill = { 11, 7, S },
		belt = { 11, 10, 11, 11, 10, 11, 10, 21 },
		last = S,
		forge = { 10, 10, S },
		busy = true,
		needs = { "5-bolt-portal" },
		sort = { at = { 11, 9, S }, ore = VOLTITE },
		extra = { belt(5, { 10, 9 }, W) },
	},
	backRight = {
		id = "back-right",
		what = "back right",
		drill = { 16, 4, S },
		belt = { 16, 7, 16, 22, 14, 22 },
		last = W,
		forge = { 16, 7, S },
		busy = true,
		sort = { at = { 16, 6, S }, ore = VOLTITE },
		extra = { place("cash_portal", 5, 14, 8, S), belt(5, { 15, 6, 15, 7 }, S) },
	},
	right = {
		id = "right",
		what = "right",
		drill = { 19, 10, S },
		belt = { 19, 13, 19, 15, 17, 15 },
		last = W,
		forge = { 19, 13, S },
		needs = { "5-back-right" },
		sort = { at = { 19, 12, S }, ore = VOLTITE },
		extra = { place("cash_portal", 5, 17, 12, S) },
	},
	-- Sells what it digs as it is, in a Cash Portal of its own.
	cornerRight = {
		id = "corner-right",
		what = "right corner",
		drill = { 20, 3, S },
		belt = { 20, 5, 20, 6 },
		last = S,
		extra = { place("cash_portal", 5, 20, 7, S) },
	},
	backLeft = {
		id = "back-left",
		what = "back left",
		drill = { 6, 4, S },
		belt = { 7, 7, 7, 22, 9, 22 },
		last = E,
		forge = { 6, 7, S },
		busy = true,
		needs = { "5-bolt-portal" },
		sort = { at = { 7, 6, S }, ore = VOLTITE },
		extra = { belt(5, { 8, 6, 8, 7 }, S) },
	},
	left = {
		id = "left",
		what = "left",
		drill = { 3, 10, S },
		belt = { 4, 13, 4, 16, 6, 16 },
		last = E,
		forge = { 3, 13, S },
		needs = { "5-back-left" },
		sort = { at = { 4, 12, S }, ore = VOLTITE },
		extra = { place("cash_portal", 5, 5, 12, S) },
	},
	cornerLeft = {
		id = "corner-left",
		what = "left corner",
		drill = { 2, 3, S },
		belt = { 3, 5, 3, 6 },
		last = S,
		extra = { place("cash_portal", 5, 2, 7, S) },
	},
	edgeRight = {
		id = "edge-right",
		what = "right edge",
		drill = { 20, 15, S },
		belt = { 20, 18, 20, 23, 14, 23 },
		last = W,
		forge = { 20, 18, S },
		sort = { at = { 20, 17, S }, ore = VOLTITE },
		extra = { belt(5, { 19, 17, 19, 20 }, E) },
	},
	-- Its ore goes to a Crafter making Volt Coils two at a time.
	edgeLeft = { id = "edge-left", what = "left edge", drill = { 2, 15, S }, belt = { 3, 17, 3, 23, 9, 23 }, last = E },
}
local FIVE_LINES = {
	FIVE.backRight,
	FIVE.right,
	FIVE.rich,
	FIVE.middle,
	FIVE.cornerRight,
	FIVE.backLeft,
	FIVE.left,
	FIVE.cornerLeft,
	FIVE.edgeRight,
	FIVE.edgeLeft,
}

local FIVE_GEODES = {
	{ id = "geode-left", rot = S, spots = { { 9, 1 }, { 9, 3 }, { 9, 5 } } },
	{ id = "geode-right", rot = S, spots = { { 13, 1 }, { 13, 3 }, { 13, 5 } } },
}

local five: { Step } = {
	drillStep(5, FIVE.middle),
	drillStep(5, FIVE.backRight),
	forgeStep(5, FIVE.backRight),
	forgeStep(5, FIVE.middle, { 5, 1 }),
	drillStep(5, FIVE.right),
	forgeStep(5, FIVE.right),
	{
		id = "5-bolt-portal",
		about = "Cash Portal for the rich and back left Drills' Bolt Crystals",
		ops = { place("cash_portal", 5, 8, 8, S) },
	},
	drillStep(5, FIVE.rich),
	forgeStep(5, FIVE.rich),
	{
		-- A Splitter in front of the first engine Crafter sends half its engines up a lift beside it, and the rest to
		-- the Core. The second's all go to the Core.
		id = "5-battery",
		about = "Crafter making Storm Batteries, with Blaze Engines down a lift from layer 4",
		after = { 5, 1 },
		needs = { "5-right-forge", "5-back-right-forge", "4-engine-2" },
		ops = {
			clear(4, 10, 21, 12, 21),
			place("splitter", 4, 11, 21, S),
			place("lift", 4, 12, 21, E),
			clear(5, 16, 14, 18, 16),
			place("assembler", 5, 16, 14, S),
			belt(5, { 13, 21, 14, 21, 14, 19, 15, 19, 15, 15 }, E),
		},
	},
	mk(2, "5-battery", "battery Crafter", 5, 16, 14, "5-battery"),
	drillStep(5, FIVE.backLeft),
	forgeStep(5, FIVE.backLeft),
	drillStep(5, FIVE.cornerRight),
	mk(3, "5-battery", "battery Crafter", 5, 16, 14, "5-battery-mk2"),
	drillStep(5, FIVE.left),
	forgeStep(5, FIVE.left),
	drillStep(5, FIVE.edgeRight),
	forgeStep(5, FIVE.edgeRight),
	drillStep(5, FIVE.edgeLeft),
	{
		-- The Crafter takes one Voltite for each Bolt Crystal, straight from the Drill. A Sorter sends the Voltite left
		-- over to the Forge, and Bolt Crystals to the Crafter, or to a Cash Portal when it is full of them.
		id = "5-edge-left-coils",
		about = "Crafter making two Volt Coils at a time, with a Forge for what is left",
		after = { 5, 2 },
		needs = { "5-edge-left" },
		ops = {
			clear(5, 3, 18, 3, 22),
			place("sorter", 5, 3, 18, S, VOLTITE),
			place("cash_portal", 5, 4, 17, S),
			place("forge", 5, 3, 19, S),
			belt(5, { 3, 21, 3, 22 }, S),
			place("assembler", 5, 0, 17, S),
			belt(5, { 2, 20, 2, 23 }, E),
		},
	},
	drillStep(5, FIVE.cornerLeft),
	mk(2, "5-edge-left-coils", "coil Crafter", 5, 0, 17, "5-edge-left-coils"),
}
for _, geode in FIVE_GEODES do
	splice(five, geodeSteps(5, geode.id, geode.rot, geode.spots))
end

for level = 2, 3 do
	for _, from in FIVE_LINES do
		splice(five, lineTier(5, from, level))
	end
	for _, geode in FIVE_GEODES do
		splice(five, geodeTier(5, geode.id, geode.spots, level))
	end
end
-- The last quests, and layer 6's star Crafters, need more Storm Batteries, so the first engine Crafter sends all its
-- engines up from here.
table.insert(five, {
	id = "5-engines-up",
	about = "Belts in place of the Splitter, so every engine from the first engine Crafter goes up the lift",
	after = { 5, 6 },
	needs = { "5-battery-mk3" },
	ops = {
		clear(4, 11, 21),
		belt(4, { 10, 21, 11, 21 }, E),
	},
})
Plans[5] = five

-- Star Core -------------------------------------------------------------------------------------------------------

local SIX: { [string]: Line } = {
	middle = {
		id = "middle",
		what = "middle",
		drill = { 11, 16, S },
		belt = { 12, 18, 12, 21 },
		last = S,
		forge = { 11, 18, S },
	},
	rich = {
		id = "rich",
		what = "rich",
		drill = { 11, 10, W },
		belt = { 10, 10, 10, 21 },
		last = S,
		forge = { 10, 12, S },
		busy = true,
	},
	backRight = {
		id = "back-right",
		what = "back right",
		drill = { 16, 1, S },
		belt = { 16, 3, 16, 22, 14, 22 },
		last = W,
		forge = { 16, 3, S },
	},
	right = {
		id = "right",
		what = "right",
		drill = { 19, 7, W },
		belt = { 18, 7, 17, 7 },
		last = W,
		forge = { 17, 7, W },
		needs = { "6-back-right" },
	},
	lowRight = {
		id = "low-right",
		what = "low right",
		drill = { 19, 12, W },
		belt = { 18, 12, 17, 12 },
		last = W,
		forge = { 17, 12, W },
		needs = { "6-back-right" },
	},
	backLeft = {
		id = "back-left",
		what = "back left",
		drill = { 6, 1, S },
		belt = { 7, 3, 7, 22, 9, 22 },
		last = E,
		forge = { 6, 3, S },
	},
	left = {
		id = "left",
		what = "left",
		drill = { 3, 7, E },
		belt = { 5, 7, 6, 7 },
		last = E,
		forge = { 5, 7, E },
		needs = { "6-back-left" },
	},
	lowLeft = {
		id = "low-left",
		what = "low left",
		drill = { 3, 12, E },
		belt = { 5, 12, 6, 12 },
		last = E,
		forge = { 5, 12, E },
		needs = { "6-back-left" },
	},
	edgeRight = {
		id = "edge-right",
		what = "right edge",
		drill = { 21, 17, S },
		belt = { 21, 19, 21, 23, 14, 23 },
		last = W,
		forge = { 21, 19, S },
	},
	edgeLeft = {
		id = "edge-left",
		what = "left edge",
		drill = { 1, 17, S },
		belt = { 2, 19, 2, 23, 9, 23 },
		last = E,
		forge = { 1, 19, S },
	},
}
local SIX_LINES = {
	SIX.backRight,
	SIX.right,
	SIX.lowRight,
	SIX.rich,
	SIX.middle,
	SIX.backLeft,
	SIX.left,
	SIX.lowLeft,
	SIX.edgeRight,
	SIX.edgeLeft,
}

local SIX_GEODES = {
	{ id = "geode-left", rot = S, spots = { { 1, 1 }, { 1, 3 }, { 1, 5 } } },
	{ id = "geode-right", rot = S, spots = { { 21, 1 }, { 21, 3 }, { 21, 5 } } },
}

local six: { Step } = {
	drillStep(6, SIX.middle),
	drillStep(6, SIX.backRight),
	forgeStep(6, SIX.backRight),
	forgeStep(6, SIX.middle, { 6, 1 }),
	drillStep(6, SIX.right),
	forgeStep(6, SIX.right),
	{
		id = "6-star",
		about = "Crafter making Pocket Stars, with Storm Batteries down a tube from layer 5",
		after = { 6, 1 },
		needs = { "6-right-forge", "5-battery-mk3" },
		ops = {
			clear(5, 16, 21, 16, 22),
			place("sorter", 5, 16, 21, S, "storm_battery"),
			place("tube_in", 5, 16, 22, S),
			belt(5, { 15, 21 }, S),
			clear(6, 16, 14, 16, 16),
			place("assembler", 6, 16, 14, S),
			place("tube_out", 6, 15, 15, E),
		},
	},
	drillStep(6, SIX.lowRight),
	forgeStep(6, SIX.lowRight),
	mk(2, "6-star", "star Crafter", 6, 16, 14, "6-star"),
	drillStep(6, SIX.rich),
	forgeStep(6, SIX.rich),
	mk(3, "6-star", "star Crafter", 6, 16, 14, "6-star-mk2"),
	drillStep(6, SIX.backLeft),
	forgeStep(6, SIX.backLeft),
	drillStep(6, SIX.left),
	forgeStep(6, SIX.left),
	{
		-- Beside the first, with Starsteel split off the main belt and Storm Batteries split off on layer 5 and sent
		-- through a tube of their own. A Crafter after another gets only its Pocket Stars.
		id = "6-star-2",
		about = "Second star Crafter, beside the first",
		needs = { "6-star-mk3" },
		ops = {
			clear(5, 16, 20),
			place("splitter", 5, 16, 20, S),
			tube("tube_in", 4, 5, 15, 20, W),
			place("assembler", 6, 19, 14, S),
			tube("tube_out", 4, 6, 22, 15, W),
			clear(6, 16, 10),
			place("splitter", 6, 16, 10, S),
			belt(6, { 17, 10, 21, 10, 21, 13 }, S),
			belt(6, { 19, 17, 19, 20, 17, 20 }, W),
		},
	},
	mk(2, "6-star-2", "second star Crafter", 6, 19, 14, "6-star-2"),
	mk(3, "6-star-2", "second star Crafter", 6, 19, 14, "6-star-2-mk2"),
	drillStep(6, SIX.lowLeft),
	forgeStep(6, SIX.lowLeft),
	drillStep(6, SIX.edgeRight),
	forgeStep(6, SIX.edgeRight),
	drillStep(6, SIX.edgeLeft),
	forgeStep(6, SIX.edgeLeft),
	{
		id = "5-battery-3",
		about = "Third battery Crafter, across the floor, with Blaze Engines through a tube",
		after = { 6, 1 },
		needs = { "5-battery-mk3", "5-left-forge" },
		ops = {
			clear(5, 15, 16),
			place("splitter", 5, 15, 16, N),
			tube("tube_in", 2, 5, 14, 16, W),
			clear(5, 7, 14, 7, 16),
			place("assembler", 5, 7, 14, S),
			tube("tube_out", 2, 5, 6, 15, E),
		},
	},
	{
		id = "6-star-3",
		about = "Third star Crafter, with Storm Batteries from the third battery Crafter",
		needs = { "5-battery-3", "6-star-2", "6-left-forge" },
		ops = {
			clear(5, 7, 20, 9, 22),
			place("sorter", 5, 7, 20, S, "storm_battery"),
			tube("tube_in", 3, 5, 7, 21, S),
			belt(5, { 8, 20, 8, 22, 9, 22 }, E),
			clear(6, 7, 14, 7, 16),
			place("assembler", 6, 7, 14, S),
			tube("tube_out", 3, 6, 6, 15, E),
		},
	},
	mk(2, "5-battery-3", "third battery Crafter", 5, 7, 14, "5-battery-3"),
	mk(2, "6-star-3", "third star Crafter", 6, 7, 14, "6-star-3"),
	{
		-- Beside the third, fed the way the second is.
		id = "6-star-4",
		about = "Fourth star Crafter, beside the third",
		needs = { "6-star-3-mk2" },
		ops = {
			clear(5, 7, 19),
			place("splitter", 5, 7, 19, S),
			tube("tube_in", 5, 5, 6, 19, W),
			place("assembler", 6, 2, 14, S),
			tube("tube_out", 5, 6, 1, 15, E),
			clear(6, 7, 9),
			place("splitter", 6, 7, 9, S),
			belt(6, { 6, 9, 2, 9, 2, 13 }, S),
			belt(6, { 4, 17, 6, 17 }, E),
		},
	},
	mk(3, "5-battery-3", "third battery Crafter", 5, 7, 14, "5-battery-3-mk2"),
	mk(3, "6-star-3", "third star Crafter", 6, 7, 14, "6-star-3-mk2"),
	mk(2, "6-star-4", "fourth star Crafter", 6, 2, 14, "6-star-4"),
	mk(3, "6-star-4", "fourth star Crafter", 6, 2, 14, "6-star-4-mk2"),
}
for _, geode in SIX_GEODES do
	splice(six, geodeSteps(6, geode.id, geode.rot, geode.spots))
end

for level = 2, 3 do
	for _, from in SIX_LINES do
		splice(six, lineTier(6, from, level))
	end
	for _, geode in SIX_GEODES do
		splice(six, geodeTier(6, geode.id, geode.spots, level))
	end
end
Plans[6] = six

return Plans
