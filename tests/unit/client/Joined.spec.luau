--!strict
-- Lines that run into each other, as they do when a player joins one to the next: two things on one belt into a machine,
-- a machine's own work led back into it, a Splitter that sends some of it elsewhere. Real factories, and a player who does
-- each thing the card says and nothing else, for minutes on end: no step comes again and again, none is for what isn't
-- unlocked, and none is missing.
--   MEND_RUNS=6 lune run tests/run client/Joined                 6 for each quest, from a new number
--   MEND_SEED=1234 MEND_RUNS=6 lune run tests/run client/Joined  the same from 1234

local process = require("@lune/process")

local factories = require("./factories")
local harness = require("../../harness")
local kit = require("../build/kit")
local mending = require("./mending")
local place = require("../../place")

local Content = place.load("src/shared/content/Content")
local Kinds = place.load("src/client/factory/Kinds")
local Mend = place.load("src/client/guide/Mend")
local Preview = place.load("src/client/build/Preview")
local Slices = place.load("src/client/guide/Slices")
local Stalled = place.load("src/client/guide/Stalled")

local describe, it, expect = harness.describe, harness.it, harness.expect
local E, S, W = kit.E, kit.S, kit.W

local USUAL_SEED = 4
local RUNS = tonumber(process.env.MEND_RUNS or "")
local FIRST_SEED = tonumber(process.env.MEND_SEED or "") or if RUNS then os.time() % 1_000_000 else USUAL_SEED
local LONG = 1_200
-- The most often that one step may be done in one place, and a belt of old items be cleared.
local MOST_TIMES = Stalled.MOST_TIMES
local MOST_CLEARS = Stalled.MOST_OLD_CLEARS
-- The longest that nothing sells and nothing is said: what is on its way still counts for a while.
local MOST_SILENT = Stalled.COMING_SECONDS + 30

local function optionsFor(factory: any, layer: number, quest: number): any
	return { knows = factory.knows, has = mending.has(layer, quest), floors = layer, standing = layer }
end

local function put(typeId: string, floor: number, x: number, z: number, rot: number, config: number?): any
	return { kind = "Place", typeId = typeId, floor = floor, x = x, z = z, rot = rot, tier = 1, config = config }
end

local function row(floor: number, x: number, z: number, rot: number, count: number): { any }
	local list: { any } = {}
	for index = 0, count - 1 do
		local toX, toZ = x + ({ 0, 1, 0, -1 })[rot + 1] * index, z + ({ -1, 0, 1, 0 })[rot + 1] * index
		table.insert(list, put("belt", floor, toX, toZ, rot))
	end
	return list
end

local function build(world: any, ...: { any })
	for _, commands in { ... } do
		kit.apply(world, commands)
	end
end

-- What is wrong with how it went, as text.
local function wrongWith(seen: mending.Obeyed): string
	local list: { string } = {}
	for step, times in seen.done do
		if times > MOST_TIMES then
			table.insert(list, `done {times} times {step}`)
		end
	end
	-- One that a sale puts away before it is done may come back, but not for ever.
	for step, times in seen.times do
		if times > MOST_CLEARS then
			table.insert(list, `{times} times {step}`)
		end
	end
	if seen.cleared > MOST_CLEARS then
		table.insert(list, `cleared {seen.cleared} times`)
	end
	-- It ends with nothing to be done, only a word on what is wrong.
	if seen.isStuck then
		table.insert(list, `left with {seen.told}`)
	end
	if seen.locked then
		table.insert(list, `not unlocked: {seen.locked}`)
	end
	if seen.silent > MOST_SILENT then
		table.insert(list, `nothing sold or said for {seen.silent // 1} s`)
	end
	return if #list == 0 then "" else `{table.concat(list, ", ")}, after {table.concat(seen.steps, " | ")}`
end

describe("a Splitter that nothing gets out of", function()
	-- Old Sun Bars down the belt of a Glowspore line whose Splitter feeds two Forges.
	it("has its belt cleared, though there is a full belt at its side", function()
		local factory = factories.by(2, 2, {})
		local world = factory.world
		build(
			world,
			{ put("drill", 2, 13, 5, S), put("splitter", 2, 13, 11, S), put("forge", 2, 13, 12, S) },
			row(2, 13, 7, S, 4),
			row(2, 13, 14, S, 8),
			row(2, 14, 11, E, 2),
			{ put("forge", 2, 16, 11, E) }
		)
		mending.run(world, 20)
		local bar, ore = world.catalog.itemIndex.sunstone_bar, world.catalog.itemIndex.sporeglass_ore
		local left = 6
		for _ = 1, 900 do
			mending.run(world, 1)
			for _, lane in world:run(1, world:buildingAt(1, 2, 13, 7).id) :: any do
				if lane.x == 13 and lane.z == 7 and lane.n > 0 and left > 0 and lane.dat[1] % 1024 == ore then
					lane.dat[1] += bar - ore
					left -= 1
				end
			end
		end
		expect(left).toBe(0)
		local seen = mending.obey(world, { "glowglass" }, optionsFor(factory, 2, 2), 300, mending.random(1))
		expect(wrongWith(seen)).toBe("")
		expect(string.find(seen.steps[1], "^clear_belt") ~= nil).toBe(true)
		expect(seen.last > 290).toBe(true)
	end)
end)

describe("old items on more than one belt", function()
	-- Old Glowglass down the belt of a Prism line, whose Splitter has a dead end on one side and another Splitter on the other.
	it("are cleared until they are gone", function()
		local factory = factories.by(3, 2, {})
		local world = factory.world
		build(
			world,
			{ put("drill", 3, 9, 1, S) },
			row(3, 9, 3, S, 3),
			{ put("splitter", 3, 9, 6, S), put("forge", 3, 9, 7, S) },
			row(3, 9, 9, S, 13),
			row(3, 8, 6, W, 2),
			{ put("belt", 3, 10, 6, E), put("splitter", 3, 11, 6, E), put("forge", 3, 12, 6, E) }
		)
		mending.run(world, 20)
		local old, ore = world.catalog.itemIndex.glowglass, world.catalog.itemIndex.prism_ore
		local left = 14
		for _ = 1, 1_500 do
			mending.run(world, 1)
			for _, lane in world:run(1, world:buildingAt(1, 3, 9, 3).id) :: any do
				if lane.x == 9 and lane.z == 3 and lane.n > 0 and left > 0 and lane.dat[1] % 1024 == ore then
					lane.dat[1] += old - ore
					left -= 1
				end
			end
		end
		local seen = mending.obey(world, { "prism_lens" }, optionsFor(factory, 3, 2), 600, mending.random(1))
		expect(wrongWith(seen)).toBe("")
		expect(seen.last > 590).toBe(true)
		-- Most of them at once: at the Splitter alone it took a Clear for every one or two.
		expect(#seen.steps <= 4).toBe(true)
	end)
end)

describe("a Crafter with both of its parts on one belt", function()
	-- Quest 3.6's line, but the ore comes in by the lenses' belt. `isApart` leaves out the belt that joins them.
	local function crown(upgraded: string, isApart: boolean?): (any, any)
		local factory = factories.by(3, 6, { "3-crown" })
		local world = factory.world
		local gone: { any } = {}
		world:forEachBuilding(1, function(building)
			if building.floor == 3 and ((building.x == 17 and building.z <= 7) or building.x == 16) then
				table.insert(gone, { kind = "Remove", id = building.id })
			end
		end)
		build(
			world,
			gone,
			{ put("drill", 3, 21, 17, S), put("belt", 3, 21, 19, S) },
			row(3, 21, 20, W, if isApart then 2 else 3)
		)
		local at = if upgraded == "ore" then { 21, 17 } else { 18, 12 }
		if upgraded ~= "none" then
			build(world, { { kind = "SetTier", id = world:buildingAt(1, 3, at[1], at[2]).id, tier = 2 } })
		end
		return world, optionsFor(factory, 3, 6)
	end

	local ITEMS = { "sun_prism" }

	it("gets no step while it sells", function()
		local world, options = crown("none")
		local seen = mending.obey(world, ITEMS, options, 600, mending.random(1))
		expect(table.concat(seen.steps, " | ")).toBe("")
		expect(seen.sales > 200).toBe(true)
	end)

	for _, upgraded in { "ore", "lens" } do
		it(`gets a belt of its own for one of them, once there is too much {upgraded}`, function()
			local world, options = crown(upgraded)
			local seen = mending.obey(world, ITEMS, options, LONG, mending.random(1))
			expect(wrongWith(seen)).toBe("")
			-- For good: it said "Clear" 85 and 228 times.
			expect(#seen.steps <= 6).toBe(true)
			expect(seen.last > LONG - 10).toBe(true)
			expect(seen.sales > 400).toBe(true)
		end)

		it(`is never joined up that way by the guide itself, with more {upgraded}`, function()
			local world, options = crown(upgraded, true)
			local fix = mending.ask(world, ITEMS, options)
			expect(`{fix.id} {fix.pick}`).toBe("feed_part belt")
			local seen = mending.obey(world, ITEMS, options, LONG, mending.random(1))
			expect(wrongWith(seen)).toBe("")
			expect(#seen.steps).toBe(1)
			expect(seen.last > LONG - 10).toBe(true)
		end)
	end
end)

describe("a line that leaks into another", function()
	-- The balance player's line with a Splitter for one of its belts, and maybe a belt on from that.
	local function leaking(
		layer: number,
		quest: number,
		step: string,
		cell: { number },
		on: any?
	): (any, { string }, any)
		local factory = factories.by(layer, quest, { step })
		local world = factory.world
		mending.run(world, mending.WARM_TICKS)
		local belt = world:buildingAt(1, cell[1], cell[2], cell[3])
		expect(belt.typeId).toBe("belt")
		build(world, {
			{ kind = "Remove", id = belt.id },
			put("splitter", cell[1], cell[2], cell[3], belt.rot),
			on,
		})
		local item = Content.quests[layer][quest].goal.item
		return world, { item }, optionsFor(factory, layer, quest)
	end

	local function leak(...: any): mending.Obeyed
		local world, items, options = (leaking :: any)(...)
		return mending.obey(world, items, options, LONG, mending.random(1))
	end

	-- All that the card would say one after another, if nothing it had said before was any use.
	local function saidIn(...: any): { string }
		local world, items, options = (leaking :: any)(...)
		mending.run(world, mending.WARM_TICKS)
		local said: { string } = {}
		local spent: { [string]: boolean } = {}
		local function nameOf(fix: any): string
			local at = if fix.path then fix.path[1] else fix.spot or fix.building or { x = "", z = "" }
			return `{fix.id} {fix.pick or fix.part} {fix.item or ""} {at.x},{at.z}`
		end
		options.isSpent = function(fix: any): boolean
			return spent[nameOf(fix)] == true
		end
		for _ = 1, 12 do
			local fix = mending.ask(world, items, options)
			local name = if fix then nameOf(fix) else ""
			if fix == nil or spent[name] then
				break
			end
			spent[name] = true
			table.insert(said, name)
		end
		return said
	end

	local function isMended(seen: mending.Obeyed)
		expect(wrongWith(seen)).toBe("")
		expect(tostring(seen.told)).toBe("nil")
		expect(seen.last > LONG - 60).toBe(true)
	end

	-- Storm Batteries go back into their Crafter, as a part of layer 6's Pocket Star.
	it("gets no step towards what a layer that isn't open is needed for", function()
		local seen = leak(5, 9, "5-battery", { 5, 16, 19 })
		isMended(seen)
		for _, step in seen.steps do
			expect(string.find(step, "place_") == nil).toBe(true)
		end
		-- Nor if nothing else were any use.
		for _, step in saidIn(5, 9, "5-battery", { 5, 16, 19 }) do
			expect(string.find(step, "stars") == nil).toBe(true)
		end
	end)

	it("gets no step that changes nothing, such as a Splitter after a Splitter", function()
		local seen = leak(4, 8, "4-engine", { 3, 13, 13 }, put("belt", 3, 14, 13, E))
		isMended(seen)
		for _, step in seen.steps do
			expect(string.find(step, "place_here splitter") == nil).toBe(true)
		end
		-- There is one place at which a Splitter is of use, and eight at which a belt can only be laid on from it.
		local splitters = 0
		for _, step in saidIn(4, 8, "4-engine", { 3, 13, 13 }, put("belt", 3, 14, 13, E)) do
			splitters += if string.find(step, "place_here splitter") then 1 else 0
		end
		expect(splitters <= 1).toBe(true)
	end)

	it("is never told to belt what is belted already", function()
		local seen = leak(5, 4, "5-battery", { 4, 12, 15 }, put("belt", 4, 11, 15, W))
		isMended(seen)
		for _, step in seen.steps do
			expect(string.find(step, "join_part") == nil).toBe(true)
		end
		for _, step in saidIn(5, 4, "5-battery", { 4, 12, 15 }, put("belt", 4, 11, 15, W)) do
			expect(string.find(step, "join_part") == nil).toBe(true)
		end
	end)
end)

describe("a belt turned into another line", function()
	-- The balance player's lines with one of their belts turned right, or a Splitter there, and laid on into the last of
	-- some cells. `up` is a Drill on layer 4 to upgrade.
	local function turned(
		layer: number,
		quest: number,
		steps: { string },
		cell: { number },
		on: { { number } },
		up: { number }?,
		isSplit: boolean?
	): (any, { string }, any)
		local factory = factories.by(layer, quest, steps)
		local world = factory.world
		mending.run(world, mending.WARM_TICKS)
		local floor, x, z = cell[1], cell[2], cell[3]
		local belt = world:buildingAt(1, floor, x, z)
		expect(belt.typeId).toBe("belt")
		local path: { any } = {}
		for _, at in on do
			table.insert(path, { x = at[1], z = at[2] })
		end
		local list: { any } = {
			{ kind = "Remove", id = belt.id },
			if isSplit then put("splitter", floor, x, z, belt.rot) else put("belt", floor, x, z, (belt.rot + 3) % 4),
		}
		for _, command in Mend.lay(Preview.new(world, 1), floor, path) do
			table.insert(list, command)
		end
		build(world, list)
		if up then
			build(world, { { kind = "SetTier", id = world:buildingAt(1, 4, up[1], up[2]).id, tier = 2 } })
		end
		return world, { Content.quests[layer][quest].goal.item }, optionsFor(factory, layer, quest)
	end

	-- What the card would say next if turning the belt back were no use.
	local function saidElse(world: any, items: { string }, options: any): string
		mending.run(world, 600)
		options.isSpent = function(fix: any): boolean
			return fix.id == "turn_part"
		end
		local fix = mending.ask(world, items, options)
		return if fix then `{fix.id} {fix.pick} {fix.item}` else ""
	end

	-- Prism Ore goes into the Lanterns' lenses. A Drill on another rock would add to that, five times over.
	for _, case in
		{
			{ 3, 4, "3-lantern-1", { 3, 5, 16 }, { { 6, 16 }, { 6, 17 }, { 6, 18 }, { 6, 19 }, { 5, 19 } } },
			{ 4, 4, "4-engine", { 3, 12, 3 }, { { 13, 3 }, { 13, 4 }, { 13, 5 }, { 13, 6 }, { 13, 7 }, { 12, 7 } } },
		} :: { { any } }
	do
		it(`gets no Drills that are of no use, in quest {case[1]}.{case[2]}`, function()
			local world, items, options = turned(case[1], case[2], { case[3] }, case[4], case[5])
			local seen = mending.obey(world, items, options, 600, mending.random(1))
			expect(wrongWith(seen)).toBe("")
			expect(seen.last > 540).toBe(true)
			local drills = 0
			for _, step in seen.steps do
				drills += if string.find(step, "^place_drill") then 1 else 0
			end
			expect(drills <= 1).toBe(true)
			local other, otherItems, otherOptions = turned(case[1], case[2], { case[3] }, case[4], case[5])
			expect(string.find(saidElse(other, otherItems, otherOptions), "^place_drill") == nil).toBe(true)
		end)
	end

	-- The Lanterns' own belt back brings Glowglass down as well, which fills up the next Crafter for good.
	for _, case in { { 4, 4 }, { 4, 8 } } do
		it(`gets no belt that fills up the next machine, in quest {case[1]}.{case[2]}`, function()
			local world, items, options = turned(
				case[1],
				case[2],
				{ "4-engine" },
				{ 3, 13, 13 },
				{ { 14, 13 }, { 15, 13 } }
			)
			local seen = mending.obey(world, items, options, 600, mending.random(1))
			expect(wrongWith(seen)).toBe("")
			expect(seen.last > 540).toBe(true)
			local other, otherItems, otherOptions = turned(
				case[1],
				case[2],
				{ "4-engine" },
				{ 3, 13, 13 },
				{ { 14, 13 }, { 15, 13 } }
			)
			expect(string.find(saidElse(other, otherItems, otherOptions), "^feed_part belt") == nil).toBe(true)
		end)
	end

	-- The Bridge of the Crafter's line was cleared 6 and 14 times, for lenses that only waited for their Glowglass.
	it("has what doesn't belong there cleared first, and not what waits for its other part", function()
		local world, items, options = turned(
			4,
			4,
			{ "4-engine" },
			{ 3, 13, 14 },
			{ { 14, 14 }, { 14, 13 }, { 15, 13 } },
			{ 11, 11 }
		)
		local seen = mending.obey(world, items, options, 600, mending.random(1))
		expect(wrongWith(seen)).toBe("")
		expect(seen.last > 540).toBe(true)
		expect(#seen.steps <= 4).toBe(true)
	end)

	it("comes off when it leads one part into the other's line over a Bridge", function()
		local way = { { 13, 7 }, { 14, 7 }, { 15, 7 }, { 15, 8 }, { 15, 9 } }
		local world, items, options = turned(4, 8, { "4-engine" }, { 3, 12, 7 }, way, { 12, 7 }, true)
		local seen = mending.obey(world, items, options, 600, mending.random(1))
		expect(wrongWith(seen)).toBe("")
		expect(seen.last > 540).toBe(true)
		expect(#seen.steps <= 6).toBe(true)
	end)
end)

describe("lines joined at random", function()
	for layer = 2, 6 do
		it(`get steps that come to an end, on layer {layer}`, function()
			local problems: { string } = {}
			local joined, stopped = 0, 0
			for quest, def in Content.quests[layer] do
				local goal = def.goal
				if goal.kind ~= "sell" and goal.kind ~= "sellTag" then
					continue
				end
				local items = mending.wanted(goal)
				for run = 1, RUNS or 1 do
					local seed = FIRST_SEED + run
					-- One of them for each quest, turn about.
					local index = (seed + quest + layer) % #mending.JOINS + 1
					local random = mending.random(seed * 1_000 + layer * 100 + quest * 10 + index)
					-- Two more of the balance player's lines, to run into.
					local steps = table.clone(mending.LEAN[items[1]])
					local all = factories.steps(layer, quest)
					for _ = 1, 2 do
						local step = all[random(#all)]
						if not table.find(steps, step) then
							table.insert(steps, step)
						end
					end
					local factory = factories.by(layer, quest, steps)
					local world = factory.world
					mending.run(world, mending.WARM_TICKS)
					local what = if mending.sells(world, items)
						then mending.join(world, mending.JOINS[index], random)
						else nil
					if what == nil then
						continue
					end
					joined += 1
					local seen = mending.obey(world, items, optionsFor(factory, layer, quest), LONG, random)
					stopped += if #seen.steps > 0 then 1 else 0
					local wrong = wrongWith(seen)
					if wrong ~= "" then
						local lines = table.concat(steps, " ")
						table.insert(problems, `from {seed - 1}, quest {quest}, {lines}, {what}: {wrong}`)
					end
				end
			end
			if RUNS then
				print(
					`      layer {layer}: {joined} joined, {stopped} got a step, {#problems} went wrong, from {FIRST_SEED}`
				)
			end
			if #problems > 0 then
				error(table.concat(problems, "\n    "), 0)
			end
			expect(joined > 0).toBe(true)
		end)
	end
end)

describe("a plot that changes while it is looked over", function()
	-- The next look drops the search, but it may go on for a moment until then.
	it("ends the search without an error", function()
		local problems: { string } = {}
		local searches = 0
		-- With a machine turned round, or a Belt gone.
		for _, case in { { 2, 4, "turn" }, { 3, 6, "belt" }, { 5, 3, "turn" }, { 5, 9, "belt" } } :: { { any } } do
			local layer, quest = case[1], case[2]
			local items = mending.wanted(Content.quests[layer][quest].goal)
			for slices = 1, 60 do
				local factory = factories.by(layer, quest, mending.LEAN[items[1]])
				local world = factory.world
				mending.spoil(world, case[3], mending.random(7 + layer * 10 + quest))
				local options = optionsFor(factory, layer, quest)
				-- It stops at every four hundredth place it can.
				local at = 0
				local job = Slices.new(function(rest): any
					options.rest = rest
					return Mend.find(Preview.new(world, 1), items, options)
				end, function(): number
					at += 1
					return at
				end)
				for _ = 1, slices do
					job:run(400)
				end
				if job.done then
					break
				end
				searches += 1
				local gone: { any } = {}
				world:forEachBuilding(1, function(building)
					local kind = Kinds.of[building.typeId]
					if kind == "drill" or kind == "machine" then
						table.insert(gone, { kind = "Remove", id = building.id })
					end
				end)
				build(world, gone)
				local ok, problem = pcall(function(): any
					for _ = 1, 20_000 do
						job:run(400)
					end
					return nil
				end)
				if not ok then
					table.insert(problems, `{layer}.{quest} after {slices}: {problem}`)
				end
			end
		end
		expect(table.concat(problems, "\n")).toBe("")
		expect(searches > 10).toBe(true)
	end)
end)
