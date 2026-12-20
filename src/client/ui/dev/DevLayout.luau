--!strict
-- Where Studio's developer panel and its tab go, in design pixels. The tab sits on the left edge of the screen, under
-- the menu buttons, where the HUD has nothing: on a phone that is under the tools that take the menu's place in build
-- mode, too. The panel opens beside the tab, so the tab can close it again. Pure, so it can be tested.
--   local placed = DevLayout.place(false, 1280, 664, strip)
--   placed.tab.left, placed.panel.bottom

local HudLayout = require("../HudLayout")

export type Rect = HudLayout.Rect
export type Placed = { tab: Rect, panel: Rect }

local DevLayout = {}

DevLayout.SIZES = table.freeze({
	regular = { tabWidth = 64, tabHeight = 40, tabText = 17, key = 20, panelWidth = 430, gap = 10 },
	compact = { tabWidth = 58, tabHeight = 34, tabText = 15, key = 16, panelWidth = 340, gap = 8 },
})

-- How many buttons the menu is taken to have.
local RAIL_BUTTONS = 4

local function rect(left: number, top: number, width: number, height: number): Rect
	return { left = left, top = top, right = left + width, bottom = top + height }
end

-- `strip` is the free part of Roblox's top bar: see Viewport.
function DevLayout.place(compact: boolean, width: number, height: number, strip: HudLayout.Strip): Placed
	local look = HudLayout.of(compact)
	local size = if compact then DevLayout.SIZES.compact else DevLayout.SIZES.regular
	local function hud(building: boolean): HudLayout.Placed
		return HudLayout.place({
			compact = compact,
			width = width,
			height = height,
			strip = strip,
			order = true,
			guide = false,
			rush = false,
			building = building,
			touch = false,
			railButtons = RAIL_BUTTONS,
		})
	end
	local playing, building = hud(false), hud(true)
	local under = playing.rail.bottom
	local tools = HudLayout.leftTools(building)
	if tools then
		under = math.max(under, tools.bottom)
	end
	local tab = rect(look.margin, under + size.gap, size.tabWidth, size.tabHeight)
	local left = tab.right + size.gap
	local panelWidth = math.min(size.panelWidth, width - left - look.margin)
	local top = math.max(strip.height, look.top) + 2
	return { tab = tab, panel = rect(left, top, panelWidth, height - top - look.margin) }
end

return DevLayout
