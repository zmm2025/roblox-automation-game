--!strict
-- Draws one floor of a plot as an SVG.

local Grid = require("../../src/shared/sim/Grid")
local Placement = require("../../src/shared/sim/Placement")
local Sim = require("../../src/shared/sim/Sim")
local Types = require("../../src/shared/sim/Types")

local SIZE = Grid.SIZE
local DX, DZ = Grid.DX, Grid.DZ
local HEADER = 44
local FOOTER = 34

local ITEM_COLORS: { [string]: string } = {
	sunstone_ore = "#ff9f1c",
	sunstone_bar = "#ffd84d",
	sporeglass_ore = "#1fbf75",
	glowglass = "#7dffcf",
	geode = "#a9745b",
	gem_common = "#c9ced6",
	gem_uncommon = "#4ade80",
	gem_rare = "#4f8dff",
	gem_epic = "#b36bff",
	gem_legendary = "#ffc233",
	gem_mythic = "#ff4d5e",
	gem_secret = "#ffffff",
	prism_ore = "#22b8ff",
	prism_lens = "#b8f1ff",
	sun_prism = "#ff6ad5",
	glow_lantern = "#ff3ea5",
	ember_ore = "#e8562a",
	ember_ingot = "#ff8a3d",
	magma_cell = "#ff2d1f",
	heat_engine = "#ffe066",
	voltite_ore = "#3f5bff",
	bolt_crystal = "#f4ff3d",
	volt_coil = "#6fd3ff",
	storm_battery = "#9b5cff",
	stardust = "#f7c8ff",
	starsteel = "#8ea2c9",
	pocket_star = "#fff6b0",
}

local BUILDING_COLORS: { [string]: string } = {
	drill = "#c2703d",
	seller = "#e0a526",
	machine = "#7a5cff",
	generator = "#d2433b",
}

local STATUS_COLORS: { [string]: string } = {
	Working = "#4ade80",
	IdleNoInput = "#8a8fa8",
	BlockedOutput = "#ffb020",
	WrongItem = "#ff4d5e",
}

local STATUS_LABELS: { [string]: string } = {
	IdleNoInput = "idle",
	BlockedOutput = "blocked",
	WrongItem = "wrong item",
}

local function itemColor(id: string): string
	return ITEM_COLORS[id] or "#e879f9"
end

-- Where an item is, in cells. Items cross each cell from the middle of the side they came in by to its centre, and
-- then to the middle of the side they leave by.
local function itemAt(lane: Types.LaneRef, pos: number, side: number): (number, number)
	local along = pos / lane.length
	if lane.typeId == "tube_in" then
		-- It goes up from the middle.
		along = 0.5 * math.min(pos / Grid.CELL_UNITS, 1)
	end
	local from = if along < 0.5 then side else lane.dir
	local reach = math.abs(along - 0.5)
	return lane.x + 0.5 + DX[from + 1] * reach, lane.z + 0.5 + DZ[from + 1] * reach
end

-- Draws at the origin, `cell` pixels to a cell. Returns the SVG's contents and its size.
local function draw(
	world: Sim.World,
	plotId: number,
	floor: number,
	cell: number,
	title: string,
	-- Lines to write in the corner.
	notes: { string }
): (string, number, number)
	local parts: { string } = {}
	local function add(text: string)
		table.insert(parts, text)
	end
	local function px(cells: number): string
		return string.format("%.1f", cells * cell)
	end
	local function rect(x: number, z: number, w: number, d: number, inset: number, style: string)
		add(
			`<rect x="{px(x + inset)}" y="{px(z + inset)}" width="{px(w - 2 * inset)}" height="{px(d - 2 * inset)}" rx="{px(
				0.12
			)}" {style}/>`
		)
	end
	local function text(x: number, z: number, size: number, content: string, style: string?)
		add(
			`<text x="{px(x)}" y="{px(z)}" font-size="{px(size)}" text-anchor="middle" dominant-baseline="central" {style or 'fill="#fff"'}>{content}</text>`
		)
	end
	local function arrow(x: number, z: number, dir: number, size: number, style: string)
		local dx, dz = DX[dir + 1] * size, DZ[dir + 1] * size
		add(
			`<path d="M{px(x + dx)} {px(z + dz)}L{px(x - dz * 0.8)} {px(z + dx * 0.8)}L{px(x + dz * 0.8)} {px(
				z - dx * 0.8
			)}Z" {style}/>`
		)
	end

	local width, height = SIZE * cell, HEADER + SIZE * cell + FOOTER
	add(`<rect width="{width}" height="{height}" fill="#14102a"/>`)
	add(`<text x="12" y="27" font-size="16" font-weight="600" fill="#fff">{title}</text>`)
	add(`<g transform="translate(0 {HEADER})">`)
	add(`<rect width="{width}" height="{width}" fill="#1e1840"/>`)
	for i = 0, SIZE do
		add(`<path d="M{px(i)} 0V{width}M0 {px(i)}H{width}" stroke="#2b2358" stroke-width="1"/>`)
	end

	local floorInfo = world.catalog.floors[floor]
	local drawn: { [any]: boolean } = {}
	for key in floorInfo.blocked do
		local x, z = Grid.at(key)
		rect(x, z, 1, 1, 0.02, 'fill="#0c0918"')
		text(x + 0.5, z + 0.5, 0.5, "×", 'fill="#3a3168"')
	end
	for _, node in floorInfo.nodes do
		if not drawn[node] then
			drawn[node] = true
			local color = itemColor(world:itemId(node.item))
			rect(
				node.x,
				node.z,
				2,
				2,
				0.08,
				`fill="{color}" fill-opacity=".16" stroke="{color}" stroke-dasharray="5 4"`
			)
			text(node.x + 1, node.z + 1, 0.42, if node.rich then "rich" else "node", `fill="{color}"`)
		end
	end
	local core = world.catalog.content.core
	rect(core.x, core.z, core.width, core.depth, 0.06, 'fill="#e0a526"')
	text(core.x + core.width / 2, core.z + core.depth / 2, 0.8, "CORE", 'fill="#3a2500" font-weight="700"')

	for index, note in notes do
		add(`<text x="{px(0.4)}" y="{px(index * 0.6 + 0.1)}" font-size="{px(0.45)}" fill="#ffd84d">{note}</text>`)
	end

	local marks: { () -> () } = {}
	local function drawLane(building: Types.BuildingInfo, kind: string)
		local x, z, rot = building.x, building.z, building.rot
		local chevron = `fill="{({ "#6f67a8", "#49c5e6", "#f7b733" } :: { string })[building.tier] or "#fff"}"`
		if kind == "belt" then
			rect(x, z, 1, 1, 0.04, 'fill="#39315f"')
			arrow(x + 0.5, z + 0.5, rot, 0.22, chevron)
		elseif kind == "bridge" then
			rect(x, z, 1, 1, 0.04, 'fill="#39315f" stroke="#8d83c9" stroke-width="2"')
			local other = world.plots[plotId].byId[building.id].lanes[2].dir
			arrow(x + 0.5 + DX[rot + 1] * 0.28, z + 0.5 + DZ[rot + 1] * 0.28, rot, 0.16, 'fill="#fff"')
			arrow(x + 0.5 + DX[other + 1] * 0.28, z + 0.5 + DZ[other + 1] * 0.28, other, 0.16, 'fill="#8d83c9"')
		elseif kind == "lift" then
			rect(x, z, 1, 1, 0.04, 'fill="#0d6d7a" stroke="#4be0f0" stroke-width="2"')
			local leaves = building.floor ~= floor
			arrow(x + 0.5, z + 0.5, rot, 0.2, `fill="{if leaves then "#4be0f0" else "#0a4a54"}"`)
			table.insert(marks, function()
				local down = building.config % 2 == 0
				text(x + 0.5, z + 0.5, 0.6, if down then "↓" else "↑", 'fill="#fff" font-weight="700"')
			end)
		elseif kind == "tube_in" or kind == "tube_out" then
			rect(x, z, 1, 1, 0.04, 'fill="#5a2a86" stroke="#d79bff" stroke-width="2"')
			if kind == "tube_out" then
				arrow(x + 0.5 + DX[rot + 1] * 0.36, z + 0.5 + DZ[rot + 1] * 0.36, rot, 0.16, 'fill="#fff"')
			end
			table.insert(marks, function()
				local name = if kind == "tube_in" then "Launcher" else "Catcher"
				text(x + 0.5, z - 0.22, 0.34, `{name} {building.config}`, 'fill="#e6c8ff" font-weight="600"')
			end)
		else
			rect(x, z, 1, 1, 0.04, 'fill="#2f6f4f" stroke="#7cf0b0" stroke-width="2"')
			if kind == "sorter" and world.catalog.content.items[building.config] then
				table.insert(marks, function()
					local name = string.gsub(world:itemId(building.config), "_", " ")
					text(x + 0.5, z - 0.22, 0.34, name, 'fill="#7cf0b0" font-weight="600"')
				end)
			end
			for _, turn in { 0, 1, 3 } do
				local dir = (rot + turn) % 4
				arrow(x + 0.5 + DX[dir + 1] * 0.3, z + 0.5 + DZ[dir + 1] * 0.3, dir, 0.13, 'fill="#7cf0b0"')
			end
		end
	end

	local function drawStation(building: Types.BuildingInfo, kind: string)
		local def = world.catalog.byId[building.typeId]
		local w, d = Grid.size(def.width, def.depth, building.rot)
		rect(building.x, building.z, w, d, 0.08, `fill="{BUILDING_COLORS[kind] or "#555"}" stroke="#0c0918"`)
		local dir = building.rot
		for _, front in Placement.outputs(def, building.x, building.z, dir) do
			arrow(front.x + 0.5 + DX[dir + 1] * 0.36, front.z + 0.5 + DZ[dir + 1] * 0.36, dir, 0.2, 'fill="#fff"')
		end
		local status, progress, inputs, outputs, item = world:view(plotId, building.id)
		local middleX, middleZ = building.x + w / 2, building.z + d / 2
		local name = string.gsub(building.typeId, "_", " ")
		if kind == "seller" then
			text(middleX, middleZ, 0.42, name, 'fill="#3a2500" font-weight="600"')
			return
		end
		text(
			middleX,
			middleZ - 0.6,
			0.4,
			if building.tier > 1 then `{name} {building.tier}` else name,
			'fill="#fff" font-weight="600"'
		)
		local color = STATUS_COLORS[status] or "#fff"
		rect(middleX - 0.75, middleZ - 0.26, 1.5, 0.24, 0, 'fill="#0c0918" fill-opacity=".6"')
		rect(middleX - 0.75, middleZ - 0.26, 1.5 * progress / 1000, 0.24, 0, `fill="{color}"`)
		local label = STATUS_LABELS[status]
		if label == nil and kind ~= "drill" then
			label = `{inputs} in, {outputs} out`
		end
		text(middleX, middleZ + 0.2, 0.31, label or "", `fill="{color}" font-weight="600"`)
		if item then
			local verb = if status == "IdleNoInput" then "needs" else "can't use"
			text(middleX, middleZ + 0.54, 0.31, `{verb} {item}`, 'fill="#fff" font-weight="600"')
		end
	end

	-- The building table isn't in a fixed order, so sort it to draw the same picture every time.
	local buildings: { Types.BuildingInfo } = {}
	world:forEachBuilding(plotId, function(building)
		table.insert(buildings, building)
	end)
	table.sort(buildings, function(a, b)
		return a.id < b.id
	end)
	for _, building in buildings do
		local kind: string = world.catalog.byId[building.typeId].kind
		if kind == "lift" then
			if floor == building.floor or floor == Placement.liftFloor(building.floor, building.config) then
				drawLane(building, kind)
			end
		elseif building.floor == floor then
			local isLane = world.plots[plotId].byId[building.id].station == nil
			if isLane then
				drawLane(building, kind)
			else
				drawStation(building, kind)
			end
		end
	end
	for _, mark in marks do
		mark()
	end

	local counts: { [string]: number } = {}
	world:forEachItem(plotId, floor, function(lane, pos, item, variant, _, side)
		local id = world:itemId(item)
		counts[id] = (counts[id] or 0) + 1
		if pos > Grid.CELL_UNITS and lane.typeId == "tube_in" then
			-- Inside the tube.
			local along = (pos - Grid.CELL_UNITS) / (lane.length - Grid.CELL_UNITS)
			local up = lane.z + 0.5 - along * 1.6
			add(
				`<circle cx="{px(lane.x + 0.5)}" cy="{px(up)}" r="{px(0.16)}" fill="{itemColor(id)}" fill-opacity="{string.format(
					"%.2f",
					1 - 0.7 * along
				)}" stroke="#d79bff"/>`
			)
			return
		end
		local x, z = itemAt(lane, pos, side)
		local radius = if lane.typeId == "lift" then 0.1 else 0.2
		local rim = if variant > 1 then '"#fff" stroke-width="3"' else '"#14102a" stroke-width="1.5"'
		add(`<circle cx="{px(x)}" cy="{px(z)}" r="{px(radius)}" fill="{itemColor(id)}" stroke={rim}/>`)
	end)
	add("</g>")

	local names: { string } = {}
	for id in counts do
		table.insert(names, id)
	end
	table.sort(names)
	local x = 14
	local y = HEADER + SIZE * cell + FOOTER / 2
	for _, id in names do
		local label = `{string.gsub(id, "_", " ")} x{counts[id]}`
		add(`<circle cx="{x}" cy="{y}" r="{px(0.14)}" fill="{itemColor(id)}"/>`)
		add(
			`<text x="{x + cell * 0.3}" y="{y}" font-size="{px(0.33)}" dominant-baseline="central" fill="#cfc9f2">{label}</text>`
		)
		x += cell * (0.75 + #label * 0.17)
	end
	return table.concat(parts, "\n"), width, height
end

return draw
