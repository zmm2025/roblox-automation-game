--!strict
-- Puts what the server says about the player into the Store.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Breakthrough = require(script.Parent.Parent.juice.Breakthrough)
local Content = require(ReplicatedStorage.Shared.content.Content)
local Cues = require("./Cues")
local Net = require(ReplicatedStorage.Net)
local NumberFormat = require(ReplicatedStorage.Shared.util.NumberFormat)
local Spotlight = require(script.Parent.Parent.guide.Spotlight)
local Store = require("../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Upgrades = require(ReplicatedStorage.Shared.rules.Upgrades)
local Wording = require("../ui/Wording")
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

type Progress = { layer: number, quest: number, sold: number, coreCharge: number }

local PlayerState = {}

-- How long a finished quest stays up before the next one, and what it unlocks waits to be shown.
local FINISHED_SECONDS = 1.7
local UNLOCK_SECONDS = 0.7
local NOTE_SECONDS = 0.2
-- The unlocks to show a card for. The server says when a layer opens.
local HAS_CARD = { building = true, tier = true, upgrade = true, track = true, codexLuck = true }
local FLOOR_SECONDS = 0.25
-- How long a returning player sees their factory before the Offline Vault comes up.
local VAULT_SECONDS = 1.2

local progress: Progress? = nil
-- Until when a finished quest is staying up.
local finishedUntil = 0
-- The first since they joined says what it is.
local hasSeenShiny = false

-- Quests --------------------------------------------------------------------------------------------------------------

local function orderOf(state: Progress): Store.Order?
	local quests = Content.quests[state.layer]
	local quest = quests and quests[state.quest]
	if quest == nil then
		return nil
	end
	local goal: any = quest.goal
	return {
		titleKey = goal.kind,
		itemId = goal.item or goal.tag,
		progress = state.sold,
		goal = goal.count,
		rewardKey = if quest.unlocks[1] then Wording.rewardKey(quest.unlocks[1]) else nil,
	}
end

local function showOrder()
	if progress and os.clock() >= finishedUntil then
		Store.setOrder(orderOf(progress))
	end
end

local function hearProgress(state: Progress)
	progress = state
	Store.quest(state.quest)
	Store.setFloors(Store.currentFloor(), state.layer)
	Store.setCoreCharge(state.coreCharge)
	showOrder()
end

-- What a quest unlocks, all in one go, with what else it paid.
local function showUnlocks(unlocks: { any }, note: string)
	local names: { string }, icons: { string } = {}, {}
	for _, unlock in unlocks do
		if HAS_CARD[unlock.kind] then
			local name, icon = Wording.reward(Wording.rewardKey(unlock))
			table.insert(names, name)
			table.insert(icons, icon)
			if unlock.kind == "track" or unlock.kind == "upgrade" then
				Store.setDot("shop", true)
				Spotlight.show("menu")
			elseif unlock.kind == "building" then
				Spotlight.showPart(unlock.id)
			end
		end
	end
	if #names > 0 then
		local words = Strings.orders.unlockCard
		local name = if names[2] then Text.fill(words.both, { first = names[1], second = names[2] }) else names[1]
		Store.celebrate(words.title, name, icons, note)
		Cues.play("Unlock")
	else
		-- If it opened a layer, that goes first.
		task.delay(NOTE_SECONDS, function()
			Store.toast(note, "success", "sparkle")
		end)
	end
end

local function finishQuest(layer: number, number: number, sparks: number)
	finishedUntil = os.clock() + FINISHED_SECONDS
	local order = Store.order()
	if order then
		Store.setOrderProgress(order.goal)
	end
	Store.completeOrder()
	Cues.play("QuestComplete")
	task.delay(FINISHED_SECONDS + 0.05, showOrder)

	local quests = Content.quests[layer]
	local quest = quests and quests[number]
	local note = Text.fill(Strings.orders.sparkReward, { count = sparks })
	task.delay(UNLOCK_SECONDS, showUnlocks, if quest then quest.unlocks else {}, note)
end

local function hearReward(reward: any)
	if reward.kind == "Quest" then
		finishQuest(reward.layer, reward.quest, reward.sparks)
	elseif reward.kind == "Breakthrough" then
		task.delay(UNLOCK_SECONDS, Breakthrough.play, reward.layer, reward.cash)
	elseif reward.kind == "Variant" then
		local variant = (Strings.variants :: any)[reward.variant]
		local isFirst = reward.variant == "shiny" and not hasSeenShiny
		hasSeenShiny = hasSeenShiny or isFirst
		Store.toast(if isFirst then Strings.tutorial.first_shiny.prompt else variant.banner, "rare", "sparkle")
		Cues.play("Variant")
	elseif reward.kind == "Discovery" then
		Store.setDot("codex", true)
		Cues.play("Discovery")
	elseif reward.kind == "Claimed" then
		Store.toast(Text.fill(Strings.codex.rewardClaimed, { count = reward.sparks }), "success", "sparkle")
	end
end

-- The rest ------------------------------------------------------------------------------------------------------------

local function hearUnlocks(message: any)
	local unlocks, tiers, upgrades, tracks = {}, {}, {}, {}
	for _, id in message.buildings do
		unlocks[id] = true
	end
	for _, entry in message.tiers do
		tiers[entry.id] = entry.tier
	end
	for _, entry in message.upgrades do
		upgrades[entry.id] = entry.level
	end
	for _, entry in message.tracks do
		tracks[entry.id] = entry.level
	end
	unlocks.codexLuck = message.codexLuck
	Store.setUnlocks(unlocks, tiers, upgrades, tracks)
	Store.setCodex(message.codexFound, message.codexTotal)
end

-- What to say when an upgrade costs more than they have.
local function cantAfford(id: string): string
	local price = Upgrades.price(Store.upgrades(), id)
	return if price and price.currency == "sparks"
		then Strings.shop.notEnoughSparks
		else Strings.build.reasons.cantAfford
end

local function hearUpgradeResult(message: any)
	if message.ok then
		Cues.play("Bought")
		return
	end
	Cues.play("Refused")
	local reason = if message.reason == "CannotAfford"
		then cantAfford(message.id)
		elseif message.reason == "NotUnlocked" then Strings.build.reasons.locked
		elseif message.reason == "MaxedOut" then Strings.shop.maxed
		else Strings.errors.tooFast
	Store.toast(reason, "warning", "cross")
end

local function hearVault(message: any)
	task.delay(VAULT_SECONDS, function()
		Store.closeScreen()
		Store.setVault({ cash = message.cash, seconds = message.seconds, cap = message.capHours * 3600 })
	end)
end

local function hearRefund(message: any)
	local words = Strings.save.refunded
	local template = if message.count == 1 then words.one else words.many
	local cash = NumberFormat.cash(message.cash)
	Store.toast(Text.fill(template, { count = message.count, cash = cash }), "info", "coin")
end

local function followFloor()
	while true do
		local character = Players.LocalPlayer.Character
		local root = character and character.PrimaryPart
		if root then
			local floor = WorldConfig.layerOfY(root.Position.Y)
			if floor ~= Store.currentFloor() then
				Store.setFloors(floor, Store.deepestFloor())
			end
		end
		task.wait(FLOOR_SECONDS)
	end
end

function PlayerState.start()
	-- The HUD's demo has values of its own.
	if RunService:IsStudio() and workspace:GetAttribute("UiDemo") ~= nil then
		Store.setLoaded()
		return
	end
	Net.Wallet.on(function(message)
		Store.setLoaded()
		Store.setCash(message.cash)
		Store.setCashPerSecond(message.cashPerSecond)
		Store.setCurrencies(message.sparks, message.shards)
	end)
	Net.Backpack.on(function(message)
		Store.setBackpack(message.count, message.capacity)
	end)
	Net.Progress.on(hearProgress)
	Net.Unlocks.on(hearUnlocks)
	Net.Reward.on(hearReward)
	Net.UpgradeResult.on(hearUpgradeResult)
	Net.OfflineVault.on(hearVault)
	Net.FactoryRefund.on(hearRefund)
	task.spawn(followFloor)
end

return PlayerState
