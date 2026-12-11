--!strict

local Tracks = require("../../../src/shared/content/Upgrades")
local Upgrades = require("../../../src/shared/rules/Upgrades")
local Vault = require("../../../src/shared/rules/Vault")
local Wallet = require("../../../src/shared/rules/Wallet")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

local HOUR = 3600

local function levels(level: number): Upgrades.Levels
	local result = Upgrades.new()
	result.offline_vault = level
	return result
end

describe("Vault", function()
	it("pays half the rate at first", function()
		local vault = Vault.new()
		expect(Vault.fill(vault, 10, HOUR, levels(1))).toBe(10 * HOUR / 2)
		expect(vault).toEqual({ cash = 18_000, seconds = HOUR })
	end)

	it("stops at each level's cap", function()
		local caps = { { 500, 8 }, { 600, 10 }, { 750, 12 }, { 850, 16 }, { 1000, 24 } }
		expect(#Tracks.offline_vault).toBe(#caps)
		for level, cap in caps do
			local seconds = cap[2] * HOUR
			local full = 100 * seconds * cap[1] / 1000
			expect(Vault.fill(Vault.new(), 100, seconds, levels(level))).toBe(full)
			expect(Vault.fill(Vault.new(), 100, seconds + 1, levels(level))).toBe(full)
			expect(Vault.fill(Vault.new(), 100, 1000 * HOUR, levels(level))).toBe(full)
			expect(Vault.fill(Vault.new(), 100, seconds - 10, levels(level)) < full).toBe(true)
		end
	end)

	it("pays nothing for a moment, or for a clock that went back", function()
		local vault = Vault.new()
		for _, seconds in { 59, 0, -HOUR } do
			expect(Vault.fill(vault, 10, seconds, levels(1))).toBe(0)
		end
		expect(vault).toEqual({ cash = 0, seconds = 0 })
		expect(Vault.fill(vault, 10, 60, levels(1))).toBe(300)
	end)

	it("pays nothing for a factory that earned nothing", function()
		local vault = Vault.new()
		expect(Vault.fill(vault, 0, 5 * HOUR, levels(1))).toBe(0)
		expect(vault).toEqual({ cash = 0, seconds = 0 })
	end)

	it("pays in whole cash", function()
		expect(Vault.fill(Vault.new(), 0.333, 61, levels(1))).toBe(10)
	end)

	it("adds to what wasn't collected, and empties once", function()
		local vault = Vault.new()
		Vault.fill(vault, 10, HOUR, levels(1))
		Vault.fill(vault, 10, HOUR, levels(1))
		expect(vault.seconds).toBe(2 * HOUR)
		expect(Vault.claim(vault)).toBe(36_000)
		expect(Vault.claim(vault)).toBe(0)
		expect(vault).toEqual({ cash = 0, seconds = 0 })
	end)
end)

describe("the offline rate", function()
	it("isn't undone by a short visit", function()
		local rate = Wallet.newRate(1000, 50)
		expect(Wallet.offlineRate(rate, 1000)).toBe(50)
		for second = 1000, 1030 do
			Wallet.record(rate, second, 0, 1)
		end
		expect(Wallet.offlineRate(rate, 1030) > 45).toBe(true)
		-- The HUD shows what is earned now.
		expect(Wallet.liveRate(rate, 1030)).toBe(0)
	end)

	it("goes with the factory once there has been time to tell", function()
		local slower = Wallet.newRate(1000, 50)
		local faster = Wallet.newRate(1000, 50)
		for second = 1000, 1900 do
			Wallet.record(slower, second, 5, 1)
			Wallet.record(faster, second, 500, 1)
		end
		expect(Wallet.offlineRate(slower, 1900)).toBe(5)
		expect(Wallet.offlineRate(faster, 1900)).toBe(500)
	end)

	it("doesn't count time before the first visit", function()
		local rate = Wallet.newRate(1000, 0)
		for second = 1000, 1040 do
			Wallet.record(rate, second, 10, 1)
		end
		expect(Wallet.offlineRate(rate, 1040)).toBe(10)
	end)
end)
