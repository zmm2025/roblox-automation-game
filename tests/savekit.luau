--!strict
-- Helpers for tests of what is saved.

local Showcase = require("../src/client/factory/Showcase")
local place = require("./place")

type Table = { [string]: any }

local savekit = {
	-- The first player's, in saves that are in memory.
	KEY = "Player_1",
}

function savekit.start(options: { [string]: any }?): any
	local settings: any = table.clone(options or {})
	settings.play = true
	return place.start(settings)
end

function savekit.playerData(session: any): any
	return session.server("src/server/play/PlayerData")
end

function savekit.dataOf(session: any, player: any): any
	return savekit.playerData(session).get(player)
end

function savekit.simOf(session: any): any
	return session.server("src/server/sim/SimService")
end

-- What is built on a player's plot.
function savekit.layoutOf(session: any, player: any): { any }
	return savekit.simOf(session).layout(session.plots.getPlot(player))
end

-- Joins, waits a second, and keeps what the server tells the player.
function savekit.join(session: any, userId: number?): (any, Table)
	local player = session:join(userId)
	local heard: Table = { vaults = {}, refunds = {} }
	local net = player.client("build/net/Client")
	net.Wallet.on(function(message: any)
		heard.wallet = message
	end)
	net.OfflineVault.on(function(message: any)
		table.insert(heard.vaults, message)
	end)
	net.FactoryRefund.on(function(message: any)
		table.insert(heard.refunds, message)
	end)
	session:run(1)
	return player, heard
end

-- Runs servers side by side.
function savekit.runAll(sessions: { any }, seconds: number)
	for _ = 1, seconds * 10 do
		for _, session in sessions do
			session:run(0.1)
		end
	end
end

-- Takes a player to a layer.
function savekit.reach(session: any, player: any, deepest: number)
	local progress = savekit.dataOf(session, player).progress
	progress.deepest = deepest
	for layer = 1, deepest do
		progress.layers[layer] = { quest = 1, sold = 0 }
	end
	savekit.simOf(session).unlockFloor(session.plots.getPlot(player), deepest)
end

-- Puts buildings on a player's plot. All of them have to fit.
function savekit.build(session: any, player: any, buildings: { any })
	local refused = savekit.simOf(session).place(session.plots.getPlot(player), buildings)
	assert(#refused == 0, `{#refused} of the buildings don't fit`)
	session:run(0.5)
end

-- Gives a player the showcase's floors, with a big factory on them.
function savekit.buildShowcase(session: any, player: any)
	savekit.reach(session, player, Showcase.floors)
	savekit.build(session, player, Showcase.layout())
end

-- A layout by floor and cell, to compare with one built in another order.
function savekit.sorted(layout: { any }): { any }
	local result = table.clone(layout)
	table.sort(result, function(a, b)
		if a.floor ~= b.floor then
			return a.floor < b.floor
		elseif a.z ~= b.z then
			return a.z < b.z
		end
		return a.x < b.x
	end)
	return result
end

return savekit
