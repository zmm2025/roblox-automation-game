--!strict
-- Which sign shows what the guide means in the world: its arrow, or a light on the thing itself where the arrow
-- can't do it, and how both move. Pure, so that it can be tested.
--   local seen = Sign.arrow(14, 70)                    -- how much of the arrow shows, from 0 to 1
--   isGlowing = Sign.glows(isGlowing, seen, true, false)
--   local beat = Sign.beat(clock, false)               -- how bright the breath is, from 0 to 1

local Sign = {}

-- How tall the arrow is, in studs.
Sign.ARROW_STUDS = 4.7
-- The arrow fades out by how much of the screen's height it takes: whole up to the first, and gone from the second, where
-- it would cover the middle of the screen.
Sign.WHOLE_SHARE, Sign.GONE_SHARE = 0.3, 0.42
-- The glow comes once less of the arrow shows than the first, and goes once more does than the second.
Sign.GLOW_FROM, Sign.GLOW_UNTIL = 0.5, 0.75
-- How long the arrow takes to bob up and down once, and the bars and the light to breathe once.
Sign.BOB_SECONDS = 0.8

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

-- How high the arrow is in its bob, from 0 to 1. `isStill` holds it halfway.
function Sign.bob(clock: number, isStill: boolean): number
	return if isStill then 0.5 else math.abs(math.sin(clock / Sign.BOB_SECONDS * math.pi))
end

-- How bright the breath is, from 0 to 1, in step with the bob. `isStill` holds it at its brightest.
function Sign.beat(clock: number, isStill: boolean): number
	return if isStill then 1 else Sign.bob(clock, false) ^ 2
end

return Sign
