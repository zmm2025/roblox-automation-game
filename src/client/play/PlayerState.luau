--!strict
-- Puts what the server says about the player into the Store.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Breakthrough = require(script.Parent.Parent.juice.Breakthrough)
local CodexState = require("./CodexState")
local Content = require(ReplicatedStorage.Shared.content.Content)
local Cues = require("./Cues")
local Finale = require(script.Parent.Parent.juice.Finale)
local Net = require(ReplicatedStorage.Net)
local Reveals = require("./Reveals")
local NumberFormat = require(ReplicatedStorage.Shared.util.NumberFormat)
local Spotlight = require(script.Parent.Parent.guide.Spotlight)
local Store = require("../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Upgrades = require(ReplicatedStorage.Shared.rules.Upgrades)
local Wording = require("../ui/Wording")
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

-- `part` is which of the quest's goals is under way, of `parts`, and `count` how many that goal needs now (less after a
-- Recore). `met` is a quest waiting to be claimed, and `ready` the layer waiting to be broken through to, or 0.
type Progress = {
	layer: number,
	quest: number,
	sold: number,
	part: number,
	parts: number,
	count: number,
	coreCharge: number,
	met: boolean,
	ready: number,
}

local PlayerState = {}

-- How long a finished quest stays up before the next one, and what it unlocks waits to be shown.
local FINISHED_SECONDS = 1.7
local UNLOCK_SECONDS = 0.7
local NOTE_SECONDS = 0.2
-- The unlocks to show a card for. The server says when a layer opens.
local HAS_CARD = {
	building = true,
	tier = true,
	upgrade = true,
	track = true,
	codexLuck = true,
	recipe = true,
	hyperVein = true,
	recore = true,
	finale = false,
}
local FLOOR_SECONDS = 0.25
-- How long a returning player sees their factory before the Offline Vault comes up.
local VAULT_SECONDS = 1.2

local progress: Progress? = nil
-- Until when a finished quest is staying up.
local finishedUntil = 0
-- The first since they joined says what it is.
local hasSeenShiny = false

-- Quests --------------------------------------------------------------------------------------------------------------

-- A quest's unlocks that are said. A Recore is only offered while the layer after it stays shut.
local function saidOf(layer: number, unlocks: { any }): { any }
	local said = {}
	for _, unlock in unlocks do
		if unlock.kind ~= "recore" or Store.recore().count < (Content.tuning.recore.needed[layer + 1] or 0) then
			table.insert(said, unlock)
		end
	end
	return said
end

-- Whether a layer, once its quests are all claimed, still needs a Recore before the one under it opens.
function PlayerState.needsRecore(layer: number, recores: number): boolean
	return Content.quests[layer + 1] ~= nil and (Content.tuning.recore.needed[layer + 1] or 0) > recores
end

function PlayerState.orderOf(state: Progress, recores: number?): Store.Order?
	local quests = Content.quests[state.layer]
	local quest = quests and quests[state.quest]
	local total = if quests then #quests else 0
	local shut = quest == nil
		and state.ready == 0
		and quests ~= nil
		and state.quest > total
		and PlayerState.needsRecore(state.layer, recores or 0)
	if quest == nil and (state.ready > 0 or shut) and quests then
		-- Every quest is claimed, and the card offers the way down: or, while the layer under stays shut, the Recore
		-- that opens it. It keeps the last quest's goal, done.
		local last = quests[#quests]
		local goal: any = if last.more then last.more[#last.more] else last.goal
		return {
			titleKey = goal.kind,
			itemId = goal.item or goal.tag,
			progress = 1,
			goal = 1,
			part = 1,
			parts = 1,
			ready = not shut,
			recore = shut,
			nextLayer = if shut then state.layer + 1 else state.ready,
			number = total,
			total = total,
		}
	elseif quest == nil then
		return nil
	end
	local part = math.clamp(state.part, 1, 1 + #(quest.more or {}))
	local goal: any = if part == 1 then quest.goal else (quest.more :: { any })[part - 1]
	local headline = saidOf(state.layer, quest.unlocks)[1]
	return {
		titleKey = goal.kind,
		itemId = goal.item or goal.tag,
		progress = state.sold,
		-- The server's count is right after a Recore.
		goal = if state.count > 0 then state.count else goal.count,
		part = part,
		parts = math.max(state.parts, 1),
		rewardKey = if headline then Wording.rewardKey(headline) else nil,
		claimable = state.met,
		number = state.quest,
		total = total,
	}
end

local function showOrder()
	if progress and os.clock() >= finishedUntil then
		Store.setOrder(PlayerState.orderOf(progress, Store.recore().count))
	end
end

local function hearProgress(state: Progress)
	progress = state
	Store.quest(state.quest)
	Store.setFloors(Store.currentFloor(), state.layer)
	Store.setCoreCharge(state.coreCharge)
	Store.reviseGoalCards({ layer = state.layer, quest = state.quest, part = state.part, met = state.met })
	showOrder()
end

-- What a quest unlocks, all in one go, with what else it paid.
local function showUnlocks(unlocks: { any }, note: string)
	local names: { string }, icons: { string } = {}, {}
	for _, unlock: any in unlocks do
		if HAS_CARD[unlock.kind] then
			local name, icon = Wording.reward(Wording.rewardKey(unlock))
			table.insert(names, name)
			table.insert(icons, icon)
			if unlock.kind == "track" or unlock.kind == "upgrade" then
				Store.setDot("shop", true)
				-- The guide points at the Shop for it only if there is a level to buy.
				Spotlight.showUpgrade(unlock.id, Store.upgrades()[unlock.id] or 1)
			end
		end
	end
	if #names > 0 then
		local words = Strings.orders.unlockCard
		local name = if names[2] then Text.fill(words.both, { first = names[1], second = names[2] }) else names[1]
		Store.celebrate(words.title, name, icons, note, "unlock")
		Cues.play("Unlock")
	else
		-- If it opened a layer, that goes first.
		task.delay(NOTE_SECONDS, function()
			Store.toast(note, "success", "sparks")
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
	local note =
		Text.fill(if sparks == 1 then Strings.orders.sparkRewardOne else Strings.orders.sparkReward, { count = sparks })
	task.delay(UNLOCK_SECONDS, showUnlocks, if quest then saidOf(layer, quest.unlocks) else {}, note)
end

-- What a goal of a quest asked for, as the card shows it, or nil if there is no such goal.
local function goalOf(layer: number, number: number, part: number): Store.Order?
	local quests = Content.quests[layer]
	local quest = quests and quests[number]
	if quest == nil then
		return nil
	end
	local goal: any = if part == 1 then quest.goal else (quest.more or {})[part - 1]
	if goal == nil then
		return nil
	end
	local count = goal.count
	local order = Store.order()
	if order and order.part == part and order.titleKey == goal.kind then
		-- After a Recore the server's count is less, and the card has it.
		count = order.goal
	end
	return {
		titleKey = goal.kind,
		itemId = goal.item or goal.tag,
		progress = count,
		goal = count,
		part = part,
		parts = 1,
	}
end

-- One goal of a quest that has several is done, and the next is under way. The notices say what was done, what it
-- paid and what is next, and keep saying it until the player has been there to see it.
local function finishGoal(reward: any)
	Cues.play("Unlock")
	local done = goalOf(reward.layer, reward.quest, reward.part)
	local after = goalOf(reward.layer, reward.quest, reward.part + 1)
	local parts: { Store.SummaryPart } = {}
	if done then
		table.insert(parts, { icon = done.itemId, text = Wording.orderDone(done) })
	end
	table.insert(parts, { icon = "sparks", text = Wording.sparks(reward.sparks) })
	if after then
		local line = Text.fill(Strings.orders.partNext, { goal = Wording.orderTitle(after) })
		table.insert(parts, { icon = after.itemId, text = line, next = true })
	end
	Store.showSummary(
		Text.fill(Strings.orders.partDone, { count = reward.part, target = reward.parts }),
		"trophy",
		parts,
		{ layer = reward.layer, quest = reward.quest, part = reward.part }
	)
end

-- A quest's target is met: the card turns to Claim. Nothing else happens until the player claims it.
local function questMet()
	Cues.play("Unlock")
	-- The card is put away while building, so the notices say so instead.
	if Store.buildActive() then
		Store.toast(Strings.orders.claimWhileBuilding, "success", "trophy")
	end
end

local function hearReward(reward: any)
	if reward.kind == "QuestMet" then
		questMet()
	elseif reward.kind == "Quest" then
		finishQuest(reward.layer, reward.quest, reward.sparks)
	elseif reward.kind == "Goal" then
		finishGoal(reward)
	elseif reward.kind == "Finale" then
		task.delay(UNLOCK_SECONDS, Finale.play, reward.sparks, reward.beacon)
	elseif reward.kind == "Recored" then
		Finale.recored(reward.shards, reward.recores)
	elseif reward.kind == "Breakthrough" then
		task.delay(UNLOCK_SECONDS, Breakthrough.play, reward.layer, reward.cash)
	elseif reward.kind == "Variant" then
		-- Its moment comes when it shows up on a belt. The first Sparkling one is explained as it comes, by the guide,
		-- which points at it.
		local isFirst = reward.variant == "shiny" and not hasSeenShiny
		hasSeenShiny = hasSeenShiny or isFirst
		Reveals.announce(reward.variant, isFirst, reward.item)
	elseif reward.kind == "Discovery" then
		-- Its card makes the sound.
		CodexState.discovered(reward.item, reward.variant)
	end
	-- A Collection claim ("Claimed") says nothing here: the Sparks fly to their count in the Collection, where it was
	-- claimed, and the Collection button's badge says when there is more to claim.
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
	local recipes = {}
	for _, id in message.recipes do
		recipes[id] = true
	end
	Store.setRecipes(recipes)
	local wasReady = Store.recore().ready
	local recoresBefore = Store.recore().count
	Store.setRecore({ count = message.recores, ready = message.recoreReady, beacon = message.beacon })
	if message.recores ~= recoresBefore then
		-- Whether the next layer needs a Recore may have changed what the quest card says.
		showOrder()
	end
	if message.recoreReady and not wasReady then
		Store.setDot("recore", true)
	end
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
		if message.count > 1 then
			Store.toast(Text.fill(Strings.shop.boughtMany, { count = message.count }), "success", "upgrade")
		end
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
	task.spawn(function()
		-- After the title and the arrival, not over them.
		Store.waitForOpening()
		task.wait(VAULT_SECONDS)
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
		Store.setCurrencies(message.sparks, message.shards, message.lifetime)
	end)
	Net.Backpack.on(function(message)
		local before = Store.backpack().count
		Store.setBackpack(message.count, message.capacity)
		if message.count < before then
			-- Sold: a "Bag full" that is still up isn't true any more.
			Store.dismissToastText(Strings.pickaxe.backpackFull)
		end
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
