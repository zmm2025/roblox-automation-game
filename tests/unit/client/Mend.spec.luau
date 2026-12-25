--!strict
-- Breaks one thing in a factory in the middle of each quest of layers 2 to 6 that is only waited out, does nothing but
-- what the guide says, and holds it to getting the quest going again in the real simulation. The factories and what is
-- broken come from a number, as in GuideWalk.spec.
--   MEND_RUNS=20 lune run tests/run client/Mend                 20 of each kind for each quest, from a new number
--   MEND_SEED=1234 MEND_RUNS=20 lune run tests/run client/Mend  the same from 1234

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
local Spot = place.load("src/client/build/Spot")
local Stalled = place.load("src/client/guide/Stalled")
local Steps = place.load("src/client/guide/Steps")
local Supply = place.load("src/client/guide/Supply")

local describe, it, expect = harness.describe, harness.it, harness.expect
local N, E, S, W = kit.N, kit.E, kit.S, kit.W

local USUAL_SEED = 1
local RUNS = tonumber(process.env.MEND_RUNS or "")
local FIRST_SEED = tonumber(process.env.MEND_SEED or "") or if RUNS then os.time() % 1_000_000 else USUAL_SEED
-- The most steps to put one thing right.
local MOST_STEPS = 4

local GEMS = mending.wanted({ kind = "sellTag", tag = "gem" })
local function optionsFor(factory: any, layer: number, quest: number): any
	return { knows = factory.knows, has = mending.has(layer, quest), floors = layer, standing = layer }
end

-- Follows the guide, and says where it got stuck.
local function follow(world: any, items: { string }, options: any, random: mending.Random, most: number): { string }
	local followed = mending.follow(world, items, options, random, most)
	if not followed.ok then
		error(`{followed.why}, after {table.concat(followed.steps, " | ")}`, 0)
	end
	return followed.steps
end

describe("a quest whose line stops", function()
	for layer = 2, 6 do
		it(`is told what gets it going again, on layer {layer}`, function()
			local problems: { string } = {}
			local broken = 0
			for quest, def in Content.quests[layer] do
				local goal = def.goal
				if goal.kind ~= "sell" and goal.kind ~= "sellTag" then
					continue
				end
				local items = mending.wanted(goal)
				for index, kind in mending.KINDS do
					-- One of them for each quest, turn about, unless there are more runs.
					if RUNS == nil and (quest + layer) % #mending.KINDS + 1 ~= index then
						continue
					end
					for run = 1, RUNS or 1 do
						local random = mending.random((FIRST_SEED + run) * 1_000 + layer * 100 + quest * 10 + index)
						local factory = factories.by(layer, quest, mending.LEAN[items[1]])
						mending.run(factory.world, mending.WARM_TICKS)
						-- One that a new recipe has stopped needs nothing more to go wrong.
						local runs = mending.sells(factory.world, items)
						local what = if runs then mending.spoil(factory.world, kind :: any, random) else "nothing"
						if what == nil or mending.sells(factory.world, items) then
							continue
						end
						broken += 1
						local options = optionsFor(factory, layer, quest)
						local ok, problem = pcall(follow :: any, factory.world, items, options, random, MOST_STEPS)
						if not ok then
							table.insert(problems, `quest {quest}, {kind}, {what}: {problem}`)
						end
					end
				end
			end
			if RUNS then
				print(`      layer {layer}: {broken} lines stopped, {#problems} left stuck, from {FIRST_SEED}`)
			end
			if #problems > 0 then
				error(table.concat(problems, "\n    "), 0)
			end
			expect(broken > 0).toBe(true)
		end)
	end

	it("is told how to begin when nothing makes what it asks for", function()
		for _, case in { { 2, 1, "sporeglass_ore" }, { 3, 2, "prism_lens" }, { 4, 2, "ember_ingot" } } :: { { any } } do
			local factory = factories.by(case[1], case[2], { "1-middle-forge" })
			follow(factory.world, { case[3] }, optionsFor(factory, case[1], case[2]), mending.random(FIRST_SEED), 4)
		end
	end)

	it("never goes without a step, whatever has to be made first", function()
		-- Each layer as it is once the line for the quest before is up, with nothing for this one's.
		for _, case in
			{
				{ 3, 4, "glow_lantern", { "2-rich-forge", "3-crown" } },
				{ 4, 4, "heat_engine", { "3-lantern-1", "4-rich-forge" } },
				{ 5, 4, "storm_battery", { "4-engine", "5-back-right-forge" } },
				{ 6, 3, "pocket_star", { "5-battery", "6-rich-forge" } },
			} :: { { any } }
		do
			local factory = factories.by(case[1], case[2], case[4])
			local options = optionsFor(factory, case[1], case[2])
			local followed = mending.follow(factory.world, { case[3] }, options, mending.random(FIRST_SEED), 8)
			expect(followed.ok or followed.isTold == true).toBe(true)
			expect(#followed.steps > 0).toBe(true)
			-- A place for a machine only when all that it takes gets there.
			expect(string.find(followed.steps[1], "^place_machine assembler [%w_]+ %d any") ~= nil).toBe(true)
		end
	end)

	it("only ever needs what is unlocked by then", function()
		for layer = 2, 6 do
			for quest, def in Content.quests[layer] do
				local goal = def.goal
				if goal.kind == "sell" or goal.kind == "sellTag" then
					local has = mending.has(layer, quest)
					local factory = factories.by(layer, quest, mending.LEAN[mending.wanted(goal)[1]])
					factory.world:forEachBuilding(1, function(building)
						if
							building.typeId == "forge"
							or building.typeId == "assembler"
							or building.typeId == "cracker"
						then
							expect(`{layer} {quest} {building.typeId} {has(building.typeId)}`).toBe(
								`{layer} {quest} {building.typeId} true`
							)
						end
					end)
				end
			end
		end
	end)
end)

describe("layer 2's gem quest", function()
	local function drill(at: any, rot: number): (any, any)
		local factory = factories.by(2, 3, { "2-rich-forge", "2-middle-forge" })
		kit.apply(factory.world, {
			{ kind = "Place", typeId = "drill", floor = 2, x = at.x, z = at.z, rot = rot, tier = 1 },
		})
		mending.run(factory.world, 300)
		return factory.world, optionsFor(factory, 2, 3)
	end

	it("gets gems from a Drill on any Geode rock, whichever way it faces", function()
		for _, node in Content.floors[2].nodes do
			if node.item == "geode" then
				for rot = 0, 3 do
					local world, options = drill(node, rot)
					follow(world, GEMS, options, mending.random(FIRST_SEED), MOST_STEPS)
				end
			end
		end
	end)

	-- It said nothing at all.
	it("has a Drill at the back wall turned that leaves no room for a Cracker", function()
		local world, options = drill({ x = 10, z = 1 }, kit.N)
		local steps = follow(world, GEMS, options, mending.random(FIRST_SEED), MOST_STEPS)
		expect(steps[1]).toBe("turn_part drill  2 10,1")
	end)
end)

describe("old items on a belt", function()
	-- Sun Bars left on it from before, with a new Forge at its end.
	it("are to be cleared when a machine has no use for them", function()
		local factory = factories.by(1, 9, { "1-middle-forge" })
		local world = factory.world
		mending.run(world, mending.WARM_TICKS)
		expect(mending.spoil(world, "items", mending.random(FIRST_SEED)) ~= nil).toBe(true)
		expect(mending.sells(world, { "sunstone_bar" })).toBe(false)
		local fix = mending.ask(world, { "sunstone_bar" }, optionsFor(factory, 1, 9))
		expect(fix.id).toBe("clear_belt")
		expect(Preview.new(world, 1):building(fix.building.id).typeId).toBe("belt")
		expect(#follow(world, { "sunstone_bar" }, optionsFor(factory, 1, 9), mending.random(FIRST_SEED), 1)).toBe(1)
	end)
end)

describe("the place for a machine", function()
	-- A Drill on layer 2, with `belts` cells of Belt in front of it that end nowhere.
	local function placed(belts: number): any
		local factory = factories.by(2, 2, { "1-middle-forge" })
		local commands: { any } = {
			{ kind = "Place", typeId = "drill", floor = 2, x = 13, z = 5, rot = kit.S, tier = 1 },
		}
		for z = 7, 6 + belts do
			table.insert(commands, { kind = "Place", typeId = "belt", floor = 2, x = 13, z = z, rot = kit.S, tier = 1 })
		end
		kit.apply(factory.world, commands)
		return (mending.ask(factory.world, { "glowglass" }, optionsFor(factory, 2, 2)))
	end

	it("is on the Belt where one ends, and by the Drill only right in front of it", function()
		local atEnd = placed(4)
		expect(`{atEnd.id} {atEnd.pick} {atEnd.onBelt}`).toBe("place_machine forge true")
		local inFront = placed(0)
		expect(`{inFront.id} {inFront.pick} {inFront.onBelt}`).toBe("place_machine forge false")
	end)
end)

describe("a line that shares a Belt with another", function()
	-- A Glowspore Drill behind a Splitter: one side of it makes Glowglass, and the other leads into a Geode Cracker, which
	-- can't use it. `joined` is how far the Splitter is from the Geodes' Belt: Belts of its own, or right beside it.
	local function shared(entries: { { any } }): (any, any)
		local factory = factories.by(2, 6, {})
		local commands: { any } = {}
		for _, entry in entries do
			local typeId, x, z, rot, count = entry[1], entry[2], entry[3], entry[4], entry[5] or 1
			for index = 0, count - 1 do
				table.insert(commands, {
					kind = "Place",
					typeId = typeId,
					floor = 2,
					x = x + ({ 0, 1, 0, -1 })[rot + 1] * index,
					z = z + ({ -1, 0, 1, 0 })[rot + 1] * index,
					rot = rot,
					tier = 1,
				})
			end
		end
		kit.apply(factory.world, commands)
		mending.run(factory.world, 1_200)
		return factory.world, optionsFor(factory, 2, 6)
	end
	local GLASS = { "glowglass" }

	it("has the one Belt that joins them taken off, and both sell", function()
		local world, options = shared({
			{ "drill", 10, 1, S },
			{ "belt", 10, 3, S, 7 },
			{ "cracker", 10, 10, S },
			{ "belt", 10, 12, S, 10 },
			{ "drill", 13, 5, S },
			{ "splitter", 13, 7, S },
			{ "belt", 12, 7, W, 2 },
			{ "forge", 13, 8, S },
			{ "belt", 13, 10, S, 12 },
		})
		expect(mending.sells(world, GEMS)).toBe(false)
		expect(mending.sells(world, GLASS)).toBe(true)
		local steps: { string } = {}
		for _ = 1, MOST_STEPS do
			local fix = mending.ask(world, GEMS, options)
			if fix == nil then
				break
			end
			table.insert(steps, `{fix.id} {fix.part} {fix.building.x},{fix.building.z}`)
			mending.act(world, fix)
			-- Not for a moment.
			expect(mending.sells(world, GLASS)).toBe(true)
		end
		expect(steps[1]).toBe("clash_part belt 11,7")
		expect(#steps).toBe(2)
		expect(mending.sells(world, GEMS)).toBe(true)
	end)

	it("is told what is wrong when all that would help stops the other", function()
		local world, options = shared({
			{ "drill", 10, 1, S },
			{ "belt", 11, 3, S, 7 },
			{ "cracker", 11, 10, S },
			{ "belt", 11, 12, S, 10 },
			{ "drill", 13, 5, W },
			{ "splitter", 12, 5, W },
			{ "belt", 12, 4, N, 2 },
			{ "forge", 12, 1, E },
			{ "belt", 14, 2, E },
			{ "belt", 15, 2, S, 19 },
			{ "belt", 15, 21, W, 2 },
			{ "belt", 13, 21, S },
		})
		expect(mending.sells(world, GEMS)).toBe(false)
		expect(mending.sells(world, GLASS)).toBe(true)
		local fix = mending.ask(world, GEMS, options)
		expect(`{fix.id} {fix.item} {fix.building and fix.building.typeId}`).toBe("stuck_part sporeglass_ore cracker")
	end)
end)

describe("a line that also leads to a machine that can't use it", function()
	-- Quest 4.4 with a Forge gone too, so that one of the two Crafters behind the Lanterns' Splitter gets nothing else. The
	-- Lanterns fill the belt into it, which has nothing else on it, and all the others go to the Crafter that can use them.
	it("is mended all the same when nothing else is on that machine's belt", function()
		local factory = factories.by(4, 4)
		local world = factory.world
		mending.run(world, mending.WARM_TICKS)
		local gone: { any } = {}
		for _, cell in { { 4, 16, 18 }, { 4, 11, 16 }, { 2, 13, 10 } } do
			table.insert(gone, { kind = "Remove", id = world:buildingAt(1, cell[1], cell[2], cell[3]).id })
		end
		kit.apply(world, gone)
		mending.run(world, 100)
		local items = mending.wanted(Content.quests[4][4].goal)
		local followed = mending.follow(world, items, optionsFor(factory, 4, 4), mending.random(1))
		expect(followed.why).toBe(nil)
		expect(#followed.steps <= 2).toBe(true)
		-- For good, not only until that belt is full.
		mending.run(world, 6000)
		expect(mending.sells(world, items)).toBe(true)
	end)
end)

describe("a quest for what another layer makes", function()
	-- One of the balance player's lines for an item, with the Belts it gets to the Core by, and from which of them on they
	-- could be on the next layer down as well.
	local function lineFor(layer: number, quest: number, item: string): (any, { any }, number)
		for _, id in factories.steps(layer, quest) do
			local factory = factories.by(layer, quest, { id })
			local preview = Preview.new(factory.world, 1)
			local line: { any } = {}
			local at = Supply.of(preview, { knows = factory.knows }).sold[item]
			while at and Kinds.of[at.building.typeId] == "belt" do
				table.insert(line, 1, at.building)
				at = at.before
			end
			local from = 1
			for index, belt in line do
				if not Spot.check(preview, "belt", belt.floor + 1, belt.x, belt.z, belt.rot) then
					from = index + 1
				end
			end
			if #line >= from + 2 then
				return factory, line, from
			end
		end
		error(`no line for {item}`)
	end

	-- Layer 3's crown Crafter is right at the Core: turned the other way, with a way down and round to the one below.
	local function crown(layer: number, quest: number): (any, { any }, number)
		local factory = factories.by(layer, quest, { "3-crown" })
		local crafter = factory.world:buildingAt(1, 3, 14, 20)
		local function idAt(x: number, z: number): number
			return factory.world:buildingAt(1, 3, x, z).id
		end
		-- What came in at that side goes round to the back.
		local commands: { any } = {
			{ kind = "Remove", id = idAt(17, 20) },
			{ kind = "Move", id = idAt(18, 20), floor = 3, x = 18, z = 20, rot = S },
			{ kind = "Move", id = crafter.id, floor = 3, x = 14, z = 20, rot = E },
		}
		for _, at in { { 18, 21, S }, { 18, 22, S }, { 18, 23, W }, { 17, 23, W }, { 16, 23, N } } do
			table.insert(
				commands,
				{ kind = "Place", typeId = "belt", floor = 3, x = at[1], z = at[2], rot = at[3], tier = 1 }
			)
		end
		kit.apply(factory.world, commands)
		local line: { any } = { { floor = 3, x = 17, z = 21, rot = E }, { floor = 3, x = 18, z = 21, rot = S } }
		for x = 18, 14, -1 do
			table.insert(line, { floor = 3, x = x, z = 22, rot = W })
		end
		return factory, line, 1
	end

	-- Its last Belts are down there, by an Item Lift, and one of them is missing.
	local function lifted(layer: number, quest: number, item: string): (any, any, number)
		local find: any = if item == "sun_prism" then crown else lineFor
		local factory, line, from = find(layer, quest, item)
		local world, made = factory.world, line[1].floor
		local commands: { any } = {}
		for index = from, #line do
			local belt = line[index]
			if belt.id then
				table.insert(commands, { kind = "Remove", id = belt.id })
			end
			if index ~= from + 1 then
				table.insert(commands, {
					kind = "Place",
					typeId = if index == from then "lift" else "belt",
					floor = if index == from then made else made + 1,
					x = belt.x,
					z = belt.z,
					rot = belt.rot,
					tier = 1,
					config = if index == from then 0 else nil,
				})
			end
		end
		kit.apply(world, commands)
		mending.run(world, mending.WARM_TICKS)
		return world, factory, made
	end

	for layer, quests in Content.quests do
		for quest, def in quests do
			if def.goal.kind ~= "sell" or def.steps == nil or not table.find(def.steps, "floor") then
				continue
			end
			-- It sent them to where the item is made and to where the line stops, and back, for ever.
			it(`is sent to where the line stops and stays there, on {layer}.{quest}`, function()
				local item = def.goal.item
				local world, factory, made = lifted(layer, quest, item)
				local options = optionsFor(factory, layer, quest)
				local standing = layer
				local went: { string } = {}
				local function step(): any
					local _, own =
						Steps.current(def.steps, { standing = standing, itemFloor = made, goal = def.goal } :: any)
					local now = own
					if Stalled.leads(own) then
						options.standing = standing
						local fix = mending.ask(world, { item }, options)
						if fix then
							now = Stalled.step(
								fix,
								{ standing = standing, cash = math.huge, price = 1, earns = true, goal = def.goal } :: any
							)
							now.fix = fix
						end
					end
					return now
				end
				for _ = 1, 4 do
					local now = step()
					if now.id ~= "go_floor" then
						break
					end
					standing = tonumber(string.sub(now.anchor, -1)) :: number
					table.insert(went, `{standing}`)
				end
				-- At most once, and right there.
				expect(table.concat(went, " ")).toBe(if made + 1 == layer then "" else `{made + 1}`)
				local now = step()
				expect(now.fix.floor).toBe(made + 1)
				mending.act(world, now.fix)
				expect(mending.sells(world, { item })).toBe(true)
				-- And the quest's own step is back once there is nothing to put right.
				standing = made + 1
				expect(step().id).toBe("go_floor")
				standing = made
				expect(step()).toBe(nil)
			end)
		end
	end
end)

describe("looking for what to do", function()
	-- The game goes on in between: see Slices.
	it("stops for others before it goes through all that is built again, or copies it, on a full plot", function()
		local factory = factories.by(6, 7)
		local world = factory.world
		mending.run(world, mending.WARM_TICKS)
		local gone: { any } = {}
		world:forEachBuilding(1, function(building)
			if building.typeId == "assembler" then
				table.insert(gone, { kind = "Remove", id = building.id })
			end
		end)
		kit.apply(world, gone)
		local each, new = Preview.each, Preview.new
		local since, most, rests = 0, 0, 0
		Preview.each = function(...)
			since += 1
			most = math.max(most, since)
			each(...)
		end
		Preview.new = function(...)
			since += 1
			most = math.max(most, since)
			return new(...)
		end
		local options = optionsFor(factory, 6, 7)
		options.jams = world:jams(1)
		options.rest = function()
			since = 0
			rests += 1
		end
		local ok, fix = pcall(Mend.find, new(world, 1), { "pocket_star" }, options)
		Preview.each, Preview.new = each, new
		expect(ok).toBe(true)
		expect(fix ~= nil).toBe(true)
		expect(most).toBe(1)
		expect(rests > 10_000).toBe(true)
	end)
end)
