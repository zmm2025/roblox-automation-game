--!strict
-- What a player's presses do in build mode when two things happen at once.

local roblox = require("@lune/roblox") :: any

local hands = require("./hands")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

local LINE = { { "belt", 5, 4, 1 }, { "belt", 6, 4, 1 }, { "belt", 7, 4, 1 }, { "belt", 8, 4, 1 } }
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
		player.build({ { "belt", 4, 4, 1, { floor = 2 } } })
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

describe("A Lift Tube in hand", function()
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
	end)
end)

describe("The building limit", function()
	it("shows before the click, not after it", function()
		local player = hands.start()
		local Content = player.session.players[1].client("src/shared/content/Content")
		local entries, spare = {}, {}
		local Placement = player.session.players[1].client("src/shared/sim/Placement")
		local view = player.sim.world():placement(1)
		for z = 0, 23 do
			for x = 0, 23 do
				if Placement.canPlace(view, "belt", 1, x, z, 1) then
					local isRoom = #entries < Content.tuning.buildingsPerFloor
					table.insert(if isRoom then entries else spare, { "belt", x, z, 1 })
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
