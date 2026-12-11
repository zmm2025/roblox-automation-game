--!strict

local QualityTier = require("../../../src/client/factory/QualityTier")
local harness = require("../../harness")

local it, expect = harness.it, harness.expect

-- Runs at a frame rate for a while. Returns how long it took to change tier, if it did.
local function run(quality: QualityTier.QualityTier, fps: number, seconds: number): number?
	for frame = 1, seconds * fps do
		if QualityTier.update(quality, 1 / fps) then
			return frame / fps
		end
	end
	return nil
end

it("drops a tier after 3 seconds under 40 fps", function()
	local quality = QualityTier.new(3, 3)
	local after = run(quality, 30, 10)
	-- A little longer, for the average to come down.
	expect(after ~= nil and after >= 3 and after < 5).toBe(true)
	expect(quality.tier).toBe(2)
	run(quality, 30, 10)
	run(quality, 30, 10)
	expect(quality.tier).toBe(1)
	expect(run(quality, 10, 20)).toBe(nil)
end)

it("rises after 20 seconds over 55 fps", function()
	local quality = QualityTier.new(1, 3)
	local after = run(quality, 60, 40)
	expect(after ~= nil and after >= 20 and after < 22).toBe(true)
	expect(quality.tier).toBe(2)
	run(quality, 144, 40)
	expect(quality.tier).toBe(3)
	expect(run(quality, 144, 40)).toBe(nil)
end)

it("stays put in between, and through a hitch", function()
	local quality = QualityTier.new(2, 3)
	expect(run(quality, 48, 60)).toBe(nil)
	for _ = 1, 100 do
		expect(QualityTier.update(quality, 1)).toBe(false)
	end
	expect(quality.tier).toBe(2)
end)
