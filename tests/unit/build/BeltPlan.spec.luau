--!strict

local harness = require("../../harness")
local kit = require("./kit")
local place = require("../../place")

local BeltPlan = place.load("src/client/build/BeltPlan")
local Preview = place.load("src/client/build/Preview")

local describe, it, expect = harness.describe, harness.it, harness.expect
local N, E, S, W = kit.N, kit.E, kit.S, kit.W
local ARROWS = { [N] = "^", [E] = ">", [S] = "v", [W] = "<" }

type Options = { rot: number?, sideways: boolean?, bridges: boolean?, tier: number?, floor: number? }

local function drag(preview: any, from: { number }, to: { number }, options: Options?): any
	local given: Options = options or {}
	return BeltPlan.drag(preview, {
		floor = given.floor or 1,
		from = { x = from[1], z = from[2] },
		to = { x = to[1], z = to[2] },
		rot = given.rot or N,
		sideways = given.sideways == true,
		bridges = given.bridges ~= false,
		tier = given.tier or 1,
	})
end

-- A line as text: "3,4> 4,4v" and so on, with a letter for anything but a new belt, and the reason if it's no good.
local function text(plan: any): string
	local words = {}
	for _, step in plan.steps do
		local letter = if step.action == "belt" then "" else string.sub(step.action, 1, 1)
		local reason = if step.reason == "Ok" then "" else `!{step.reason}`
		table.insert(words, `{letter}{step.x},{step.z}{ARROWS[step.rot]}{reason}`)
	end
	return table.concat(words, " ")
end

describe("a line", function()
	local empty = kit.preview({})

	it("is one belt, facing as asked, when it hasn't been dragged", function()
		expect(text(drag(empty, { 3, 4 }, { 3, 4 }, { rot = W }))).toBe("3,4<")
	end)

	it("goes straight, with every belt facing along it", function()
		expect(text(drag(empty, { 3, 4 }, { 6, 4 }))).toBe("3,4> 4,4> 5,4> 6,4>")
		expect(text(drag(empty, { 3, 4 }, { 3, 2 }))).toBe("3,4^ 3,3^ 3,2^")
	end)

	it("turns one corner, setting off the way it's told", function()
		expect(text(drag(empty, { 3, 4 }, { 5, 6 }))).toBe("3,4v 3,5v 3,6> 4,6> 5,6>")
		expect(text(drag(empty, { 3, 4 }, { 5, 6 }, { sideways = true }))).toBe("3,4> 4,4> 5,4v 5,5v 5,6v")
	end)

	it("goes the other way round when something is in the way", function()
		local preview = kit.preview({ { "forge", 3, 6, N } })
		expect(text(drag(preview, { 3, 4 }, { 6, 7 }))).toBe("3,4> 4,4> 5,4> 6,4v 6,5v 6,6v 6,7v")
	end)

	it("says what is in the way, and where, when there's no way round", function()
		local preview = kit.preview({ { "forge", 5, 4, N } })
		local plan = drag(preview, { 3, 4 }, { 9, 4 })
		expect(plan.reason).toBe("Occupied")
		expect(text(plan)).toBe("3,4> 4,4> k5,4^!Occupied k6,4^!Occupied 7,4> 8,4> 9,4>")
		-- Node cells.
		expect(drag(empty, { 11, 15 }, { 11, 20 }).reason).toBe("OnNode")
	end)

	it("won't go off the floor", function()
		expect(drag(empty, { 22, 4 }, { 25, 4 }).reason).toBe("OutOfBounds")
	end)

	it("becomes the commands that build it", function()
		local world = kit.world({})
		local plan = drag(Preview.new(world, 1), { 3, 4 }, { 4, 5 }, { tier = 2 })
		kit.apply(world, BeltPlan.commands(plan, 1, 2))
		expect(kit.built(world)).toEqual({ "belt 1 3 4 2 2", "belt 1 3 5 1 2", "belt 1 4 5 1 2" })
	end)
end)

describe("trimming a line", function()
	local empty = kit.preview({})

	it("builds what it can and leaves out the rest", function()
		local world = kit.world({ { "forge", 5, 4, N } })
		local plan = BeltPlan.trim(drag(Preview.new(world, 1), { 3, 4 }, { 9, 4 }))
		expect(plan.reason).toBe("Ok")
		expect(text(plan)).toBe("3,4> 4,4> 7,4> 8,4> 9,4>")
		expect(plan.changes).toBe(5)
		kit.apply(world, BeltPlan.commands(plan, 1, 1))
		expect(#kit.built(world)).toBe(6)
	end)

	it("keeps the reason when nothing at all could be built", function()
		local plan = BeltPlan.trim(drag(empty, { 16, 17 }, { 16, 17 }))
		expect(plan.reason).toBe("OnNode")
		expect(plan.changes).toBe(0)
		expect(BeltPlan.trim(drag(empty, { 22, 4 }, { 25, 4 })).changes).toBe(2)
	end)

	it("leaves a line that is all good as it is", function()
		local plan = drag(empty, { 3, 4 }, { 6, 4 })
		expect(text(BeltPlan.trim(plan))).toBe(text(plan))
	end)
end)

describe("joining up", function()
	it("comes out of the front of a drill", function()
		for _, case in
			{
				{ rot = S, to = { 16, 21 }, line = "12,19v 12,20v 12,21> 13,21> 14,21> 15,21> 16,21>" },
				{ rot = E, to = { 15, 17 }, line = "13,17> 14,17> 15,17>" },
				{ rot = N, to = { 11, 14 }, line = "11,16^ 11,15^ 11,14^" },
			}
		do
			local preview = kit.preview({ { "drill", 11, 17, case.rot } })
			expect(text(drag(preview, { 12, 18 }, case.to))).toBe(case.line)
		end
	end)

	it("starts in front of a drill that is only clicked", function()
		local preview = kit.preview({ { "drill", 11, 17, S } })
		expect(text(drag(preview, { 12, 17 }, { 12, 17 }))).toBe("12,19v")
	end)

	it("takes whichever way out is shorter", function()
		local preview = kit.preview({ { "drill", 11, 17, S } })
		expect(text(drag(preview, { 11, 17 }, { 12, 20 }))).toBe("12,19v 12,20v")
	end)

	it("ends at the edge of the Core, pointing into it", function()
		local preview = kit.preview({ { "drill", 11, 17, S } })
		expect(text(drag(preview, { 11, 18 }, { 11, 23 }))).toBe("11,19v 11,20v 11,21v")
		expect(text(drag(preview, { 7, 20 }, { 11, 22 }, { sideways = true }))).toBe(
			"7,20> 8,20> 9,20> 10,20> 11,20v 11,21v"
		)
	end)

	it("ends at the Core, joined, when the drag goes into it or past it", function()
		local preview = kit.preview({ { "drill", 11, 17, S } })
		-- Let go past the Core, as pointing at its tall middle does: the line stops at its edge, pointing into it.
		local past = drag(preview, { 11, 18 }, { 15, 23 })
		expect(past.reason).toBe("Ok")
		expect(past.sells).toBe(true)
		expect(text(past)).toBe("11,19v 11,20v 11,21v")
		-- Straight through it from the side.
		local through = drag(kit.preview({}), { 6, 22 }, { 16, 22 }, { sideways = true })
		expect(through.reason).toBe("Ok")
		expect(text(through)).toBe("6,22> 7,22> 8,22> 9,22>")
	end)

	it("turns its last belt into a machine beside it", function()
		expect(text(drag(kit.preview({}), { 7, 21 }, { 11, 21 }))).toBe("7,21> 8,21> 9,21> 10,21> 11,21v")
		local forge = kit.preview({ { "forge", 5, 2, N } })
		expect(text(drag(forge, { 4, 6 }, { 4, 3 }))).toBe("4,6^ 4,5^ 4,4^ 4,3>")
	end)

	it("won't go into the side that items come out of", function()
		local forge = kit.preview({ { "forge", 5, 5, W } })
		expect(drag(forge, { 1, 5 }, { 5, 5 }).reason).toBe("OutputSide")
		expect(drag(forge, { 9, 5 }, { 6, 5 }).reason).toBe("Ok")
	end)

	it("runs backwards from a seller, or to a drill, so that items go the right way", function()
		local preview = kit.preview({ { "drill", 11, 17, S } })
		expect(text(drag(preview, { 12, 22 }, { 12, 20 }))).toBe("12,20v 12,21v")
		expect(text(drag(preview, { 12, 22 }, { 12, 18 }))).toBe("12,19v 12,20v 12,21v")
		expect(text(drag(preview, { 12, 21 }, { 12, 18 }))).toBe("12,19v 12,20v 12,21v")
	end)

	it("joins the side of another belt", function()
		local preview = kit.preview({ { "belt", 5, 5, E }, { "belt", 6, 5, E } })
		expect(text(drag(preview, { 5, 2 }, { 5, 5 }))).toBe("5,2v 5,3v 5,4v k5,5>")
	end)

	it("won't run head on into another belt", function()
		local preview = kit.preview({ { "belt", 5, 5, W } })
		expect(drag(preview, { 2, 5 }, { 5, 5 }).reason).toBe("Occupied")
	end)

	it("carries on from the end of another belt, turning it if need be", function()
		local preview = kit.preview({ { "belt", 4, 5, E }, { "belt", 5, 5, E } })
		expect(text(drag(preview, { 5, 5 }, { 7, 5 }))).toBe("k5,5> 6,5> 7,5>")
		expect(text(drag(preview, { 5, 5 }, { 5, 7 }))).toBe("t5,5v 5,6v 5,7v")
	end)

	it("turns round a line that was laid the wrong way", function()
		local preview = kit.preview({ { "belt", 4, 5, W }, { "belt", 5, 5, W }, { "belt", 6, 5, W } })
		expect(text(drag(preview, { 3, 5 }, { 7, 5 }))).toBe("3,5> t4,5> t5,5> t6,5> 7,5>")
		local world = preview.world
		kit.apply(world, BeltPlan.commands(drag(preview, { 3, 5 }, { 7, 5 }), 1, 1))
		for _, building in world:layout(1) do
			expect(building.rot).toBe(E)
		end
	end)

	it("changes nothing when it's all there already", function()
		local preview = kit.preview({ { "belt", 4, 5, E }, { "belt", 5, 5, E } })
		local plan = drag(preview, { 4, 5 }, { 5, 5 })
		expect(plan.changes).toBe(0)
		expect(plan.reason).toBe("Ok")
	end)

	it("comes out of a splitter, but not backwards", function()
		local preview = kit.preview({ { "splitter", 5, 5, E } })
		expect(drag(preview, { 5, 5 }, { 5, 8 }).reason).toBe("Ok")
		expect(drag(preview, { 5, 5 }, { 2, 5 }).reason).toBe("Occupied")
		expect(drag(preview, { 2, 5 }, { 5, 5 }).reason).toBe("Ok")
		expect(drag(preview, { 5, 2 }, { 5, 5 }).reason).toBe("Occupied")
	end)

	it("comes out of a lift on the floor it goes to", function()
		local preview = kit.preview({ { "lift", 5, 5, E } })
		expect(text(drag(preview, { 5, 5 }, { 8, 5 }, { floor = 2 }))).toBe("6,5> 7,5> 8,5>")
		expect(drag(preview, { 5, 5 }, { 8, 5 }, { floor = 1 }).reason).toBe("Occupied")
		expect(drag(preview, { 2, 5 }, { 5, 5 }, { floor = 1 }).reason).toBe("Ok")
	end)

	it("waits for what is still on its way to the server", function()
		local preview = kit.preview({})
		preview:run({ kind = "Place", typeId = "belt", floor = 1, x = 5, z = 5, rot = E })
		expect(drag(preview, { 5, 5 }, { 7, 5 }).reason).toBe("Ok")
		expect(drag(preview, { 5, 5 }, { 5, 7 }).reason).toBe("Occupied")
	end)
end)

describe("bridges", function()
	-- A line going east, five long.
	local function across(more: kit.Entries?): any
		local entries: kit.Entries = {}
		for x = 4, 8 do
			local entry: { any } = { "belt", x, 5, E }
			table.insert(entries, entry)
		end
		if more then
			table.move(more, 1, #more, #entries + 1, entries)
		end
		return kit.preview(entries)
	end

	it("go over a belt that's in the way", function()
		local preview = across()
		expect(text(drag(preview, { 6, 3 }, { 6, 7 }))).toBe("6,3v 6,4v b6,5v 6,6v 6,7v")
	end)

	it("carry both lines straight on", function()
		for _, case in { { from = 3, to = 7, dir = S }, { from = 7, to = 3, dir = N } } do
			local preview = across()
			local world = preview.world
			local plan = drag(preview, { 6, case.from }, { 6, case.to })
			kit.apply(world, BeltPlan.commands(plan, 1, 1))
			local bridge = world:buildingAt(1, 1, 6, 5)
			expect(bridge.typeId).toBe("bridge")
			expect(bridge.rot).toBe(E)
			expect(world:crossing(1, bridge.id)).toBe(case.dir)
		end
	end)

	it("keep the Mk of the belt they replace", function()
		local preview = kit.preview({ { "belt", 5, 4, E, 2 }, { "belt", 6, 4, E, 2 }, { "belt", 7, 4, E, 2 } })
		kit.apply(preview.world, BeltPlan.commands(drag(preview, { 6, 2 }, { 6, 6 }), 1, 1))
		expect(preview.world:buildingAt(1, 1, 6, 4).tier).toBe(2)
	end)

	it("go over several lines in a row", function()
		local more: kit.Entries = {}
		for x = 4, 8 do
			local entry: { any } = { "belt", x, 6, W }
			table.insert(more, entry)
		end
		local preview = across(more)
		expect(text(drag(preview, { 6, 3 }, { 6, 8 }))).toBe("6,3v 6,4v b6,5v b6,6v 6,7v 6,8v")
		local world = preview.world
		kit.apply(world, BeltPlan.commands(drag(preview, { 6, 3 }, { 6, 8 }), 1, 1))
		for z = 5, 6 do
			expect(world:crossing(1, world:buildingAt(1, 1, 6, z).id)).toBe(S)
		end
	end)

	it("have to be unlocked", function()
		local plan = drag(across(), { 6, 3 }, { 6, 7 }, { bridges = false })
		expect(plan.reason).toBe("BridgeLocked")
		expect(text(plan)).toBe("6,3v 6,4v b6,5v!BridgeLocked 6,6v 6,7v")
	end)

	it("aren't needed to stop at a belt", function()
		expect(drag(across(), { 6, 3 }, { 6, 5 }, { bridges = false }).reason).toBe("Ok")
	end)

	it("can't replace a belt that others come into from the side", function()
		local entry: { any } = { "belt", 6, 6, N }
		local preview = across({ entry })
		expect(drag(preview, { 6, 2 }, { 6, 4 }).reason).toBe("Ok")
		expect(drag(preview, { 6, 2 }, { 6, 8 }).reason).toBe("Occupied")
	end)

	-- At 38:44 in the second playtest a line ended against the side of another, and dragging it on across that one
	-- wouldn't bridge: the belt it was carrying on from counted as something else coming in from the side.
	it("carry on a line that ends against the side of another, in every direction", function()
		for _, dir in { N, E, S, W } do
			local dx, dz = ({ 0, 1, 0, -1 })[dir + 1], ({ -1, 0, 1, 0 })[dir + 1]
			-- The line in the way runs across the drag, through (10, 10).
			local cross = (dir + 1) % 4
			local cx, cz = ({ 0, 1, 0, -1 })[cross + 1], ({ -1, 0, 1, 0 })[cross + 1]
			local entries: kit.Entries = {}
			for k = -2, 2 do
				local entry: { any } = { "belt", 10 + cx * k, 10 + cz * k, cross }
				table.insert(entries, entry)
			end
			-- The line being carried on: three belts that end against its side.
			for k = 1, 3 do
				local entry: { any } = { "belt", 10 - dx * k, 10 - dz * k, dir }
				table.insert(entries, entry)
			end
			for _, start in { 1, 3 } do
				local preview = kit.preview(entries)
				local from = { 10 - dx * start, 10 - dz * start }
				local plan = drag(preview, from, { 10 + dx * 3, 10 + dz * 3 }, { sideways = dir % 2 == 1 })
				expect(plan.reason).toBe("Ok")
				local world = preview.world
				kit.apply(world, BeltPlan.commands(plan, 1, 1))
				local bridge = world:buildingAt(1, 1, 10, 10)
				expect(bridge.typeId).toBe("bridge")
				expect(bridge.rot).toBe(cross)
				expect(world:crossing(1, bridge.id)).toBe(dir)
				expect(world:buildingAt(1, 1, 10 + dx * 3, 10 + dz * 3).rot).toBe(dir)
			end
		end
	end)

	it("can be gone over again in the same direction", function()
		local preview = across()
		local world = preview.world
		kit.apply(world, BeltPlan.commands(drag(preview, { 6, 3 }, { 6, 7 }), 1, 1))
		local again = Preview.new(world, 1)
		expect(text(drag(again, { 6, 2 }, { 6, 8 }))).toBe("6,2v k6,3v k6,4v k6,5> k6,6v k6,7v 6,8v")
		expect(drag(again, { 3, 5 }, { 9, 5 }).reason).toBe("Ok")
		expect(drag(again, { 9, 5 }, { 3, 5 }).reason).toBe("Occupied")
	end)
end)

it("works in every rotation of the same layout", function()
	-- From a forge's front to another forge two cells over, turned round the middle of an empty part of floor 1.
	for rot = 0, 3 do
		local preview = kit.preview({ { "forge", 8, 12, rot } })
		local dx, dz = ({ 0, 1, 0, -1 })[rot + 1], ({ -1, 0, 1, 0 })[rot + 1]
		local plan = drag(preview, { 8, 12 }, { 8 + dx * 2 + math.abs(dx), 12 + dz * 2 + math.abs(dz) })
		expect(plan.reason).toBe("Ok")
		for _, step in plan.steps do
			expect(step.rot).toBe(rot)
		end
	end
end)
