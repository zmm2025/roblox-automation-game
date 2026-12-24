--!strict
-- What is said about Friend Boost: once when it goes up, by name when it was one friend, never when it goes down, and a
-- tip for a player with no friend here.

local FriendNews = require("../../../src/client/play/FriendNews")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

local SETTLE, QUIET = FriendNews.SETTLE_SECONDS, FriendNews.QUIET_SECONDS

describe("Friend Boost's notice", function()
	it("names a friend who came, once", function()
		local news = FriendNews.new()
		FriendNews.hear(news, 100, "Nova", 10)
		expect((FriendNews.due(news, 10 + SETTLE - 0.1))).toBe(nil)
		local rise, name = FriendNews.due(news, 10 + SETTLE)
		expect(rise).toBe(100)
		expect(name).toBe("Nova")
		expect((FriendNews.due(news, 100))).toBe(nil)
	end)

	it("says how much a second friend adds, not the whole boost", function()
		local news = FriendNews.new()
		FriendNews.hear(news, 100, "Nova", 0)
		FriendNews.due(news, SETTLE)
		FriendNews.hear(news, 200, "Pip", 60)
		local rise, name = FriendNews.due(news, 60 + SETTLE)
		expect(rise).toBe(100)
		expect(name).toBe("Pip")
	end)

	it("is one notice with no name for several friends at once", function()
		for _, together in { true, false } do
			local news = FriendNews.new()
			if together then
				FriendNews.hear(news, 200, nil, 0)
			else
				FriendNews.hear(news, 100, "Nova", 0)
				FriendNews.hear(news, 200, "Pip", 0.4)
			end
			local rise, name = FriendNews.due(news, SETTLE)
			expect(rise).toBe(200)
			expect(name).toBe(nil)
			expect((FriendNews.due(news, 100))).toBe(nil)
		end
	end)

	it("says nothing when the boost goes down, and says the next rise in full", function()
		local news = FriendNews.new()
		FriendNews.hear(news, 200, nil, 0)
		FriendNews.due(news, SETTLE)
		FriendNews.hear(news, 100, nil, 10)
		expect((FriendNews.due(news, 100))).toBe(nil)
		FriendNews.hear(news, 200, "Rook", 110)
		local rise, name = FriendNews.due(news, 110 + SETTLE)
		expect(rise).toBe(100)
		expect(name).toBe("Rook")
	end)

	it(
		"says nothing for a friend who is gone before it could, and names no one when it can't tell who stayed",
		function()
			local news = FriendNews.new()
			FriendNews.hear(news, 100, "Nova", 0)
			FriendNews.hear(news, 0, nil, 1)
			expect((FriendNews.due(news, 100))).toBe(nil)

			FriendNews.hear(news, 200, nil, 200)
			FriendNews.hear(news, 100, nil, 201)
			local rise, name = FriendNews.due(news, 200 + SETTLE)
			expect(rise).toBe(100)
			expect(name).toBe(nil)
		end
	)
end)

describe("Friend Boost's tip", function()
	it("comes on layer 2, once nothing else has gone on for a while", function()
		local news = FriendNews.new()
		expect(FriendNews.tipDue(news, 1, true, 0)).toBe(false)
		expect(FriendNews.tipDue(news, 1, true, QUIET * 5)).toBe(false)
		expect(FriendNews.tipDue(news, 2, true, 200)).toBe(false)
		expect(FriendNews.tipDue(news, 2, true, 200 + QUIET - 1)).toBe(false)
		-- Something else came up: it waits as long again.
		expect(FriendNews.tipDue(news, 2, false, 200 + QUIET)).toBe(false)
		expect(FriendNews.tipDue(news, 2, true, 201 + QUIET)).toBe(false)
		expect(FriendNews.tipDue(news, 2, true, 201 + 2 * QUIET)).toBe(true)
	end)

	it("never comes to a player with a friend here", function()
		local news = FriendNews.new()
		FriendNews.hear(news, 100, "Nova", 0)
		expect(FriendNews.tipDue(news, 2, true, 0)).toBe(false)
		expect(FriendNews.tipDue(news, 2, true, 1000)).toBe(false)
	end)
end)
