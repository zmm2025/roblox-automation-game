--!strict
-- The code made from network.blink.

local Codex = require("../../../src/shared/rules/Codex")
local Content = require("../../../src/shared/content/Content")
local harness = require("../../harness")
local place = require("../../place")

local describe, it, expect = harness.describe, harness.it, harness.expect

local BUILDING = { typeIndex = 65535, floor = 3, x = 23, z = 22, rot = 3, tier = 2, config = 0x8000, paused = true }

local function building(kind: string): any
	local copy: any = table.clone(BUILDING)
	copy.kind = kind
	return copy
end

-- What a player can send, and what only the server can.
local ACTIONS: { any } = {
	building("Place"),
	{ kind = "Remove", id = 4294967295 },
	{ kind = "Move", id = 70000, floor = 2, x = 1, z = 2, rot = 3 },
	{ kind = "SetTier", id = 5, tier = 3 },
	{ kind = "Configure", id = 6, config = 65535 },
}
local COMMANDS: { any } = {
	{ kind = "UnlockFloor", floor = 6 },
	{ kind = "UnlockRecipe", recipe = 255 },
	{ kind = "SetSpeed", permille = 1000000 },
	{ kind = "Boost", buildingIds = { 1, 4294967295 }, permille = 8000, untilTick = 4294967295 },
	{ kind = "Boost", buildingIds = {}, permille = 1000, untilTick = 0 },
	{ kind = "SetNextVariant", drillId = 4294967295, variant = 5 },
	{ kind = "ClearItems" },
	{ kind = "LoadLayout", buildings = { BUILDING, BUILDING } },
	{ kind = "LoadLayout", buildings = {} },
}

local session = place.start()
local player = session:join()
session:run(0.2)
local server = session.server("build/net/Server")
local client = player.client("build/net/Client")

-- Sends a message to the client and returns what it gets.
local function toClient(event: string, message: any): any
	local got
	client[event].on(function(value)
		got = value
	end)
	server[event].fire(player, message)
	session:run(0.1)
	return got
end

local function toServer(event: string, message: any): any
	local got
	server[event].on(function(_, value)
		got = value
	end)
	client[event].fire(message)
	session:run(0.1)
	return got
end

describe("messages to the client", function()
	for _, command in COMMANDS do
		it(`carry a {command.kind}`, function()
			local message = { plot = 6, tick = 4294967295, commands = { command } }
			expect(toClient("PlotCommands", message)).toEqual(message)
		end)
	end

	it("carry every command at once, in order", function()
		local all = {}
		for _, list in { ACTIONS, COMMANDS, ACTIONS } do
			for _, command in list do
				table.insert(all, command)
			end
		end
		local message = { plot = 1, tick = 1, commands = all }
		expect(toClient("PlotCommands", message)).toEqual(message)
	end)

	it("carry a big snapshot", function()
		local snapshot = buffer.create(200_000)
		buffer.writeu32(snapshot, 199_996, 0xDEADBEEF)
		local got = toClient("PlotSnapshot", { plot = 2, tick = 9, snapshot = snapshot })
		expect(buffer.tostring(got.snapshot) == buffer.tostring(snapshot)).toBe(true)
	end)

	it("carry a plot's state", function()
		local full = { plot = 1, ownerUserId = 12345678901, unlockedFloors = 3, layout = buffer.fromstring("abcd") }
		expect(toClient("PlotState", full)).toEqual(full)
		-- Players in a Studio test have ids below zero.
		local guest = { plot = 1, ownerUserId = -2, unlockedFloors = 1 }
		expect(toClient("PlotState", guest)).toEqual(guest)
		local free = { plot = 4, unlockedFloors = 1 }
		expect(toClient("PlotState", free)).toEqual(free)
	end)

	it("carry the rest", function()
		local hash = { plot = 1, tick = 100, hash = 4294967295 }
		expect(toClient("PlotHash", hash)).toEqual(hash)
		local clock = { tick = 100, serverTime = 1765432100.123 }
		expect(toClient("Clock", clock)).toEqual(clock)
		local result = { requestId = 4294967295, ok = false, reason = "Occupied", tick = 7 }
		expect(toClient("BuildResult", result)).toEqual(result)
	end)

	-- A display name is up to 20 characters, and each of these takes 3 bytes.
	it("carry a long display name in Japanese", function()
		local name = string.rep("あ", 20)
		expect(#name).toBe(60)
		local row = { user = 1, name = name, place = 1, value = 5, extra = 0 }
		local boards = { deepest = { row }, richest = { row }, rarest = { row } }
		expect(toClient("Leaderboards", boards)).toEqual(boards)
		for _, event in
			{
				{ kind = "Helped", player = name },
				{ kind = "BeaconLit", plot = 1, from = 0, tier = 1, player = name },
				{ kind = "RareFind", player = name, item = "sunstone_ore", variant = "golden" },
			} :: { any }
		do
			expect(toClient("WorldEvent", event)).toEqual(event)
		end
	end)

	it("carry a whole Codex", function()
		local everything = (Codex.TOTAL // #Content.variants)
		local items = {}
		for _, item in Content.items do
			table.insert(items, { item = item.id, found = 2 ^ #Content.variants - 1, claimed = 0b10101 })
		end
		expect(#items).toBe(everything)
		local message = { items = items }
		expect(toClient("Codex", message)).toEqual(message)
		expect(toClient("Codex", { items = {} })).toEqual({ items = {} })
	end)
end)

describe("messages to the server", function()
	it("carry every action", function()
		local message = { requestId = 3, plot = 2, actions = ACTIONS }
		expect(toServer("BuildRequest", message)).toEqual(message)
	end)

	it("carry subscriptions", function()
		for _, event in { "Subscribe", "Unsubscribe", "RequestResync" } do
			expect(toServer(event, { plot = 255 })).toEqual({ plot = 255 })
		end
	end)

	it("are dropped when they're nonsense", function()
		local got = 0
		server.BuildRequest.on(function()
			got += 1
		end)
		local function send(data: any)
			pcall(function()
				session.toServer:Fire(player, data, {})
			end)
		end
		local bytes = {}
		for i = 1, 200 do
			table.insert(bytes, string.char(i * 37 % 256))
		end
		send("not a buffer")
		send(nil)
		for length = 1, 200 do
			send(buffer.fromstring(table.concat(bytes, "", 1, length)))
		end
		expect(got).toBe(0)
		-- And the next real one still gets through.
		client.BuildRequest.fire({ requestId = 1, plot = 1, actions = ACTIONS })
		session:run(0.1)
		expect(got).toBe(1)
	end)
end)
