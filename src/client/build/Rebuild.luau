--!strict
-- The blueprints saved at the last Recore, and what it would take to build the floor the player stands on again. The
-- server works it out again for itself when they ask, and charges for what it does.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Aim = require(script.Parent.Aim)
local Blueprints = require(ReplicatedStorage.Shared.rules.Blueprints)
local Content = require(ReplicatedStorage.Shared.content.Content)
local Cues = require("../play/Cues")
local Net = require(ReplicatedStorage.Net)
local NumberFormat = require(ReplicatedStorage.Shared.util.NumberFormat)
local Orders = require(script.Parent.Orders)
local Pacer = require(ReplicatedStorage.Shared.util.Pacer)
local Reasons = require(script.Parent.Reasons)
local RebuildHint = require(script.Parent.RebuildHint)
local RebuildPlans = require(ReplicatedStorage.Shared.rules.RebuildPlans)
local Refusal = require("../state/Refusal")
local Store = require("../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Wire = require(ReplicatedStorage.Shared.net.Wire)

local Rebuild = {}

local CHECK_SECONDS = 0.5
-- The most of a frame that working out a rebuild takes, give or take a step of it.
local WORK_SECONDS = 0.003

local wire = Wire.new(Content)
local saved: Blueprints.Saved = {}
local plans = RebuildPlans.new(saved)
local hint = RebuildHint.new()
-- What a press would do now, and where. Nil until it has been worked out for the floor they stand on.
local ready: { floor: number, plan: Blueprints.Rebuild }? = nil

-- Puts a flat list of buildings into floors.
local function byFloor(layout: { any }): Blueprints.Saved
	local floors: Blueprints.Saved = {}
	for _, entry in layout do
		local list = floors[entry.floor]
		if list == nil then
			-- A gap in the floors would end the list early.
			for number = #floors + 1, entry.floor do
				floors[number] = {}
			end
			list = floors[entry.floor]
		end
		table.insert(list, entry)
	end
	return floors
end

-- The floor the player stands on, if it has a blueprint.
local function floorHere(): number?
	local _, floor = Aim.standing()
	local list = if floor then saved[floor] else nil
	return if list and #list > 0 then floor else nil
end

-- How much of that floor is back.
local function shareOf(floor: number): number
	local preview = Orders.preview()
	return if preview then Blueprints.share(preview.placement, saved, floor) else 0
end

-- The same floor, while what a press would do there has to be known: in build mode, and before it for the guide.
local function floorNow(): number?
	local floor = floorHere()
	if floor and (Store.buildActive() or hint:isOpen(Store.recore().count, floor, shareOf(floor))) then
		return floor
	end
	return nil
end

local function check()
	local preview, floor = Orders.preview(), floorNow()
	if preview == nil or floor == nil then
		ready = nil
		Store.setRebuild(nil)
		return
	end
	local rebuild = Store.rebuild()
	if rebuild and rebuild.floor ~= floor then
		Store.setRebuild(nil)
	end
	local now = {
		view = preview.placement,
		owned = preview:owned(),
		levels = Store.upgrades(),
		recipes = Store.recipes(),
	}
	local from = plans
	local plan = plans:plan(now, floor, Store.cash() - Orders.owed(), Pacer.new(WORK_SECONDS))
	if floorNow() ~= floor or plans ~= from then
		-- They went somewhere else while it was being worked out.
		return
	end
	ready = { floor = floor, plan = plan }
	if #plan.commands == 0 and plan.next == nil and plan.waitsFor == nil then
		Store.setRebuild(nil)
		return
	end
	local isWaiting = #plan.commands == 0
	Store.setRebuild({
		floor = floor,
		price = plan.price,
		changes = #plan.commands,
		left = plan.left,
		next = if isWaiting then plan.next else nil,
		waitsFor = if isWaiting then plan.waitsFor else nil,
	})
end

-- Says how much cash is missing for the next part, until there is enough.
local function sayMissing(missing: number)
	local price = Store.cash() + missing
	Cues.play("Refused")
	Store.toast(
		Text.fill(Strings.build.rebuild.cantAfford, { cash = NumberFormat.cash(missing) }),
		"warning",
		"coin",
		nil,
		Refusal.tooDear(Store.cash, function(): boolean
			return Store.cash() >= price
		end)
	)
end

local function sayWaits(floor: number)
	Cues.play("Refused")
	Store.toast(Text.fill(Strings.build.rebuild.waits, { floor = floor }), "warning", "copy")
end

-- How things stand on the floor the player is on, for RebuildHint. Nil where there is no blueprint.
local function hintState(): RebuildHint.Now?
	local floor = floorHere()
	if floor == nil then
		return nil
	end
	local plan = if ready and ready.floor == floor then ready.plan else nil
	return {
		recores = Store.recore().count,
		layer = Store.deepestFloor(),
		quest = Store.quest(),
		floor = floor,
		share = shareOf(floor),
		cash = Store.cash() - Orders.owed(),
		plan = if plan then { price = plan.price, next = plan.next } else nil,
	}
end

-- Whether the guide asks for the Rebuild button where the player stands before any of the quest's own steps, and whether it
-- asks for it again in place of the one step that the quest has now: see RebuildHint.
function Rebuild.first(): RebuildHint.Answer
	local now = hintState()
	return if now then hint:first(now) else "no"
end

function Rebuild.again(own: RebuildHint.Own): RebuildHint.Answer
	local now = hintState()
	return if now then hint:again(now, own) else "no"
end

-- Asks the server to build the floor again, as far as there's cash for. Says why not when there is nothing to ask for.
function Rebuild.request()
	local rebuild = Store.rebuild()
	if rebuild == nil then
		return
	end
	local missing = if rebuild.next then rebuild.next - (Store.cash() - Orders.owed()) else 0
	if missing > 0 then
		sayMissing(missing)
	elseif rebuild.waitsFor then
		sayWaits(rebuild.waitsFor)
	else
		Net.RebuildFloor.fire({ floor = rebuild.floor })
	end
end

local function hearResult(message: any)
	local words = Strings.build.rebuild
	if message.ok then
		if message.cash > 0 then
			hint:pressed(message.floor)
		end
	elseif message.reason == "Nothing" or message.reason == "Waits" or message.reason == "NoBlueprint" then
		-- The guide doesn't go on asking for what can't be done.
		hint:stop(message.floor)
	end
	if message.ok and message.changes == 0 then
		-- Every building was there already, and only filters or channels were put back.
		Cues.play("BlueprintBuild")
		Store.toast(words.nothing, "success", "check")
	elseif message.ok then
		Cues.play("BlueprintBuild")
		Store.toast(
			Text.fill(
				words.done,
				{ count = NumberFormat.commas(message.changes), cash = NumberFormat.cash(message.cash) }
			),
			"success",
			"copy"
		)
	elseif message.reason == "CannotAfford" then
		sayMissing(message.cash)
	elseif message.reason == "Waits" then
		sayWaits(message.changes)
	elseif message.reason == "Nothing" then
		Store.toast(words.nothing, "info", "check")
	else
		Cues.play("Refused")
		local text = if message.reason == "RateLimited" then Strings.errors.tooFast else Reasons.text(message.reason)
		Store.toast(text, "warning", "cross")
	end
end

function Rebuild.start()
	Net.Blueprints.on(function(message)
		saved = byFloor(wire:unpackLayout(message.layout))
		plans = RebuildPlans.new(saved)
		hint = RebuildHint.new()
		ready = nil
	end)
	Net.RebuildResult.on(hearResult)
	task.spawn(function()
		while true do
			check()
			task.wait(CHECK_SECONDS)
		end
	end)
end

return Rebuild
