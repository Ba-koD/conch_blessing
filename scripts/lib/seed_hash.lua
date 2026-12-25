-- Rolls that follow a seed: the same seed always gives the same roll, and seeds
-- close to each other give unrelated ones (murmur3's finaliser).
-- One code for both engines a mod runs on. The game's Lua 5.3 multiplies 64-bit
-- integers; REPENTOGON 2.0's LuaJIT has doubles, exact only up to 2^53, so a
-- 32-bit number times a 32-bit constant lost its low bits there: more than a
-- third of all seeds became one value and a 10% roll came up 43% of the time.
-- `multiply` never leaves 2^53. Hash seeds here, never with a product of your own
-- (tests/test_seed_hash.py looks for one).
local M = {}

local WORD, HALF = 4294967296, 65536

--- The low 32 bits of a * b, both whole and in [0, 2^32).
function M.multiply(a, b)
    local low = a % HALF
    return (low * b + ((a - low) / HALF * b % HALF) * HALF) % WORD
end
local multiply = M.multiply

--- A 32-bit number well mixed from any whole one.
function M.mix(value)
    local h = value & 0xffffffff
    h = multiply(h ~ (h >> 16), 0x85ebca6b) & 0xffffffff
    h = multiply(h ~ (h >> 13), 0xc2b2ae35) & 0xffffffff
    return h ~ (h >> 16)
end

local function whole(seed) return math.floor(tonumber(seed) or 0) end

--- A seed for RNG():SetSeed, never 0. The engine's RNG gives back its seed's
--- xorshift as the first value, which leans one way for small and for sequential
--- seeds (measured 2026-10-28 and 2026-11-24).
function M.forRng(seed)
    local h = M.mix(whole(seed))
    return h == 0 and 1 or h
end

--- A roll in [0, 1) from a seed, the item's own salt and a small count `n`.
function M.roll(seed, salt, n)
    return M.mix(whole(seed) ~ salt ~ (whole(n) * 0x9e3779b9)) / WORD
end

--- Cosmetic noise in [0, 1] for grain (i, j) of a visual, `salt` telling its uses
--- apart; i, j and salt are small. Never math.random or a game RNG.
function M.noise(seed, i, j, salt)
    local h = (seed ~ (i * 374761393) ~ (j * 668265263) ~ (salt * 2246822519)) & 0x7fffffff
    h = multiply(h ~ (h >> 13), 1274126177) & 0x7fffffff
    return (h ~ (h >> 16)) / 0x7fffffff
end

return M
