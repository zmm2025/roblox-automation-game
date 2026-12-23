--!strict

export type Tier = {
	-- To the tip of its star, and across its segments, in studs. Each tier is a little wider than the one before, so a
	-- tall Beacon still reads as a stocky tower: from 2 times as tall as it is wide at the first to 4 at the last.
	heightStuds: number,
	widthStuds: number,
	-- Of its light, which only lights the star and the top of the tower.
	brightness: number,
	color: string,
	-- Its tint cycles through every hue instead of `color`.
	rainbow: boolean?,
}

-- A player's monument on the Top Level. The finale lights the first tier, and each Recore after that raises it one.
local StarBeacon: { Tier } = {
	{ heightStuds = 40, widthStuds = 20, brightness = 0.35, color = "#ffd23d" },
	{ heightStuds = 55, widthStuds = 23, brightness = 0.4, color = "#24dc8d" },
	{ heightStuds = 70, widthStuds = 25, brightness = 0.45, color = "#4de8ff" },
	{ heightStuds = 85, widthStuds = 27, brightness = 0.5, color = "#ff5a3c" },
	{ heightStuds = 100, widthStuds = 29, brightness = 0.55, color = "#b08aff" },
	{ heightStuds = 120, widthStuds = 32, brightness = 0.6, color = "#ff4df0" },
	{ heightStuds = 140, widthStuds = 35, brightness = 0.65, color = "#ffffff", rainbow = true },
}

return StarBeacon
