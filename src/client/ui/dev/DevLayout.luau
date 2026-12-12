--!strict
-- Where Studio's developer panel and its tab go, in design pixels. The tab sits on a screen edge where the HUD has
-- nothing: under the settings gear on the right in the regular layout, and under the menu buttons on the left in the
-- compact one, which has no gear. The panel opens beside the tab, so the tab can close it again. Pure, so it can be
-- tested.
--   local placed = DevLayout.place(false, 1280, 664)
--   placed.tab.left, placed.panel.bottom

local TopRow = require("../TopRow")

export type Rect = TopRow.Rect
export type Placed = { tab: Rect, panel: Rect }

-- The compact rail (Hud's COMPACT.railTop, and Rail's two by two buttons of 50 with a gap of 8) ends this far down.
local COMPACT_RAIL_BOTTOM = 72 + 50 * 2 + 8

local DevLayout = {}

DevLayout.SIZES = table.freeze({
	regular = { tabWidth = 64, tabHeight = 40, tabText = 17, key = 20, panelWidth = 430, gap = 10 },
	compact = { tabWidth = 58, tabHeight = 34, tabText = 15, key = 16, panelWidth = 340, gap = 8 },
})

local function rect(left: number, top: number, width: number, height: number): Rect
	return { left = left, top = top, right = left + width, bottom = top + height }
end

function DevLayout.place(compact: boolean, width: number, height: number): Placed
	if compact then
		local hud, size = TopRow.HUD.compact, DevLayout.SIZES.compact
		local tab = rect(hud.margin, COMPACT_RAIL_BOTTOM + size.gap + 4, size.tabWidth, size.tabHeight)
		local left = tab.right + size.gap
		local panelWidth = math.min(size.panelWidth, width - left - hud.margin)
		return { tab = tab, panel = rect(left, hud.top, panelWidth, height - hud.top - hud.margin) }
	end
	local hud, size = TopRow.HUD.regular, DevLayout.SIZES.regular
	-- Between the gear and the top of the depth gauge.
	local tabTop = hud.top + hud.gear + size.gap
	local tab = rect(width - hud.margin - size.tabWidth, tabTop, size.tabWidth, size.tabHeight)
	local right = tab.left - size.gap
	local panelWidth = math.min(size.panelWidth, right - hud.margin)
	return { tab = tab, panel = rect(right - panelWidth, hud.top, panelWidth, height - hud.top - hud.margin) }
end

return DevLayout
