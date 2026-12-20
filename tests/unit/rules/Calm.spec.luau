--!strict

local Calm = require("../../../src/shared/rules/Calm")
local Content = require("../../../src/shared/content/Content")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

local tuning = Content.events.calm

local function progress(layer: number, quest: number, recores: number?): any
	local layers = {}
	for number = 1, layer do
		layers[number] = { quest = if number == layer then quest else 99 }
	end
	return { deepest = layer, recores = recores or 0, layers = layers }
end

describe("a new player", function()
	it("is new until they claim layer 1's quest that ends it", function()
		expect(Calm.isNew(progress(1, 1))).toBe(true)
		expect(Calm.isNew(progress(1, tuning.quest))).toBe(true)
		expect(Calm.isNew(progress(1, tuning.quest + 1))).toBe(false)
		expect(Calm.isNew(progress(2, 1))).toBe(false)
	end)

	it("isn't new after a Recore", function()
		expect(Calm.isNew(progress(1, 1, 1))).toBe(false)
	end)
end)

describe("canStart", function()
	it("lets the first surprise start at once", function()
		local state = Calm.new()
		for _, kind in { "meteor", "vein", "event" } :: { Calm.Kind } do
			expect(Calm.canStart(state, 0, kind)).toBe(true)
		end
	end)

	it("keeps any two surprises apart", function()
		local state = Calm.new()
		Calm.started(state, 100)
		for _, kind in { "meteor", "vein", "event" } :: { Calm.Kind } do
			expect(Calm.canStart(state, 100 + tuning.gapSeconds - 1, kind)).toBe(false)
			expect(Calm.canStart(state, 100 + tuning.gapSeconds, kind)).toBe(true)
		end
	end)

	it("keeps a Hyper Vein back for a while after a server event ends", function()
		local state = Calm.new()
		Calm.eventEnded(state, 500)
		expect(Calm.canStart(state, 500 + tuning.veinAfterEventSeconds - 1, "vein")).toBe(false)
		expect(Calm.canStart(state, 500 + tuning.veinAfterEventSeconds, "vein")).toBe(true)
		expect(Calm.canStart(state, 501, "meteor")).toBe(true)
	end)

	it("asks for the gaps the brief set: 90 s apart, and 60 s after an event", function()
		expect(tuning.gapSeconds).toBe(90)
		expect(tuning.veinAfterEventSeconds).toBe(60)
		expect(tuning.quest).toBe(4)
	end)
end)
