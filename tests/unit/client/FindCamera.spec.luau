--!strict
-- A rare find and the HUD: while the camera is taken to the find the HUD is put away whole, and the dark bars close in.
-- When the camera stays with the player the HUD stays too, and there are no bars. Each find is named once: in big words,
-- or on the card at the bottom. On the real HUD and notices.

local harness = require("../../harness")
local uikit = require("../../uikit")
local roblox = require("@lune/roblox") :: any

local describe, it, expect = harness.describe, harness.it, harness.expect

local none = function() end
-- Stands in for something that only draws or plays a sound.
local function quiet(own: { [string]: any }?): any
	return setmetatable(own or {}, {
		__index = function()
			return none
		end,
	})
end

local VIEWS = { "hud/Hud", "hud/BreakthroughView", "hud/GuideView", "hud/RevealView", "hud/MomentCard", "hud/Notices" }
local FRAME = 1 / 60

type Seen = {
	-- Whether each was there, and whether the HUD was up in a frame with the bars over it.
	camera: boolean,
	bars: boolean,
	away: boolean,
	cut: boolean,
	-- Whether the find's card had the notices' place in every frame that the HUD was away, but the first few.
	named: boolean,
	-- Whether a find's card was ever there, and whether it was there with the big words up.
	card: boolean,
	twice: boolean,
}

describe("a rare find", function()
	local ui: any, Store: any, LookAt: any
	local parts: { [string]: any } = {}
	local items: any
	local step: ((number) -> ())? = nil
	local find = roblox.Vector3.new(4, 0, 4)
	local still = false

	local function start()
		items = quiet({
			findRare = function(): (number, any)
				return 1, find
			end,
			where = function(): any
				return find
			end,
		})
		local stubs: { [string]: any } = {
			["src/shared/Assets.luau"] = {
				has = function()
					return false
				end,
			},
			["src/client/factory/Items.luau"] = items,
			["src/client/state/Comfort.luau"] = quiet({
				still = function()
					return still
				end,
				flashes = function()
					return true
				end,
				particles = function()
					return 0
				end,
			}),
			["src/client/camera/Clearing.luau"] = {
				nearParts = function()
					return {}
				end,
				count = function()
					return 0
				end,
			},
			["src/client/sim/SimClient.luau"] = quiet({
				localPlot = function()
					return 1
				end,
			}),
		}
		for _, name in
			{
				"build/BuildMode",
				"camera/SeeThrough",
				"factory/Effects",
				"factory/FactoryView",
				"factory/Pieces",
				"guide/Guide",
				"juice/Shake",
				"juice/SlowMo",
				"play/Cues",
				"play/StuckLine",
				"ui/WorldLabels",
			}
		do
			stubs[`src/client/{name}.luau`] = quiet()
		end
		ui = uikit.new(stubs)
		ui.services.Players.LocalPlayer.Character = nil
		ui.services.RunService.BindToRenderStep = function(_, _, _, handler)
			step = handler
		end
		ui.services.RunService.UnbindFromRenderStep = function()
			step = nil
		end
		local camera = ui.newInstance("Camera", true)
		camera.CFrame = roblox.CFrame.new(0, 10, 30)
		camera.FieldOfView = 70
		camera.ViewportSize = roblox.Vector2.new(1920, 1080)
		ui.workspace.CurrentCamera = camera
		ui.workspace.FindFirstChild = function()
			return nil
		end
		Store = ui.load("src/client/state/Store")
		LookAt = ui.load("src/client/juice/LookAt")
		local gui = ui.newInstance("ScreenGui", true)
		ui.load("Packages/Vide").mount(function()
			local made = {}
			for _, view in VIEWS do
				table.insert(made, ui.load(`src/client/ui/{view}`)())
			end
			return made
		end, gui)
		Store.setLoaded()
		ui.load("src/client/play/Reveals").start()
		parts = {}
		for _, one in ui.inside(gui) do
			if one.Name == "All" then
				parts.hud = one
			elseif one.Name == "Reveal" then
				parts.reveal = one
			end
		end
		parts.top, parts.bottom = parts.reveal:FindFirstChild("Top"), parts.reveal:FindFirstChild("Bottom")
		ui.run(1)
	end

	local function barsShut(): boolean
		return parts.reveal.Visible and (parts.top.Position.Y.Scale > 0 or parts.bottom.Position.Y.Scale < 1)
	end

	-- Runs for some seconds, a frame at a time, and says what was on the screen.
	local function watch(seconds: number): Seen
		local seen: Seen =
			{ camera = false, bars = false, away = false, cut = false, named = true, card = false, twice = false }
		local awayFor = 0
		for _ = 1, math.round(seconds / FRAME) do
			ui.run(FRAME)
			local handler = step
			if handler then
				handler(FRAME)
			end
			local away, bars = not parts.hud.Visible, barsShut()
			seen.camera = seen.camera or LookAt.isPlaying()
			seen.away = seen.away or away
			seen.bars = seen.bars or bars
			seen.cut = seen.cut or (bars and not away)
			awayFor = if away then awayFor + 1 else 0
			if awayFor > 30 and Store.noticeSlot() ~= "summary" then
				seen.named = false
			end
			local card = Store.noticeSlot() == "summary"
			seen.card = seen.card or card
			seen.twice = seen.twice or (card and Store.reveal() ~= nil)
		end
		return seen
	end

	local function meet(variant: string)
		local Reveals = ui.load("src/client/play/Reveals")
		Reveals.announce(variant, false, "sunstone_ore")
		items.rare(1, 1, "sunstone_ore", variant, { Position = find })
	end

	it(
		"has the camera and the whole screen from a Golden up, with bars for the biggest, and then gives it back",
		function()
			local finds: { [string]: { camera: boolean, bars: boolean } } = {
				shiny = { camera = false, bars = false },
				golden = { camera = true, bars = false },
				prismatic = { camera = true, bars = true },
				voidheart = { camera = true, bars = true },
			}
			for variant, expected in finds do
				start()
				meet(variant)
				local seen = watch(5)
				expect(seen.camera).toBe(expected.camera)
				expect(seen.away).toBe(expected.camera)
				expect(seen.bars).toBe(expected.bars)
				expect(seen.cut).toBe(false)
				expect(seen.named).toBe(not expected.bars)
				expect(parts.hud.Visible).toBe(true)
				expect(Store.reveal()).toBe(nil)
				expect(LookAt.isPlaying()).toBe(false)
			end
		end
	)

	it("leaves the HUD whole, with no bars, when the camera stays with the player", function()
		local ways: { [string]: () -> () } = {
			building = function()
				Store.setBuildActive(true)
			end,
			screen = function()
				Store.openScreen("shop")
			end,
			vault = function()
				Store.setVault({ cash = 100, seconds = 600, cap = 600 })
			end,
			reward = function()
				Store.showFinaleReward(2, 1, 60)
			end,
			still = function()
				still = true
			end,
		}
		for _, way in ways do
			for _, variant in { "golden", "prismatic" } do
				start()
				way()
				ui.run(0.5)
				local building, screen, vault = Store.buildActive(), Store.screen(), Store.vault()
				local reward = Store.finaleReward()
				meet(variant)
				local seen = watch(4)
				expect(seen.camera).toBe(false)
				expect(seen.bars).toBe(false)
				expect(seen.away).toBe(false)
				expect(Store.buildActive()).toBe(building)
				expect(Store.screen()).toBe(screen)
				expect(Store.vault()).toBe(vault)
				expect(Store.finaleReward()).toBe(reward)
				still = false
			end
		end
	end)

	it("names each once: a Prismatic or a Cosmic in big words, and any other on the card", function()
		local finds: { [string]: boolean } = { shiny = false, golden = false, prismatic = true, voidheart = true }
		for variant, isBig in finds do
			for _, isBuilding in { false, true } do
				start()
				Store.setBuildActive(isBuilding)
				meet(variant)
				local seen = watch(10)
				expect(seen.card).toBe(not isBig)
				expect(seen.twice).toBe(false)
				expect(Store.summary()).toBe(nil)
			end
		end
	end)

	it("has any other card wait for the big words, and then gives it its time", function()
		start()
		Store.showFind("golden", "sunstone_bar", "Golden Sun Bar!", "50x cash")
		expect(watch(0.5).card).toBe(true)
		meet("prismatic")
		watch(0.5)
		expect(watch(1.5).card).toBe(false)
		-- One that comes meanwhile waits too.
		Store.showFind("golden", "sunstone_ore", "Golden Sunstone!", "50x cash")
		local seen = watch(0.5)
		expect(seen.card).toBe(false)
		local titles: { any } = {}
		for _ = 1, 120 do
			local up = Store.summary()
			if watch(0.1).card and up and not table.find(titles, up.title) then
				table.insert(titles, up.title)
			end
		end
		expect(titles).toEqual({ "Golden Sun Bar!", "Golden Sunstone!" })
	end)

	it("puts a find on the card after all, when the player could not have seen the big words", function()
		-- Away, with another find on the same card.
		start()
		Store.here(false)
		meet("golden")
		watch(1)
		meet("prismatic")
		local seen = watch(8)
		expect(seen.twice).toBe(false)
		expect(Store.summary().variant).toBe("prismatic")
		expect(Store.summary().count).toBe(2)
		Store.here(true)
		expect(watch(1).card).toBe(true)
		watch(10)
		expect(Store.summary()).toBe(nil)
		-- Under a cinematic.
		start()
		meet("voidheart")
		watch(0.3)
		Store.setCinematic({ layer = 1, stage = "finale" })
		expect(watch(4).card).toBe(false)
		expect(Store.summary().variant).toBe("voidheart")
		Store.setCinematic(nil)
		expect(watch(1).card).toBe(true)
	end)

	it("gives the HUD back at once to a screen or Build mode opened meanwhile, and keeps it open", function()
		for _, isScreen in { true, false } do
			start()
			meet("prismatic")
			expect(watch(1).bars).toBe(true)
			expect(parts.hud.Visible).toBe(false)
			if isScreen then
				Store.openScreen("shop")
			else
				Store.setBuildActive(true)
			end
			watch(FRAME)
			expect(parts.hud.Visible).toBe(true)
			local seen = watch(4)
			expect(seen.away).toBe(false)
			expect(seen.bars).toBe(false)
			expect(LookAt.isPlaying()).toBe(false)
			expect(Store.screen()).toBe(if isScreen then "shop" else nil)
			expect(Store.buildActive()).toBe(not isScreen)
		end
	end)

	it("leaves a quest waiting to be claimed as it was, and an unlock card its turn after", function()
		start()
		Store.setOrder({ titleKey = "sell", itemId = "sunstone_ore", progress = 5, goal = 5, number = 1, total = 4 })
		Store.setOrderProgress(5)
		ui.run(1)
		local order = Store.order()
		meet("golden")
		ui.run(0.2)
		Store.celebrate("New Unlock!", "Forge", { "forge" }, nil, "unlock")
		local seen = watch(3)
		expect(seen.away).toBe(true)
		expect(seen.named).toBe(true)
		expect(Store.moment()).toBe(nil)
		-- Then the find's card has the rest of its time, and the unlock card comes.
		local came = false
		for _ = 1, 100 do
			came = came or Store.noticeSlot() == "moment"
			watch(0.1)
		end
		expect(came).toBe(true)
		expect(parts.hud.Visible).toBe(true)
		expect(Store.order()).toBe(order)
	end)

	it("puts the HUD away for the Look button in Build mode, and Build mode goes on after it", function()
		start()
		Store.setBuildActive(true)
		meet("golden")
		watch(4)
		expect(Store.look() ~= nil).toBe(true)
		ui.load("src/client/play/Reveals").look()
		expect(watch(1).away).toBe(true)
		expect(LookAt.isPlaying()).toBe(true)
		expect(parts.hud.Visible).toBe(false)
		watch(4)
		expect(LookAt.isPlaying()).toBe(false)
		expect(parts.hud.Visible).toBe(true)
		expect(Store.buildActive()).toBe(true)
	end)

	it("ends early with a press, and the words and bars go with the camera", function()
		start()
		meet("voidheart")
		watch(1.5)
		LookAt.skip()
		local seen = watch(0.6)
		expect(seen.cut).toBe(false)
		expect(parts.hud.Visible).toBe(true)
		expect(parts.reveal.Visible).toBe(false)
	end)
end)
