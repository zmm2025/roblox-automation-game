--!strict
-- Items that fly through the air: from a node to the player who mined it, and from the player to what they sell to.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Colors = require(script.Parent.Parent.factory.Colors)
local Pieces = require(script.Parent.Parent.factory.Pieces)
local Visuals = require(ReplicatedStorage.Shared.content.Visuals)
local FrameProbe = require("../FrameProbe")

type Flight = {
	parts: { BasePart },
	offsets: { CFrame },
	from: Vector3,
	to: () -> Vector3?,
	startedAt: number,
	seconds: number,
	arc: number,
	spin: number,
	arrived: ((position: Vector3) -> ())?,
}

local ItemFlight = {}

-- The most in the air at once.
local MOST = 30

local flights: { Flight } = {}
local connection: RBXScriptConnection? = nil

local function finish(index: number, position: Vector3?)
	local flight = flights[index]
	flights[index] = flights[#flights]
	flights[#flights] = nil
	for _, part in flight.parts do
		part:Destroy()
	end
	if position and flight.arrived then
		flight.arrived(position)
	end
end

local function frame()
	local now = os.clock()
	for index = #flights, 1, -1 do
		local flight = flights[index]
		local t = math.clamp((now - flight.startedAt) / flight.seconds, 0, 1)
		local to = flight.to()
		if to == nil or t >= 1 then
			finish(index, to)
			continue
		end
		-- Slowly at first, as if thrown up and then sucked in.
		local way = t * t * (3 - 2 * t)
		local height = flight.arc * 4 * t * (1 - t)
		local at = CFrame.new(flight.from:Lerp(to, way) + Vector3.yAxis * height)
			* CFrame.Angles(flight.spin * t, flight.spin * t * 1.3, 0)
		for k, part in flight.parts do
			part.CFrame = at * flight.offsets[k]
		end
	end
	if #flights == 0 and connection then
		connection:Disconnect()
		connection = nil
	end
end

-- Throws an item. `to` is asked every frame where it's going, and ends the flight with nil. `arrived` is called with
-- where it got to.
function ItemFlight.throw(
	itemId: string,
	from: Vector3,
	to: () -> Vector3?,
	seconds: number,
	arc: number,
	arrived: ((position: Vector3) -> ())?
)
	local art = Visuals.items[itemId]
	if art == nil or #flights >= MOST then
		return
	end
	local parts, offsets = {}, {}
	for _, piece in Pieces.of(art.model) do
		local part = piece.part:Clone()
		Pieces.still(part, if art.tint then Colors.of(art.tint) else part.Color, part.Material)
		part.CFrame = CFrame.new(from) * piece.offset
		part.Parent = workspace
		table.insert(parts, part)
		table.insert(offsets, piece.offset)
	end
	table.insert(flights, {
		parts = parts,
		offsets = offsets,
		from = from,
		to = to,
		startedAt = os.clock(),
		seconds = seconds,
		arc = arc,
		spin = (math.random() + 0.5) * 6,
		arrived = arrived,
	})
	if connection == nil then
		connection = RunService.PreRender:Connect(FrameProbe.wrap("play.ItemFlight", frame))
	end
end

return ItemFlight
