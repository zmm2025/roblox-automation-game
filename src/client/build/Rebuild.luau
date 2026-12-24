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
local Reasons = require(script.Parent.Reasons)
local Store = require("../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Wire = require(ReplicatedStorage.Shared.net.Wire)

local Rebuild = {}

local CHECK_SECONDS = 0.5

local wire = Wire.new(Content)
local saved: Blueprints.Saved = {}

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

local function check()
	local preview = Orders.preview()
	local _, floor = Aim.standing()
	local list = if floor then saved[floor] else nil
	if not Store.buildActive() or preview == nil or floor == nil or list == nil or #list == 0 then
		Store.setRebuild(nil)
		return
	end
	local plan = Blueprints.rebuild(preview.placement, saved, floor, preview:owned(), Store.upgrades(), Store.cash())
	if #plan.commands == 0 and plan.next == nil then
		Store.setRebuild(nil)
		return
	end
	Store.setRebuild({ floor = floor, price = plan.price, changes = #plan.commands, left = plan.left })
end

-- Asks the server to build the floor again, as far as there's cash for.
function Rebuild.request()
	local rebuild = Store.rebuild()
	if rebuild then
		Net.RebuildFloor.fire({ floor = rebuild.floor })
	end
end

local function hearResult(message: any)
	local words = Strings.build.rebuild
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
		Cues.play("Refused")
		Store.toast(words.cantAfford, "warning", "coin")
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
