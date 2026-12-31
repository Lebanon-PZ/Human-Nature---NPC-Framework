local HN = require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
local Store = require "HumanNature/HN_Store"
local Traits = require "HumanNature/HN_Traits"
local Grudge = require "HumanNature/HN_Grudge"
local Group = require "HumanNature/HN_Group"
local Envoy = require "HumanNature/HN_Envoy"
local War = require "HumanNature/HN_War"
local Visit = require "HumanNature/HN_Visit"
local Parley = require "HumanNature/HN_Parley"
local Thread = require "HumanNature/HN_Thread"

local Tribute = {}
HN.Tribute = Tribute

Tribute.ON = true
Tribute.SIZE = 6
Tribute.ODDS = 1.4
Tribute.KIND = 42
Tribute.WISH = { size = 3, hard = 0.4, odds = 8, pride = 0.2, line = 22 }
Tribute.AGAIN = 12 * 1440
Tribute.HALF, Tribute.LESS = 0.5, 0.25
Tribute.WHO = 5
Tribute.count = { came = 0, half = 0, less = 0 }

local function pe(r, k) return Traits.personality(r, k) end

function Tribute.think(gid, g, now)
    if not Tribute.ON or not Visit.ON or Group.youLead(gid) or g.hh == nil or Group.size(gid) < Tribute.SIZE or Envoy.busy(gid) ~= nil then return nil end
    local p = getSpecificPlayer(0)
    if p == nil or p:isDead() then return nil end
    local key = Grudge.key(p)
    local side = Group.side(key)
    if side == gid or Visit.knowsYou(gid, key) == nil or Envoy.truce(gid, side, now) ~= nil then return nil end
    local m = Visit.memo(gid, key)
    if m.calledAt ~= nil and now - m.calledAt < Visit.AGAIN or m.trib ~= nil and now - m.trib < Tribute.AGAIN then return nil end
    if #Envoy.pacts(gid, side, "promise") > 0 then return nil end
    local voice = Store.get(Group.voice(gid, now) or "")
    if voice == nil or pe(voice, "kindness") > Tribute.KIND then return nil end
    local s = Group.standing(gid, side, now)
    if s.word == "friends" or s.word == "good" or s.word == "afraid" then return nil end
    local odds = War.odds(gid, side, now)
    if odds < Tribute.ODDS then return nil end
    local W = Tribute.WISH
    local v = (Group.size(gid) - Tribute.SIZE) * W.size + (50 - pe(voice, "kindness")) * W.hard + (odds - 1) * W.odds + (pe(voice, "ambition") - 50) * W.pride
    if not Group.over(gid, "tribute", side, v - W.line, now) then return nil end
    local who = Visit.pick(gid, Tribute.WHO, key, now, "demand", 1)
    if who == nil or #who < 3 then return nil end
    local w = Visit.start(gid, "demand", key, who, { kind = "food", why = "tribute", trib = true }, now)
    if w == nil then return nil end
    m.trib = now
    Tribute.count.came = Tribute.count.came + 1
    if HN.proof ~= nil then HN.proof("tribute", who[1], #who .. " of them are on their way") end
    return "tribute"
end
table.insert(Envoy.thinkers, 1, Tribute.think)

function Tribute.answer(m, word, rec, settled, refused, now)
    local gid, side = m.from, Group.side(m.to)
    if word == "pay" then
        settled()
        m.loot = Tribute.HALF
        Tribute.count.half = Tribute.count.half + 1
    elseif word == "less" then
        local L = Parley.LESS
        if Group.over(gid, "tribute.less", side, L.base + (pe(rec, "kindness") - 50) * L.kind + math.min(15, Group.standing(gid, side, now).like), now) then
            settled()
            m.loot = Tribute.LESS
            Tribute.count.less = Tribute.count.less + 1
        else refused(0) end
    end
end

function Tribute.worth(e)
    if e == nil then return 0 end
    return HN.Value ~= nil and HN.tryOnce("tribute.worth", HN.Value.of, e.t) or 1
end
function Tribute.most(w, shelves)
    local n = 0
    for i = 1, #shelves do n = n + shelves[i]:getItems():size() end
    return math.floor(n * (w.loot or 0) + 0.5)
end

local function matter(c) return Parley.matter(c) end
Thread.facts["envoy.tribute"] = function(c) local m = matter(c) return m ~= nil and m.k == "demand" and m.d.trib == true end
Thread.facts["tribute.half"] = function(c) local m = matter(c) return m ~= nil and m.loot == Tribute.HALF end
Thread.facts["tribute.less"] = function(c) local m = matter(c) return m ~= nil and m.loot == Tribute.LESS end

return Tribute
