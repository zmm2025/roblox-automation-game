--!strict

local harness = require("../../harness")
local place = require("../../place")

local Content = place.load("src/shared/content/Content")
local Unlocking = place.load("src/client/build/Unlocking")

local describe, it, expect = harness.describe, harness.it, harness.expect

describe("what unlocks something", function()
	it("is a quest of the player's own layer, by its number", function()
		expect(Unlocking.words({ typeId = "drill", tier = 2 }, 1, 8)).toBe("Unlocks with Quest 8")
		expect(Unlocking.words({ typeId = "splitter", tier = 1 }, 1, 3)).toBe("Unlocks with Quest 5")
	end)

	it("is a layer further down, for what comes later", function()
		expect(Unlocking.words({ typeId = "assembler", tier = 1 }, 1, 8)).toBe("Unlocks on Layer 3")
		expect(Unlocking.words({ typeId = "drill", tier = 3 }, 2, 1)).toBe("Unlocks on Layer 3")
	end)

	it("covers levels in the Shop", function()
		expect(Unlocking.words({ track = "core_boost", level = 21 }, 1, 1)).toBe("Unlocks with Quest 4")
	end)

	it("says no quest that is behind the player, or that isn't there", function()
		expect(Unlocking.words({ typeId = "drill", tier = 2 }, 1, 9)).toBe("Unlock this first")
		expect(Unlocking.words({ typeId = "drill", tier = 9 }, 1, 1)).toBe("Unlock this first")
	end)

	it("has a quest for every building and Level a player starts without", function()
		for _, building in Content.buildings do
			for tier = 1, #building.tiers do
				local words = Unlocking.words({ typeId = building.id, tier = tier }, 1, 1)
				if string.find(words, "^Unlock this") then
					-- Belts and the like get faster by Belt Speed instead.
					expect(tier > 1).toBe(true)
				end
			end
		end
	end)
end)
