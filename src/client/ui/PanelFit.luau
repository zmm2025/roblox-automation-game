--!strict
-- Where an open screen's window goes, and how big it is drawn: in the middle of the whole screen, Roblox's top bar
-- included, and as big as it is designed unless the screen is too short for that. It only keeps below the top bar where
-- it would otherwise sit under Roblox's own buttons. Pure, so that it can be tested. In design pixels.
--   local fit = PanelFit.place({ width = 1680, height = 600, strip = strip, panel = { width = 1060, height = 590 }, margin = 8 })
--   fit.top, fit.scale

export type Input = {
	-- The screen.
	width: number,
	height: number,
	-- The free part of Roblox's top bar: see Viewport.
	strip: { left: number, right: number, height: number },
	-- The window at full size.
	panel: { width: number, height: number },
	-- Kept clear at the top and the bottom.
	margin: number,
}

export type Fit = {
	-- Where its top edge and its middle are, and how big it is drawn.
	top: number,
	middle: number,
	scale: number,
	-- Its size as drawn.
	width: number,
	height: number,
}

local PanelFit = {}

-- Never smaller than this.
PanelFit.SMALLEST = 0.5

function PanelFit.place(input: Input): Fit
	local panel, strip = input.panel, input.strip
	local function fits(least: number): number
		return math.clamp((input.height - least - input.margin) / panel.height, PanelFit.SMALLEST, 1)
	end
	-- Whether it would reach under Roblox's buttons at a size, or past the free part of the bar on the right.
	local function under(scale: number): boolean
		local wide = panel.width * scale
		local left = (input.width - wide) / 2
		return strip.height > 0 and (left < strip.left or left + wide > strip.right)
	end
	-- Using the whole height if that keeps it clear of the buttons, and the height below the bar otherwise.
	local least = input.margin
	local scale = fits(least)
	if under(scale) then
		least = strip.height + input.margin / 2
		scale = fits(least)
	end
	local tall = panel.height * scale
	local top = math.max(least, (input.height - tall) / 2)
	return { top = top, middle = top + tall / 2, scale = scale, width = panel.width * scale, height = tall }
end

return PanelFit
