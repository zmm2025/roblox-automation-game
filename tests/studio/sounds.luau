--!strict
-- Checks that every sound in SoundAssets loads, and is still by the creator and of the name and length written there.
-- A sound that is private, or was taken down, fails to load without a word, so this is the only way to know. In a
-- playtest:
--
--   node tools/studio/cli.mjs exec --dm Client --file tests/studio/sounds.luau
--
-- Prints a line for each sound, and returns how many failed. Not part of the built place.

local ContentProvider = game:GetService("ContentProvider")
local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local SoundAssets = require(ReplicatedStorage.Shared.content.SoundAssets)

-- The accounts each creator name in SoundAssets stands for.
local ACCOUNTS = { Roblox = 1, ProSoundEffects = 7462895450, APMOfficial = 7462718749 }
-- How far the length may be from what SoundAssets says, in seconds.
local SLACK = 0.6

local keys: { string } = {}
for key in SoundAssets do
	table.insert(keys, key)
end
table.sort(keys)

local sounds: { Sound } = {}
for _, key in keys do
	local sound = Instance.new("Sound")
	sound.Name = key
	sound.SoundId = `rbxassetid://{SoundAssets[key].id}`
	sound.Parent = SoundService
	table.insert(sounds, sound)
end
local statuses: { [string]: string } = {}
ContentProvider:PreloadAsync(sounds, function(contentId: string, status: Enum.AssetFetchStatus)
	statuses[contentId] = status.Name
end)

local lines: { string } = {}
local failed = 0
for index, key in keys do
	local asset = SoundAssets[key]
	local sound = sounds[index]
	local problems: { string } = {}
	if not sound.IsLoaded then
		table.insert(problems, `not loaded ({statuses[sound.SoundId] or "?"})`)
	elseif math.abs(sound.TimeLength - asset.seconds) > math.max(SLACK, asset.seconds * 0.1) then
		table.insert(problems, `length {string.format("%.2f", sound.TimeLength)}`)
	end
	local ok, info = pcall(MarketplaceService.GetProductInfo, MarketplaceService, asset.id, Enum.InfoType.Asset)
	if not ok then
		table.insert(problems, "no product info")
	else
		if info.Creator.CreatorTargetId ~= ACCOUNTS[asset.creator] then
			table.insert(problems, `creator {info.Creator.Name} ({info.Creator.CreatorTargetId})`)
		end
		if info.Name ~= asset.name then
			table.insert(problems, `named "{info.Name}"`)
		end
	end
	if #problems > 0 then
		failed += 1
	end
	table.insert(
		lines,
		string.format(
			"%s %s %d %.2fs %s",
			if #problems == 0 then "ok  " else "FAIL",
			key,
			asset.id,
			sound.TimeLength,
			table.concat(problems, ", ")
		)
	)
	sound:Destroy()
end
table.insert(lines, `{#keys - failed} of {#keys} sounds load and match`)
print(table.concat(lines, "\n"))
return table.concat(lines, "\n")
