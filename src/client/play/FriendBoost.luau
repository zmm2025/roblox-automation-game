--!strict
-- Friend Boost, as the server pays it: puts it on the HUD (hud/FriendChip), says so once when it goes up, and tells a
-- player with no friend here, once ever, that friends help. When it goes down only the HUD changes. See FriendNews.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Content = require(ReplicatedStorage.Shared.content.Content)
local FriendNews = require("./FriendNews")
local Net = require(ReplicatedStorage.Net)
local Remembered = require("../state/Remembered")
local Store = require("../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Tips = require("../state/Tips")

local FriendBoost = {}

FriendBoost.TIP = "friends"
local LOOK_SECONDS = 0.5

local news = FriendNews.new()

local function say(rise: number, friend: string?)
	local percent = rise // 10
	local text = if friend
		then Text.fill(Strings.friends.came, { name = friend, percent = percent })
		else Text.fill(Strings.friends.up, { percent = percent })
	Store.toast(text, "success", "friends")
end

local function isQuiet(): boolean
	return Remembered.isLoaded()
		and Store.cinematic() == nil
		and Store.screen() == nil
		and not Store.buildActive()
		and Store.noticeSlot() == nil
		and Store.tip() == nil
end

local function look()
	local now = os.clock()
	if not Store.opening() then
		local rise, friend = FriendNews.due(news, now)
		if rise then
			say(rise, friend)
		end
	end
	if not Remembered.isTold(FriendBoost.TIP) and FriendNews.tipDue(news, Store.deepestFloor(), isQuiet(), now) then
		Tips.show(FriendBoost.TIP, { percent = Content.tuning.friendBoostPermille // 10 })
		Remembered.tell(FriendBoost.TIP)
	end
end

function FriendBoost.start()
	Net.FriendBoost.on(function(message)
		Store.friendBoost(message.permille)
		FriendNews.hear(news, message.permille, message.friend, os.clock())
		if message.permille > 0 then
			Tips.hide(FriendBoost.TIP)
		end
	end)
	task.spawn(function()
		while true do
			task.wait(LOOK_SECONDS)
			look()
		end
	end)
end

return FriendBoost
