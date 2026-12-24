--!strict
-- Random numbers that a player can't work out, however many of the earlier ones they know. Whatever is rolled on the server
-- and matters to a player comes from here.
--
-- math.random is no good for that. It is a PCG32, whose next numbers all follow from a few of the last ones. These are
-- SHA-256 hashes of a counter and a secret that never leaves the server.

local EncodingService = game:GetService("EncodingService")
local HttpService = game:GetService("HttpService")

-- 122 random bits each. One would do. Nothing else that comes from GenerateGUID may be sent to a client.
local SECRET_PARTS = 4
-- The bytes in a hash, and in a number.
local HASH_BYTES, NUMBER_BYTES = 32, 4

local Fresh = {}

local secret = ""
for _ = 1, SECRET_PARTS do
	secret ..= HttpService:GenerateGUID(false)
end

local block = ""
local blocks = 0
local at = HASH_BYTES

-- A whole number from 0 to 2^32 - 1.
function Fresh.number(): number
	if at >= HASH_BYTES then
		blocks += 1
		block = EncodingService:ComputeStringHash(`{blocks} {secret}`, Enum.HashAlgorithm.Sha256)
		at = 0
	end
	local number = string.unpack("<I4", block, at + 1)
	at += NUMBER_BYTES
	return number
end

return Fresh
