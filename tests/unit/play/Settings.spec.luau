--!strict
-- Sound volumes, the Visual FX level and Hide Other Items that a player chooses, kept from one visit to the next.

local harness = require("../../harness")
local savekit = require("../../savekit")

local describe, it, expect = harness.describe, harness.it, harness.expect

-- Joins, and keeps the last volumes the server sends.
local function join(session: any, userId: number?): (any, { volumes: any? })
	local player = session:join(userId)
	local heard: { volumes: any? } = {}
	player.client("build/net/Client").Volumes.on(function(message: any)
		heard.volumes = message
	end)
	session:run(1)
	return player, heard
end

describe("volume settings", function()
	it("tells a new player the usual volumes", function()
		local session = savekit.start()
		local _, heard = join(session)
		expect(heard.volumes).toEqual({
			music = 6,
			effects = 8,
			machines = 6,
			muted = false,
			visualFx = 1,
			hideOthers = false,
		})
	end)

	it("keeps what a player chose after they leave and come back", function()
		local session = savekit.start()
		local player = join(session)
		local chosen = { music = 2, effects = 10, machines = 0, muted = true, visualFx = 3, hideOthers = true }
		player.client("build/net/Client").SetVolumes.fire(chosen)
		session:run(1)
		expect(savekit.dataOf(session, player).settings.music).toBe(2)
		session:leave(player)
		session:run(5)

		local again, heard = join(session, 1)
		expect(heard.volumes).toEqual(chosen)
		expect(savekit.dataOf(session, again).settings.machines).toBe(0)
	end)

	it("keeps only volumes it can use", function()
		local session = savekit.start()
		local player = join(session)
		player.client("build/net/Client").SetVolumes.fire({
			music = 200,
			effects = 5,
			machines = 3,
			muted = false,
			visualFx = 9,
			hideOthers = false,
		})
		session:run(1)
		expect(savekit.dataOf(session, player).settings.music).toBe(10)
		expect(savekit.dataOf(session, player).settings.visualFx).toBe(3)
	end)
end)
