local HN = require "HumanNature/HN_Core"

local Dice = {}
HN.Dice = Dice

local P1, P2 = 67108859, 67108837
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
