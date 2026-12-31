local HN = require "HumanNature/HN_Core"
local Health = require "HumanNature/HN_Health"
local Traits = require "HumanNature/HN_Traits"

local Grudge = {}
HN.Grudge = Grudge

Grudge.FADE_MIN = 14 * 24 * 60
Grudge.FADE_AT = 20
Grudge.DEEP = 40
Grudge.KEEP = 0.5
Grudge.WITNESS = 0.5
Grudge.STOPPED = 3
Grudge.DOWN = 5
Grudge.KILL = 60
Grudge.WOUND = { br = 0, sc = 5, cu = 10, dw = 25, bt = 30 }
Grudge.ACCIDENT_R = 2
Grudge.AGAIN_MIN = 60
Grudge.ACCIDENT_KIN_R = 4
Grudge.MIN = 1
Grudge.DEED_SAVE = 10

Grudge.DEEDS = {
    saved = { v = 15, stay = 0.3, need = "safety", needV = 12, words = "killed a zombie that was after them" },
    beside = { v = 2, day = 6, need = "safety", needV = 2, words = "fought beside them" },
    time = { v = 1, day = 4, words = "good company" },
    word = { v = 1, day = 2, words = "a kind word" },
    treated = { v = 12, stay = 0.1, need = "care", needV = 12, words = "treated their wound" },
    gift = { v = 4, need = "food", needV = 6, words = "gave them something they needed" },
    trade = { v = 2, day = 6, words = "a fair trade" },
    promise = { v = 6, words = "kept their word" },
    news = { v = 3, day = 6, words = "told them the truth" },
    told = { v = 3, words = "well spoken of" },
}
Grudge.FEAR_MIN = 4 * 24 * 60
Grudge.GOT_MIN = 3 * 24 * 60
Grudge.LEAST = 0.05

function Grudge.now() return Health.now() end

local function mine(player)
    local md = nil
    pcall(function() md = player:getModData() end)
    return md
end
function Grudge.key(player)
    local life = HN.Store ~= nil and HN.Store.ready() and HN.Store.houses("life") or nil
    if life ~= nil and life.n ~= nil then
        local md = mine(player)
        if md ~= nil then
            if md.HumanNatureKey == nil then md.HumanNatureKey = "you#" .. tostring(math.floor(life.n) + 1) end
            return md.HumanNatureKey
        end
    end
    local name = nil
    pcall(function() name = player:getUsername() end)
    if name == nil or name == "" then return "player" end
    return tostring(name)
end
function Grudge.died(player)
    local md = mine(player)
    if md == nil or md.HumanNatureDied or not HN.Store.ready() then return end
    md.HumanNatureKey, md.HumanNatureDied = Grudge.key(player), true
    local life = HN.Store.houses("life")
    life.n = (life.n or 0) + 1
end

function Grudge.harm(w, dmg, fell)
    local h = Grudge.STOPPED
    if w ~= nil then h = (dmg or 0) + (Grudge.WOUND[w] or 0) end
    if fell then h = h + Grudge.DOWN end
    return h
end

local function floorOf(h)
    if h <= Grudge.DEEP then return 0 end
    return (h - Grudge.DEEP) * Grudge.KEEP
end
local function spanOf(h)
    local s = Grudge.FADE_MIN * (h / Grudge.FADE_AT)
    if s < Grudge.FADE_MIN * 0.25 then s = Grudge.FADE_MIN * 0.25 end
    return s
end

Grudge.BURIED = 40 * 24 * 60
function Grudge.tidy(rec, now)
    if rec == nil or rec.gr == nil then return 0 end
    local old = {}
    for who, g in pairs(rec.gr) do
        if string.find(who, "^n%d+$") ~= nil and HN.Store.get(who) == nil and (rec.with == nil or rec.with[who] == nil) and (rec.kin == nil or rec.kin[who] == nil)
            and not (rec.heart ~= nil and (rec.heart.w == who or rec.heart.was == who)) and who ~= Grudge.key(getSpecificPlayer(0)) then
            local at = math.max(g.at or 0, g.accAt or 0, g.pos ~= nil and g.pos.at or 0, g.fear ~= nil and g.fear.at or 0)
            for _, e in pairs(g.got or {}) do at = math.max(at, e.at or 0) end
            if now - at > Grudge.BURIED then old[#old + 1] = who end
        end
    end
    for i = 1, #old do rec.gr[old[i]] = nil end
    return #old
end

function Grudge.level(rec, who, now)
    local g = rec.gr ~= nil and rec.gr[who] or nil
    if g == nil or (g.h or 0) <= 0 then return 0 end
    now = now or Grudge.now()
    local keep = floorOf(g.h)
    local f = 1 - (now - g.at) / spanOf(g.h)
    if f < 0 then f = 0 end
    if f > 1 then f = 1 end
    local v = keep + (g.h - keep) * f - (g.m or 0)
    if v < keep then v = keep end
    if v < Grudge.MIN then return 0 end
    return v
end

function Grudge.mend(rec, who, amount, now)
    local g = rec.gr ~= nil and rec.gr[who] or nil
    if g == nil then return 0, 0 end
    now = now or Grudge.now()
    local before = Grudge.level(rec, who, now)
    if before <= 0 then return 0, 0 end
    g.m = (g.m or 0) + amount
    if amount >= 2 then g.mn = (g.mn or 0) + 1 end
    local after = Grudge.level(rec, who, now)
    return after, before - after
end
function Grudge.holds(rec, who, now) return Grudge.level(rec, who, now) > 0 end

function Grudge.goneIn(rec, who, now)
    local g = rec.gr ~= nil and rec.gr[who] or nil
    if g == nil or Grudge.level(rec, who, now) <= 0 then return nil end
    if floorOf(g.h) >= Grudge.MIN then return nil end
    now = now or Grudge.now()
    local left = spanOf(g.h) * (1 - Grudge.MIN / g.h) - (now - g.at)
    if left < 0 then left = 0 end
    return left
end

local function entry(rec, who, now)
    rec.gr = rec.gr or {}
    local g = rec.gr[who]
    if g == nil then
        g = { h = 0, at = now, n = 0 }
        rec.gr[who] = g
    end
    return g
end

function Grudge.add(rec, who, harm, now, how)
    now = now or Grudge.now()
    local left = Grudge.level(rec, who, now)
    local g = entry(rec, who, now)
    g.h = left + harm
    g.at = now
    g.m = nil
    g.n = (g.n or 0) + 1
    how = how or {}
    if left <= 0 then g.top = nil end
    if g.k ~= "struck" then g.k = how.k or g.k or "struck" end
    if harm >= (g.top or 0) then
        g.top = harm
        g.what = how.what
    end
    return g.h
end

local function left(s, now, fade, least)
    if s == nil or (s.h or 0) <= 0 then return 0 end
    local span = math.max(fade * least, fade * s.h / Grudge.FADE_AT)
    local f = 1 - (now - s.at) / span
    if f < 0 then f = 0 elseif f > 1 then f = 1 end
    local keep = math.min(s.stay or 0, s.h)
    local v = keep + (s.h - keep) * f
    if v < Grudge.LEAST then return 0 end
    return v
end

function Grudge.goodLevel(rec, who, now)
    local g = rec.gr ~= nil and rec.gr[who] or nil
    if g == nil or g.pos == nil then return 0 end
    return left(g.pos, now or Grudge.now(), Grudge.FADE_MIN, 0.25)
end
function Grudge.fearLevel(rec, who, now)
    local g = rec.gr ~= nil and rec.gr[who] or nil
    if g == nil or g.fear == nil then return 0 end
    return left(g.fear, now or Grudge.now(), Grudge.FEAR_MIN, 0.25)
end
function Grudge.gotLevel(rec, who, kind, now)
    local g = rec.gr ~= nil and rec.gr[who] or nil
    local t = g ~= nil and g.got ~= nil and g.got[kind] or nil
    if t == nil then return 0 end
    local f = 1 - ((now or Grudge.now()) - t.at) / Grudge.GOT_MIN
    if f <= 0 then return 0 end
    return t.v * math.min(1, f)
end

function Grudge.taking(rec) return 0.5 + Traits.personality(rec, "trust") / 100 end

function Grudge.deed(rec, who, kind, now, more)
    local d = Grudge.DEEDS[kind]
    if d == nil then return 0, 0 end
    now = now or Grudge.now()
    more = more or {}
    local v = more.v or d.v
    if v <= 0 then return 0, 0 end
    local g = entry(rec, who, now)
    if g.pos == nil then g.pos = { h = 0, at = now, stay = 0, n = 0 } end
    local p = g.pos
    if d.day ~= nil then
        local today = math.floor(now / 1440)
        if p.day == nil or p.day.n ~= today then p.day = { n = today } end
        v = math.min(v, d.day - (p.day[kind] or 0))
        if v <= 0 then return 0, 0 end
        p.day[kind] = (p.day[kind] or 0) + v
    end
    local mends = kind == "saved" and Grudge.DEED_SAVE or v
    local _, off = Grudge.mend(rec, who, mends, now)
    local got = v * (1 - off / mends) * Grudge.taking(rec)
    if got > 0 then
        local h = left(p, now, Grudge.FADE_MIN, 0.25)
        p.h, p.at = h + got, now
        p.stay = (p.stay or 0) + got * (d.stay or 0)
        p.n = (p.n or 0) + 1
        local words = more.words or d.words
        if words ~= nil and got >= (p.top or 0) then p.top, p.what = got, words end
    end
    local need, needV = more.need or d.need, more.needV or d.needV
    if need ~= nil and needV ~= nil then
        g.got = g.got or {}
        g.got[need] = { v = Grudge.gotLevel(rec, who, need, now) + needV, at = now }
    end
    return got, off
end

function Grudge.scare(rec, who, amount, now)
    if amount <= 0 or Traits.has(rec, "base:desensitized") then return 0 end
    now = now or Grudge.now()
    local g = entry(rec, who, now)
    local h = g.fear ~= nil and left(g.fear, now, Grudge.FEAR_MIN, 0.25) or 0
    g.fear = { h = h + amount * (1.5 - Traits.personality(rec, "nerve") / 100), at = now }
    return g.fear.h
end

function Grudge.accident(rec, who, now, kin)
    now = now or Grudge.now()
    local g = entry(rec, who, now)
    if not kin and g.accAt ~= nil and now - g.accAt < Grudge.AGAIN_MIN then return false end
    g.accAt = now
    g.accN = (g.accN or 0) + 1
    return true
end

local function ago(mins)
    if mins < 1 then return "just now" end
    if mins < 60 then return HN.round(mins) .. " min ago" end
    if mins < 48 * 60 then return HN.round(mins / 60) .. " h ago" end
    return HN.round(mins / 1440) .. " days ago"
end
function Grudge.word(v)
    if v < 10 then return "a little" end
    if v < 25 then return "somewhat" end
    if v < 50 then return "a good deal" end
    return "deeply"
end

function Grudge.describe(rec, me, now)
    local out = {}
    if rec.gr == nil then return out end
    now = now or Grudge.now()
    for who, g in pairs(rec.gr) do
        local whom = who == me and "you" or who
        local v = Grudge.level(rec, who, now)
        if v > 0 then
            local how = g.k == "saw" and ("saw " .. whom .. " do it: ") or g.k == "told" and ("only heard of it: ") or (whom .. " did it to them: ")
            local line = "Holds it against " .. whom .. ": " .. Grudge.word(v) .. " (" .. HN.round(v) .. "; " .. how ..
                tostring(g.what or "a blow") .. ", " .. ago(now - g.at) .. ((g.n or 1) > 1 and ("; " .. g.n .. " times") or "") .. ")"
            local left = Grudge.goneIn(rec, who, now)
            if (g.mn or 0) > 0 then line = line .. ". Mended by " .. g.mn .. " deed" .. (g.mn > 1 and "s" or "") .. " of yours" end
            if left == nil then line = line .. ". Some of it will never go"
            elseif left < 48 * 60 then line = line .. ". Gone in about " .. math.max(1, HN.round(left / 60)) .. " h"
            else line = line .. ". Gone in about " .. HN.round(left / 1440) .. " days" end
            out[#out + 1] = line
        elseif g.accAt ~= nil and now - g.accAt < Grudge.FADE_MIN then
            out[#out + 1] = "Let it go as an accident when " .. whom .. " hit them with a zombie right there (" .. ago(now - g.accAt) .. ")"
        end
    end
    return out
end

return Grudge
