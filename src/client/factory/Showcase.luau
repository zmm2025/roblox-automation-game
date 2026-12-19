--!strict
-- A factory on six floors that uses everything there is to draw, for DemoSource. No Roblox APIs, so the tests run it
-- under Lune.

local N, E, S, W = 0, 1, 2, 3
local UP = 1

-- Cells along each side of a floor.
local SIZE = 24
-- The width and depth of each building that isn't a single cell.
local WIDTHS: { [string]: number } =
	{ drill = 2, forge = 2, cracker = 2, cash_portal = 2, assembler = 3, generator = 2 }

type Point = { number }

-- The simulation's LayoutBuilding.
type Building = {
	typeId: string,
	floor: number,
	x: number,
	z: number,
	rot: number,
	tier: number?,
	config: number?,
	filter: string?,
}

local Showcase = {
	floors = 6,
}

local function sign(number: number): number
	return if number > 0 then 1 elseif number < 0 then -1 else 0
end

-- Puts buildings in a list. The floors are the same on both sides, so anything on the left can also go on the right.
local function builder(list: { Building }, taken: { [string]: boolean }, flipped: boolean)
	local function put(
		typeId: string,
		floor: number,
		x: number,
		z: number,
		rot: number,
		tier: number?,
		config: number?,
		filter: string?
	)
		local width = WIDTHS[typeId] or 1
		local atX = if flipped then SIZE - width - x else x
		for cellX = atX, atX + width - 1 do
			for cellZ = z, z + width - 1 do
				taken[`{floor} {cellX} {cellZ}`] = true
			end
		end
		table.insert(list, {
			typeId = typeId,
			floor = floor,
			x = atX,
			z = z,
			rot = if flipped and rot % 2 == 1 then 4 - rot else rot,
			tier = tier or 1,
			config = config or 0,
			filter = filter,
		})
	end

	-- A line of belts that goes from corner to corner, around whatever is already there, and ends facing `out`.
	local function belts(floor: number, tier: number, out: number, corners: { Point })
		local function belt(x: number, z: number, rot: number)
			local atX = if flipped then SIZE - 1 - x else x
			if not taken[`{floor} {atX} {z}`] then
				put("belt", floor, x, z, rot, tier)
			end
		end
		for i = 2, #corners do
			local x, z = corners[i - 1][1], corners[i - 1][2]
			local stepX, stepZ = sign(corners[i][1] - x), sign(corners[i][2] - z)
			local rot = if stepX > 0 then E elseif stepX < 0 then W elseif stepZ > 0 then S else N
			while x ~= corners[i][1] or z ~= corners[i][2] do
				belt(x, z, rot)
				x += stepX
				z += stepZ
			end
		end
		local last = corners[#corners]
		belt(last[1], last[2], out)
	end

	return put, belts
end

-- What both sides of a floor have.
local function buildSide(list: { Building }, taken: { [string]: boolean }, flipped: boolean)
	local put, belts = builder(list, taken, flipped)

	-- Floor 1. From the drill at the back, through a forge and down to the Core.
	belts(1, 3, S, { { 11, 7 }, { 10, 7 } })
	put("forge", 1, 10, 8, S, 3)
	belts(1, 3, W, { { 11, 10 } })
	put("splitter", 1, 10, 13, S, 3)
	put("bridge", 1, 10, 14, S, 3)
	belts(1, 3, S, { { 10, 10 }, { 10, 21 } })

	-- The drill beside the Core.
	put("drill", 1, 6, 16, S, 2)
	belts(1, 2, S, { { 6, 18 } })
	belts(1, 2, S, { { 7, 18 } })
	put("forge", 1, 6, 19, S, 2)
	belts(1, 2, E, { { 6, 21 }, { 8, 21 }, { 8, 22 }, { 9, 22 } })

	-- The one further back.
	put("drill", 1, 4, 9, S, 2)
	belts(1, 1, S, { { 4, 11 } })
	belts(1, 1, S, { { 5, 11 } })
	put("forge", 1, 4, 12, S, 2)

	-- From a lift to the machine in the middle.
	belts(1, 2, S, { { 3, 2 }, { 3, 3 }, { 9, 3 }, { 9, 5 }, { 7, 5 }, { 7, 9 } })

	-- From another lift, the long way round to the Core.
	belts(1, 1, E, {
		{ 8, 1 },
		{ 0, 1 },
		{ 0, 3 },
		{ 1, 3 },
		{ 1, 5 },
		{ 0, 5 },
		{ 0, 7 },
		{ 6, 7 },
		{ 6, 8 },
		{ 0, 8 },
		{ 0, 9 },
		{ 3, 9 },
		{ 3, 11 },
		{ 0, 11 },
		{ 0, 13 },
		{ 3, 13 },
		{ 3, 15 },
		{ 0, 15 },
		{ 0, 17 },
		{ 4, 17 },
		{ 4, 19 },
		{ 0, 19 },
		{ 0, 21 },
		{ 4, 21 },
		{ 4, 23 },
		{ 9, 23 },
	})

	-- Floor 2. Up the lift that the long way round starts from.
	put("lift", 2, 9, 1, W, 3, UP)
	belts(2, 2, W, { { 11, 5 } })
	belts(2, 2, W, { { 10, 1 } })
	put("drill", 2, 3, 6, N, 3)
	belts(2, 2, N, { { 3, 5 }, { 10, 5 }, { 10, 2 } })

	-- Back and forth to the Core.
	put("drill", 2, 5, 14, N, 3)
	belts(2, 1, E, {
		{ 5, 13 },
		{ 9, 13 },
		{ 9, 11 },
		{ 0, 11 },
		{ 0, 9 },
		{ 10, 9 },
		{ 10, 16 },
		{ 0, 16 },
		{ 0, 18 },
		{ 9, 18 },
		{ 9, 20 },
		{ 2, 20 },
		{ 2, 22 },
		{ 9, 22 },
	})

	-- Floor 3.
	put("drill", 3, 4, 15, S, 3)
	belts(3, 1, S, { { 4, 17 } })
	belts(3, 1, S, { { 5, 17 } })
	belts(
		3,
		1,
		E,
		{ { 11, 18 }, { 3, 18 }, { 3, 19 }, { 9, 19 }, { 9, 20 }, { 0, 20 }, { 0, 21 }, { 9, 21 }, { 9, 22 } }
	)
end

-- The buildings, as LoadLayout takes them.
function Showcase.layout(): { Building }
	local list: { Building } = {}
	local taken: { [string]: boolean } = {}
	local put, belts = builder(list, taken, false)

	-- Floor 1, down the middle.
	put("drill", 1, 11, 17, S, 3)
	belts(1, 1, S, { { 11, 19 }, { 11, 21 } })
	belts(1, 1, S, { { 12, 19 }, { 12, 21 } })
	put("drill", 1, 11, 5, S, 3)
	put("cash_portal", 1, 11, 12, S)

	-- On the left, geodes to gems.
	put("cracker", 1, 6, 10, E, 2)
	belts(1, 2, E, { { 8, 10 }, { 9, 10 } })
	belts(1, 2, E, { { 8, 11 }, { 9, 11 } })
	-- And bars over to the right.
	put("splitter", 1, 8, 14, E, 2)
	belts(1, 2, E, { { 4, 14 }, { 9, 14 } })
	belts(1, 2, S, { { 8, 15 }, { 8, 20 } })

	-- On the right, Solar Crowns up from floor 3, sold.
	put("cash_portal", 1, 15, 10, W)
	put("splitter", 1, 16, 14, W, 2)
	belts(1, 2, W, { { 19, 14 }, { 16, 14 } })
	belts(1, 2, S, { { 16, 15 }, { 15, 15 }, { 15, 20 } })

	-- Floor 2: geodes up to the left, lenses up to the right, and glowglass up both lifts in the middle.
	put("drill", 2, 7, 3, W, 2)
	belts(2, 2, W, { { 6, 4 }, { 6, 2 }, { 5, 2 } })
	put("lift", 2, 4, 2, W, 2, UP)
	belts(2, 2, E, { { 18, 2 } })
	put("lift", 2, 19, 2, E, 2, UP)
	put("drill", 2, 11, 9, N, 3)
	belts(2, 2, N, { { 11, 8 } })
	belts(2, 2, N, { { 12, 8 } })
	put("forge", 2, 11, 6, N, 3)
	put("drill", 2, 15, 3, N, 2)
	belts(2, 2, N, { { 16, 2 }, { 13, 2 } })
	put("drill", 2, 11, 16, S, 3)
	belts(2, 1, S, { { 11, 18 }, { 11, 21 } })
	belts(2, 1, S, { { 12, 18 }, { 12, 21 } })

	-- Floor 3: Solar Crowns from one Drill. Half its ore goes straight into the Crafter, and the other half through a
	-- Forge and in at the Crafter's other side as Prism Crystals. The crowns go up the lifts.
	put("drill", 3, 11, 3, E, 3)
	put("assembler", 3, 14, 3, N, 2)
	belts(3, 2, E, { { 13, 3 } })
	belts(3, 2, S, { { 13, 4 }, { 13, 6 } })
	put("forge", 3, 13, 7, E, 2)
	belts(3, 2, N, { { 15, 8 }, { 15, 6 } })
	belts(3, 2, E, { { 14, 2 }, { 16, 2 } })
	put("lift", 3, 17, 2, E, 2, UP)
	put("drill", 3, 11, 16, S, 3)

	-- Floor 4: Emberstone to bars, and to Magma Cells that fuel a Generator.
	put("drill", 4, 11, 14, S, 2)
	belts(4, 2, S, { { 11, 16 } })
	belts(4, 2, S, { { 12, 16 } })
	put("forge", 4, 11, 17, S, 2)
	belts(4, 2, S, { { 11, 19 }, { 11, 21 } })
	belts(4, 2, S, { { 12, 19 }, { 12, 21 } })
	put("drill", 4, 5, 14, S, 2)
	belts(4, 1, S, { { 5, 16 } })
	belts(4, 1, S, { { 6, 16 } })
	put("assembler", 4, 5, 17, S, 2)
	belts(4, 1, E, { { 5, 20 } })
	belts(4, 1, S, { { 6, 20 } })
	belts(4, 1, S, { { 7, 20 } })
	put("generator", 4, 6, 21, S, 2)

	-- Floor 5: a Sorter picks the Bolt Crystals out of a Storm Vault vein's Voltite.
	put("drill", 5, 11, 15, S, 2)
	belts(5, 2, S, { { 11, 17 } })
	put("sorter", 5, 11, 18, S, 2, nil, "bolt_crystal")
	belts(5, 2, S, { { 11, 19 }, { 11, 21 } })
	belts(5, 2, S, { { 12, 17 }, { 12, 21 } })
	belts(5, 2, S, { { 10, 18 }, { 10, 21 } })

	-- Floor 6: Stardust the long way round, and the short way by cargo tube.
	put("drill", 6, 3, 12, S, 2)
	belts(6, 1, S, { { 3, 14 } })
	put("tube_in", 6, 3, 15, S, 1, 3)
	put("tube_out", 6, 10, 19, S, 1, 3)
	belts(6, 1, S, { { 10, 20 }, { 10, 21 } })
	belts(6, 1, S, { { 4, 14 }, { 4, 18 }, { 12, 18 }, { 12, 21 } })

	buildSide(list, taken, false)
	buildSide(list, taken, true)

	-- The rest of the way over the bridges to the right, and down to the Core.
	belts(1, 2, E, { { 11, 14 }, { 12, 14 } })
	belts(1, 2, S, { { 15, 14 }, { 14, 14 }, { 14, 21 } })
	return list
end

return Showcase
