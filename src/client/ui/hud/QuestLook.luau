--!strict
--# selene: allow(mixed_table)
-- What both forms of the Core Quest's card have in common, the full one and the slim one while building: its colour, its
-- picture, its bar, its button, what pressing it does and how it celebrates. They all follow Store.questPhase, so the
-- two forms answer a claim in the same frame and look the same at it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Motion = require("../Motion")
local New = require("../New")
local NumberFormat = require(ReplicatedStorage.Shared.util.NumberFormat)
local QuestCard = require("../../state/QuestCard")
local Quests = require(script.Parent.Parent.Parent.play.Quests)
local Shape = require("../components/Shape")
local Store = require("../../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Theme = require("../Theme")
local Vide = require(ReplicatedStorage.Packages.Vide)

local QuestLook = {}

-- Waiting for the player: to claim it, to break through, or to Recore.
function QuestLook.waiting(): boolean
	return QuestCard.waits(Store.questPhase())
end

-- A claim is being celebrated.
function QuestLook.done(): boolean
	return Store.questPhase() == "done"
end

function QuestLook.fill(): Theme.Fill
	if QuestLook.done() then
		return Theme.fills.green
	end
	return if QuestLook.waiting() then Theme.fills.gold else Theme.fills.panel
end

-- The name of the layer the card is about to lead to.
function QuestLook.nextName(): string
	local order = Store.order()
	local layer = order and order.nextLayer
	local words = layer and Strings.layers[layer]
	return if words then words.name else ""
end

-- Whether the card is in the middle of a claim: it is celebrating, or shows the goal of a next quest that is met already,
-- whose Claim comes in a moment. A press then does nothing, as it is a second one on the last claim.
function QuestLook.isBusy(): boolean
	return Store.questBeat() ~= nil
end

function QuestLook.tooltip(): string?
	local phase = Store.questPhase()
	if QuestLook.isBusy() then
		return nil
	elseif phase == "claim" then
		return Strings.orders.claimTip
	elseif phase == "recore" then
		return Strings.orders.recoreTip
	elseif phase == "down" then
		return Text.fill(Strings.orders.breakThroughTip, { name = QuestLook.nextName() })
	end
	return Strings.hud.orderCard.hint
end

function QuestLook.icon(): string
	local order = Store.order()
	if order == nil then
		return "gem"
	end
	return if order.recoreFor == "beacon"
		then "star_beacon"
		elseif order.recore then "recore"
		elseif order.ready then "core"
		else order.itemId
end

-- What the button says while the card waits, and its colour.
function QuestLook.button(): string
	local phase = Store.questPhase()
	if phase == "recore" then
		return Strings.orders.recoreButton
	end
	return if phase == "down" then Strings.orders.breakThrough else Strings.orders.claim
end
function QuestLook.buttonFill(): Theme.Fill
	local phase = Store.questPhase()
	return if phase == "down" or phase == "recore" then Theme.fills.pink else Theme.fills.green
end

-- How far along the bar is, what it says, and its colour.
function QuestLook.share(): number
	local order = Store.order()
	return if order then order.progress / math.max(order.goal, 1) else 0
end
function QuestLook.count(): string
	local order = Store.order()
	if order == nil then
		return ""
	end
	return Text.fill(Strings.hud.orderCard.progress, {
		count = NumberFormat.commas(math.min(order.progress, order.goal)),
		target = NumberFormat.commas(order.goal),
	})
end
function QuestLook.barFill(): Theme.Fill
	return if QuestLook.done() then Theme.fills.green else Theme.fills.progress
end

-- What pressing the card does. `look` is for while there is nothing to claim or open.
function QuestLook.press(look: () -> ())
	local phase = Store.questPhase()
	if QuestLook.isBusy() then
		return
	elseif phase == "down" then
		Quests.breakThrough()
	elseif phase == "recore" then
		Store.openScreen("recore")
	elseif Quests.isClaimable() then
		Quests.claim()
	else
		look()
	end
end

-- Makes the whole card pop as a quest is claimed.
function QuestLook.pop(): any
	return New("UIScale")({ Motion.popWhen(Store.ordersCompleted, 1.08) })
end

-- A white flash over the whole card as a quest is claimed.
function QuestLook.flash(radius: number): any
	local flash: Frame = New("Frame")({
		Name = "Flash",
		BackgroundColor3 = Theme.colors.white,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 10,
		Shape.corner(radius),
	})
	local completed = Store.ordersCompleted()
	Vide.effect(function()
		local count = Store.ordersCompleted()
		if count ~= completed then
			completed = count
			flash.BackgroundTransparency = 0
			Motion.tween(flash, Theme.motion.flash, { BackgroundTransparency = 1 })
		end
	end)
	return flash
end

return QuestLook
