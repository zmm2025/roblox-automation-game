--!strict
-- Asks the server to change the player's factory.
--
--	local request = BuildClient.place({ typeId = "belt", floor = 1, x = 4, z = 9, rot = 1 })
--	request:onAnswer(function(ok, reason) ... end)
--	request:onApplied(function() ... end)

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Content = require(ReplicatedStorage.Shared.content.Content)
local Net = require(ReplicatedStorage.Net)
local Signal = require(ReplicatedStorage.Packages.Signal)
local SimClient = require(script.Parent.SimClient)
local SyncConfig = require(ReplicatedStorage.Shared.net.SyncConfig)
local Types = require(ReplicatedStorage.Shared.sim.Types)
local Wire = require(ReplicatedStorage.Shared.net.Wire)

type Event<T...> = {
	Fire: (self: any, T...) -> (),
	Connect: (self: any, handler: (T...) -> ()) -> { Disconnect: (self: any) -> () },
}

local Request = {}
Request.__index = Request

export type Request = typeof(setmetatable(
	{} :: {
		requestId: number,
		plotIndex: number,
		-- Sent, then Refused, or Accepted and then Applied once it shows in the player's copy of their factory.
		status: "Sent" | "Refused" | "Accepted" | "Applied",
		-- Why it was refused, or "Ok". Nil until it's answered.
		reason: string?,
		-- The server's tick that it happens on, once accepted.
		tick: number?,
		answerHandlers: { (ok: boolean, reason: string) -> () },
		appliedHandlers: { () -> () },
	},
	Request
))

local BuildClient = {}

-- Fire with (request).
BuildClient.answered = (Signal.new() :: any) :: Event<Request>
BuildClient.applied = (Signal.new() :: any) :: Event<Request>

local wire = Wire.new(Content)
local lastId = 0
-- Requests that are Sent, by id, and that are Accepted.
local sent: { [number]: Request } = {}
local accepted: { Request } = {}

-- Calls back with the server's answer, straight away if there is one already.
function Request.onAnswer(self: Request, handler: (ok: boolean, reason: string) -> ())
	if self.reason then
		task.spawn(handler, self.status ~= "Refused", self.reason)
	else
		table.insert(self.answerHandlers, handler)
	end
end

-- Calls back once the player's copy of their factory has the change, straight away if it does already. Never, when the
-- request is refused.
function Request.onApplied(self: Request, handler: () -> ())
	if self.status == "Applied" then
		task.spawn(handler)
	else
		table.insert(self.appliedHandlers, handler)
	end
end

-- Waits for the server's answer.
function Request.await(self: Request): (boolean, string)
	if self.reason == nil then
		local thread = coroutine.running()
		table.insert(self.answerHandlers, function()
			task.spawn(thread)
		end)
		coroutine.yield()
	end
	return self.status ~= "Refused", self.reason :: string
end

local function answer(request: Request, ok: boolean, reason: string)
	request.status = if ok then "Accepted" else "Refused"
	request.reason = reason
	for _, handler in request.answerHandlers do
		task.spawn(handler, ok, reason)
	end
	BuildClient.answered:Fire(request)
end

-- Finds what has reached the player's copy of their factory, and says so in the order it was asked for.
local function checkApplied()
	local done: { Request } = {}
	local waiting: { Request } = {}
	for _, request in accepted do
		local hasRun = SimClient.hasRun(request.plotIndex, request.tick :: number)
		table.insert(if hasRun then done else waiting, request)
	end
	if #done == 0 then
		return
	end
	accepted = waiting
	for _, request in done do
		request.status = "Applied"
		for _, handler in request.appliedHandlers do
			task.spawn(handler)
		end
		BuildClient.applied:Fire(request)
	end
end

-- Does several things, in order, or none of them if any can't be done. The commands can only be ones that players may
-- use: Place, Remove, Move, SetTier, Configure, ClearBelt and Pause. `plotIndex` is the player's own plot: the server refuses any other.
function BuildClient.batch(commands: { Types.Command }, plotIndex: number?): Request
	lastId += 1
	local index = plotIndex or SimClient.localPlot()
	local request: Request = setmetatable({
		requestId = lastId,
		plotIndex = index or 0,
		status = "Sent" :: "Sent",
		reason = nil :: string?,
		tick = nil :: number?,
		answerHandlers = {},
		appliedHandlers = {},
	}, Request) :: any

	local actions: { any } = {}
	for _, command in commands do
		if Wire.isForPlayers(command.kind) then
			table.insert(actions, wire:pack(command))
		end
	end
	if index == nil then
		answer(request, false, "NotYourPlot")
	elseif #actions ~= #commands or #actions < 1 or #actions > SyncConfig.ACTIONS_PER_REQUEST then
		answer(request, false, "BadRequest")
	else
		sent[lastId] = request
		Net.BuildRequest.fire({ requestId = lastId, plot = index, actions = actions })
	end
	return request
end

local function asCommand(building: Types.LayoutBuilding): Types.Command
	return {
		kind = "Place",
		typeId = building.typeId,
		floor = building.floor,
		x = building.x,
		z = building.z,
		rot = building.rot,
		tier = building.tier,
		config = building.config,
		filter = building.filter,
	}
end

function BuildClient.place(building: Types.LayoutBuilding): Request
	return BuildClient.batch({ asCommand(building) })
end

-- Places all of the buildings, in order, or none of them.
function BuildClient.placeBatch(buildings: { Types.LayoutBuilding }): Request
	local commands = {}
	for _, building in buildings do
		table.insert(commands, asCommand(building))
	end
	return BuildClient.batch(commands)
end

function BuildClient.remove(id: number): Request
	return BuildClient.batch({ { kind = "Remove", id = id } })
end

function BuildClient.move(id: number, floor: number, x: number, z: number, rot: number): Request
	return BuildClient.batch({ { kind = "Move", id = id, floor = floor, x = x, z = z, rot = rot } })
end

function BuildClient.setTier(id: number, tier: number): Request
	return BuildClient.batch({ { kind = "SetTier", id = id, tier = tier } })
end

-- `filter` is a sorter's: an item id or "any_variant".
function BuildClient.configure(id: number, config: number?, filter: string?): Request
	return BuildClient.batch({ { kind = "Configure", id = id, config = config, filter = filter } })
end

-- Throws away the items on a belt, or with `whole` on its whole run.
function BuildClient.clearBelt(id: number, whole: boolean): Request
	return BuildClient.batch({ { kind = "ClearBelt", id = id, whole = whole } })
end

function BuildClient.init()
	SimClient.ticked:Connect(checkApplied)
	SimClient.snapshotLoaded:Connect(checkApplied)
end

function BuildClient.start()
	Net.BuildResult.on(function(message)
		local request = sent[message.requestId]
		if request then
			sent[message.requestId] = nil
			request.tick = message.tick
			if message.ok then
				table.insert(accepted, request)
			end
			answer(request, message.ok, message.reason)
			checkApplied()
		end
	end)
end

return BuildClient
