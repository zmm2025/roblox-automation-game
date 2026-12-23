--!strict
-- What each gamepad button does where: every keyboard action has a gamepad way to it, no two actions that are on at
-- once share a button, and while a screen or the HUD has the gamepad's selection the d-pad and A move and press it
-- and do nothing in the world.

local harness = require("../../harness")
local place = require("../../place")
local roblox = require("@lune/roblox")

local describe, it, expect = harness.describe, harness.it, harness.expect

local Actions = place.load("src/client/input/Actions")
local Key = (roblox :: any).Enum.KeyCode

local PLAYING = { opening = false, screen = false, focus = false, building = false, finale = false }

local function with(changes: { [string]: boolean }): any
	local state = table.clone(PLAYING)
	for name, value in changes do
		(state :: any)[name] = value
	end
	return state
end

local function fires(state: any, key: any, modifier: any?): string
	return table.concat(Actions.resolve(state, key, modifier), ",")
end

-- Keyboard actions a gamepad reaches some other way, and how.
local OTHER_WAYS: { [string]: string } = {
	-- L1 and R1 step through the slots, and Select then A reaches the build bar's More.
	Slot1 = "L1/R1",
	Slot2 = "L1/R1",
	Slot3 = "L1/R1",
	Slot4 = "L1/R1",
	Slot5 = "L1/R1",
	Slot6 = "L1/R1",
	Slot7 = "L1/R1",
	Slot8 = "Select, A",
	-- Select puts the selection on the menu, at its first button.
	OpenShop = "Select, A",
	-- Build mode's own buttons: R2 + L2, and D-pad Right.
	RemoveHere = "D-pad Up, then R2 + L2",
	MoveHere = "D-pad Up, then D-pad Right",
	-- The Clear tool's gamepad button is being added separately.
	ClearHere = "not yet",
	Clear = "not yet",
}

describe("gamepad", function()
	it("has a way to everything the keyboard does", function()
		for _, context in Actions.contexts do
			if context.studio then
				continue
			end
			for _, action in context.actions do
				if #action.keyboard > 0 and #action.gamepad == 0 then
					expect(OTHER_WAYS[action.name] ~= nil).toBe(true)
				end
			end
		end
	end)

	it("never gives two actions in one context the same button", function()
		for _, context in Actions.made() do
			local seen: { [string]: string } = {}
			for _, action in context.actions do
				for _, binding in action.gamepad do
					local id = binding.key.Name .. "+" .. (if binding.modifier then binding.modifier.Name else "")
					expect(seen[id]).toBe(nil)
					seen[id] = action.name
				end
			end
		end
	end)

	it("plays with the d-pad and face buttons", function()
		expect(fires(PLAYING, Key.DPadUp)).toBe("ToggleBuild")
		expect(fires(PLAYING, Key.DPadDown)).toBe("OpenSettings")
		expect(fires(PLAYING, Key.DPadRight)).toBe("UpgradeHere")
		expect(fires(PLAYING, Key.DPadLeft)).toBe("PauseHere")
		expect(fires(PLAYING, Key.ButtonX)).toBe("Mine")
		expect(fires(PLAYING, Key.ButtonY)).toBe("OpenCodex")
		expect(fires(PLAYING, Key.ButtonSelect)).toBe("OpenMenu")
		-- A jumps: Roblox's own.
		expect(fires(PLAYING, Key.ButtonA)).toBe("")
	end)

	it("builds with build mode's buttons over play's", function()
		local building = with({ building = true })
		expect(fires(building, Key.ButtonR2)).toBe("Place")
		expect(fires(building, Key.ButtonR2, Key.ButtonL2)).toBe("Remove")
		expect(fires(building, Key.ButtonX)).toBe("Rotate")
		expect(fires(building, Key.ButtonY)).toBe("Upgrade")
		expect(fires(building, Key.ButtonB)).toBe("Cancel")
		expect(fires(building, Key.DPadRight)).toBe("Move")
		expect(fires(building, Key.DPadDown)).toBe("Copy")
		expect(fires(building, Key.DPadLeft)).toBe("Undo")
		expect(fires(building, Key.ButtonL1)).toBe("PreviousSlot")
		expect(fires(building, Key.ButtonR1)).toBe("NextSlot")
		-- Done.
		expect(fires(building, Key.DPadUp)).toBe("ToggleBuild")
		expect(fires(building, Key.ButtonSelect)).toBe("OpenMenu")
	end)

	it("leaves the d-pad and A to a screen's selection", function()
		for _, state in { with({ screen = true }), with({ screen = true, building = true }) } do
			for _, key in { Key.DPadUp, Key.DPadDown, Key.DPadLeft, Key.DPadRight, Key.ButtonA, Key.ButtonX } do
				expect(fires(state, key)).toBe("")
			end
			expect(fires(state, Key.ButtonB)).toBe("CloseMenu")
			expect(fires(state, Key.ButtonSelect)).toBe("OpenMenu")
			expect(fires(state, Key.ButtonY)).toBe("OpenCodex")
		end
	end)

	it("leaves the d-pad and A to the HUD's selection, in build mode too", function()
		for _, state in { with({ focus = true }), with({ focus = true, building = true }) } do
			for _, key in
				{
					Key.DPadUp,
					Key.DPadDown,
					Key.DPadLeft,
					Key.DPadRight,
					Key.ButtonA,
					Key.ButtonX,
					Key.ButtonR2,
					Key.ButtonL1,
					Key.ButtonR1,
				}
			do
				expect(fires(state, key)).toBe("")
			end
			expect(fires(state, Key.ButtonB)).toBe("CloseMenu")
			expect(fires(state, Key.ButtonSelect)).toBe("OpenMenu")
		end
	end)

	it("starts with A on the title and nothing else", function()
		local opening = with({ opening = true })
		expect(fires(opening, Key.ButtonA)).toBe("Start")
		expect(fires(opening, Key.DPadUp)).toBe("")
		expect(fires(opening, Key.ButtonSelect)).toBe("")
	end)

	it("skips the finale with A or B", function()
		local finale = with({ finale = true })
		expect(fires(finale, Key.ButtonA)).toBe("Skip")
		expect(fires(finale, Key.ButtonB)).toBe("Skip")
	end)
end)
