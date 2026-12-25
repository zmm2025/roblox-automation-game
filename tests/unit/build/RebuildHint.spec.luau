--!strict
-- What the guide asks for after a Recore, in the real Guide and Rebuild modules: the Rebuild button, once on each floor, in
-- place of what it would have the player build by hand.

local roblox = require("@lune/roblox") :: any

local RebuildHint = require("../../../src/client/build/RebuildHint")
local harness = require("../../harness")
local uikit = require("../../uikit")

local describe, it, expect = harness.describe, harness.it, harness.expect

local function ask(changes: { [string]: any }, hint: RebuildHint.RebuildHint?): string
	local now: any =
		{ recores = 1, layer = 1, quest = 2, floor = 1, share = 0, cash = 30, plan = { price = 24, next = 40 } }
	for key, value in changes do
		now[key] = if value == "none" then nil else value
	end
	local one: RebuildHint.RebuildHint = if hint then hint else RebuildHint.new()
	return one:ask(now)
end

describe("RebuildHint", function()
	it("asks from the second quest on, after a Recore only", function()
		expect(ask({})).toBe("yes")
		expect(ask({ quest = 1 })).toBe("no")
		expect(ask({ quest = 1, layer = 2, floor = 2 })).toBe("yes")
		expect(ask({ recores = 0 })).toBe("no")
	end)

	it("waits for what costs cash, not for free Belts", function()
		expect(ask({ cash = 5, plan = { price = 0, next = 10 } })).toBe("no")
		expect(ask({ cash = 5, plan = { price = 0 } })).toBe("no")
	end)

	it("holds on while a press is worked out, or was worked out for other cash", function()
		expect(ask({ plan = "none" })).toBe("wait")
		expect(ask({ cash = 10, plan = { price = 0, next = 10 } })).toBe("wait")
		expect(ask({ cash = 20 })).toBe("wait")
	end)

	it("asks once on each floor, and not on one that is half back", function()
		local hint = RebuildHint.new()
		hint:done(1)
		expect(ask({}, hint)).toBe("no")
		expect(ask({ layer = 2, floor = 2 }, hint)).toBe("yes")
		expect(ask({ share = 0.5 })).toBe("no")
		expect(ask({ share = 0.49 })).toBe("yes")
	end)
end)

-- A player on quest 2 of layer 1 whose floor has a blueprint: a Drill and the Belts to the Core Drill.
local function game(): any
	local made: any = { sent = {}, floor = 1 }
	local heard: { [string]: (any) -> () } = {}
	local place = require("../../place")
	local Content = place.load("src/shared/content/Content")
	local Sim = place.load("src/shared/sim/Sim")
	local Preview = place.load("src/client/build/Preview")
	local world = Sim.new(Content)
	world:addPlot(1, 1)
	world:apply(1, { kind = "UnlockFloor", floor = 2 })
	world:step()
	made.world = world
	local function on(name: string): any
		return {
			on = function(run: (any) -> ())
				heard[name] = run
			end,
			fire = function(message: any)
				table.insert(made.sent, message)
			end,
		}
	end
	local orders = {
		version = 0,
		owed = function()
			return 0
		end,
		preview = function()
			return Preview.new(world, 1)
		end,
	}
	made.orders = orders
	local net = setmetatable({}, {
		__index = function(self, name)
			local one = on(name)
			rawset(self, name, one)
			return one
		end,
	})
	local ui = uikit.new({
		["build/net/Client.luau"] = net,
		["src/client/build/Orders.luau"] = orders,
		["src/client/build/Aim.luau"] = {
			standing = function()
				return 1, made.floor
			end,
		},
		["src/client/factory/FactoryView.luau"] = { sold = { Connect = function() end } },
		["src/client/factory/Machines.luau"] = { watchOf = function() end },
		["src/client/build/BuildMode.luau"] = {
			isDragging = function()
				return false
			end,
		},
		["src/client/factory/FloorProps.luau"] = { setTreasure = function() end },
		["src/client/guide/Pointer.luau"] = {
			start = function() end,
			show = function() end,
			cells = function()
				return { frame = roblox.CFrame.new(), width = 1, depth = 1, height = 5 }
			end,
		},
		["src/client/play/Cues.luau"] = { play = function() end },
		["src/client/play/Reveals.luau"] = {},
		["src/client/play/Veins.luau"] = {},
	})
	ui.workspace.GetAttribute = function() end
	ui.services.Players.LocalPlayer.GetAttribute = function(_, name: string)
		return if name == "PlotIndex" then 1 else nil
	end
	made.ui = ui
	made.Store = ui.load("src/client/state/Store")
	local Store = made.Store
	Store.inputMode("mouse")
	Store.unlocks({ drill = true, belt = true })
	Store.deepestFloor(1)
	Store.quest(2)
	Store.order({
		kind = "sell",
		titleKey = "sellBelt",
		itemId = "sunstone_ore",
		by = "belt",
		goal = 20,
		progress = 0,
	})
	Store.recore({ count = 1, cleared = 0, ready = false, beacon = 0 })

	ui.load("src/client/build/Rebuild").start()
	local Wire = ui.load("src/shared/net/Wire")
	local layout: { any } = {}
	for floor = 1, 2 do
		local rock = Content.floors[floor].nodes[1]
		table.insert(layout, { typeId = "drill", floor = floor, x = rock.x, z = rock.z, rot = 2, tier = 1 })
		table.insert(layout, { typeId = "belt", floor = floor, x = rock.x, z = rock.z + 2, rot = 2, tier = 1 })
	end
	heard.Blueprints({ layout = Wire.new(Content):packLayout(layout) })
	made.layout = layout
	ui.load("src/client/guide/Guide").start()

	function made.said(): string
		ui.run(2)
		local guide = Store.guide()
		return `{if guide then guide.text else "nothing"} > {Store.guideAnchor()}`
	end
	-- The server's answer to a press.
	function made.answer(floor: number, cash: number)
		for _, entry in layout do
			if entry.floor == floor and (cash > 0 or entry.typeId == "belt") then
				local command = table.clone(entry)
				command.kind = "Place"
				world:apply(1, command)
			end
		end
		world:step()
		orders.version += 1
		heard.RebuildResult({ floor = floor, ok = true, reason = "Ok", changes = 2, cash = cash })
	end
	return made
end

describe("the guide after a Recore", function()
	it("opens Build, then points at Rebuild, and goes back to the quest's steps after a press", function()
		local made = game()
		local Store = made.Store
		Store.cash(500)
		expect(made.said()).toBe("Rebuild this layer: open Build {key} > build")
		Store.buildActive(true)
		expect(made.said()).toBe("Press Rebuild to get this layer back > rebuild")
		made.answer(1, 10)
		Store.buildActive(false)
		expect((string.find(made.said(), "Rebuild", 1, true))).toBe(nil)
	end)

	it("keeps to the quest's steps until there is cash for more than Belts", function()
		local made = game()
		made.Store.cash(5)
		expect((string.find(made.said(), "Rebuild", 1, true))).toBe(nil)
		made.answer(1, 0)
		expect((string.find(made.said(), "Rebuild", 1, true))).toBe(nil)
		-- A press for the Belts alone isn't the one it asks for.
		made.Store.cash(500)
		expect((string.find(made.said(), "Rebuild this layer", 1, true))).toBe(1)
	end)

	it("asks on the next layer too, and not before the first Recore", function()
		local made = game()
		made.Store.cash(1_000_000)
		made.answer(1, 10)
		made.Store.deepestFloor(2)
		made.Store.quest(1)
		made.floor = 2
		expect((string.find(made.said(), "Rebuild this layer", 1, true))).toBe(1)
		made.floor = 1
		expect((string.find(made.said(), "Rebuild", 1, true))).toBe(nil)
		made.floor = 2
		made.Store.recore({ count = 0, cleared = 0, ready = false, beacon = 0 })
		expect((string.find(made.said(), "Rebuild", 1, true))).toBe(nil)
	end)
end)
