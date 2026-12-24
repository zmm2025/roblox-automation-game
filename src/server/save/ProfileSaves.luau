--!strict
-- Keeps saves in Roblox's data stores, through ProfileStore. It saves every five minutes, when a player leaves and when
-- the server shuts down, and makes sure that only one server has a save open.
--
-- ProfileStore looks after a save that moves between servers, but not one that is opened again in the server that has
-- just had it, so that is seen to here:
--   A last save that fails is tried again, but ProfileStore drops it if the player comes back to this server first, and
--   opens what was saved before it. So what it would have written is kept until it is known to be in the data store.
--   Opening a save while the same player's last visit still has it, or is still opening it, fails. So this waits.

local SaveShape = require(script.Parent.SaveShape)
local SaveTypes = require(script.Parent.SaveTypes)

-- How long to keep trying. ProfileStore takes over a save from a server that doesn't answer after about 45 seconds.
local OPEN_SECONDS = 120

-- What a session's last save writes, until it has got through.
type Unsaved = {
	data: any,
	-- How many times the save had been opened, counting that session.
	opened: number,
}

local ProfileSaves = {}

-- `profileStore` is the ProfileStore module, and `name` the data store to keep them in.
function ProfileSaves.new(profileStore: any, name: string): SaveTypes.Keeper
	local store = profileStore.New(name)
	-- By key: the saves that this server has open or is opening, and the last ones that may not have got through.
	local taken: { [string]: boolean } = {}
	local unsaved: { [string]: Unsaved } = {}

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

		-- Opened once more since then, by this, so nobody else has had it: what was left here is the newest there is.
		local left = unsaved[key]
		unsaved[key] = nil
		local isBehind = left ~= nil and profile.SessionLoadCount == left.opened + 1
		if left and isBehind then
			profile.Data = left.data
		end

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
		end)
		profile.OnLastSave:Connect(function()
			unsaved[key] = { data = profile.Data, opened = profile.SessionLoadCount }
		end)
		profile.OnAfterSave:Connect(function(saved)
			-- One from before the last may only be done now.
			local last = unsaved[key]
			if last and last.opened == profile.SessionLoadCount and last.data.saves == saved.saves then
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
