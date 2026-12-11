--!strict

export type Tier = {
	heightStuds: number,
	-- Of its light.
	brightness: number,
	color: string,
}

-- A player's monument on the Top Rim. The finale lights the first tier, and each Recore after that raises it one.
local StarBeacon: { Tier } = {
	{ heightStuds = 40, brightness = 2, color = "#ffd23d" },
	{ heightStuds = 55, brightness = 2.5, color = "#24dc8d" },
	{ heightStuds = 70, brightness = 3, color = "#4de8ff" },
	{ heightStuds = 85, brightness = 3.5, color = "#ff5a3c" },
	{ heightStuds = 100, brightness = 4, color = "#b08aff" },
	{ heightStuds = 120, brightness = 5, color = "#ff4df0" },
	{ heightStuds = 140, brightness = 6, color = "#ffffff" },
}

return StarBeacon
