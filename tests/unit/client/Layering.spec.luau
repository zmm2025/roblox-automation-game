--!strict
-- What the overlay draws over what: it draws its parts in the order App lists them.

local fs = require("@lune/fs")

local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

describe("the overlay's order", function()
	local source = fs.readFile("src/client/ui/App.luau")
	local function at(part: string): number
		local found = string.find(source, `\t{part}(),`, 1, true)
		if found == nil then
			error(`App doesn't list {part}`)
		end
		return found
	end

	it("flies coins under every card at the bottom of the screen", function()
		-- The Look button is RevealView's, and the find cards, toasts and tips are Notices'.
		for _, card in { "RevealView", "FinaleView", "MomentCard", "DiscoveryCard", "Notices", "Tooltip.View" } do
			if at(card) < at("CoinBurst.Over") then
				error(`coins fly over {card}`)
			end
		end
	end)

	it("flies coins over the guide's line, the banner and the ticker", function()
		for _, part in { "GuideView", "Banner", "Ticker" } do
			expect(at(part) < at("CoinBurst.Over")).toBe(true)
		end
	end)
end)
