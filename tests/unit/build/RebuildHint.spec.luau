--!strict
-- What the guide asks for after a Recore, in the real Guide and Rebuild modules: the Rebuild button, once on each floor, in
-- place of what it would have the player build by hand.

local fs = require("@lune/fs")
local roblox = require("@lune/roblox") :: any
local serde = require("@lune/serde")

local RebuildHint = require("../../../src/client/build/RebuildHint")
local Blueprints = require("../../../src/shared/rules/Blueprints")
local Prices = require("../../../src/shared/rules/Prices")
local SavedLayout = require("../../../src/shared/rules/SavedLayout")
local Upgrades = require("../../../src/shared/rules/Upgrades")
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
	return one:first(now)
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
		hint:pressed(1)
		expect(ask({}, hint)).toBe("no")
		expect(ask({ layer = 2, floor = 2 }, hint)).toBe("yes")
		expect(ask({ share = 0.5 })).toBe("no")
		expect(ask({ share = 0.49 })).toBe("yes")
	end)
end)

describe("RebuildHint, once a press has put something back", function()
	-- Presses once, and goes on from there.
	local function play(): any
		local made: any = { at = 0, hint = RebuildHint.new(), change = "a" }
		made.hint:pressed(1)
		function made.ask(byHand: boolean, changes: { [string]: any }?): string
			local now: any = {
				recores = 1,
				layer = 1,
				quest = 3,
				floor = 1,
				share = 0.2,
				cash = 45,
				plan = { price = 40, next = 55 },
			}
			for key, value in changes or {} :: { [string]: any } do
				now[key] = value
			end
			return made.hint:again(now, { byHand = byHand, at = made.at, change = made.change })
		end
		return made
	end
	local BROKE = { cash = 10, plan = { price = 0, next = 40 } }

	it("asks again only in place of something to do by hand that a press can pay for", function()
		expect(play().ask(true)).toBe("yes")
		expect(play().ask(false)).toBe("no")
		expect(play().ask(true, BROKE)).toBe("no")
		expect(play().ask(true, { share = 0.5 })).toBe("no")
		expect(play().ask(true, { plan = { price = 0 } })).toBe("no")
		local never = play()
		never.hint:stop(1)
		expect(never.ask(true)).toBe("no")
	end)

	it("goes back to the quest's step at once when a press can't pay for anything", function()
		local made = play()
		expect(made.ask(true)).toBe("yes")
		made.at = 0.2
		expect(made.ask(true, BROKE)).toBe("no")
		-- Nothing is left to put back.
		made = play()
		expect(made.ask(true)).toBe("yes")
		expect(made.ask(true, { plan = { price = 0 } })).toBe("no")
	end)

	it("doesn't go back and forth, however the cash and the quest's step do", function()
		local made = play()
		local said: { string } = {}
		local last, since = "", -math.huge
		for tick = 0, 400 do
			made.at = tick * 0.15
			-- The quest's step comes and goes, and there is cash for a part every other look.
			local answer = made.ask(tick % 3 == 0, if tick % 40 < 20 then nil else BROKE)
			if answer ~= last then
				if answer == "yes" and last ~= "" then
					expect(made.at - since >= RebuildHint.HOLD_SECONDS - 0.2).toBe(true)
				end
				last, since = answer, made.at
				table.insert(said, answer)
			end
		end
		expect(#said < 30).toBe(true)
		-- With cash all along, it stays.
		made = play()
		for tick = 0, 400 do
			made.at = tick * 0.15
			expect(made.ask(tick % 3 == 0, { cash = 45 + tick % 9 })).toBe("yes")
		end
	end)

	it("leaves the quest's step up for a while too, unless the player presses or builds", function()
		local made = play()
		expect(made.ask(true, BROKE)).toBe("no")
		made.at = 1
		expect(made.ask(true)).toBe("no")
		made.at = 5
		expect(made.ask(true)).toBe("yes")

		made = play()
		expect(made.ask(true, BROKE)).toBe("no")
		made.at, made.change = 1, "b"
		expect(made.ask(true)).toBe("yes")
		-- The quest is only waiting now: it lets go after a while, and doesn't come straight back.
		made.at = 4
		expect(made.ask(false)).toBe("yes")
		made.at = 6
		expect(made.ask(false)).toBe("no")
		made.at = 7
		expect(made.ask(true)).toBe("no")
		made.hint:pressed(1)
		expect(made.ask(true)).toBe("yes")
	end)
end)

-- A player on quest 2 of layer 1 whose floor has a blueprint: a Drill and the Belts to the Core Drill.
local function game(factory: any?): any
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
	if factory then
		layout = SavedLayout.unpack(factory.floors)
		for _, recipeId in factory.recipes do
			world:apply(1, { kind = "UnlockRecipe", recipeId = recipeId })
		end
		world:step()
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
	-- A press as the server does it.
	function made.press(): number
		local plan = Blueprints.rebuild(
			{
				view = world:placement(1),
				owned = Prices.count(world:layout(1)),
				levels = Upgrades.new(),
				recipes = (factory :: any).recipes,
			} :: any,
			Blueprints.capture(layout),
			1,
			Store.cash()
		)
		for _, command in plan.commands do
			world:apply(1, command)
		end
		world:step()
		orders.version += 1
		Store.cash(Store.cash() - plan.price)
		heard.RebuildResult({ floor = 1, ok = true, reason = "Ok", changes = plan.built, cash = plan.price })
		return plan.price
	end
	return made
end

describe("the guide after a Recore", function()
	-- It said "Place a Forge" on quest 3, with the cash for the very Forge that a press puts back.
	it("asks again in place of a Forge to buy by hand, and not in turns with it", function()
		local factory = serde.decode("json", fs.readFile("tests/factories/layer4.json"))
		for _, cash in { 10, 37, 60 } do
			local made = game(factory)
			local Store = made.Store
			Store.unlocks({ drill = true, belt = true, forge = true })
			Store.cash(cash)
			expect((string.find(made.said(), "Rebuild this layer", 1, true))).toBe(1)
			made.press()
			expect((string.find(made.said(), "Rebuild", 1, true))).toBe(nil)
			Store.quest(3)
			Store.order({ kind = "sell", titleKey = "sell", itemId = "sunstone_bar", goal = 10, progress = 0 })
			local asks, changes, before = 0, 0, ""
			-- The cash trickles in, a dollar at a time.
			for _ = 1, 160 do
				Store.cash(Store.cash() + 1)
				made.ui.run(0.5)
				local guide = Store.guide()
				local text = if guide then guide.text else ""
				if text ~= "" and text ~= before then
					before = text
					changes += 1
				end
				expect((string.find(text, "Place a Forge", 1, true))).toBe(nil)
				if string.find(text, "Rebuild", 1, true) then
					asks += 1
					-- They look at it for a moment first.
					if asks % 4 == 0 then
						expect(made.press() > 0).toBe(true)
					end
				end
			end
			expect(asks > 0).toBe(true)
			-- The one step, then Rebuild, then what comes after each press.
			expect(changes <= 6).toBe(true)
		end
	end)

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
