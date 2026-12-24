--!strict
-- Says when a line on the floor in sight has been stuck for a few seconds (see Stuck), and points the way to where it
-- breaks: a chip that points there when pressed, and a badge at the edge of the screen while the break is out of sight.
-- Says nothing until a line of the player's has reached the Core once: until then the tutorial says what to do.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Colors = require(script.Parent.Parent.factory.Colors)
local EdgePointer = require("./EdgePointer")
local Guide = require(script.Parent.Parent.guide.Guide)
local Kinds = require(script.Parent.Parent.factory.Kinds)
local Machines = require(script.Parent.Parent.factory.Machines)
local Orders = require(script.Parent.Parent.build.Orders)
local Pointer = require(script.Parent.Parent.guide.Pointer)
local Store = require("../state/Store")
local Stuck = require("./Stuck")
local Trace = require(script.Parent.Parent.guide.Trace)
local Visuals = require(ReplicatedStorage.Shared.content.Visuals)

local StuckLine = {}

local LOOK_SECONDS = 0.5
-- Once pressed, the chip stays away while the guide points at the break, so that it never covers what it shows.
local SHOWING_SECONDS = 8

local seen: { [string]: number } = {}
local showingUntil = -math.huge
-- The break that the guide points at, once the chip is pressed.
local showing: string? = nil

-- Whether any drill of the player's gets its items to the Core. Once one has, that's remembered.
local function hasJoined(): boolean
	if Store.lineJoined() then
		return true
	elseif Store.deepestFloor() > 1 then
		-- A layer has opened: lines have sold plenty.
		Store.lineJoined(true)
		return true
	end
	local preview = Orders.preview()
	if preview == nil then
		return false
	end
	local joined = false
	preview:each(function(building)
		if not joined and Kinds.of[building.typeId] == "drill" and Trace.follow(preview, building).sold then
			joined = true
		end
	end)
	if joined then
		Store.lineJoined(true)
	end
	return joined
end

local function look()
	local now = os.clock()
	local byKey: { [string]: Machines.Shown } = {}
	local found = {}
	for _, shown in Machines.breaks() do
		byKey[`{shown.floor} {shown.x} {shown.z}`] = shown
		table.insert(found, { floor = shown.floor, x = shown.x, z = shown.z })
	end
	if showing and byKey[showing] == nil then
		-- Mended: the guide stops pointing at it, and the chip can come back for another.
		showing = nil
		showingUntil = -math.huge
		Guide.endBreak()
	end
	-- What the guide's line is about already isn't said twice.
	local breaks = Stuck.track(seen, found, now)
	local picked = Stuck.pick(breaks, now, Orders.lastEdit, Store.buildActive(), Guide.line())
	if not hasJoined() then
		picked = nil
	end
	local shown = if picked and now >= showingUntil then byKey[`{picked.floor} {picked.x} {picked.z}`] else nil
	local before = Store.stuck()
	if shown == nil then
		if before then
			Store.stuck(nil)
		end
	elseif before == nil or before.x ~= shown.x or before.z ~= shown.z or before.floor ~= shown.floor then
		Store.stuck(table.freeze({
			plotIndex = shown.plotIndex,
			floor = shown.floor,
			x = shown.x,
			z = shown.z,
			at = shown.at,
		}))
	end
end

-- Points at the break: what pressing the chip does.
function StuckLine.show()
	local stuck = Store.stuck()
	if stuck then
		Guide.showBreak(stuck.plotIndex, stuck.floor, stuck.x, stuck.z)
		showingUntil = os.clock() + SHOWING_SECONDS
		showing = `{stuck.floor} {stuck.x} {stuck.z}`
		Store.stuck(nil)
	end
end

function StuckLine.start()
	EdgePointer.add("LineBreak", Colors.of(Visuals.lineBreak), function(): Vector3?
		local stuck = Store.stuck()
		-- While the guide points at it, its own pointer shows the way.
		if stuck == nil or Pointer.at() ~= nil then
			return nil
		end
		return stuck.at
	end)
	task.spawn(function()
		while true do
			look()
			task.wait(LOOK_SECONDS)
		end
	end)
end

return StuckLine
