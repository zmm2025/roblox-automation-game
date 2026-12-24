--!strict
-- Where Studio's developer panel and its tab go, in design pixels. The tab sits in Roblox's top bar, just past Roblox's
-- own buttons, and the HUD treats it as part of them (see HudLayout's `devTab`), so it covers no card, button or notice
-- on any screen. With no top bar to sit in, it goes on the left edge under the menu buttons instead. The panel opens
-- under the tab, so the tab can close it again. Pure, so it can be tested.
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

-- How many buttons the menu is taken to have, down the side with a mouse.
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
			railButtons = if compact then HudLayout.RAIL else RAIL_BUTTONS,
		})
	end
	local playing, building = hud(false), hud(true)
	local under = playing.rail.bottom
	local tools = HudLayout.leftTools(building)
	if tools then
		under = math.max(under, tools.bottom)
	end
	if strip.height >= size.tabHeight + 4 then
		local tab = rect(strip.left + size.gap, (strip.height - size.tabHeight) / 2, size.tabWidth, size.tabHeight)
		local top = strip.height + size.gap
		local panelWidth = math.min(size.panelWidth, width - 2 * look.margin)
		return { tab = tab, panel = rect(look.margin, top, panelWidth, height - top - look.margin) }
	end
	local tab = rect(look.margin, under + size.gap, size.tabWidth, size.tabHeight)
	local left = tab.right + size.gap
	local panelWidth = math.min(size.panelWidth, width - left - look.margin)
	local top = math.max(strip.height, look.top) + 2
	return { tab = tab, panel = rect(left, top, panelWidth, height - top - look.margin) }
end

return DevLayout
