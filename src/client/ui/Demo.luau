--!strict
-- Feeds the Store made-up values, to see the HUD working without the game. Only runs in Studio, when Workspace has a
-- "UiDemo" attribute: "still" fills the HUD in and ticks the cash, and "loop" plays through everything else too. "build"
-- only unlocks everything there is to build, with plenty of cash.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Content = require(ReplicatedStorage.Shared.content.Content)
local Store = require("../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)

local TICK = 0.5
local INCOME = 1240
local ORDER_GOAL = 60

local Demo = {}

local function newOrder(progress: number)
	Store.setOrder({
		titleKey = "sell",
		itemId = "glowglass",
		progress = progress,
		goal = ORDER_GOAL,
		part = 1,
		parts = 1,
		rewardKey = "cracker",
	})
end

local function fill()
	Store.setCash(128_400)
	Store.setCashPerSecond(INCOME)
	Store.setFloors(2, 2)
	Store.setCoreCharge(0.4)
	Store.setBackpack(7, 10)
	Store.setCodex(9, 48)
	Store.setEvent({ secondsLeft = 154 })
	Store.setDot("shop", true)
	Store.setDot("codex", true)
	newOrder(38)

	local unlocks = { drill = true, belt = true, forge = true, splitter = true, bridge = true, cash_portal = true }
	Store.setUnlocks(unlocks, {}, {}, {})
end

local function unlockAll()
	Store.setCash(5_000_000)
	local unlocks, tiers = {}, {}
	for _, def in Content.buildings do
		unlocks[def.id] = true
		tiers[def.id] = #def.tiers
	end
	Store.setUnlocks(unlocks, tiers, {}, {})
end

local function income()
	while true do
		task.wait(TICK)
		Store.setCash(Store.cash() + INCOME * TICK)
		local event = Store.event()
		if event then
			Store.setEvent({ kind = event.kind, secondsLeft = math.max(event.secondsLeft - TICK, 0) })
		end
	end
end

local function playOnce()
	-- An order fills up and completes.
	newOrder(44)
	Store.setCoreCharge(0.55)
	for progress = 46, ORDER_GOAL, 2 do
		task.wait(0.35)
		Store.setOrderProgress(progress)
		Store.setCoreCharge(0.55 + 0.2 * (progress - 44) / (ORDER_GOAL - 44))
	end
	Store.completeOrder()
	Store.toast(Strings.orders.complete, "success", "check")
	task.wait(0.8)
	Store.setCash(Store.cash() + 42_000)
	Store.toast(Strings.variants.shiny.banner, "rare", "sparkle")
	task.wait(1)
	Store.toast(Strings.variants.shiny.banner, "rare", "sparkle")
	newOrder(0)
	task.wait(1.5)

	-- Up a floor and back.
	Store.setFloors(1, 2)
	Store.setBackpack(10, 10)
	task.wait(1.5)
	Store.setFloors(2, 2)
	Store.setBackpack(3, 10)
	Store.setEvent({ kind = "meteorShower", secondsLeft = 90 })
	task.wait(1.5)

	-- In and out of build mode.
	Store.setBuildActive(true)
	task.wait(0.8)
	for slot = 1, 3 do
		Store.selectSlot(slot)
		task.wait(0.6)
	end
	Store.setBuildTool("remove")
	task.wait(1)
	Store.setBuildActive(false)
	task.wait(1)

	-- Into the next layer.
	for charge = 80, 100, 5 do
		Store.setCoreCharge(charge / 100)
		task.wait(0.3)
	end
	task.wait(1.5)
	Store.setFloors(3, 3)
	Store.setCoreCharge(0)
	task.wait(3)
	Store.setFloors(2, 2)
	Store.setEvent({ secondsLeft = 154 })
end

function Demo.start()
	local mode = Workspace:GetAttribute("UiDemo")
	if not RunService:IsStudio() or mode == nil then
		return
	end
	if mode == "build" then
		unlockAll()
		return
	end
	fill()
	task.spawn(income)
	if mode == "loop" then
		task.spawn(function()
			task.wait(2)
			while true do
				playOnce()
			end
		end)
	end
end

return Demo
