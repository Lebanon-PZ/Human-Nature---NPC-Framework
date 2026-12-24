-- HN_Grudge.lua (v0.2.54, combat-plan.md piece 7, stage H3): they remember who hurt them.
--
-- Until now a survivor you hit flinched and forgot it. Here each person keeps, per
-- person who harmed them, how much they hold against them and since when. H4 (get away
-- or fight back) reads it; this file only remembers.
--
-- Joe's calls (2026-12-22):
--  * Accidents are forgiven: "if a zombie was right there when you swung, they let it
--    go; otherwise one hit is an attack."
--  * Grudges fade with time: "over about two weeks of game time, slower the worse the
--    wound; a really bad one never fully goes."
--  * Others who saw it remember too (knowledge from sight: only those who see you at
--    that moment; survivors do not notice each other yet, so "saw it" is "saw you do it").
--
-- How much (Grudge.harm, the one hook): the health the blow took off the part, plus a
-- weight for an open wound (a bruise adds none), a little for a blow their clothes
-- stopped (they were still swung at), more for being knocked down. One who only saw it
-- holds a share (Grudge.WITNESS). Seeing someone killed is its own, large, amount.
--
-- Fading: a grudge of strength h fades in a straight line over
--     FADE_MIN x (h / FADE_AT) minutes (at least a quarter of FADE_MIN),
-- so a middling one (FADE_AT) is gone in two weeks, a slight one sooner, a heavy one
-- later. Whatever is above Grudge.DEEP leaves a share (Grudge.KEEP) that never goes.
-- Nothing ticks: the strength now is worked out from "how strong, since when" whenever
-- it is asked. A new harm is added to what is left of the old.
--
-- An accident that happens again inside Grudge.AGAIN_MIN is not believed a second time.
--
-- Data, on the record (saved): rec.gr[who] = { h = strength when last added to,
-- at = then (game minutes), n = times, k = "struck" | "saw", what = the worst of it in
-- words, top = that harm, accAt / accN = the last accident let go and how many }.
-- "who" is the player's user name (Grudge.key), so it will carry to several players.
--
-- Mending (v0.2.68, combat-plan.md piece 14, stage G4). Joe's call (2026-12-23): a
-- grudge can be mended by deeds, for now (talking and gifts come with Interaction).
-- A deed takes a fixed amount off (Grudge.mend), kept apart from the fading as "m".
-- It never goes below nothing, and never below the share of a really bad one that
-- "never goes". A new harm starts from what is left, mending included.
-- The one deed today: you kill a zombie that was after them, where they can see you
-- (Grudge.DEED_SAVE). Treating their wound is not possible yet: you cannot tend a
-- survivor until Interaction.
--
-- The good side, fear, and what was had (v0.2.109, interaction-plan.md P3), in the same entry:
--   .pos  = { h, at, stay, n, what, top, day }  held FOR them. It fades as a grudge does, a small
--           kindness in days; stay = the share that never goes (somebody saved their life)
--   .fear = { h, at }                           how feared they are; the fastest to fade
--   .got  = { kind = { v, at } }                what was had from them lately: safety, food ...
-- Grudge.deed is the one way in for anything good. A deed first mends what is held against its
-- doer; what is left of it counts for them, by how trusting the one who holds it is
-- (Grudge.taking). Small things count only so much a day (Grudge.DEEDS[kind].day).
-- What it all comes to (trust, love, fear, need) is HN_Bond's.
--
-- Call rates: Grudge.add / accident once per hit, per person told. level / describe on
-- demand ("Show them", tests, and later H4's choice). Nothing per frame or per second.

local HN = require "HumanNature/HN_Core"
local Health = require "HumanNature/HN_Health"
local Traits = require "HumanNature/HN_Traits"

local Grudge = {}
HN.Grudge = Grudge

Grudge.FADE_MIN = 14 * 24 * 60 -- two weeks of game time, in game minutes
Grudge.FADE_AT = 20            -- a grudge this strong takes FADE_MIN to fade
Grudge.DEEP = 40               -- above this, some of it never goes
Grudge.KEEP = 0.5              -- the share of what is above DEEP that stays for good
Grudge.WITNESS = 0.5           -- one who saw it holds this share of the harm
Grudge.STOPPED = 3             -- a blow their clothes stopped
Grudge.DOWN = 5                -- being knocked down by it
Grudge.KILL = 60               -- seeing you kill someone
Grudge.WOUND = { br = 0, sc = 5, cu = 10, dw = 25, bt = 30 }
Grudge.ACCIDENT_R = 2          -- "a zombie was right there": within this many tiles of the one hit
Grudge.AGAIN_MIN = 60          -- a second "accident" inside this long is not believed
Grudge.MIN = 1                 -- below this it is gone
Grudge.DEED_SAVE = 10          -- (v0.2.68) taken off for killing a zombie that was after them

-- (v0.2.109) What counts for somebody. v: how much; stay: the share that never goes; day: the
-- most of it in one game day; need, needV: what they had by it; words: the reason, for whoever
-- did it. The last four are for the stages that build them (P5, P6, dialogue).
Grudge.DEEDS = {
    saved = { v = 15, stay = 0.3, need = "safety", needV = 12, words = "killed a zombie that was after them" },
    beside = { v = 2, day = 6, need = "safety", needV = 2, words = "fought beside them" },
    time = { v = 1, day = 4, words = "good company" }, -- (an hour)
    word = { v = 1, day = 2, words = "a kind word" },
    treated = { v = 12, stay = 0.1, need = "care", needV = 12, words = "treated their wound" },
    gift = { v = 4, need = "food", needV = 6, words = "gave them something they needed" },
    trade = { v = 2, day = 6, words = "a fair trade" },
    promise = { v = 6, words = "kept their word" },
    news = { v = 3, day = 6, words = "told them the truth" }, -- (v0.2.118, HN_Word)
    told = { v = 3, words = "well spoken of" }, -- (v0.2.116: hearsay, HN_Chat, which caps it)
}
Grudge.FEAR_MIN = 4 * 24 * 60  -- fear this strong (FADE_AT) takes four days to fade, never under one
Grudge.GOT_MIN = 3 * 24 * 60   -- what was had counts for three days, less each day
Grudge.LEAST = 0.05            -- below this a good thing or a fear is gone

function Grudge.now() return Health.now() end

-- Who a player is to them. The hook for several players.
function Grudge.key(player)
    local name = nil
    pcall(function() name = player:getUsername() end)
    if name == nil or name == "" then return "player" end
    return tostring(name)
end

-- How much one blow is held against the one who struck it. The hook for traits.
-- w = the wound ("br", "sc", "cu", "dw", "bt") or nil when their clothes stopped it.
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

-- How much they hold against "who" right now (0 = nothing).
function Grudge.level(rec, who, now)
    local g = rec.gr ~= nil and rec.gr[who] or nil
    if g == nil or (g.h or 0) <= 0 then return 0 end
    now = now or Grudge.now()
    local keep = floorOf(g.h)
    local f = 1 - (now - g.at) / spanOf(g.h)
    if f < 0 then f = 0 end
    if f > 1 then f = 1 end
    local v = keep + (g.h - keep) * f - (g.m or 0) -- (v0.2.68: less what deeds have mended)
    if v < keep then v = keep end
    if v < Grudge.MIN then return 0 end
    return v
end

-- (v0.2.68) A deed of yours takes this much off. Returns what is left, and how much
-- really came off (0 when nothing was held, or only what never goes is left).
function Grudge.mend(rec, who, amount, now)
    local g = rec.gr ~= nil and rec.gr[who] or nil
    if g == nil then return 0, 0 end
    now = now or Grudge.now()
    local before = Grudge.level(rec, who, now)
    if before <= 0 then return 0, 0 end
    g.m = (g.m or 0) + amount
    if amount >= 2 then g.mn = (g.mn or 0) + 1 end -- (deeds, not every hour spent near)
    local after = Grudge.level(rec, who, now)
    return after, before - after
end
function Grudge.holds(rec, who, now) return Grudge.level(rec, who, now) > 0 end

-- Minutes until it is gone, or nil when part of it never goes (or nothing is held).
function Grudge.goneIn(rec, who, now)
    local g = rec.gr ~= nil and rec.gr[who] or nil
    if g == nil or Grudge.level(rec, who, now) <= 0 then return nil end
    if floorOf(g.h) >= Grudge.MIN then return nil end
    now = now or Grudge.now()
    -- the straight line reaches Grudge.MIN a little before its end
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

-- Hold this harm against "who". how = { k = "struck" | "saw", what = words }.
-- Returns the strength after.
function Grudge.add(rec, who, harm, now, how)
    now = now or Grudge.now()
    local left = Grudge.level(rec, who, now)
    local g = entry(rec, who, now)
    g.h = left + harm
    g.at = now
    g.m = nil -- (what was mended is already in "left")
    g.n = (g.n or 0) + 1
    how = how or {}
    if left <= 0 then g.top = nil end -- (v0.2.109: the old one is over: this is the reason now)
    if g.k ~= "struck" then g.k = how.k or g.k or "struck" end
    if harm >= (g.top or 0) then
        g.top = harm
        g.what = how.what
    end
    return g.h
end

---------------------------------------------------------------------------
-- (v0.2.109) The good side, fear, and what was had
---------------------------------------------------------------------------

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

-- How readily good deeds count with them: half for the least trusting, half as much again for
-- the most. The hook for traits.
function Grudge.taking(rec) return 0.5 + Traits.personality(rec, "trust") / 100 end

-- "who" did something for them, and they know it. more (optional): { v = instead of the kind's
-- own, need, needV, words }. Returns how much now counts for them more, and how much it mended.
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
    if d.day ~= nil then -- (so much a day and no more)
        local today = math.floor(now / 1440)
        if p.day == nil or p.day.n ~= today then p.day = { n = today } end
        v = math.min(v, d.day - (p.day[kind] or 0))
        if v <= 0 then return 0, 0 end
        p.day[kind] = (p.day[kind] or 0) + v
    end
    -- first it mends (a saved life takes DEED_SAVE off a grudge, anything else its own worth)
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

-- "who" frightened them: by their nerve (the steady half as much, the shaky half as much again).
function Grudge.scare(rec, who, amount, now)
    if amount <= 0 or Traits.has(rec, "base:desensitized") then return 0 end
    now = now or Grudge.now()
    local g = entry(rec, who, now)
    local h = g.fear ~= nil and left(g.fear, now, Grudge.FEAR_MIN, 0.25) or 0
    g.fear = { h = h + amount * (1.5 - Traits.personality(rec, "nerve") / 100), at = now }
    return g.fear.h
end

-- A zombie was right there: do they let it go? True when they do (and it is noted);
-- false when it has happened too lately to be believed again.
function Grudge.accident(rec, who, now)
    now = now or Grudge.now()
    local g = entry(rec, who, now)
    if g.accAt ~= nil and now - g.accAt < Grudge.AGAIN_MIN then return false end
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

-- Lines for "Show them". me = the key that is "you" (the one looking).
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
