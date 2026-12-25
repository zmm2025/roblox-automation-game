--!strict
--# selene: allow(mixed_table)
-- What the quest list says each quest gives: what it unlocks that is new, or else its Sparks. See tests/uikit.

local Content = require("../../../src/shared/content/Content")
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

describe("the quest list", function()
	local ui: any, Store: any, gui: any, icons: { [any]: string }

	-- Opens the list for a player on a quest, who has these buildings, tiers, upgrades and tracks after this many Recores.
	local function open(layer: number, quest: number, recores: number, had: { [string]: any })
		icons = {}
		local stubs: { [string]: any } = table.clone(STUBS) :: any
		stubs["src/client/ui/components/Icon.luau"] = function(props: any)
			local made = ui.newInstance("ImageLabel")
			icons[made] = if type(props.name) == "function" then props.name() else props.name
			return made
		end
		ui = uikit.new(stubs)
		Store = ui.load("src/client/state/Store")
		Store.setFloors(layer, layer)
		Store.quest(quest)
		Store.setUnlocks(had.buildings or {}, had.tiers or {}, had.upgrades or {}, had.tracks or {})
		Store.setRecore({ count = recores, cleared = if recores > 0 then 4 else 0, ready = false, beacon = 0 })
		gui = ui.newInstance("ScreenGui", true)
		ui.load("Packages/Vide").mount(ui.load("src/client/ui/screens/Screens"), gui)
		Store.openQuests(layer)
		ui.run(0.1)
	end

	-- What the row of a quest says after its arrow: icons, and the Sparks in words.
	local function gives(number: number): string
		for _, row in ui.inside(gui) do
			if row.Name == `Quest{number}` then
				local said: { string } = {}
				local isAfter = false
				for _, one in ui.inside(row) do
					local icon = icons[one]
					if icon == "next" then
						isAfter = true
					elseif isAfter and icon then
						table.insert(said, icon)
					elseif isAfter and one:IsA("TextLabel") and one.Text ~= "" then
						table.insert(said, one.Text)
					end
				end
				return table.concat(said, " ")
			end
		end
		error(`no quest {number}`)
	end

	it("shows what each unlocks to a new player, done or not", function()
		open(1, 3, 0, { buildings = { drill = true, belt = true, forge = true } })
		expect(gives(1)).toBe("drill belt")
		expect(gives(2)).toBe("forge")
		expect(gives(3)).toBe("pickaxe")
		expect(gives(5)).toBe("splitter")
		expect(gives(9)).toBe("core")
	end)

	it("shows the Sparks of what unlocks nothing new after a Recore", function()
		open(1, 3, 1, {
			buildings = { drill = true, belt = true, forge = true, splitter = true },
			tiers = { drill = 3, forge = 3 },
			tracks = { pickaxe_power = 6, core_boost = 41, bigger_bag = 8 },
			upgrades = { bigger_bag = 1 },
		})
		for _, number in { 1, 2, 3, 4, 5, 7, 8 } do
			expect(gives(number)).toBe(`sparks +{Content.tuning.sparks.quest}`)
		end
		-- What a Recore takes back.
		expect(gives(6)).toBe("backpack")
		expect(gives(9)).toBe("core")
	end)

	it("still shows what a Recore had taken back once it is done again", function()
		open(1, 8, 1, { tiers = { forge = 3 }, tracks = { bigger_bag = 8 }, upgrades = { bigger_bag = 2 } })
		expect(gives(6)).toBe("backpack")
		expect(gives(7)).toBe(`sparks +{Content.tuning.sparks.quest}`)
	end)

	it("shows the Sparks of a quest that unlocks nothing at all", function()
		open(5, 2, 1, {})
		expect(gives(6)).toBe(`sparks +{Content.tuning.sparks.quest}`)
	end)
end)
