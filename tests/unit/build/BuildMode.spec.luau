--!strict
-- What a player's presses do in build mode when two things happen at once.

local roblox = require("@lune/roblox") :: any

local hands = require("./hands")
local harness = require("../../harness")
local simkit = require("../../simkit")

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

	-- Whatever takes the player away from their factory turns the keys of build mode off, which lets go of the trigger
	-- for them, either there and then or once what did it is done.
	local ways: { { name: string, go: (player: any) -> () } } = {
		{
			name = "a screen opens",
			go = function(player)
				player.Store.openScreen("shop")
			end,
		},
		{
			name = "build mode ends",
			go = function(player)
				player.Store.setBuildActive(false)
			end,
		},
		{
			name = "Select is pressed",
			go = function(player)
				player.select()
			end,
		},
		{
			name = "a breakthrough begins",
			go = function(player)
				player.cinematics.breakthrough()
			end,
		},
		{
			name = "the finale begins",
			go = function(player)
				player.cinematics.finale()
			end,
		},
	}
	for _, way in ways do
		for _, when in { "now", "later" } do
			it(`clears nothing when {way.name}, with the trigger let go {when}`, function()
				local player = start()
				player.letGo = when
				player.press("Place")
				way.go(player)
				player.run(0.5)
				player.release("Place")
				player.run(0.5)
				expect(player.cleared).toEqual({})
			end)
		end
	end

	it("builds nothing of a drag when Select is pressed", function()
		for _, when in { "now", "later" } do
			local player = hands.start()
			player.letGo = when
			player.Store.setInputMode("gamepad")
			player.Store.holdPart("belt")
			player.point(5, 4)
			player.press("Place")
			player.point(8, 4)
			player.select()
			player.run(0.5)
			player.release("Place")
			player.run(1)
			expect(player.built()).toEqual({})
		end
	end)
end)

describe("A finger", function()
	it("pressing on a belt with Clear clears nothing once the build menu is open", function()
		local player = hands.start()
		player.Store.setInputMode("touch")
		player.build(LINE)
		player.Store.setBuildTool("clear")
		local BuildClient = player.session.players[1].client("src/client/sim/BuildClient")
		local cleared = 0
		BuildClient.clearBelt = function()
			cleared += 1
			return { onAnswer = function() end }
		end
		local finger = player.finger(6, 4)
		finger.down()
		player.run(0.5)
		finger.up()
		expect(cleared).toBe(1)
		finger.down()
		player.Store.openScreen("build")
		player.run(0.5)
		finger.up()
		expect(cleared).toBe(1)
	end)

	local function dragBelts(): (any, any, any)
		local player = hands.start()
		player.Store.setInputMode("touch")
		player.Store.holdPart("belt")
		player.point(5, 4)
		local first, second = player.finger(5, 4), player.finger(15, 15)
		first.down()
		first.move(8, 4)
		expect(player.camera.CameraType).toBe(roblox.Enum.CameraType.Scriptable)
		return player, first, second
	end

	it("leaves the drag of one that is still down alone", function()
		local player, first, second = dragBelts()
		-- It has been down for longer than a lost one is waited for, moving a little.
		for _ = 1, 4 do
			player.run(0.5)
			first.move(8, 4)
		end
		player.run(1.3)
		second.down()
		second.move(18, 18)
		player.run(0.5)
		second.up()
		expect(player.camera.CameraType).toBe(roblox.Enum.CameraType.Scriptable)
		first.up()
		player.run(1)
		expect(player.built()).toEqual(LINE_BUILT)
	end)

	it("takes over from one that has been silent, and builds nothing of its drag", function()
		local player = hands.start()
		player.Store.setInputMode("touch")
		player.build({ LINE[1], LINE[2], LINE[3], LINE[4], { "belt", 15, 15, 1 } })
		player.Store.setBuildTool("remove")
		local lost, new = player.finger(5, 4), player.finger(15, 15)
		lost.down()
		lost.move(8, 4)
		player.run(1.6)
		new.down()
		new.move(16, 16)
		player.run(0.5)
		new.up()
		expect(player.camera.CameraType).toBe(roblox.Enum.CameraType.Custom)
		lost.up()
		player.run(1)
		expect(player.built()).toEqual(LINE_BUILT)
	end)
end)

describe("A building picked up by touch", function()
	local FORGE: { { any } } = { { "forge", 11, 14, 0 } }
	-- With the middle of the screen over a Forge, taps it with Move on. Then the camera turns to bare floor.
	local function pickUp(set: ((player: any) -> ())?): any
		local player = hands.start()
		player.Store.setInputMode("touch")
		player.build(FORGE)
		player.Store.setBuildTool("move")
		player.point(16, 12)
		if set then
			set(player)
		end
		local finger = player.finger(11, 14)
		finger.down()
		finger.up()
		expect(player.Store.buildCarry()).toBe("forge")
		player.run(0.1)
		return player
	end
	local function forge(player: any): string
		player.run(1)
		local found = player.sim.world():layout(1)
		expect(#found).toBe(1)
		return `{found[1].x},{found[1].z} rot {found[1].rot}`
	end
	local function ghost(player: any): string
		return `{player.scene.ghosts[1].x},{player.scene.ghosts[1].z}`
	end

	it("stays where it stands while it is turned and put down", function()
		local player = pickUp()
		player.press("Rotate")
		player.press("Rotate")
		player.press("Place")
		expect(player.Store.buildCarry()).toBe(nil)
		expect(forge(player)).toBe("11,14 rot 2")
	end)

	it("goes where the player taps next", function()
		local player = pickUp()
		local finger = player.finger(5, 6)
		finger.down()
		finger.up()
		player.press("Place")
		expect(forge(player)).toBe("5,6 rot 0")
	end)

	it("can be dragged from where it stands", function()
		local player = pickUp()
		local finger = player.finger(11, 14)
		finger.down()
		finger.move(7, 8)
		player.run(0.5)
		finger.up()
		player.press("Place")
		expect(forge(player)).toBe("7,8 rot 0")
	end)

	it("stays put near the edge of what is in view", function()
		local player = pickUp(function(them)
			them.view = { x = 12.1, z = 15.1 }
		end)
		expect(ghost(player)).toBe("11,14")
	end)

	it("comes to the middle of the screen when its own is out of view, or goes out of view", function()
		local player = pickUp(function(them)
			them.view = { x = 11.9, z = 24 }
		end)
		expect(ghost(player)).toBe("16,12")
		player = pickUp()
		expect(ghost(player)).toBe("11,14")
		player.view = { x = 11.9, z = 24 }
		player.run(0.1)
		expect(ghost(player)).toBe("16,12")
	end)

	it("comes to the middle of the screen from under a button", function()
		local player = pickUp(function(them)
			them.isUnderUi = function(x: number): boolean
				return x > 11.8 and x < 12.2
			end
		end)
		expect(ghost(player)).toBe("16,12")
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

describe("An Item Lift being moved to Layer 1", function()
	local UP_FROM_2: { { any } } = { { "lift", 4, 4, 1, { floor = 2, config = 1 } } }

	local function lift(player: any): any
		local found = {}
		for _, b in player.sim.world():layout(1) do
			if b.typeId == "lift" then
				table.insert(found, b)
			end
		end
		expect(#found).toBe(1)
		return found[1]
	end
	local function pickUp(player: any)
		player.floor = 2
		player.Store.setFloors(2, 3)
		player.Store.setBuildTool("move")
		player.point(4, 4)
		player.press("Place")
		expect(player.scene.ghosts[1].drop).toBe(-1)
		player.floor = 1
		player.Store.setFloors(1, 3)
	end

	it("turns to go down, and back when it is undone", function()
		local player = hands.start()
		player.build(UP_FROM_2)
		pickUp(player)
		player.point(9, 4)
		expect(player.scene.ghosts[1].ok).toBe(true)
		expect(player.scene.ghosts[1].drop).toBe(1)
		expect(player.Store.buildTip().text).toBe("Goes down a layer")
		player.press("Place")
		player.run(1)
		local moved = lift(player)
		expect({ moved.floor, moved.x, moved.z, moved.rot, moved.config }).toEqual({ 1, 9, 4, 1, 0 })
		player.press("Undo")
		player.run(1)
		local back = lift(player)
		expect({ back.floor, back.x, back.z, back.rot, back.config }).toEqual({ 2, 4, 4, 1, 1 })
	end)

	it("stays there when it is undone with something else where it was", function()
		local player = hands.start()
		player.build(UP_FROM_2)
		player.Store.holdPart("belt")
		player.point(12, 12)
		player.press("Place")
		player.release("Place")
		player.run(1)
		pickUp(player)
		player.point(9, 4)
		player.press("Place")
		player.run(1)
		player.build({ { "splitter", 4, 4, 1, { floor = 2 } } :: { any } })
		local shakes = player.shakes
		player.press("Undo")
		player.run(1)
		local kept = lift(player)
		expect({ kept.floor, kept.x, kept.config }).toEqual({ 1, 9, 0 })
		expect(player.shakes).toBe(shakes + 1)
		expect(table.find(player.built(), "belt 1 12 12") ~= nil).toBe(true)
		-- The next one goes on to the step before.
		player.press("Undo")
		player.run(1)
		expect(table.find(player.built(), "belt 1 12 12")).toBe(nil)
		expect(lift(player).floor).toBe(1)
	end)

	it("can go right over where it was", function()
		local player = hands.start()
		player.build(UP_FROM_2)
		pickUp(player)
		player.point(4, 4)
		expect(player.scene.ghosts[1].ok).toBe(true)
		player.press("Place")
		player.run(1)
		local moved = lift(player)
		expect({ moved.floor, moved.x, moved.z, moved.config }).toEqual({ 1, 4, 4, 0 })
	end)

	it("stays as it was when it is put away, or taken back to its own layer", function()
		local player = hands.start()
		player.build(UP_FROM_2)
		pickUp(player)
		player.point(9, 4)
		player.press("Cancel")
		player.run(1)
		local kept = lift(player)
		expect({ kept.floor, kept.x, kept.config }).toEqual({ 2, 4, 1 })
		pickUp(player)
		player.point(9, 4)
		player.floor = 2
		player.Store.setFloors(2, 3)
		player.point(9, 4)
		expect(player.scene.ghosts[1].drop).toBe(-1)
		player.press("Place")
		player.run(1)
		local moved = lift(player)
		expect({ moved.floor, moved.x, moved.config }).toEqual({ 2, 9, 1 })
	end)

	it("names what is in the way on Layer 2", function()
		local player = hands.start()
		player.build({ UP_FROM_2[1], { "forge", 10, 10, 1, { floor = 2 } } :: { any } })
		pickUp(player)
		player.point(10, 10)
		expect(player.scene.ghosts[1].ok).toBe(false)
		expect(player.Store.buildTip().text).toBe("Forge on Layer 2")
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

-- With the guide's step to upgrade a Forge, and the mouse on a Drill whose next Level is locked.
describe("a press on something locked", function()
	local function said(changes: any?): string
		local player = hands.start()
		local machines: { { any } } = { { "drill", 11, 17, simkit.S }, { "forge", 11, 19, simkit.S } }
		player.build(machines)
		player.Store.setBuildTool("upgrade")
		player.Store.setGuide(changes)
		player.point(11, 17)
		player.press("Place")
		player.release("Place")
		local list = {}
		for _, toast in player.Store.toasts() do
			table.insert(list, toast.text)
		end
		return table.concat(list, " | ")
	end

	it("says which kind of building the step is about", function()
		expect(said({ text = "", action = "Upgrade", upgrade = "forge" })).toBe("Point at a Forge")
	end)

	it("says what unlocks it when it is the kind that is meant, or no step is about a Level", function()
		local words = said({ text = "", action = "Upgrade", upgrade = "drill" })
		expect(string.find(words, "^Unlock") ~= nil).toBe(true)
		expect(said({ text = "", action = "Upgrade", part = "forge" })).toBe(words)
		expect(said(nil)).toBe(words)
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

	-- With a finger dragging a box to remove what is in it.
	local function startDrag(): (any, any)
		local player = hands.start()
		player.Store.setInputMode("touch")
		player.build(LINE)
		player.Store.setBuildTool("remove")
		local finger = player.finger(5, 4)
		finger.down()
		finger.move(8, 4)
		expect(player.camera.CameraType).toBe(Scriptable)
		return player, finger
	end

	for _, name in { "breakthrough", "finale", "recore" } do
		it(`has it back after a {name} that began during a drag`, function()
			local player, finger = startDrag()
			local seconds = player.cinematics[name]()
			local held, longest = 0, 0
			for _ = 1, seconds * 10 do
				player.run(0.1)
				-- Once a cinematic has the camera, it keeps it until it is over or hands it over at the end.
				held = if player.camera.CameraType == Scriptable then held + 1 else 0
				longest = math.max(longest, held)
				if player.Store.cinematic() then
					finger.up()
				end
			end
			expect(player.Store.cinematic()).toBe(nil)
			expect(longest > 40).toBe(true)
			expect(player.camera.CameraType).toBe(Custom)
		end)

		it(`has it back after a {name} with reduced motion that began during a drag`, function()
			for _, isLifted in { true, false } do
				local player, finger = startDrag()
				player.setReducedMotion(true)
				local seconds = player.cinematics[name]()
				player.run(2)
				if isLifted then
					finger.up()
				end
				player.run(seconds)
				-- It stays with the player in the finale and a Recore, so the drag goes on until the finger is up.
				finger.up()
				expect(player.Store.cinematic()).toBe(nil)
				expect(player.camera.CameraType).toBe(Custom)
			end
		end)
	end

	it("leaves it to a cinematic that has taken it", function()
		for _, name in { "breakthrough", "finale" } do
			local player, finger = startDrag()
			player.cinematics[name]()
			player.run(1)
			expect(player.camera.CameraType).toBe(Scriptable)
			finger.up()
			player.run(0.5)
			expect(player.camera.CameraType).toBe(Scriptable)
		end
	end)

	it("keeps it with a drag and a look at a find until both are over", function()
		local player, finger = startDrag()
		player.lookAtFind()
		player.run(1)
		expect(player.camera.FieldOfView).toBe(50)
		player.run(3)
		expect(player.camera.CameraType).toBe(Scriptable)
		expect(player.camera.FieldOfView).toBe(70)
		finger.up()
		expect(player.camera.CameraType).toBe(Custom)

		player.run(1)
		player.build(LINE)
		player.lookAtFind()
		finger.down()
		finger.move(8, 4)
		player.run(0.5)
		finger.up()
		expect(player.camera.CameraType).toBe(Scriptable)
		player.run(3)
		expect(player.camera.CameraType).toBe(Custom)
		expect(player.camera.FieldOfView).toBe(70)
	end)

	it("leaves the view to settle after a lift ride when a drag begins meanwhile", function()
		local player = hands.start()
		player.Store.setInputMode("touch")
		player.build(LINE)
		player.Store.setBuildTool("remove")
		player.camera.FieldOfView = 90
		local finger = player.finger(5, 4)
		finger.down()
		player.camera.FieldOfView = 70
		player.run(0.5)
		finger.up()
		expect(player.camera.FieldOfView).toBe(70)
	end)

	for _, name in { "breakthrough", "finale", "recore" } do
		it(`sees as wide as before after a {name} that began during a look at a find`, function()
			local player = hands.start()
			player.lookAtFind()
			player.run(if name == "recore" then 0.1 else 1)
			local seconds = player.cinematics[name]()
			player.run(seconds)
			expect(player.Store.cinematic()).toBe(nil)
			expect(player.camera.CameraType).toBe(Custom)
			expect(player.camera.FieldOfView).toBe(70)
		end)
	end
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
