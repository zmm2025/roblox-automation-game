--!strict
-- What the notices do while a Sorter's or a Cargo Tube's picker is open over the build bar, where they go otherwise: a
-- tip waits until it closes, and the rest go over it.

local harness = require("../../harness")
local uikit = require("../../uikit")

local describe, it, expect = harness.describe, harness.it, harness.expect

local STUBS = {
	["src/shared/Assets.luau"] = {
		has = function()
			return false
		end,
	},
	["src/client/factory/Pieces.luau"] = {},
	["src/client/factory/FactoryView.luau"] = {},
}

-- Build mode, with the building of a type picked, or none.
local function pick(Store: any, typeId: string?)
	Store.buildTarget(
		if typeId then { id = 1, typeId = typeId, tier = 1, refund = 0, config = 0, floor = 1, linked = 0 } else nil
	)
end

describe("a picker that is open", function()
	for _, typeId in { "sorter", "tube_in", "tube_out" } do
		it(`keeps a tip waiting until it closes, for a {typeId}`, function()
			local ui = uikit.new(STUBS)
			local Store = ui.load("src/client/state/Store")
			local Lane = ui.load("src/client/ui/hud/Lane")
			Store.buildActive(true)
			Store.tip({ id = "a", text = "Upgrade a Forge" })
			expect(Lane.wanted()).toBe("tip")
			pick(Store, typeId)
			expect(Lane.wanted()).toBe(nil)
			pick(Store, "forge")
			expect(Lane.wanted()).toBe("tip")
			pick(Store, typeId)
			pick(Store, nil)
			expect(Lane.wanted()).toBe("tip")
		end)

		it(`has a toast over it, for a {typeId}`, function()
			local ui = uikit.new(STUBS)
			local Store = ui.load("src/client/state/Store")
			local Lane = ui.load("src/client/ui/hud/Lane")
			local Placed = ui.load("src/client/ui/hud/Placed")
			Store.buildActive(true)
			Store.toast("Not enough cash", "warning")
			Store.noticeSlot("toast")
			local before = Lane.current()
			pick(Store, typeId)
			local now = Lane.current()
			local picker = Placed.picker()
			local tall = Lane.toastHeight(Lane.layout(), Lane.toast())
			-- It would lie over the choices where it goes otherwise.
			expect(before.toast + tall > picker.top).toBe(true)
			expect(now.hidden).toBe(false)
			expect(now.toast + tall * now.scale < picker.top).toBe(true)
			pick(Store, nil)
			expect(Lane.current().toast).toBe(before.toast)
		end)
	end
end)
