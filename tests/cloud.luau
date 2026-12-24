--!strict
-- Pretend data stores, for servers from tests/place to share. They're only as much of Roblox's as ProfileStore uses.
--
--	local clouds = cloud.new()
--	local server = place.start({ play = true, cloud = clouds })

local serde = require("@lune/serde")

-- How long a request takes.
local SECONDS = 0.2

local Cloud = {}
Cloud.__index = Cloud

type Listener = { session: any, hear: (message: any) -> () }

export type Cloud = typeof(setmetatable(
	{} :: {
		-- What is saved, by data store and then key, as JSON.
		stores: { [string]: { [string]: string } },
		-- Who listens to what on MessagingService.
		topics: { [string]: { Listener } },
		-- Makes every request fail.
		isDown: boolean,
		-- How long the answer to a write takes to come back, once it's written.
		replySeconds: number,
		-- How many of the next writes are stored, but come back as errors.
		lostReplies: number,
		writes: number,
		guids: number,
	},
	Cloud
))

local cloud = {}

function cloud.new(): Cloud
	return setmetatable({
		stores = {},
		topics = {},
		isDown = false,
		replySeconds = 0,
		lostReplies = 0,
		writes = 0,
		guids = 0,
	}, Cloud)
end

local function request(self: Cloud, session: any)
	session.task.wait(SECONDS)
	if self.isDown then
		error("502: API Services rejected request with error. HTTP 500 (Internal Server Error)")
	end
end

-- What is saved for a player, as ProfileStore keeps it, or nil.
function Cloud.read(self: Cloud, userId: number): any
	local json = self.stores.Players and self.stores.Players[`Player_{userId}`]
	return if json then serde.decode("json", json) else nil
end

-- The services for a server to use.
function Cloud.services(self: Cloud, session: any): { [string]: any }
	local function openStore(name: string): any
		local entries = self.stores[name] or {}
		self.stores[name] = entries
		return {
			UpdateAsync = function(_, key: string, transform: (any) -> any): (any, any)
				request(self, session)
				local json = entries[key]
				local value = transform(if json then serde.decode("json", json) else nil)
				if value == nil then
					return nil, nil
				end
				json = serde.encode("json", value)
				entries[key] = json
				self.writes += 1
				if self.replySeconds > 0 then
					session.task.wait(self.replySeconds)
				end
				if self.lostReplies > 0 then
					self.lostReplies -= 1
					error("502: API Services rejected request with error. HTTP 504 (Gateway Timeout)")
				end
				return serde.decode("json", json), {}
			end,
		}
	end

	return {
		DataStoreService = {
			GetDataStore = function(_, name: string)
				return openStore(name)
			end,
		},
		MessagingService = {
			SubscribeAsync = function(_, topic: string, hear: (message: any) -> ()): any
				request(self, session)
				local listeners = self.topics[topic] or {}
				self.topics[topic] = listeners
				local listener = { session = session, hear = hear }
				table.insert(listeners, listener)
				return {
					Disconnect = function()
						local at = table.find(listeners, listener)
						if at then
							table.remove(listeners, at)
						end
					end,
				}
			end,
			PublishAsync = function(_, topic: string, data: any)
				request(self, session)
				local listeners: { Listener } = self.topics[topic] or {}
				for _, listener in listeners do
					listener.session.task.delay(0, listener.hear, { Data = data })
				end
			end,
		},
		HttpService = {
			GenerateGUID = function(): string
				self.guids += 1
				return `guid-{self.guids}`
			end,
		},
	}
end

return cloud
