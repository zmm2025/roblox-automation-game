--!strict

local fs = require("@lune/fs")
local serde = require("@lune/serde")

local BeaconStack = require("../../src/shared/BeaconStack")
local StarBeacon = require("../../src/shared/content/StarBeacon")
local Visuals = require("../../src/shared/content/Visuals")
local harness = require("../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

local ART = Visuals.beacon

-- The models' heights as the kit's manifest has them.
local manifest = serde.decode("json", fs.readFile("assets/source/kit5/manifest.json"))
local heights: { [string]: number } = {}
for _, asset in manifest.assets do
	heights[asset.id] = asset.bounds_studs.size[3]
end

describe("the Star Beacon's plan", function()
	it("uses the models' own heights", function()
		expect(heights[ART.base]).toBeCloseTo(ART.baseStuds, 0.01)
		expect(heights[ART.segment]).toBeCloseTo(ART.segmentStuds, 0.01)
		expect(heights[ART.crown]).toBeCloseTo(ART.crownStuds, 0.01)
	end)

	it("has one segment for each tier, and stretches each by under 3.5%", function()
		for tier, def in StarBeacon do
			local plan = BeaconStack.plan(tier)
			expect(plan.segments).toBe(tier)
			expect(plan.height).toBe(def.heightStuds)
			expect(math.abs(plan.scale - 1) < 0.035).toBe(true)
		end
	end)

	it("keeps to the tiers there are", function()
		expect(BeaconStack.plan(0).tier).toBe(1)
		expect(BeaconStack.plan(99).tier).toBe(#StarBeacon)
	end)

	it("puts the tip of the star at the tier's height", function()
		for tier in StarBeacon do
			local plan = BeaconStack.plan(tier)
			local pieces = BeaconStack.pieces(plan, plan.segments)
			local crown = pieces[#pieces]
			expect(crown.part).toBe("crown")
			expect(crown.y + ART.crownStuds * plan.scale).toBeCloseTo(plan.height, 1e-6)
		end
	end)

	it("stacks each piece on the one under it, with no gaps", function()
		local plan = BeaconStack.plan(7)
		local pieces = BeaconStack.pieces(plan, plan.segments)
		expect(#pieces).toBe(plan.segments + 2)
		expect(pieces[1].part).toBe("base")
		expect(pieces[1].y).toBe(0)
		local top = ART.baseStuds * plan.scale
		for index = 2, #pieces - 1 do
			expect(pieces[index].part).toBe("segment")
			expect(pieces[index].y).toBeCloseTo(top, 1e-6)
			top += ART.segmentStuds * plan.scale
		end
		expect(pieces[#pieces].y).toBeCloseTo(top, 1e-6)
	end)
end)

describe("the Star Beacon going up", function()
	it("starts as the crown on the base", function()
		local plan = BeaconStack.plan(4)
		local pieces = BeaconStack.pieces(plan, 0)
		expect(#pieces).toBe(2)
		expect(pieces[2].part).toBe("crown")
		expect(pieces[2].y).toBeCloseTo(ART.baseStuds * plan.scale, 1e-6)
	end)

	it("grows the newest segment out of the base, pushing the rest up", function()
		local plan = BeaconStack.plan(3)
		local pieces = BeaconStack.pieces(plan, 1.25)
		-- The base, the growing one, the whole one and the crown.
		expect(#pieces).toBe(4)
		expect(pieces[2].grown).toBeCloseTo(0.25, 1e-6)
		expect(pieces[2].y).toBeCloseTo(ART.baseStuds * plan.scale, 1e-6)
		expect(pieces[3].grown).toBe(1)
		expect(pieces[3].y).toBeCloseTo((ART.baseStuds + ART.segmentStuds * 0.25) * plan.scale, 1e-6)
		expect(pieces[4].y).toBeCloseTo(BeaconStack.crownY(plan, 1.25), 1e-6)
	end)

	it("rises steadily from where it was to the whole Beacon", function()
		local plan = BeaconStack.plan(6)
		for _, from in { 0, 5 } do
			expect(BeaconStack.risen(plan, from, 0)).toBe(from)
			expect(BeaconStack.risen(plan, from, 1)).toBe(plan.segments)
			local last = from
			for step = 1, 100 do
				local now = BeaconStack.risen(plan, from, step / 100)
				expect(now >= last).toBe(true)
				last = now
			end
		end
	end)

	it("lands one segment at each equal share of the time", function()
		local plan = BeaconStack.plan(4)
		expect(BeaconStack.landed(plan, 0, 0)).toBe(0)
		expect(BeaconStack.landed(plan, 0, 0.24)).toBe(0)
		expect(BeaconStack.landed(plan, 0, 0.25)).toBe(1)
		expect(BeaconStack.landed(plan, 0, 0.5)).toBe(2)
		expect(BeaconStack.landed(plan, 0, 0.99)).toBe(3)
		expect(BeaconStack.landed(plan, 0, 1)).toBe(4)
		-- Growing by one, as after a Recore.
		expect(BeaconStack.landed(plan, 3, 0.5)).toBe(3)
		expect(BeaconStack.landed(plan, 3, 1)).toBe(4)
	end)
end)
