--!strict
-- Checks that players get a plot each, and that leaving frees it. Needs two players or more:
--
--   node tools/studio/cli.mjs test-multiplayer --players 2
--   node tools/studio/cli.mjs studios                          (in another terminal, for the server's id)
--   node tools/studio/cli.mjs exec --studio <server id> --dm Server --file tests/studio/plots.luau
--
-- Not part of the built place. It ends the multiplayer test, which prints the result.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StudioTestService = game:GetService("StudioTestService")

local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

local plots = (workspace :: any).World.Plots :: Instance
local failures: { string } = {}
local notes: { string } = {}

local function check(pass: boolean, description: string)
	table.insert(if pass then notes else failures, description)
end

local function plotModel(index: number): Instance
	return plots:FindFirstChild(`Plot{index}`) :: Instance
end

local function run()
	local deadline = os.clock() + 30
	while #Players:GetPlayers() < 2 and os.clock() < deadline do
		task.wait(0.5)
	end
	task.wait(4)
	local players = Players:GetPlayers()
	check(#players >= 2, `{#players} players joined`)

	local taken: { [number]: boolean } = {}
	for _, player in players do
		local index = player:GetAttribute("PlotIndex") :: number
		check(type(index) == "number", `{player.Name} has plot {index}`)
		check(not taken[index], `plot {index} has one owner`)
		taken[index] = true
		check(
			plotModel(index):GetAttribute("OwnerUserId") == player.UserId,
			`plot {index} is tagged with {player.Name}`
		)
		check(plotModel(index):FindFirstChild("OwnerSign") ~= nil, `plot {index} has a sign`)
		local character = player.Character
		local at: number?, floor: number?
		if character then
			at, floor = WorldConfig.locate(character:GetPivot().Position)
		end
		check(at == index and floor == 1, `{player.Name} stands on plot {at} floor {floor}`)
	end

	local leaver = players[#players]
	local left = leaver:GetAttribute("PlotIndex") :: number
	local model = plotModel(left)
	model:SetAttribute("DebugUnlock", 2)
	task.wait(1)
	check(model:GetAttribute("UnlockedFloors") == 2, `plot {left} opened floor 2`)
	leaver:Kick()
	task.wait(3)
	check(model:GetAttribute("OwnerUserId") == nil, `plot {left} is free after its owner left`)
	check(model:FindFirstChild("OwnerSign") == nil, `plot {left} has no sign any more`)
	check(model:GetAttribute("UnlockedFloors") == 1, `plot {left} is sealed below floor 1 again`)
	check(#Players:GetPlayers() == #players - 1, "the others are still here")
end

xpcall(run, function(message)
	table.insert(failures, tostring(message))
end)
task.defer(function()
	StudioTestService:EndTest({ passed = #failures == 0, failures = failures, checks = notes })
end)
return `{#notes} passed, {#failures} failed`
