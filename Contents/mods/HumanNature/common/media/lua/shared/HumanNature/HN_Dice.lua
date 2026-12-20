-- Human Nature: seeded dice (v0.1.105). A roll worked out from words, not from the
-- game's random numbers, so the same survivor rolls the same way after a reload.
--
--   Dice.roll01("seed text")            -> a number from 0 up to (not including) 1
--   Dice.for01(rec, "what", n)          -> the same, seeded by the survivor's id, what the
--                                          roll is for, and a number (a day, a try ...)
--   Dice.next01(rec, "what")            -> the next roll in this survivor's own row for
--                                          "what": 1st, 2nd, 3rd ... The place in the row
--                                          is kept in the record, so it carries over saves.
--   Dice.range(lo, hi, roll), Dice.chance(p, roll): a whole number lo..hi, or true with
--                                          chance p (0 to 1), from a roll.
--
-- How: the text is turned into two numbers (one pass over its letters, two different
-- multipliers, each kept under a prime just below 2^26 so every product stays exact
-- in Lua's numbers). Each is then squared-and-added a few times, which mixes them
-- (squaring is not a straight line, so "day 4" and "day 5" land far apart), and the
-- two are put together into one number between 0 and 1.
-- Every % goes through HN.mod (Kahlua's % differs for negatives; KAHLUA-LUA51.md).
--
-- Call rate: on demand only. A roll is a loop over the seed's letters plus 8 small
-- sums; it makes one string (the seed). Not for use every frame.

local HN = require "HumanNature/HN_Core"

local Dice = {}
HN.Dice = Dice

local P1, P2 = 67108859, 67108837 -- primes under 2^26: x * x stays under 2^53
local byte = string.byte
local mod = HN.mod

local function lane(s, mult, p, add)
    local h = #s
    for i = 1, #s do h = mod(h * mult + byte(s, i), p) end
    for _ = 1, 4 do h = mod(h * h + add, p) end
    return h
end

function Dice.roll01(seed)
    local s = tostring(seed)
    local a = lane(s, 263, P1, 40961)
    local b = lane(s, 307, P2, 28657)
    return (a * P2 + b) / (P1 * P2)
end

function Dice.for01(rec, what, n)
    local id = "?"
    if rec ~= nil and rec.id ~= nil then id = tostring(rec.id) end
    return Dice.roll01(id .. "|" .. tostring(what) .. "|" .. tostring(n or 0))
end

-- The next roll in this survivor's row for "what". rec.dice is saved with the record.
function Dice.next01(rec, what)
    if rec.dice == nil then rec.dice = {} end
    local n = (rec.dice[what] or 0) + 1
    rec.dice[what] = n
    return Dice.for01(rec, what, n)
end

function Dice.range(lo, hi, roll)
    local v = lo + math.floor(roll * (hi - lo + 1))
    if v > hi then v = hi end
    return v
end

function Dice.chance(p, roll)
    return roll < p
end

return Dice
