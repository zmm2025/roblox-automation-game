--!strict
-- Starts the client's side of mining, selling and quests.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Net)
local Pickaxe = require("./Pickaxe")
local PlayerState = require("./PlayerState")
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
		}
	end)
	SimDebugClient.add("mine", Pickaxe.hold)
	SimDebugClient.add("upgrade", function(id: string)
		Net.BuyUpgrade.fire({ id = id })
	end)
end

function Play.init() end

function Play.start()
	PlayerState.start()
	Pickaxe.start()
	Sales.start()
	addDebugCommands()
end

return Play
