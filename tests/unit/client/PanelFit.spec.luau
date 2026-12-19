--!strict

local PanelFit = require("../../../src/client/ui/PanelFit")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

local WIDE = { width = 1060, height = 590 }
local NORMAL = { width = 780, height = 520 }

describe("where an open screen's window goes", function()
	it("sits in the middle of the whole screen when it is clear of Roblox's buttons", function()
		-- Studio's viewport on the owner's PC, in design pixels.
		local strip = { left = 180, right = 1679, height = 64 }
		local fit = PanelFit.place({ width = 1679, height = 600, strip = strip, panel = NORMAL, margin = 8 })
		expect(fit.scale).toBe(1)
		expect(fit.middle).toBe(300)
		expect(fit.top).toBe(40)
		-- It uses the top bar's height too, which it would not fit below.
		expect(fit.top < strip.height).toBe(true)
	end)

	it("is drawn smaller when the screen is too short, and still fits", function()
		local strip = { left = 180, right = 1679, height = 64 }
		local fit = PanelFit.place({ width = 1679, height = 600, strip = strip, panel = WIDE, margin = 8 })
		expect(fit.scale < 1).toBe(true)
		expect(fit.top >= 8).toBe(true)
		expect(fit.top + fit.height <= 600 - 8 + 0.001).toBe(true)
		expect(fit.height).toBeCloseTo(590 * fit.scale, 0.001)
		expect(fit.width).toBeCloseTo(1060 * fit.scale, 0.001)
	end)

	it("keeps below the top bar where it would sit under Roblox's buttons", function()
		local strip = { left = 164, right = 1280, height = 58 }
		local fit = PanelFit.place({ width = 1280, height = 720, strip = strip, panel = WIDE, margin = 8 })
		expect((1280 - fit.width) / 2 < strip.left).toBe(true)
		expect(fit.top >= strip.height).toBe(true)
		expect(fit.top + fit.height <= 720 - 8 + 0.001).toBe(true)
		expect(fit.scale).toBe(1)
	end)

	it("fits a phone", function()
		local strip = { left = 151, right = 779, height = 53.5 }
		for _, panel in { { width = 560, height = 272 }, { width = 728, height = 290 } } do
			local fit = PanelFit.place({ width = 779, height = 360, strip = strip, panel = panel, margin = 4 })
			expect(fit.top >= 4).toBe(true)
			expect(fit.top + fit.height <= 360 - 4 + 0.001).toBe(true)
			expect(fit.scale >= 0.9).toBe(true)
		end
	end)

	it("is never drawn smaller than it can be read", function()
		local strip = { left = 164, right = 1280, height = 58 }
		local fit = PanelFit.place({ width = 1280, height = 200, strip = strip, panel = WIDE, margin = 8 })
		expect(fit.scale).toBe(PanelFit.SMALLEST)
	end)

	it("uses the whole height where there is no top bar", function()
		local strip = { left = 0, right = 1280, height = 0 }
		local fit = PanelFit.place({ width = 1280, height = 720, strip = strip, panel = WIDE, margin = 8 })
		expect(fit.middle).toBe(360)
	end)
end)
