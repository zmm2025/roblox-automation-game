--!strict

local Grid = require("../../../src/shared/sim/Grid")
local Sim = require("../../../src/shared/sim/Sim")
local harness = require("../../harness")
local simkit = require("../../simkit")

local describe, it, expect = harness.describe, harness.it, harness.expect
local N, E, S, W = simkit.N, simkit.E, simkit.S, simkit.W
local put, run, join = simkit.put, simkit.run, simkit.join
local DX, DZ = Grid.DX, Grid.DZ

-- A drill in front of the Core, and the belt between them.
local LINE_NODES = { { x = 11, z = 17, item = "ore" } }
local LINE = join({ put("drill", 11, 17, S) }, run(12, 19, S, 3))

local function mostPerLane(world: Sim.World): number
	local most = 0
	local counts: { [any]: number } = {}
	world:forEachItem(1, nil, function(lane)
		counts[lane] = (counts[lane] or 0) + 1
		most = math.max(most, counts[lane])
	end)
	return most
end

describe("throughput", function()
	it("sells one item per 20 ticks from one Mk1 drill", function()
		local world = simkit.world(simkit.content(LINE_NODES), LINE)
		simkit.steps(world, 200)
		world:drainStats(1)
		for _ = 1, 20 do
			simkit.steps(world, 20)
			local stats = world:drainStats(1)
			expect(simkit.total(stats.soldCount, "ore")).toBe(1)
			expect(stats.soldValue).toBe(2)
		end
	end)

	it("fills a Mk1 belt with four Mk1 drills", function()
		local nodes = {}
		local layout = run(12, 8, S, 14)
		for _, z in { 10, 14 } do
			table.insert(nodes, { x = 10, z = z, item = "ore" })
			table.insert(nodes, { x = 13, z = z, item = "ore" })
			table.insert(layout, put("drill", 10, z, E))
			table.insert(layout, put("drill", 13, z, W))
		end
		local world = simkit.world(simkit.content(nodes), layout)
		simkit.steps(world, 400)
		world:drainStats(1)
		for _ = 1, 40 do
			simkit.steps(world, 10)
			expect(simkit.total(world:drainStats(1).soldCount, "ore")).toBe(2)
			expect(mostPerLane(world) <= 2).toBe(true)
		end
	end)

	it("carries an item every 120 units at every speed", function()
		for tier, perThousand in { 200, 400, 800 } do
			-- Two Mk3 drills on rich nodes make 667 items per 1,000 ticks, and four make 1,333.
			local nodes = {}
			local layout = run(12, 2, S, 20, 1, tier)
			for _, z in { 4, 8 } do
				table.insert(nodes, { x = 10, z = z, item = "ore", rich = true })
				table.insert(nodes, { x = 13, z = z, item = "ore", rich = true })
				table.insert(layout, put("drill", 10, z, E, { tier = 3 }))
				table.insert(layout, put("drill", 13, z, W, { tier = 3 }))
			end
			local world = simkit.world(simkit.content(nodes), layout)
			simkit.steps(world, 500)
			world:drainStats(1)
			simkit.steps(world, 1000)
			expect(simkit.total(world:drainStats(1).soldCount, "ore")).toBe(perThousand)
		end
	end)

	it("keeps a fast belt's items apart behind a slow one", function()
		local layout = join(
			{ put("drill", 11, 8, S, { tier = 3 }) },
			run(12, 10, S, 4, 1, 3),
			run(12, 14, S, 4, 1, 1),
			run(12, 18, S, 4, 1, 3)
		)
		local world = simkit.world(simkit.content({ { x = 11, z = 8, item = "ore", rich = true } }), layout)
		for _ = 1, 300 do
			world:step()
			expect(simkit.broken(world)).toBe(nil)
		end
		world:drainStats(1)
		simkit.steps(world, 500)
		expect(simkit.total(world:drainStats(1).soldCount, "ore")).toBe(100)
	end)
end)

describe("back-pressure", function()
	it("keeps items apart where a belt meets a splitter, too", function()
		local layout = join(
			{ put("drill", 11, 8, S, { tier = 3 }) },
			run(12, 10, S, 4, 1, 3),
			{ put("splitter", 12, 14, S) },
			run(12, 15, S, 7)
		)
		local world = simkit.world(simkit.content({ { x = 11, z = 8, item = "ore", rich = true } }), layout)
		local belt = (world.plots[1].byId[simkit.id(world, 12, 13)] :: any).lanes[1]
		local splitter = (world.plots[1].byId[simkit.id(world, 12, 14)] :: any).lanes[1]
		local close = 0
		for _ = 1, 300 do
			world:step()
			if belt.n > 0 and splitter.n > 0 then
				close += 1
				expect(belt.length - belt.pos[1] + splitter.pos[splitter.n] >= Grid.SPACING).toBe(true)
			end
		end
		expect(close > 100).toBe(true)
	end)

	it("fills a blocked belt with 2 items per cell and stalls the drill", function()
		local layout = join({ put("drill", 11, 8, S) }, run(12, 10, S, 5))
		local world = simkit.world(simkit.content({ { x = 11, z = 8, item = "ore" } }), layout)
		simkit.steps(world, 600)
		local counts: { [any]: number } = {}
		local spots: { string } = {}
		world:forEachItem(1, 1, function(lane, pos)
			counts[lane] = (counts[lane] or 0) + 1
			table.insert(spots, `{lane.z}:{pos}`)
		end)
		local lanes = 0
		for _, count in counts do
			lanes += 1
			expect(count).toBe(2)
		end
		expect(lanes).toBe(5)

		local drill = simkit.id(world, 11, 8)
		local status, progress, _, waiting = world:view(1, drill)
		expect(status).toBe("BlockedOutput")
		expect(progress).toBe(1000)
		expect(waiting).toBe(1)
		expect(simkit.total(world:drainStats(1).produced, "ore")).toBe(11)

		simkit.steps(world, 400)
		expect(simkit.riding(world)).toBe(10)
		expect(simkit.total(world:drainStats(1).produced, "ore")).toBe(0)
		local after: { string } = {}
		world:forEachItem(1, 1, function(lane, pos)
			table.insert(after, `{lane.z}:{pos}`)
		end)
		expect(after).toEqual(spots)
	end)

	it("starts moving again once there is somewhere to go", function()
		local layout = join({ put("drill", 11, 8, S) }, run(12, 10, S, 5))
		local world = simkit.world(simkit.content({ { x = 11, z = 8, item = "ore" } }), layout)
		simkit.steps(world, 600)
		for _, entry in run(12, 15, S, 7) do
			local command = entry :: any
			command.kind = "Place"
			world:apply(1, command)
		end
		simkit.steps(world, 600)
		local stats = world:drainStats(1)
		local drill = simkit.held(world, "ore").leaving
		expect(simkit.total(stats.produced, "ore")).toBe(
			simkit.total(stats.soldCount, "ore") + simkit.riding(world) + drill
		)
		expect(simkit.total(stats.soldCount, "ore") > 20).toBe(true)
	end)
end)

-- The items sold, in order, as one string.
local function sales(world: Sim.World): string
	local sold = {}
	for _, event in world:drainStats(1).events do
		if event.kind == "Sold" then
			table.insert(sold, string.sub(event.item, 1, 1))
		end
	end
	return table.concat(sold)
end

describe("taking turns", function()
	local nodes = { { x = 6, z = 12, item = "ore" }, { x = 17, z = 12, item = "coal" } }

	it("alternates two belts that feed one", function()
		local layout = join(
			{ put("drill", 6, 12, E, { tier = 3 }), put("drill", 17, 12, W, { tier = 3 }) },
			run(8, 12, E, 4),
			run(16, 13, W, 4),
			run(12, 12, S, 10)
		)
		-- Both reach the belt at x = 12: one on row 12 and the other a cell further along.
		local world = simkit.world(simkit.content(nodes), layout)
		simkit.steps(world, 400)
		sales(world)
		simkit.steps(world, 500)
		local sold = sales(world)
		expect(#sold).toBe(100)
		expect(string.match(sold, "oo")).toBe(nil)
		expect(string.match(sold, "cc")).toBe(nil)
	end)

	it("alternates two drills beside one belt cell", function()
		local beside = { { x = 10, z = 11, item = "ore" }, { x = 13, z = 11, item = "coal" } }
		local layout =
			join({ put("drill", 10, 11, E, { tier = 3 }), put("drill", 13, 11, W, { tier = 3 }) }, run(12, 12, S, 10))
		local world = simkit.world(simkit.content(beside), layout)
		simkit.steps(world, 400)
		sales(world)
		simkit.steps(world, 500)
		local sold = sales(world)
		expect(#sold).toBe(100)
		expect(string.match(sold, "oo")).toBe(nil)
		expect(string.match(sold, "cc")).toBe(nil)
	end)

	it("lets a slow feeder in beside a full one", function()
		local layout = join(
			{ put("drill", 6, 12, E, { tier = 3 }), put("drill", 17, 12, W) },
			run(8, 12, E, 4),
			run(16, 13, W, 4),
			run(12, 12, S, 10)
		)
		local world = simkit.world(simkit.content(nodes), layout)
		simkit.steps(world, 400)
		sales(world)
		simkit.steps(world, 400)
		local _, coal = string.gsub(sales(world), "c", "c")
		expect(coal).toBe(20)
	end)

	it("splits three ways evenly", function()
		local layout = join({
			put("drill", 11, 4, S, { tier = 3 }),
			put("splitter", 12, 10, S),
			put("portal", 12, 15, N),
			put("portal", 17, 10, N),
			put("portal", 6, 10, N),
		}, run(12, 6, S, 4), run(12, 11, S, 4), run(13, 10, E, 4), run(11, 10, W, 4))
		local world = simkit.world(simkit.content({ { x = 11, z = 4, item = "ore" } }), layout)
		local bySeller: { [number]: number } = {}
		for _ = 1, 2000 do
			world:step()
			for _, event in world:drainStats(1).events do
				if event.kind == "Sold" then
					bySeller[event.seller] = (bySeller[event.seller] or 0) + 1
				end
			end
			local least, most = math.huge, 0
			for _, portal in { simkit.id(world, 12, 15), simkit.id(world, 17, 10), simkit.id(world, 6, 10) } do
				least = math.min(least, bySeller[portal] or 0)
				most = math.max(most, bySeller[portal] or 0)
			end
			expect(most - least <= 1).toBe(true)
		end
		expect(bySeller[simkit.id(world, 12, 15)] > 100).toBe(true)
	end)

	it("splits between the outputs that aren't blocked", function()
		local layout = join({
			put("drill", 11, 4, S, { tier = 3 }),
			put("splitter", 12, 10, S),
			put("portal", 17, 10, N),
			put("portal", 6, 10, N),
		}, run(12, 6, S, 4), run(12, 11, S, 2), run(13, 10, E, 4), run(11, 10, W, 4))
		local world = simkit.world(simkit.content({ { x = 11, z = 4, item = "ore" } }), layout)
		simkit.steps(world, 300)
		world:drainStats(1)
		simkit.steps(world, 1000)
		local right, left = 0, 0
		for _, event in world:drainStats(1).events do
			if event.kind == "Sold" then
				if event.seller == simkit.id(world, 17, 10) then
					right += 1
				else
					left += 1
				end
			end
		end
		expect(right + left).toBe(200)
		expect(math.abs(right - left) <= 1).toBe(true)
	end)

	it("shares a merge between a splitter and a belt", function()
		-- The splitter feeds the same belt as another drill does, and has nowhere else to send items.
		local layout = join({
			put("drill", 6, 12, E, { tier = 3 }),
			put("splitter", 11, 12, E),
			put("drill", 17, 12, W, { tier = 3 }),
		}, run(8, 12, E, 3), run(16, 13, W, 4), run(12, 12, S, 10))
		local world = simkit.world(simkit.content(nodes), layout)
		simkit.steps(world, 400)
		sales(world)
		simkit.steps(world, 1000)
		local sold = sales(world)
		local _, ore = string.gsub(sold, "o", "o")
		expect(#sold).toBe(200)
		expect(ore).toBe(100)
	end)

	it("gives a splitter its turn at a full belt right beside it", function()
		-- Its other way out goes to a belt, then straight to a portal.
		for _, ahead in { run(12, 11, S, 11), { put("portal", 11, 11, N) } } do
			local layout = join({
				put("drill", 11, 4, S, { tier = 3 }),
				put("drill", 13, 4, S, { tier = 3 }),
				put("splitter", 12, 10, S),
				put("portal", 13, 17, N),
			}, run(12, 6, S, 4), run(13, 6, S, 11), ahead)
			local content = simkit.content({ { x = 11, z = 4, item = "ore" }, { x = 13, z = 4, item = "coal" } })
			local world = simkit.world(content, layout)
			simkit.steps(world, 600)
			world:drainStats(1)
			simkit.steps(world, 1000)
			local beside = simkit.id(world, 13, 17)
			local sold = { ore = 0, coal = 0 }
			for _, event in world:drainStats(1).events do
				if event.kind == "Sold" and event.seller == beside then
					sold[event.item] += 1
				end
			end
			expect(sold).toEqual({ ore = 100, coal = 100 })
		end
	end)
end)

describe("sorters", function()
	local nodes = { { x = 6, z = 8, item = "ore" }, { x = 6, z = 11, item = "coal" } }
	-- Both drills feed one belt, which a sorter splits: ahead to one portal, and left or right to the others.
	local function sorted(filter: string?): { [number]: string }
		local layout = join({
			put("drill", 6, 8, E),
			put("drill", 6, 11, E),
			put("sorter", 8, 16, S, { filter = filter }),
			put("portal", 8, 19, N),
			put("portal", 4, 16, N),
			put("portal", 12, 16, N),
		}, run(8, 8, S, 8), run(8, 17, S, 2), run(9, 16, E, 3), run(7, 16, W, 2))
		local world = simkit.world(simkit.content(nodes), layout)
		world:apply(1, { kind = "SetNextVariant", drillId = simkit.id(world, 6, 8), variant = "shiny" })
		simkit.steps(world, 1000)
		local at = { [simkit.id(world, 8, 19)] = 1, [simkit.id(world, 4, 16)] = 2, [simkit.id(world, 12, 16)] = 3 }
		local kinds: { { [string]: boolean } } = { {}, {}, {} }
		for _, event in world:drainStats(1).events do
			if event.kind == "Sold" then
				kinds[at[event.seller]][`{event.variant} {event.item}`] = true
			end
		end
		local result = {}
		for i, set in kinds do
			local names = {}
			for name in set do
				table.insert(names, name)
			end
			table.sort(names)
			result[i] = table.concat(names, ", ")
		end
		return result
	end

	it("sends its item ahead and the rest to the sides", function()
		expect(sorted("coal")).toEqual({ "none coal", "none ore", "none ore, shiny ore" })
	end)

	it("can pick out variants", function()
		expect(sorted("any_variant")[1]).toBe("shiny ore")
	end)

	it("splits everything when it isn't set", function()
		expect(sorted(nil)[1] ~= "").toBe(true)
	end)

	it("waits when the side an item needs has nothing on it", function()
		local layout = join(
			{ put("drill", 11, 8, S), put("sorter", 12, 12, S, { filter = "coal" }) },
			run(12, 10, S, 2),
			run(12, 13, S, 9)
		)
		local world = simkit.world(simkit.content({ { x = 11, z = 8, item = "ore" } }), layout)
		simkit.steps(world, 600)
		expect(world:drainStats(1).soldValue).toBe(0)
		expect(simkit.riding(world)).toBe(6)
	end)
end)

describe("lifts", function()
	it("takes items down a floor and back up", function()
		local layout = join({
			put("drill", 11, 4, S),
			put("lift", 12, 8, S, { config = 0 }),
			put("lift", 12, 11, S, { floor = 2, config = 1 }),
		}, run(12, 6, S, 2), run(12, 9, S, 2, 2), run(12, 12, S, 10))
		local world = simkit.world(simkit.content({ { x = 11, z = 4, item = "ore" } }), layout)
		local onFloor: { [number]: boolean } = {}
		for _ = 1, 600 do
			world:step()
			world:forEachItem(1, 2, function(lane)
				if lane.typeId == "belt" then
					onFloor[2] = true
				end
			end)
		end
		expect(onFloor[2]).toBe(true)
		local stats = world:drainStats(1)
		expect(simkit.total(stats.soldCount, "ore") > 10).toBe(true)
		for _, event in stats.events do
			if event.kind == "Sold" then
				expect(event.seller).toBe(-1)
			end
		end
	end)

	it("delivers to the Core of the floor it goes to", function()
		local layout =
			join({ put("drill", 11, 14, S), put("lift", 12, 17, S) }, run(12, 16, S, 1), run(12, 18, S, 4, 2))
		local world = simkit.world(simkit.content({ { x = 11, z = 14, item = "ore" } }), layout)
		simkit.steps(world, 400)
		local sold = 0
		for _, event in world:drainStats(1).events do
			if event.kind == "Sold" then
				expect(event.seller).toBe(-2)
				sold += 1
			end
		end
		expect(sold > 5).toBe(true)
	end)

	it("takes 50 ticks at Mk1", function()
		local world = simkit.world(simkit.content(), { put("lift", 12, 17, S) })
		local lift = world.plots[1].byId[simkit.id(world, 12, 17)].lanes[1]
		expect(lift.length / lift.speed).toBe(50)
		expect(lift.exitFloor).toBe(2)
	end)
end)

describe("bridges", function()
	local nodes = { { x = 11, z = 4, item = "ore" }, { x = 4, z = 12, item = "coal" } }

	local function crossing(coalFromWest: boolean): Sim.World
		local across = if coalFromWest
			then join({ put("drill", 4, 12, E), put("portal", 18, 12, N) }, run(6, 12, E, 6), run(13, 12, E, 5))
			else join(
				{ put("drill", 4, 12, S), put("portal", 5, 15, N) },
				run(5, 14, E, 12),
				run(17, 14, N, 2),
				run(17, 12, W, 5),
				run(11, 12, W, 5)
			)
		local down = join({ put("drill", 11, 4, S), put("bridge", 12, 12, S) }, run(12, 6, S, 6), run(12, 13, S, 9))
		return simkit.world(simkit.content(nodes), join(down, across))
	end

	it("never mixes the lanes that cross", function()
		local world = crossing(true)
		simkit.steps(world, 1000)
		local core, portal = 0, 0
		for _, event in world:drainStats(1).events do
			if event.kind == "Sold" then
				expect(event.item).toBe(if event.seller == -1 then "ore" else "coal")
				if event.seller == -1 then
					core += 1
				else
					portal += 1
				end
			end
		end
		expect(core > 20 and portal > 20).toBe(true)
	end)

	local function crossingDir(layout: any): number?
		local world = simkit.world(simkit.content(), layout)
		return world:crossing(1, simkit.id(world, 12, 12))
	end

	it("says which buildings have no crossing lane", function()
		local world = simkit.world(simkit.content(), { put("belt", 5, 5, E), put("bridge", 12, 12, S) })
		expect(world:crossing(1, simkit.id(world, 12, 12))).toBe(W)
		expect(world:crossing(1, simkit.id(world, 5, 5))).toBe(nil)
		expect(world:crossing(1, -5000)).toBe(nil)
	end)

	it("sends the crossing lane away from what feeds it", function()
		local bridge = put("bridge", 12, 12, S)
		expect(crossingDir({ bridge })).toBe(W)
		expect(crossingDir({ bridge, put("belt", 11, 12, E) })).toBe(E)
		expect(crossingDir({ bridge, put("belt", 13, 12, W) })).toBe(W)
		expect(crossingDir({ bridge, put("belt", 11, 12, E), put("belt", 13, 12, W) })).toBe(W)
		expect(crossingDir({ bridge, put("splitter", 11, 12, S) })).toBe(E)
		expect(crossingDir({ bridge, put("bridge", 11, 12, N), put("belt", 10, 12, E) })).toBe(E)
		expect(crossingDir({ bridge, put("bridge", 11, 12, E) })).toBe(E)
		-- A lift feeds it where it comes out, up from floor 2, and not where it goes in.
		expect(crossingDir({ bridge, put("lift", 11, 12, E, { floor = 2, config = 1 }) })).toBe(E)
		expect(crossingDir({ bridge, put("lift", 11, 12, E, { floor = 1, config = 0 }) })).toBe(W)
	end)

	-- The rule as first written: every bridge looked at again after each one that nothing decides.
	local function slowDirections(plot: any): { [number]: number }
		local known: { [number]: number } = {}
		local bridges = {}
		for _, building in plot.list do
			if building.typeId == "bridge" then
				table.insert(bridges, building)
			end
		end
		local function sends(x: number, z: number, dir: number): boolean
			if x < 0 or z < 0 or x > 23 or z > 23 then
				return false
			end
			local from = plot.grid[1][z * 24 + x + 1]
			if not from then
				return false
			elseif from.typeId == "splitter" then
				return dir ~= (from.rot + 2) % 4
			end
			return dir == from.rot or (from.typeId == "bridge" and dir == known[from.id])
		end
		local function settle()
			local changed = true
			while changed do
				changed = false
				for _, bridge in bridges do
					if known[bridge.id] == nil then
						local right, left = (bridge.rot + 1) % 4, (bridge.rot + 3) % 4
						local fromLeft = sends(bridge.x + DX[left + 1], bridge.z + DZ[left + 1], right)
						local fromRight = sends(bridge.x + DX[right + 1], bridge.z + DZ[right + 1], left)
						if fromLeft ~= fromRight then
							known[bridge.id] = if fromLeft then right else left
							changed = true
						end
					end
				end
			end
		end
		settle()
		for _, bridge in bridges do
			if known[bridge.id] == nil then
				known[bridge.id] = (bridge.rot + 1) % 4
				settle()
			end
		end
		return known
	end

	it("points crowds of bridges the way the rule says", function()
		local rng = simkit.rng(20)
		local undecided = 0
		for _ = 1, 60 do
			local layout = {}
			local bridgesIn10 = rng(4, 10)
			for z = 0, 11 do
				for x = 0, 11 do
					if rng(1, 10) <= 8 then
						local typeId = if rng(1, 10) <= bridgesIn10
							then "bridge"
							elseif rng(1, 4) == 1 then "splitter"
							else "belt"
						table.insert(layout, put(typeId, x, z, rng(0, 3)))
					end
				end
			end
			local world = simkit.world(simkit.content(), layout)
			for id, dir in slowDirections(world.plots[1]) do
				expect(world:crossing(1, id)).toBe(dir)
				undecided += 1
			end
		end
		expect(undecided > 2000).toBe(true)
	end)

	-- Counts how often the layout is looked at, since time depends on the PC. 480 bridges used to take 43 looks each,
	-- against 17 each for 96.
	it("costs about the same for each bridge, however many there are", function()
		local function looksPerBridge(rows: number): number
			local layout = {}
			for z = 0, rows - 1 do
				for x = 0, 23 do
					table.insert(layout, put("bridge", x, z, N))
				end
			end
			local world = simkit.world(simkit.content(), layout)
			local plot = world.plots[1]
			local looks = 0
			local cells = plot.grid[1]
			plot.grid[1] = setmetatable({}, {
				__index = function(_, key)
					looks += 1
					return cells[key]
				end,
			}) :: any
			plot.dirty = true
			world:step()
			plot.grid[1] = cells
			return looks / #layout
		end
		expect(looksPerBridge(20) < looksPerBridge(4) * 2).toBe(true)
	end)

	it("keeps its items when the crossing lane turns around", function()
		local world = simkit.world(
			simkit.content(nodes),
			join({ put("drill", 4, 12, E), put("bridge", 12, 12, S) }, run(6, 12, E, 6))
		)
		simkit.steps(world, 600)
		local before = simkit.riding(world)
		world:apply(1, { kind = "Remove", id = simkit.id(world, 11, 12) })
		world:apply(1, { kind = "Place", typeId = "belt", floor = 1, x = 13, z = 12, rot = W })
		world:step()
		-- Only the two items on the belt that was removed are gone.
		expect(simkit.riding(world)).toBe(before - 2)
		expect(simkit.broken(world)).toBe(nil)
		local bridge = world.plots[1].byId[simkit.id(world, 12, 12)]
		expect(bridge.lanes[2].dir).toBe(W)
		expect(bridge.lanes[2].n).toBe(2)
	end)
end)

describe("loops", function()
	-- A ring of belts clockwise from (8, 8), with a drill feeding one side.
	local function ring(size: number): any
		return join(
			run(8, 8, E, size),
			run(8 + size, 8, S, size),
			run(8 + size, 8 + size, W, size),
			run(8, 8 + size, N, size)
		)
	end

	it("neither crashes nor loses items when nothing can leave", function()
		local layout = join(ring(4), { put("drill", 10, 4, S) }, run(11, 6, S, 2))
		local world = simkit.world(simkit.content({ { x = 10, z = 4, item = "ore" } }), layout)
		local produced = 0
		for _ = 1, 3000 do
			world:step()
			produced += simkit.total(world:drainStats(1).produced, "ore")
			expect(simkit.riding(world) + simkit.held(world, "ore").leaving).toBe(produced)
			expect(simkit.broken(world)).toBe(nil)
		end
		expect(produced > 30).toBe(true)
	end)

	it("keeps flowing when there is a way out", function()
		local layout = join(ring(4), { put("drill", 10, 4, S) }, run(11, 6, S, 2))
		for index, entry in layout do
			if entry.x == 12 and entry.z == 10 then
				layout[index] = put("splitter", 12, 10, S)
			end
		end
		table.insert(layout, put("portal", 13, 10, N))
		local world = simkit.world(simkit.content({ { x = 10, z = 4, item = "ore" } }), layout)
		simkit.steps(world, 2000)
		world:drainStats(1)
		simkit.steps(world, 2000)
		expect(simkit.total(world:drainStats(1).soldCount, "ore")).toBe(100)
	end)
end)

describe("forEachItem", function()
	it("says where each item is and keeps its identity", function()
		local layout = join({ put("drill", 11, 8, S) }, run(12, 10, E, 1), run(13, 10, S, 1))
		local world = simkit.world(simkit.content({ { x = 11, z = 8, item = "ore" } }), layout)
		simkit.steps(world, 22)
		local seen: { any } = {}
		local function look()
			table.clear(seen)
			world:forEachItem(1, 1, function(lane, pos, item, variant, uid, side)
				table.insert(seen, {
					x = lane.x,
					z = lane.z,
					dir = lane.dir,
					pos = pos,
					item = world:itemId(item),
					variant = world:variantId(variant),
					uid = uid,
					side = side,
				})
			end)
		end
		look()
		-- It came out of the drill, so it entered from the north.
		expect(seen).toEqual({
			{ x = 12, z = 10, dir = E, pos = 24 * 4, item = "ore", variant = "none", uid = 1, side = N },
		})
		simkit.steps(world, 8)
		look()
		expect(seen).toEqual({
			{ x = 13, z = 10, dir = S, pos = 24 * 2, item = "ore", variant = "none", uid = 1, side = W },
		})
	end)

	it("only visits the floor asked for", function()
		local world = simkit.world(simkit.content(LINE_NODES), LINE)
		simkit.steps(world, 100)
		local count = 0
		world:forEachItem(1, 2, function()
			count += 1
		end)
		expect(count).toBe(0)
		expect(simkit.riding(world) > 0).toBe(true)
	end)
end)
