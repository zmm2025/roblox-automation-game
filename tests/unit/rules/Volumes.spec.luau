--!strict

local Volumes = require("../../../src/shared/rules/Volumes")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

describe("Volumes", function()
	it("starts with music and machines quieter than effects", function()
		local volumes = Volumes.new()
		expect(volumes.muted).toBe(false)
		expect(volumes.music < volumes.effects).toBe(true)
		expect(volumes.machines < volumes.effects).toBe(true)
	end)

	it("turns anything into volumes it can use", function()
		expect(Volumes.clean(nil)).toEqual(Volumes.new())
		expect(Volumes.clean("loud")).toEqual(Volumes.new())
		expect(Volumes.clean({ music = 3 }).music).toBe(3)
		expect(Volumes.clean({ music = 3 }).effects).toBe(Volumes.new().effects)
		expect(Volumes.clean({ music = 99 }).music).toBe(Volumes.STEPS)
		expect(Volumes.clean({ music = -4 }).music).toBe(0)
		expect(Volumes.clean({ music = 2.6 }).music).toBe(3)
		expect(Volumes.clean({ music = 0 / 0 }).music).toBe(Volumes.new().music)
		expect(Volumes.clean({ music = "7" }).music).toBe(Volumes.new().music)
		expect(Volumes.clean({ muted = true }).muted).toBe(true)
		expect(Volumes.clean({ muted = 1 }).muted).toBe(false)
	end)

	it("writes into settings without touching anything else there", function()
		local settings: { [string]: any } = { quickPlace = true }
		Volumes.write(settings, { music = 2, effects = 4, machines = 0, muted = true })
		expect(settings).toEqual({ quickPlace = true, music = 2, effects = 4, machines = 0, muted = true })
		expect(Volumes.clean(settings)).toEqual({ music = 2, effects = 4, machines = 0, muted = true })
	end)

	it("is silent when muted, and keeps the steps", function()
		local volumes = Volumes.clean({ music = 5, effects = 10, machines = 0 })
		expect(Volumes.level(volumes, "music")).toBe(0.5)
		expect(Volumes.level(volumes, "effects")).toBe(1)
		expect(Volumes.level(volumes, "machines")).toBe(0)
		volumes.muted = true
		expect(Volumes.level(volumes, "effects")).toBe(0)
		expect(volumes.effects).toBe(10)
	end)

	it("goes a step at a time, and no further than the ends", function()
		local volumes = Volumes.clean({ music = 9, effects = 1 })
		expect(Volumes.nudge(volumes, "music", 1).music).toBe(10)
		expect(Volumes.nudge(Volumes.nudge(volumes, "music", 1), "music", 1).music).toBe(10)
		expect(Volumes.nudge(volumes, "effects", -1).effects).toBe(0)
		expect(Volumes.nudge(volumes, "effects", -5).effects).toBe(0)
		expect(volumes.music).toBe(9)
		expect(Volumes.equal(volumes, Volumes.clean(volumes))).toBe(true)
		expect(Volumes.equal(volumes, Volumes.nudge(volumes, "music", -1))).toBe(false)
	end)
end)
