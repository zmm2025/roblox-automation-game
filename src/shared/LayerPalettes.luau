--!strict
-- The colours and lighting of each layer. Colours are "#rrggbb", so this also runs outside Roblox.

export type Lighting = {
	ambient: string,
	outdoorAmbient: string,
	brightness: number,
	exposure: number,
	-- The haze between the camera and the far side of the shaft.
	haze: string,
	hazeDecay: string,
	hazeDensity: number,
	tint: string,
	saturation: number,
	contrast: number,
	bloom: number,
}

export type Palette = {
	-- Surfaces, dark to light.
	rock: string,
	wall: string,
	floor: string,
	-- Emissive.
	glow: string,
	accent: string,
	accent2: string,
	lighting: Lighting,
}

local LayerPalettes: { Palette } = {
	-- Sunstone Caves
	{
		rock = "#6a3fb0",
		wall = "#9355d8",
		floor = "#765ccc",
		glow = "#ff8c00",
		accent = "#18c4ff",
		accent2 = "#ff5a1f",
		lighting = {
			ambient = "#96789f",
			outdoorAmbient = "#9c82b4",
			brightness = 2,
			exposure = 0.05,
			haze = "#7a4be0",
			hazeDecay = "#4a2aa8",
			hazeDensity = 0.28,
			tint = "#fff4e6",
			saturation = 0.2,
			contrast = 0.06,
			bloom = 0.5,
		},
	},
	-- Glowcap Hollow
	{
		rock = "#23959a",
		wall = "#2cc4b0",
		floor = "#2f8a84",
		glow = "#14e85a",
		accent = "#ff3aa0",
		accent2 = "#ffd84a",
		lighting = {
			ambient = "#5f9c9c",
			outdoorAmbient = "#6fb0a8",
			brightness = 1.6,
			exposure = 0.05,
			haze = "#12a39a",
			hazeDecay = "#0a6a78",
			hazeDensity = 0.28,
			tint = "#ecfff6",
			saturation = 0.22,
			contrast = 0.06,
			bloom = 0.5,
		},
	},
	-- Prism Rift
	{
		rock = "#3f5ce0",
		wall = "#5c80ff",
		floor = "#4a62c4",
		glow = "#1f9cff",
		accent = "#ff2f86",
		accent2 = "#9a5cff",
		lighting = {
			ambient = "#6272bd",
			outdoorAmbient = "#7080cc",
			brightness = 1.6,
			exposure = 0.05,
			haze = "#2a56f0",
			hazeDecay = "#1a2fb0",
			hazeDensity = 0.28,
			tint = "#eef3ff",
			saturation = 0.24,
			contrast = 0.06,
			bloom = 0.55,
		},
	},
	-- Magma Falls
	{
		rock = "#b42c48",
		wall = "#e0404c",
		floor = "#a83a50",
		glow = "#ff4a08",
		accent = "#ffb400",
		accent2 = "#ff2050",
		lighting = {
			ambient = "#a86a6a",
			outdoorAmbient = "#b87468",
			brightness = 1.6,
			exposure = 0.05,
			haze = "#d8301c",
			hazeDecay = "#8c1230",
			hazeDensity = 0.3,
			tint = "#fff0e4",
			saturation = 0.2,
			contrast = 0.06,
			bloom = 0.55,
		},
	},
	-- Storm Vault
	{
		rock = "#1c4a2c",
		wall = "#2f6b34",
		floor = "#35683c",
		glow = "#ffe000",
		accent = "#e8ff5a",
		accent2 = "#9030ff",
		lighting = {
			ambient = "#6f8c62",
			outdoorAmbient = "#7a9868",
			brightness = 1.5,
			exposure = 0.05,
			haze = "#2c5c14",
			hazeDecay = "#123412",
			hazeDensity = 0.3,
			tint = "#fbffe8",
			saturation = 0.22,
			contrast = 0.08,
			bloom = 0.55,
		},
	},
	-- Star Core
	{
		rock = "#261a5a",
		wall = "#3a2884",
		floor = "#4a3a98",
		glow = "#ffc870",
		accent = "#ff30d0",
		accent2 = "#20c8ff",
		lighting = {
			ambient = "#5a4f8c",
			outdoorAmbient = "#62569a",
			brightness = 1.4,
			exposure = 0.05,
			haze = "#1c1050",
			hazeDecay = "#3a1870",
			hazeDensity = 0.24,
			tint = "#fffaf0",
			saturation = 0.28,
			contrast = 0.06,
			bloom = 0.65,
		},
	},
}

return LayerPalettes
