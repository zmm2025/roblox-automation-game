--!strict
-- Which sign shows what the guide means in the world: its arrow, or a soft gold glow on the thing itself where the arrow
-- can't do it. Pure, so that it can be tested.
--   local seen = Sign.arrow(14, 70)                    -- how much of the arrow shows, from 0 to 1
--   isGlowing = Sign.glows(isGlowing, seen, true, false)

local Sign = {}

-- How tall the arrow is, in studs.
Sign.ARROW_STUDS = 4.7
-- The arrow fades out by how much of the screen's height it takes: whole up to the first, and gone from the second, where
-- it would cover the middle of the screen.
Sign.WHOLE_SHARE, Sign.GONE_SHARE = 0.3, 0.42
-- The glow comes once less of the arrow shows than the first, and goes once more does than the second.
Sign.GLOW_FROM, Sign.GLOW_UNTIL = 0.5, 0.75

-- How much of the screen's height the arrow takes, `studs` from the camera, whose field of view is `degrees` high.
function Sign.share(studs: number, degrees: number): number
	return Sign.ARROW_STUDS / (2 * math.max(studs, 0.1) * math.tan(math.rad(degrees) / 2))
end

-- How much of the arrow shows there, from 0 to 1.
function Sign.arrow(studs: number, degrees: number): number
	return math.clamp((Sign.GONE_SHARE - Sign.share(studs, degrees)) / (Sign.GONE_SHARE - Sign.WHOLE_SHARE), 0, 1)
end

-- Whether what is meant glows: when little of the arrow shows, the arrow is off the screen, or something stands in front
-- of the thing itself. `was` is whether it glows now.
function Sign.glows(was: boolean, seen: number, isOnScreen: boolean, isHidden: boolean): boolean
	return isHidden or not isOnScreen or seen < (if was then Sign.GLOW_UNTIL else Sign.GLOW_FROM)
end

return Sign
