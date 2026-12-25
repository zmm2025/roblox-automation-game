--!strict
-- Puts what the server says about the player into the Store.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local AfterFinale = require("./AfterFinale")
local Breakthrough = require(script.Parent.Parent.juice.Breakthrough)
local CodexState = require("./CodexState")
local Content = require(ReplicatedStorage.Shared.content.Content)
local Cues = require("./Cues")
local Finale = require(script.Parent.Parent.juice.Finale)
local Had = require("../state/Had")
local Orders = require("../state/Orders")
local Progress = require(ReplicatedStorage.Shared.rules.Progress)
local RecipeBook = require(ReplicatedStorage.Shared.rules.RecipeBook)
local Net = require(ReplicatedStorage.Net)
local Reveals = require("./Reveals")
local RecoreRules = require(ReplicatedStorage.Shared.rules.Recore)
local NumberFormat = require(ReplicatedStorage.Shared.util.NumberFormat)
local ShopWatch = require("./ShopWatch")
local Refusal = require("../state/Refusal")
local Store = require("../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Tips = require("../state/Tips")
local Upgrades = require(ReplicatedStorage.Shared.rules.Upgrades)
local Unlocking = require("../build/Unlocking")
local Wording = require("../ui/Wording")
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

local PlayerState = {}

-- How long after a quest is claimed the card for what it unlocks comes.
local UNLOCK_SECONDS = 0.7
-- How long after a quest's unlock card the tip for a boosted recipe it unlocked comes.
local TIP_AFTER_SECONDS = 2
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

local progress: Orders.Progress? = nil
-- A quest's target has been met and the notices haven't said so.
local metUnsaid = false
-- The first since they joined says what it is.
local hasSeenShiny = false

-- After the finale -----------------------------------------------------------------------------------------------------

-- What a Recore paid when the card last offered one after the finale.
local shardsShown = 0

-- After the finale there is no quest, and the card offers a Recore instead.
local function putAfterFinale()
	if progress and AfterFinale.isFinished(progress.layer, progress.quest) then
		shardsShown = RecoreRules.gainOf(Store.lifetime(), Store.shards())
		Store.setOrder(AfterFinale.order(progress.layer, progress.quest, Store.recore(), shardsShown))
	end
end

local function showAfterFinale()
	if Store.questBeat() ~= "done" then
		putAfterFinale()
	end
end

-- Quests --------------------------------------------------------------------------------------------------------------

-- Puts the quest under way on the card.
local function putOrder()
	if progress then
		Store.setOrder(Orders.of(progress, Store.recore().count, Had()))
		putAfterFinale()
	end
end

-- The card says a met quest is ready to claim. While building it is only a slim one, so the notices say it too, for as
-- long as it is so.
local function sayMet()
	if not metUnsaid or Store.questPhase() ~= "claim" then
		return
	end
	metUnsaid = false
	if Store.buildActive() then
		local quest = Store.quest()
		Store.toast(Strings.orders.claimWhileBuilding, "success", "trophy", nil, function(): boolean
			return Store.questPhase() == "claim" and Store.quest() == quest
		end)
	end
end

-- A claimed quest stays on the card until its celebration is over: see Store.completeOrder.
local function showOrder()
	if Store.questBeat() ~= "done" then
		putOrder()
		sayMet()
	end
end

local function hearProgress(state: Orders.Progress)
	progress = state
	Store.quest(state.quest)
	Store.setFloors(Store.currentFloor(), state.layer)
	Store.setCoreCharge(state.coreCharge)
	showOrder()
end

-- What a quest unlocks that is new, all in one go, with what else it paid.
local function showUnlocks(unlocks: { any }, note: string)
	local names: { string }, icons: { string } = {}, {}
	for _, unlock: any in unlocks do
		if HAS_CARD[unlock.kind] then
			local name, icon = Wording.reward(Wording.rewardKey(unlock))
			table.insert(names, name)
			table.insert(icons, icon)
			if unlock.kind == "track" or unlock.kind == "upgrade" then
				ShopWatch.unlocked()
			end
		end
	end
	if #names > 0 then
		Store.celebrate(Strings.orders.unlockCard.title, Wording.unlockCard(names), icons, note, "unlock")
		Cues.play("Unlock")
	else
		-- If it opened a layer, that goes first.
		task.delay(NOTE_SECONDS, function()
			Store.toast(note, "success", "sparks")
		end)
	end
end

local function finishQuest(layer: number, number: number, sparks: number)
	local order = Store.order()
	if order then
		Store.setOrderProgress(order.goal)
	end
	Store.completeOrder(putOrder, sayMet)
	Cues.play("QuestComplete")

	local quests = Content.quests[layer]
	local quest = quests and quests[number]
	local note =
		Text.fill(if sparks == 1 then Strings.orders.sparkRewardOne else Strings.orders.sparkReward, { count = sparks })
	-- What they have now, before the server says what they have with it.
	local said: { any } = if quest then Progress.newUnlocks(quest, Store.recore().count, Had()) else {}
	task.delay(UNLOCK_SECONDS, showUnlocks, said, note)
end

-- A quest's target is met: the card turns to Claim. Nothing else happens until the player claims it.
local function questMet()
	Cues.play("Unlock")
	metUnsaid = true
end

local function hearReward(reward: any)
	if reward.kind == "QuestMet" then
		questMet()
	elseif reward.kind == "Quest" then
		finishQuest(reward.layer, reward.quest, reward.sparks)
	elseif reward.kind == "Finale" then
		task.delay(UNLOCK_SECONDS, Finale.play, reward.sparks, reward.beacon)
	elseif reward.kind == "Recored" then
		Finale.recored(reward.shards, reward.recores)
	elseif reward.kind == "Breakthrough" then
		task.delay(UNLOCK_SECONDS, Breakthrough.play, reward.layer, reward.cash)
	elseif reward.kind == "Variant" then
		-- Its moment comes when it shows up on a belt. The first Shiny one is explained as it comes, by the guide,
		-- which points at it.
		local isFirst = reward.variant == "shiny" and not hasSeenShiny
		hasSeenShiny = hasSeenShiny or isFirst
		Reveals.announce(reward.variant, isFirst, reward.item)
	elseif reward.kind == "VariantOff" then
		if Reveals.withdraw(reward.variant, reward.item) then
			hasSeenShiny = false
		end
	elseif reward.kind == "Discovery" then
		-- Its card makes the sound.
		CodexState.discovered(reward.item, reward.variant)
	end
	-- A Collection claim ("Claimed") says nothing here: the Sparks fly to their count in the Collection, where it was
	-- claimed, and the Collection button's badge says when there is more to claim.
end

-- The rest ------------------------------------------------------------------------------------------------------------

-- Whether the recipes unlocked on joining have been heard.
local heardRecipes = false

-- The tip for a boosted recipe just unlocked: what goes in and what comes out, in pictures, how many, and what it makes
-- in words. Each recipe's is a tip of its own, so putting one away doesn't hide the next.
local function tipRecipe(line: RecipeBook.Line)
	local name = Wording.made(line.recipe)
	-- After the unlock card for it has come up.
	task.delay(UNLOCK_SECONDS + TIP_AFTER_SECONDS, function()
		Tips.show(
			"boost_recipe",
			{ name = name },
			{ inputs = line.inputs, output = line.output, count = line.count },
			`boost_recipe_{line.recipe}`
		)
	end)
end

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
	-- A boosted recipe a quest has just unlocked is shown once, in pictures, as a tip. Not those there on joining.
	for _, line in RecipeBook.newLines(Store.recipes(), message.recipes, not heardRecipes) do
		tipRecipe(line)
	end
	heardRecipes = true
	Store.setRecipes(recipes)
	Store.veinRate(message.veinRate)
	local wasReady = Store.recore().ready
	Store.setRecore({
		count = message.recores,
		cleared = message.cleared,
		ready = message.recoreReady,
		beacon = message.beacon,
	})
	-- Whether the next layer needs a Recore, and what the quest unlocks that they don't have, may have changed what the
	-- quest card says.
	showOrder()
	-- And what the Star Beacon is now, what a Recore after the finale is for.
	showAfterFinale()
	if message.recoreReady and not wasReady then
		Store.setDot("recore", true)
	end
end

-- What to say when an upgrade costs more than they have, and for how long that is so.
local function cantAfford(id: string): (string, () -> boolean)
	local asked = Upgrades.price(Store.upgrades(), id)
	local isSparks = asked ~= nil and asked.currency == "sparks"
	local wallet: () -> number = if isSparks then Store.sparks else Store.cash
	return if isSparks then Strings.shop.notEnoughSparks else Strings.build.reasons.cantAfford,
		Refusal.tooDear(wallet, function(): boolean
			local price = Upgrades.price(Store.upgrades(), id)
			return price == nil or wallet() >= price.amount
		end)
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
	if message.reason == "CannotAfford" then
		local text, still = cantAfford(message.id)
		Store.toast(text, "warning", "cross", nil, still)
		return
	end
	local reason = if message.reason == "NotUnlocked"
		then Unlocking.words(
			{ track = message.id, level = (Store.upgrades()[message.id] or 1) + 1 },
			Store.deepestFloor(),
			Store.quest()
		)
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
	Store.toast(Text.fill(template, { count = NumberFormat.commas(message.count), cash = cash }), "info", "coin")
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
		if RecoreRules.gainOf(message.lifetime, message.shards) ~= shardsShown then
			showAfterFinale()
		end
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
	ShopWatch.start()
	task.spawn(followFloor)
	task.spawn(function()
		Store.waitForOpening()
		Net.Arrived.fire()
	end)
end

return PlayerState
