--!strict
-- Starts the client's side of mining, selling and quests.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CodexState = require("./CodexState")
local EdgePointer = require("./EdgePointer")
local EventWatch = require("./EventWatch")
local Net = require(ReplicatedStorage.Net)
local Pickaxe = require("./Pickaxe")
local PlayerState = require("./PlayerState")
local PowerWatch = require("./PowerWatch")
local Reveals = require("./Reveals")
local Sales = require("./Sales")
local SorterTags = require("./SorterTags")
local SimDebugClient = require(script.Parent.Parent.sim.SimDebugClient)
local StarBeacons = require(script.Parent.Parent.world.StarBeacons)
local CoreTier = require(script.Parent.Parent.world.CoreTier)
local Store = require("../state/Store")
local Travel = require("./Travel")

local Play = {}

-- For Studio tests.
local function addDebugCommands()
	SimDebugClient.add("store", function()
		local order = Store.order()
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
			finale = if Store.finale() then table.clone(Store.finale() :: any) else nil,
			finaleReward = if Store.finaleReward() then table.clone(Store.finaleReward() :: any) else nil,
		}
	end)
	SimDebugClient.add("events", EventWatch.state)
	-- What the Top Rim shows: each plot's Star Beacon and Core Drill, and how many Sorter tags are up.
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
	SimDebugClient.add("toast", function(text: string)
		Store.toast(text, "rare", "sparkle")
	end)
	SimDebugClient.add("skipFinale", Store.skipFinale)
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
			screen = Store.screen(),
		}
	end)
	SimDebugClient.add("openCodex", function(item: string?)
		Store.openCodex(item)
	end)
	SimDebugClient.add("claimAll", function()
		Net.ClaimAllRewards.fire()
	end)
end

function Play.init() end

function Play.start()
	PlayerState.start()
	Pickaxe.start()
	Sales.start()
	PowerWatch.start()
	CodexState.start()
	Reveals.start()
	EventWatch.start()
	EdgePointer.start()
	SorterTags.start()
	addDebugCommands()
end

return Play
