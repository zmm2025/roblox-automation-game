--!strict
-- Keeps saves in Roblox's data stores, through ProfileStore. It saves every five minutes, when a player leaves and when
-- the server shuts down, and makes sure that only one server has a save open.

local SaveShape = require(script.Parent.SaveShape)
local SaveTypes = require(script.Parent.SaveTypes)

-- How long to keep trying. ProfileStore takes over a save from a server that doesn't answer after about 45 seconds.
local OPEN_SECONDS = 120

local ProfileSaves = {}

-- `profileStore` is the ProfileStore module, and `name` the data store to keep them in.
function ProfileSaves.new(profileStore: any, name: string): SaveTypes.Keeper
	local store = profileStore.New(name)

	local function open(userId: number, hooks: SaveTypes.Hooks, isWanted: () -> boolean): SaveTypes.Session?
		local deadline = os.clock() + OPEN_SECONDS
		local ok, profile = pcall(function()
			return store:StartSessionAsync(`Player_{userId}`, {
				Cancel = function()
					return not isWanted() or os.clock() > deadline
				end,
			})
		end)
		if not ok then
			warn(`[Deepbelt] couldn't open a save: {profile}`)
			return nil
		elseif profile == nil then
			return nil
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
			-- What is saved must not depend on this working.
			local saved, problem = pcall(hooks.saving)
			if not saved then
				warn(`[Deepbelt] couldn't bring a save up to date: {problem}`)
			end
			-- A copy, as it takes a moment, and everything in a save must be from the same time.
			profile.Data = SaveShape.copy(session.data)
		end)
		profile.OnSessionEnd:Connect(hooks.ended)
		-- So that Roblox can say whose save it is, when somebody asks for theirs to be deleted.
		profile:AddUserId(userId)
		return session
	end

	return { name = "data store", open = open }
end

return ProfileSaves
