--!strict
-- Keeps saves in Roblox's data stores, through ProfileStore. It saves every five minutes, when a player leaves and when
-- the server shuts down, and makes sure that only one server has a save open.
--
-- ProfileStore looks after a save that moves between servers, but not one that is opened again in the server that has
-- just had it, so that is seen to here:
--   A last save that fails is tried again, but ProfileStore drops it if the player comes back to this server first, and
--   opens what was saved before it. So what it would have written is kept until it is known to be in the data store, or
--   known to be out of date. Every save has a stamp of its own, so what is opened says who wrote it last.
--   Opening a save while the same player's last visit still has it, or is still opening it, fails. So this waits.

local SaveShape = require(script.Parent.SaveShape)
local SaveTypes = require(script.Parent.SaveTypes)

-- How long to keep trying. ProfileStore takes over a save from a server that doesn't answer after about 45 seconds.
local OPEN_SECONDS = 120

-- What a session's last save writes, until it has got through.
type Unsaved = {
	data: any,
	-- The stamps of the save that session opened and of every one it made. With any of these in the data store, no other
	-- server has saved since.
	stamps: { [string]: true },
	-- The stamp of the last one that was known to be in the data store.
	stored: string,
	-- Whether this server has begun to open the save again, which also stops the last save from being tried again.
	isReopened: boolean,
}

-- Which save this is, or "" for a new player's.
local function stampOf(data: any): string
	return data.stamp or ""
end

local ProfileSaves = {
	-- By key: the last saves that may not have got through. Nothing else changes it; the tests look at it.
	unsaved = {} :: { [string]: Unsaved },
}

-- `profileStore` is the ProfileStore module, and `name` the data store to keep them in.
function ProfileSaves.new(profileStore: any, name: string): SaveTypes.Keeper
	local store = profileStore.New(name)
	local http = game:GetService("HttpService")
	local unsaved = ProfileSaves.unsaved
	-- By key: the saves that this server has open or is opening.
	local taken: { [string]: boolean } = {}

	local function open(userId: number, hooks: SaveTypes.Hooks, isWanted: () -> boolean): SaveTypes.Session?
		local key = `Player_{userId}`
		local deadline = os.clock() + OPEN_SECONDS
		local function isCancelled(): boolean
			return not isWanted() or os.clock() > deadline
		end
		while taken[key] do
			if isCancelled() then
				return nil
			end
			task.wait()
		end
		taken[key] = true
		if unsaved[key] then
			unsaved[key].isReopened = true
		end
		local ok, profile = pcall(function()
			return store:StartSessionAsync(key, {
				Cancel = function()
					-- With a last save still to get through, it's opened even if they have left again, and then finished
					-- with as usual, which saves it. ProfileStore would write back the older one if it let go by itself.
					return os.clock() > deadline or (unsaved[key] == nil and not isWanted())
				end,
			})
		end)
		if not ok or profile == nil then
			taken[key] = nil
			if not ok then
				warn(`[Deepbelt] couldn't open a save: {profile}`)
			end
			return nil
		end

		local stamps: { [string]: true } = { [stampOf(profile.Data)] = true }
		-- No other server has saved since what was left here, so that is the newest there is.
		local left = unsaved[key]
		unsaved[key] = nil
		local isBehind = left ~= nil and left.stamps[stampOf(profile.Data)] == true
		if left and isBehind then
			profile.Data = left.data
		end

		local opened = profile.Data
		local session: SaveTypes.Session
		session = {
			data = profile.Data,
			save = function()
				if profile:IsActive() then
					profile:Save()
				end
			end,
			finish = function()
				profile:EndSession()
			end,
		}
		profile.OnSave:Connect(function()
			hooks.saving()
			-- A copy, as it takes a moment, and everything in a save must be from the same time.
			profile.Data = SaveShape.copy(session.data)
			-- One that nobody played with keeps its stamp. A server too old to read it hasn't changed it, and a new stamp
			-- would tell another server that what it still has for the player is out of date.
			if session.data ~= opened then
				profile.Data.stamp = http:GenerateGUID(false)
			end
			stamps[stampOf(profile.Data)] = true
		end)
		local last: Unsaved? = nil
		profile.OnLastSave:Connect(function()
			last = {
				data = profile.Data,
				stamps = stamps,
				stored = stampOf(profile.LastSavedData),
				isReopened = false,
			}
			unsaved[key] = last :: any
		end)
		-- Called with what is in the data store, whether or not this wrote it.
		profile.OnAfterSave:Connect(function(saved)
			if last == nil or unsaved[key] ~= last then
				return
			end
			local stamp = stampOf(saved)
			local isThrough = stamp == last.data.stamp
			-- Nothing new was written, as another server has the save now, or has saved. ProfileStore doesn't try again.
			-- Any other stamp of this session's is from a save before the last, which was only answered now.
			local isOver = stamps[stamp] == nil or (stamp == last.stored and not last.isReopened)
			if isThrough or isOver then
				unsaved[key] = nil
			end
		end)
		profile.OnSessionEnd:Connect(function()
			taken[key] = nil
			hooks.ended()
		end)
		-- So that Roblox can say whose save it is, when somebody asks for theirs to be deleted.
		profile:AddUserId(userId)
		if isBehind then
			profile:Save()
		end
		return session
	end

	return { name = "data store", open = open }
end

return ProfileSaves
