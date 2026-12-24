--!strict
-- What a player's presses do in build mode when two things happen at once.

local roblox = require("@lune/roblox") :: any

local hands = require("./hands")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

local LINE: { { any } } = { { "belt", 5, 4, 1 }, { "belt", 6, 4, 1 }, { "belt", 7, 4, 1 }, { "belt", 8, 4, 1 } }
local LINE_BUILT = { "belt 1 5 4", "belt 1 6 4", "belt 1 7 4", "belt 1 8 4" }

describe("A drag", function()
	it("builds a line of belts", function()
		local player = hands.start()
		player.Store.holdPart("belt")
		player.point(5, 4)
		player.press("Place")
		player.point(8, 4)
		player.release("Place")
		player.run(1)
		expect(player.built()).toEqual(LINE_BUILT)
	end)

	it("of belts doesn't become a box to remove when the Remove key is pressed", function()
		local player = hands.start()
		player.build(LINE)
		player.Store.holdPart("belt")
		player.point(5, 2)
		player.press("Place")
		player.point(9, 6)
		player.press("Remove")
		player.release("Place")
		player.run(1)
		expect(player.built()).toEqual(LINE_BUILT)
	end)

	it("doesn't carry on on another layer", function()
		local player = hands.start()
		player.Store.setBuildTool("remove")
		player.build({ { "belt", 4, 4, 1, { floor = 2 } } :: { any } })
		player.point(2, 2)
		player.press("Place")
		player.point(6, 6)
		player.floor = 2
		player.run(0.1)
		player.release("Place")
		player.run(1)
		expect(player.built()).toEqual({ "belt 2 4 4" })
	end)
end)

describe("Holding the trigger with Clear", function()
	local function start(): any
		local player = hands.start()
		player.Store.setInputMode("gamepad")
		player.build(LINE)
		player.Store.setBuildTool("clear")
		player.point(6, 4)
		player.cleared = {}
		local BuildClient = player.session.players[1].client("src/client/sim/BuildClient")
		local clear = BuildClient.clearBelt
		BuildClient.clearBelt = function(id: number, whole: boolean)
			table.insert(player.cleared, if whole then "run" else "belt")
			return clear(id, whole)
		end
		return player
	end

	it("clears the belt, or the run when it is let go soon", function()
		local player = start()
		player.press("Place")
		player.run(0.5)
		player.release("Place")
		player.press("Place")
		player.release("Place")
		expect(player.cleared).toEqual({ "belt", "run" })
	end)

	it("clears nothing once the tool is put away", function()
		local player = start()
		player.press("Place")
		player.press("Cancel")
		expect(player.Store.buildTool()).toBe("place")
		player.run(0.5)
		player.release("Place")
		expect(player.cleared).toEqual({})
	end)

	it("clears nothing once a screen is open", function()
		local player = start()
		player.press("Place")
		player.Store.openScreen("shop")
		player.run(0.5)
		player.release("Place")
		expect(player.cleared).toEqual({})
	end)
end)

describe("An Item Lift in hand", function()
	it("goes down on Layer 1 when it was picked up lower, and up again back there", function()
		local player = hands.start()
		player.floor = 2
		player.Store.setFloors(2, 3)
		player.Store.holdPart("lift")
		player.point(4, 4)
		expect(player.scene.ghosts[1].drop).toBe(-1)
		player.floor = 1
		player.Store.setFloors(1, 3)
		player.run(0.3)
		expect(player.scene.ghosts[1].drop).toBe(1)
		expect(player.scene.ghosts[1].ok).toBe(true)
		player.press("Place")
		player.run(1)
		expect(player.built()).toEqual({ "lift 1 4 4" })
		player.floor = 2
		player.Store.setFloors(2, 3)
		player.point(4, 9)
		expect(player.scene.ghosts[1].drop).toBe(-1)
	end)
end)

describe("An Item Lift that can't go where it is", function()
	local function tipAt(player: any, x: number, z: number): (string, string?)
		player.point(x, z)
		expect(player.scene.ghosts[1].ok).toBe(false)
		local tip = player.Store.buildTip()
		return tip.text, tip.hint
	end

	it("names what is in the way on the layer it goes to", function()
		local player = hands.start()
		player.build({
			{ "forge", 10, 10, 1, { floor = 2 } } :: { any },
			{ "belt", 14, 14, 1, { floor = 2 } } :: { any },
			-- One here as well, which the lift would take the place of.
			{ "belt", 11, 10, 1 } :: { any },
		})
		player.Store.holdPart("lift")
		for _, at in { { 10, 10 }, { 11, 10 } } do
			local text, hint = tipAt(player, at[1], at[2])
			expect(text).toBe("Forge on Layer 2")
			expect(hint).toBe("Try an empty spot")
		end
		expect((tipAt(player, 14, 14))).toBe("Belt on Layer 2")
		-- An ore rock of Layer 2's.
		expect((tipAt(player, 5, 11))).toBe("Ore rock on Layer 2")
	end)

	it("names what is in the way where it stands first", function()
		local player = hands.start()
		player.build({ { "forge" :: any, 10, 10, 1 }, { "splitter", 10, 10, 1, { floor = 2 } } :: { any } })
		player.Store.holdPart("lift")
		expect((tipAt(player, 10, 10))).toBe("Forge is here")
		-- An ore rock of this layer's.
		expect((tipAt(player, 6, 16))).toBe("Only Drills go on ore rocks")
	end)

	it("names it for one being moved too", function()
		local player = hands.start()
		player.build({ { "lift" :: any, 4, 6, 1 }, { "forge", 10, 10, 1, { floor = 2 } } :: { any } })
		player.Store.setBuildTool("move")
		player.point(4, 6)
		player.press("Place")
		expect((tipAt(player, 10, 10))).toBe("Forge on Layer 2")
	end)
end)

describe("The building limit", function()
	it("shows before the click, not after it", function()
		local player = hands.start()
		local Content = player.session.players[1].client("src/shared/content/Content")
		local entries: { { any } }, spare: { { any } } = {}, {}
		local Placement = player.session.players[1].client("src/shared/sim/Placement")
		local view = player.sim.world():placement(1)
		for z = 0, 23 do
			for x = 0, 23 do
				if Placement.canPlace(view, "belt", 1, x, z, 1) then
					local isRoom = #entries < Content.tuning.buildingsPerFloor
					table.insert(if isRoom then entries else spare, { "belt" :: any, x, z, 1 })
				end
			end
		end
		player.build(entries)
		player.Store.holdPart("belt")
		player.point(spare[1][2], spare[1][3])
		expect(player.scene.ghosts[1].ok).toBe(false)
		expect(player.Store.buildTip().text).toBe("This layer is full")
		-- A machine in place of four belts leaves room.
		player.Store.holdPart("forge")
		player.point(entries[1][2], entries[1][3])
		expect(player.scene.ghosts[1].ok).toBe(true)
	end)
end)

describe("Build mode and the camera", function()
	local Custom = roblox.Enum.CameraType.Custom
	local Scriptable = roblox.Enum.CameraType.Scriptable

	it("doesn't start under a cinematic", function()
		local player = hands.start()
		player.Store.setCinematic({ layer = 1, stage = "finale" })
		player.press("ToggleBuild")
		expect(player.Store.buildActive()).toBe(false)
		player.press("Slot1")
		expect(player.Store.buildActive()).toBe(false)
		player.press("RemoveHere")
		expect(player.Store.buildActive()).toBe(false)
		player.Store.setCinematic(nil)
		player.press("ToggleBuild")
		expect(player.Store.buildActive()).toBe(true)
	end)

	it("leaves the camera to a cinematic that starts during a drag", function()
		local player = hands.start()
		player.Store.setInputMode("touch")
		player.build(LINE)
		player.Store.setBuildTool("remove")
		local finger = player.finger(5, 4)
		finger.down()
		expect(player.camera.CameraType).toBe(Scriptable)
		player.Store.setCinematic({ layer = 1, stage = "finale" })
		player.run(0.1)
		expect(player.camera.CameraType).toBe(Scriptable)
	end)

	it("gives the camera back after a drag that began while it was looking at a find", function()
		local player = hands.start()
		player.Store.setInputMode("touch")
		player.build(LINE)
		player.Store.setBuildTool("remove")
		player.camera.CameraType = Scriptable
		local finger = player.finger(5, 4)
		finger.down()
		finger.move(8, 4)
		player.run(0.5)
		finger.up()
		expect(player.camera.CameraType).toBe(Custom)
	end)
end)

-- A lot of random building, removing, moving and upgrading on three layers, faster than the server answers.
describe("Random building", function()
	local function describeAll(preview: any): string
		local list = {}
		preview:each(function(b: any)
			-- A tube placed with no channel gets the first one.
			local isTube = b.typeId == "tube_in" or b.typeId == "tube_out"
			local config = if isTube then math.max(b.config, 1) else b.config
			table.insert(list, `{b.typeId} {b.floor} {b.x} {b.z} {b.rot} {b.tier} {config}`)
		end)
		table.sort(list)
		return table.concat(list, "\n")
	end

	local function try(seed: number, actions: number)
		local state = seed * 7919
		local function roll(most: number): number
			state = state * 16807 % 2147483647
			return state % most + 1
		end
		local player = hands.start(0.2)
		local client = player.session.players[1].client
		local orders, parts = client("src/client/build/Orders"), client("src/client/build/Quote").parts
		local refused = {}
		orders.refused:Connect(function(reason: string)
			table.insert(refused, reason)
		end)
		-- What the player saw after each thing they did.
		local seen = { describeAll(orders.preview()) }
		for _ = 1, actions do
			local x, z = roll(24) - 1, roll(24) - 1
			if roll(12) == 1 then
				player.floor = roll(3)
				player.Store.setFloors(player.floor, 3)
			end
			local kind = roll(10)
			if kind <= 6 then
				player.Store.holdPart(if roll(2) == 1 then "belt" else parts[roll(#parts)])
			else
				player.Store.setBuildTool(if kind == 7 then "remove" elseif kind == 8 then "upgrade" else "move")
			end
			player.point(x, z)
			if kind <= 6 and roll(3) == 1 then
				player.press("Rotate")
			end
			player.press("Place")
			if kind >= 9 then
				player.point(roll(24) - 1, roll(24) - 1)
				player.press("Place")
			else
				player.point(math.min(x + roll(6), 23), math.min(z + roll(4), 23))
			end
			player.release("Place")
			player.Store.setBuildTool("place")
			player.run(0.1)
			local now = describeAll(orders.preview())
			if now ~= seen[#seen] then
				table.insert(seen, now)
			end
		end
		player.run(1)
		expect(refused).toEqual({})
		expect(describeAll(orders.preview())).toBe(seen[#seen])
		-- Undo goes back 30 steps.
		for back = 1, math.min(29, #seen - 1) do
			orders.undo()
			player.run(1)
			expect(describeAll(orders.preview()) == seen[#seen - back]).toBe(true)
		end
		expect(refused).toEqual({})
	end

	for seed = 1, 3 do
		it(`is never refused, and undoes step by step ({seed})`, function()
			try(seed, 60)
		end)
	end
end)
