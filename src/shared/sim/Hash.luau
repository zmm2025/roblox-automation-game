--!strict
-- Order-sensitive 32-bit integer hash (MurmurHash3). The server and clients compare these to check their simulations
-- agree, so a result must never depend on the platform.

local Hash = {}

-- 32-bit multiply, wrapping. A plain `a * b` loses low bits once the product passes 2^53.
local function imul(a: number, b: number): number
	local high = bit32.rshift(a, 16)
	local low = bit32.band(a, 0xFFFF)
	return bit32.bor(low * b + bit32.lshift(bit32.band(high * b, 0xFFFF), 16))
end

-- Folds one integer into a running hash. Negative integers count as their 32-bit two's complement.
function Hash.mix(hash: number, value: number): number
	local k = imul(bit32.bor(value), 0xCC9E2D51)
	k = imul(bit32.lrotate(k, 15), 0x1B873593)
	return bit32.bor(bit32.lrotate(bit32.bxor(hash, k), 13) * 5 + 0xE6546B64)
end

-- Finishes a running hash made of `count` mixed values.
function Hash.finish(hash: number, count: number): number
	hash = bit32.bxor(hash, count * 4)
	hash = imul(bit32.bxor(hash, bit32.rshift(hash, 16)), 0x85EBCA6B)
	hash = imul(bit32.bxor(hash, bit32.rshift(hash, 13)), 0xC2B2AE35)
	return bit32.bxor(hash, bit32.rshift(hash, 16))
end

-- Hashes a list of integers.
function Hash.list(values: { number }, seed: number?): number
	local hash = seed or 0
	for _, value in values do
		hash = Hash.mix(hash, value)
	end
	return Hash.finish(hash, #values)
end

return Hash
