--!strict
-- The changes a player asks for. Sends them to the server, shows them without waiting for it, and undoes them.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BuildClient = require(script.Parent.Parent.sim.BuildClient)
local FactoryView = require(script.Parent.Parent.factory.FactoryView)
local History = require(script.Parent.History)
local Layout = require(script.Parent.Parent.factory.Layout)
local Preview = require(script.Parent.Preview)
local Quote = require(script.Parent.Quote)
local Signal = require(ReplicatedStorage.Packages.Signal)
local SimClient = require(script.Parent.Parent.sim.SimClient)
local Store = require("../state/Store")
local Types = require(ReplicatedStorage.Shared.sim.Types)
local Upgrades = require(ReplicatedStorage.Shared.rules.Upgrades)

-- A change that isn't in the player's copy of their factory yet.
type Pending = {
	commands: { Types.Command },
	-- What it costs, until the server has agreed to it.
	cost: number,
}

local UNDO_STEPS = 30

local Orders = {}

-- Fires with (reason) when the server says no.
Orders.refused = Signal.new() :: any
-- Fires with nothing when there is nothing left to undo.
Orders.nothingToUndo = Signal.new() :: any

-- Goes up when what is on its way changes.
Orders.version = 0

-- The last change the player made, on os.clock(), and the cells it touched: so that a line they are still building
-- isn't called stuck.
Orders.lastEdit = { at = -math.huge, cells = {} :: { { floor: number, x: number, z: number } } }

local pending: { Pending } = {}
local history = History.new(UNDO_STEPS)
-- Undos that wait for what is on its way.
local undosWaiting = 0
-- Steps that an undo took back after it had been given up, so that another try at it doesn't bring them back.
local takenBack: { [History.Step]: boolean } = setmetatable({}, { __mode = "k" }) :: any
-- Goes up when the plot starts over, as in a Recore. What was asked for before that is no step to undo.
local life = 0

-- The player's plot with what is on its way. A new one each time, so that it can be changed. Nil when they have none.
function Orders.preview(): Preview.Preview?
	local plotIndex = SimClient.localPlot()
	if plotIndex == nil or not SimClient.isSubscribed(plotIndex) then
		return nil
	end
	local preview = Preview.new(SimClient.world(), plotIndex)
	for _, change in pending do
		for _, command in change.commands do
			preview:run(command)
		end
	end
	return preview
end

-- The cost of what the server hasn't agreed to yet.
function Orders.owed(): number
	local total = 0
	for _, change in pending do
		total += change.cost
	end
	return total
end

local function drop(change: Pending)
	local at = table.find(pending, change)
	if at then
		table.remove(pending, at)
		Orders.version += 1
	end
end

-- Draws what a step does.
local function show(preview: Preview.Preview, step: History.Step): () -> ()
	local removed: { number } = {}
	local placed: { FactoryView.Foreseen } = {}
	for _, done in step do
		local before, after = done.before, done.after
		if before and before.id > 0 then
			table.insert(removed, before.id)
		end
		if after then
			table.insert(placed, {
				info = after :: any,
				look = Layout.look(preview.layout, after :: any),
				upgraded = done.kind == "SetTier",
			})
		end
	end
	return FactoryView.foresee(preview.plotIndex, removed, placed)
end

local undoNext: () -> ()

-- Sends some commands. `undone` is the step that they undo, if that's what they're for.
local function send(commands: { Types.Command }, undone: History.Step?)
	local preview, scratch = Orders.preview(), Orders.preview()
	if preview == nil or scratch == nil or #commands == 0 then
		return
	end
	local change: Pending = { commands = commands, cost = Quote.run(scratch, commands) }
	local step = History.run(preview, commands)
	local cells = {}
	for _, done in step do
		for _, building in { done.before, done.after } do
			if building then
				table.insert(cells, { floor = building.floor, x = building.x, z = building.z })
			end
		end
	end
	-- A pause or a setting moves nothing: the last line built is still the one being built.
	if #cells > 0 then
		Orders.lastEdit = { at = os.clock(), cells = cells }
	end
	local over = show(preview, step)
	local asked = life
	table.insert(pending, change)
	Orders.version += 1

	local request = BuildClient.batch(commands)
	local isGivenUp = false
	request:onAnswer(function(ok, reason)
		if ok then
			change.cost = 0
			return
		end
		isGivenUp = true
		drop(change)
		over()
		if undone and not takenBack[undone] and asked == life then
			history:push(undone)
		end
		undosWaiting = 0
		Orders.refused:Fire(reason)
	end)
	request:onApplied(function()
		-- A pause or a setting is no step to undo, and mustn't push a real one out of the history.
		if undone == nil and #step > 0 and asked == life then
			history:push(step)
		end
		if isGivenUp then
			-- The server did it late, and all that is left to put right is what Undo does next.
			if undone then
				takenBack[undone] = true
				history:remove(undone)
			end
			return
		end
		drop(change)
		-- Once the real thing has been drawn.
		task.defer(over)
		if #pending == 0 and undosWaiting > 0 then
			undosWaiting -= 1
			task.defer(undoNext)
		end
	end)
end

-- Asks for some changes. The server does all of them or none.
function Orders.send(commands: { Types.Command })
	send(commands)
end

-- Whether a machine of the player's own is paused, with a pause still on its way counted. Nil when it isn't one.
function Orders.isPaused(id: number): boolean?
	local preview = Orders.preview()
	local building = if preview then preview:building(id) else nil
	return if building then building.paused else nil
end

-- Pauses a machine of the player's own, or sets it going again: what the card's Pause button does. Returns whether it
-- is paused now, or nil when it isn't one that can be.
function Orders.togglePause(id: number): boolean?
	local now = Orders.isPaused(id)
	if now == nil then
		return nil
	end
	send({ { kind = "Pause", id = id, paused = not now } })
	return not now
end

function undoNext()
	local preview = Orders.preview()
	if preview == nil then
		return
	end
	while true do
		local step = history:pop()
		if step == nil then
			undosWaiting = 0
			Orders.nothingToUndo:Fire()
			return
		end
		local commands, stuck = History.undo(step, preview)
		for _, command in commands do
			if command.kind == "Place" and Upgrades.isLane(command.typeId) then
				-- Belt Speed may have been bought since.
				command.tier = Upgrades.placeTier(Store.upgrades(), command.typeId)
			end
		end
		if #commands > 0 then
			send(commands, step)
			return
		elseif stuck then
			undosWaiting = 0
			Orders.refused:Fire(stuck)
			return
		end
	end
end

-- Undoes the last thing that was done.
function Orders.undo()
	if #pending > 0 then
		undosWaiting += 1
	else
		undoNext()
	end
end

SimClient.plotReset:Connect(function(plotIndex)
	if plotIndex == SimClient.localPlot() then
		life += 1
		undosWaiting = 0
		history:clear()
	end
end)

return Orders
