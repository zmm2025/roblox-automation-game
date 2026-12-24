--!strict
-- Starts the client's side of mining, selling and quests.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local BackedUpTip = require("./BackedUpTip")
local CodexState = require("./CodexState")
local EdgePointer = require("./EdgePointer")
local EventWatch = require("./EventWatch")
local Finale = require("../juice/Finale")
local Focus = require("../input/Focus")
local FriendBoost = require("./FriendBoost")
local Net = require(ReplicatedStorage.Net)
local Items = require(script.Parent.Parent.factory.Items)
local Leaderboards = require("./Leaderboards")
local Mixer = require("../juice/Mixer")
local Pickaxe = require("./Pickaxe")
local PlayerState = require("./PlayerState")
local PowerWatch = require("./PowerWatch")
local Presence = require("../state/Presence")
local Quests = require("./Quests")
local Remembered = require("../state/Remembered")
local Reveals = require("./Reveals")
local Sales = require("./Sales")
local SorterTags = require("./SorterTags")
local Standout = require("./Standout")
local SimClient = require(script.Parent.Parent.sim.SimClient)
local SimDebugClient = require(script.Parent.Parent.sim.SimDebugClient)
local StarBeacons = require(script.Parent.Parent.world.StarBeacons)
local StuckLine = require("./StuckLine")
local CoreTier = require(script.Parent.Parent.world.CoreTier)
local Store = require("../state/Store")
local Tips = require("../state/Tips")
local Travel = require("./Travel")
local Vide = require(ReplicatedStorage.Packages.Vide)
local Viewport = require("../ui/Viewport")
local Lookup = require(ReplicatedStorage.Shared.rules.Lookup)

local Play = {}

-- How often it looks at whether Hide Other Items is on.
local HIDE_CHECK_SECONDS = 0.5
-- How often it looks at whether the player is there.
local PRESENCE_SECONDS = 0.5

local presence = Presence.new(os.clock())

-- For Studio tests.
local function addDebugCommands()
	SimDebugClient.add("store", function()
		local order = Store.order()
		local moment = Store.moment()
		return {
			cash = Store.cash(),
			cashPerSecond = Store.cashPerSecond(),
			sparks = Store.sparks(),
			backpack = Store.backpack(),
			order = if order then table.clone(order) else nil,
			ordersCompleted = Store.ordersCompleted(),
			coreCharge = Store.coreCharge(),
			deepestFloor = Store.deepestFloor(),
			unlocks = table.clone(Store.unlocks()),
			upgrades = table.clone(Store.upgrades()),
			recipes = table.clone(Store.recipes()),
			recore = table.clone(Store.recore()),
			power = if Store.power() then table.clone(Store.power() :: any) else nil,
			surges = Store.surges(),
			shards = Store.shards(),
			lifetime = Store.lifetime(),
			rebuild = if Store.rebuild() then table.clone(Store.rebuild() :: any) else nil,
			-- Whether a celebration or a cinematic is on screen.
			busy = Store.moment() ~= nil or Store.cinematic() ~= nil,
			moment = if moment then { title = moment.title, name = moment.name } else nil,
			finale = if Store.finale() then table.clone(Store.finale() :: any) else nil,
			finaleReward = if Store.finaleReward() then table.clone(Store.finaleReward() :: any) else nil,
		}
	end)
	SimDebugClient.add("events", EventWatch.state)
	-- What the Top Level shows: each plot's Star Beacon and Core Drill, and how many Sorter tags are up.
	SimDebugClient.add("rim", function()
		return { beacons = StarBeacons.state(), cores = CoreTier.state(), sorterTags = SorterTags.count() }
	end)
	-- What the guide says and points at, and how to stage what it reacts to.
	SimDebugClient.add("guide", function()
		local guide = Store.guide()
		return { guide = if guide then table.clone(guide :: any) else nil, anchor = Store.guideAnchor() }
	end)
	SimDebugClient.add("travel", function(floor: number, toStage: boolean?)
		Travel.go(floor, toStage)
	end)
	SimDebugClient.add("screen", function(screen: any)
		if screen then
			Store.openScreen(screen)
		else
			Store.closeScreen()
		end
	end)
	SimDebugClient.add("build", function(active: boolean)
		Store.setBuildActive(active)
	end)
	-- Picks a part to place, as the build bar does.
	SimDebugClient.add("hold", Store.holdPart)
	-- A toast; "warning" for one that answers something the player did.
	SimDebugClient.add("toast", function(text: string, tone: string?)
		if tone == "warning" then
			Store.toast(text, "warning")
		else
			Store.toast(text, "rare", "sparkle")
		end
	end)
	-- Throws coins to the cash from a point on the screen, as shares of its width and height, as a big sale does there.
	SimDebugClient.add("coins", function(x: number, y: number, count: number?)
		local camera = workspace.CurrentCamera
		if camera then
			Store.throwCoins(camera.ViewportSize * Vector2.new(x, y), count or 12)
		end
	end)
	-- What the notices show for a reward and for an event starting.
	SimDebugClient.add("summary", function(title: string, cash: string, sparks: string?)
		local parts: { Store.SummaryPart } = { { icon = "coin", text = cash } }
		if sparks then
			table.insert(parts, { icon = "sparks", text = sparks })
		end
		Store.showSummary(title, "trophy", parts)
	end)
	SimDebugClient.add("banner", function(title: string, text: string)
		Store.showBanner(title, text, "star", "pink")
	end)
	SimDebugClient.add("skipFinale", Store.skipFinale)
	-- A camera scene by itself: "finale" or "recore".
	SimDebugClient.add("scene", function(name: string)
		task.spawn(Finale.rehearse, name)
	end)
	-- The finale's reward card, as the finale shows it, for tests of what may sit over it.
	SimDebugClient.add("finaleReward", function(sparks: number?, tier: number?, seconds: number?)
		Store.showFinaleReward(sparks or 50, tier or 1, seconds or 20)
	end)
	-- A debug command's answer.
	SimDebugClient.add("tell", function(text: string)
		Store.toast(text, "info")
	end)
	SimDebugClient.add("mine", Pickaxe.hold)
	SimDebugClient.add("upgrade", function(id: string, max: boolean?)
		Net.BuyUpgrade.fire({ id = id, max = max == true })
	end)
	SimDebugClient.add("recore", function()
		Net.Recore.fire()
	end)
	SimDebugClient.add("rebuild", function(floor: number)
		Net.RebuildFloor.fire({ floor = floor })
	end)
	SimDebugClient.add("codex", function()
		local discovery = Store.discovery()
		return {
			book = Store.codexBook(),
			unclaimed = Store.unclaimed(),
			discovery = if discovery then table.clone(discovery) else nil,
			reveal = if Store.reveal() then table.clone(Store.reveal() :: any) else nil,
			look = if Store.look() then table.clone(Store.look() :: any) else nil,
			stuck = if Store.stuck() then table.clone(Store.stuck() :: any) else nil,
			screen = Store.screen(),
		}
	end)
	-- A "New item!" card, as if the server had said the item was found for the first time.
	SimDebugClient.add("discovered", function(item: string, variant: string?)
		CodexState.discovered(item, variant or Lookup.PLAIN)
	end)
	SimDebugClient.add("openCodex", function(item: string?)
		Store.openCodex(item)
	end)
	SimDebugClient.add("openScreen", function(screen: any)
		Store.openScreen(screen)
	end)
	SimDebugClient.add("closeScreen", Store.closeScreen)
	SimDebugClient.add("dismissMoment", Store.dismissMoment)
	-- Shows the Welcome Back screen with this much cash stored over this many hours, for captures, or puts it away with
	-- nothing claimed.
	SimDebugClient.add("vault", function(cash: number?, hours: number?)
		Store.setVault(if cash then { cash = cash, seconds = (hours or 4) * 3600, cap = 8 * 3600 } else nil)
	end)
	-- Lays the UI out as if the screen were this size, and a touch screen if `touch`, for captures of both layouts. A
	-- touch screen also takes touch as the input, so keycaps and touch-only buttons show as they would on a phone.
	SimDebugClient.add("pretend", function(width: number?, height: number?, touch: boolean?)
		Viewport.pretendTouch(touch == true)
		Viewport.pretend(if width and height then Vector2.new(width, height) else nil)
		local preferred = UserInputService.PreferredInput
		Store.setInputMode(
			if touch == true or preferred == Enum.PreferredInput.Touch
				then "touch"
				elseif preferred == Enum.PreferredInput.Gamepad then "gamepad"
				else "mouse"
		)
	end)
	-- Holds the player away (false) or there (true), whatever they do, or with nil goes back to watching them.
	SimDebugClient.add("presence", function(here: boolean?)
		presence.forced = here
		Store.here(Presence.here(presence, os.clock()))
		return Store.here()
	end)
	-- Lays the HUD out for a gamepad (or "mouse" or "touch"), for captures of its button hints.
	SimDebugClient.add("inputMode", function(mode: any)
		Store.setInputMode(mode)
		return Store.inputMode()
	end)
	-- What the game remembers (state/Remembered) and the Build bar now; with `hotbar`, remembers that row, as if from
	-- an earlier visit, for testing what a rejoin lays out.
	SimDebugClient.add("remembered", function(hotbar: { string }?)
		if hotbar then
			Remembered.setHotbar(hotbar)
		end
		local row = {}
		for _, slot in Store.hotbar() do
			table.insert(row, slot.buildingId)
		end
		return {
			row = table.concat(row, " "),
			hotbar = table.concat(Remembered.hotbar(), " "),
			told = table.concat(Remembered.told(), " "),
			floor = Remembered.floor() or 0,
		}
	end)
	-- A find's card, a tip and the quest list, for captures of them.
	SimDebugClient.add("find", Reveals.card)
	SimDebugClient.add("tip", Tips.show)
	SimDebugClient.add("quests", Store.openQuests)
	SimDebugClient.add("claimAll", function()
		Net.ClaimAllRewards.fire()
	end)
	-- Opens a phone's panel of layers, or closes it.
	SimDebugClient.add("layers", function(open: boolean?)
		Store.layersOpen(open ~= false)
	end)
	-- Writes a goal to sell something over what the Core Quest card asks for, and over the Rush card's if one is up, for
	-- captures of how long ones fit. `unlocks` is what the quest unlocks, by reward key. The server knows nothing of it.
	SimDebugClient.add(
		"goals",
		function(item: string, count: number, rushItem: string?, rushCount: number?, unlocks: { string }?)
			local keys = unlocks or { "cracker" }
			Store.setOrder({
				titleKey = "sell",
				itemId = item,
				progress = count // 3,
				goal = count,
				rewardKey = keys[1],
				rewardKeys = keys,
			})
			local rush = Store.rush()
			if rush and rushItem and rushCount then
				local other = table.clone(rush)
				other.item, other.count = rushItem, rushCount
				Store.rush(table.freeze(other))
			end
			return rush ~= nil
		end
	)
	-- The Core Quest's two buttons: Claim, and Break through.
	SimDebugClient.add("claimQuest", Quests.claim)
	SimDebugClient.add("breakThrough", Quests.breakThrough)
	-- Puts a gamepad's selection on the HUD as Select does, for checks without a controller.
	SimDebugClient.add("focus", Focus.enter)
end

function Play.init() end

-- Hide Other Items: only the player's own plot's items are drawn while it's on.
local function followHideOthers()
	task.spawn(function()
		while true do
			local hide = Vide.untrack(Mixer.volumes).hideOthers
			Items.drawOnly(if hide then SimClient.localPlot() or 0 else nil)
			task.wait(HIDE_CHECK_SECONDS)
		end
	end)
end

-- The floor they are on is remembered once the title is over, so that they come back to it next time.
local function followFloor()
	task.spawn(function()
		while true do
			if Remembered.isLoaded() and not Store.opening() then
				Remembered.setFloor(Store.currentFloor())
			end
			task.wait(1)
		end
	end)
end

-- Whether the player is there to see what happens: see Presence.
local function followPresence()
	local function did()
		Presence.input(presence, os.clock())
	end
	UserInputService.InputBegan:Connect(did)
	UserInputService.InputChanged:Connect(did)
	UserInputService.TouchStarted:Connect(did)
	UserInputService.WindowFocused:Connect(function()
		Presence.focus(presence, true, os.clock())
	end)
	UserInputService.WindowFocusReleased:Connect(function()
		Presence.focus(presence, false, os.clock())
	end)
	task.spawn(function()
		while true do
			local here = Presence.here(presence, os.clock())
			if here ~= Vide.untrack(Store.here) then
				Store.here(here)
			end
			task.wait(PRESENCE_SECONDS)
		end
	end)
end

function Play.start()
	followHideOthers()
	followPresence()
	Remembered.start()
	followFloor()
	PlayerState.start()
	Pickaxe.start()
	Sales.start()
	PowerWatch.start()
	CodexState.start()
	Reveals.start()
	EventWatch.start()
	EdgePointer.start()
	StuckLine.start()
	BackedUpTip.start()
	FriendBoost.start()
	SorterTags.start()
	Standout.start()
	Leaderboards.start()
	addDebugCommands()
end

return Play
