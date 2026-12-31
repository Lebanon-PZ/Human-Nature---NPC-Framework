local HN = require "HumanNature/HN_Core"
local Dice = require "HumanNature/HN_Dice"

local Grey = {}
HN.Grey = Grey

Grey.PERIOD_MS = 40000
Grey.OWN = 0.5
Grey.exact = false
Grey.testHook = nil

function Grey.width(rec, key, width)
    return width
end

local function entry(rec, st, key)
    local g = st.grey
    if g == nil then
        g = {}
        st.grey = g
    end
    local e = g[key]
    if e == nil then
        e = { own = 2 * Dice.for01(rec, key, "own") - 1,
              off = math.floor(Dice.for01(rec, key, "when") * Grey.PERIOD_MS), n = nil, u = 0 }
        g[key] = e
    end
    return e
end

function Grey.once(rec, st, key, width, n)
    if Grey.exact or width == nil or width == 0 then return 0 end
    if Grey.testHook ~= nil and Grey.testHook() == true then return 0 end
    local e = entry(rec, st, key)
    return (Grey.OWN * e.own + (1 - Grey.OWN) * (2 * Dice.for01(rec, key, "#" .. tostring(n)) - 1)) * Grey.width(rec, key, width)
end

function Grey.own(rec, st, key)
    if Grey.exact then return 0 end
    if Grey.testHook ~= nil and Grey.testHook() == true then return 0 end
    return entry(rec, st, key).own
end

function Grey.line(rec, st, key, width, now)
    if Grey.exact or width == nil or width == 0 then return 0 end
    if Grey.testHook ~= nil and Grey.testHook() == true then return 0 end
    local e = entry(rec, st, key)
    local n = math.floor((now + e.off) / Grey.PERIOD_MS)
    if n ~= e.n then
        e.n = n
        e.u = Grey.OWN * e.own + (1 - Grey.OWN) * (2 * Dice.for01(rec, key, n) - 1)
    end
    return e.u * Grey.width(rec, key, width)
end

function Grey.over(rec, st, key, x, width, now)
    return x > Grey.line(rec, st, key, width, now)
end

function Grey.under(rec, st, key, x, width, now)
    return x < Grey.line(rec, st, key, width, now)
end

function Grey.close(x, width)
    return width ~= nil and x >= -width and x <= width
end

return Grey
