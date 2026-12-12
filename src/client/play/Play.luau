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
local SimDebugClient = require(script.Parent.Parent.sim.SimDebugClient)
local Store = require("../state/Store")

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
		}
	end)
	SimDebugClient.add("events", EventWatch.state)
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
	addDebugCommands()
end

return Play
