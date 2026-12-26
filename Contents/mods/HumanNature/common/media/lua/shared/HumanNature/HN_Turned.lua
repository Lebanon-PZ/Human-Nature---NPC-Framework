-- HN_Turned.lua (people-plan.md 2): a friend who gets up again is known by face.
--
-- WHO. Store "turned", a list: the entry HN_Missed keeps of somebody dead ({ id, n, f, x, y, z, at, skin,
-- hh, t = who knew the name, seen }) with o = the game's number of what they wear, yes = your key, when
-- you had promised them that they would not get up, and faces = { [survivor] = true: has seen them }.
-- Written when the game sets their corpse to rise (RT.onCorpse) and when HN_Trace makes somebody who
-- died bitten far away: they are on their feet already.
-- WHICH ZOMBIE. The corpse is given a note (ModData HNTurned = id). The game hands it on to the zombie that
-- gets up, saves it with that zombie, and wipes it when it uses the zombie again: the note is the proof.
-- (The number of the clothes is not: it is not saved, and 500 others may wear the same.) Only somebody
-- HN_Trace has put on their feet (walk = true) has no note at first: they are known by their clothes, near
-- where they were put (Turned.R), and get the note then.
-- SEEN by somebody who knew them: a shock, a word, the name; they know now, and wait no longer. The close
-- ones cannot bring themselves to strike for a moment (Turned.hold: what they felt, against their nerve).
-- The hard ones can. Whoever is bitten or hurt defends themselves as ever.
-- PUT DOWN: whoever did it, you too. Those who loved them and see it thank them for it, or cannot look at
-- them: by their nature, and by whether it had been asked for. They lie there again, for whoever comes.
--
-- Hooks: none. All numbers are Joe's to change.
-- Call rate: "turned.look" every 2 game seconds, once for all: one compare while nobody of ours has
-- turned. Else one read (has it a note?) for each zombie within Turned.NEAR tiles of you, and
-- for the one that is theirs a distance and a sight check for each survivor near it.
--
-- Game calls (javap, 42.23): IsoZombie.getPersistentOutfitID, getModData, hasModData, isDead,
-- getAttackedBy; IsoGameCharacter.CanSee; IsoDeadBody.getModData; the events OnZombieDead and
-- OnDeadBodySpawn (HN_Runtime's).

local HN = require "HumanNature/HN_Core"
require "HumanNature/HN_Sched"
local Store = require "HumanNature/HN_Store"
local Places = require "HumanNature/HN_Places"
local Traits = require "HumanNature/HN_Traits"
local Fight = require "HumanNature/HN_Fight"
local Flee = require "HumanNature/HN_Flee"
local Goals = require "HumanNature/HN_Goals"
local Grudge = require "HumanNature/HN_Grudge"
local Meet = require "HumanNature/HN_Meet"
local Bond = require "HumanNature/HN_Bond"
local Mood = require "HumanNature/HN_Mood"
local Missed = require "HumanNature/HN_Missed"
require "HumanNature/HN_Bitten"
require "HumanNature/HN_Gun"

local Turned = {}
HN.Turned = Turned

Turned.ON = true
Turned.MOST, Turned.LONG = 40, 40 -- kept, and for how many days
Turned.NEAR = 45              -- tiles from you: zombies are looked at
Turned.R = 60                 -- tiles: known by the clothes alone, this near to where HN_Trace put it
Turned.KEPT = 15              -- tiles: their body is gone before it got up, with you this near: you saw to it
Turned.SEE_R = 14             -- tiles: a face is known
Turned.SHOCK, Turned.PITY = 55, 20 -- strain: somebody close; somebody they knew
Turned.HOLD = { 1500, 12000 } -- ms they cannot strike, from and to
Turned.THANKS = 5             -- for whoever put them down: from here they thank you
Turned.ASKED = 22             -- ... the dead one had asked for it
Turned.CANT = 7               -- held against whoever did it, at most about so much
Turned.NEVER = 40 * 1440      -- "they have seen somebody turn": so long it weighs (HN_Bitten)
Turned.last = nil             -- for tests: { id, what, who }
Turned.found = {}             -- id -> the zombie, as last seen
Turned.count = { risen = 0, faces = 0, down = 0 }

local floor, max, min, sqrt = math.floor, math.max, math.min, math.sqrt
local function name(rec) return Store.fullName(rec) end
local function pe(rec, k) return Traits.personality(rec, k) end
local function did(rec, what, who, text)
    Turned.last = { id = rec.id, what = what, who = who }
    HN.log(name(rec) .. " " .. text)
end

function Turned.list() local t = Store.houses("turned") if t.list == nil then t.list = {} end return t.list end
function Turned.add(e)
    if e == nil or e.o == nil then return nil end
    local l = Turned.list()
    for i = 1, #l do if l[i].id == e.id then return l[i] end end
    e.at, e.faces, e.up = Places.now(), {}, true
    l[#l + 1] = e
    while #l > Turned.MOST do table.remove(l, 1) end
    Turned.count.risen = Turned.count.risen + 1
    HN.log(e.n .. " is one of the dead now")
    return e
end
function Turned.drop(e)
    local l = Turned.list()
    for i = #l, 1, -1 do if l[i] == e then table.remove(l, i) end end
    Turned.found[e.id] = nil
end

-- Is this zombie one of them? The entry, or nil.
function Turned.who(z)
    local l = Turned.list()
    if #l == 0 or z == nil then return nil end
    local note = z:hasModData() and z:getModData().HNTurned or nil
    if note ~= nil then
        for i = 1, #l do if l[i].id == note then l[i].out = true return l[i] end end
        return nil
    end
    local k = nil
    for i = 1, #l do
        local e = l[i]
        if e.walk and not e.out and HN.dist2(z:getX(), z:getY(), e.x, e.y) <= Turned.R * Turned.R then
            k = k or HN.RT.outfitKey(z:getPersistentOutfitID())
            if k == nil then return nil end
            if e.o == k then
                z:getModData().HNTurned = e.id
                e.out = true
                return e
            end
        end
    end
    return nil
end
-- Their body is gone, and nobody got up: buried, burned, or carried off in time. Whoever promised it and
-- was there has kept their word.
function Turned.quiet(id)
    local l = Turned.list()
    for i = 1, #l do
        local e = l[i]
        if e.id == id and not e.out and not e.rest then
            e.rest = true -- (kept on the list: should they get up after all, they are known)
            local p = getSpecificPlayer(0)
            if e.yes == nil or p == nil or Grudge.key(p) ~= e.yes or HN.dist2(p:getX(), p:getY(), e.x, e.y) > Turned.KEPT * Turned.KEPT then return false end
            local n = 0
            for rid, body in pairs(HN.RT.bodies) do
                local rec = Store.get(rid)
                if rec ~= nil and Missed.close(rec, id, e.hh) and HN.dist2(body:getX(), body:getY(), e.x, e.y) <= Turned.NEAR * Turned.NEAR then
                    Grudge.deed(rec, e.yes, "promise", nil, { words = "kept the promise to " .. e.n })
                    did(rec, "kept", id, "knows that you kept your word to " .. e.n)
                    n = n + 1
                end
            end
            return n > 0
        end
    end
    return false
end

-- They see who that is.
function Turned.face(rec, st, e, z, now)
    e.faces[rec.id] = true
    Turned.count.faces = Turned.count.faces + 1
    local close = Missed.close(rec, e.id, e.hh)
    rec.sawTurn = Places.now()
    Mood.strain(rec, close and Turned.SHOCK or Turned.PITY)
    if close then
        local v = 0.35 + Bond.love(rec, e.id) / 40 + (50 - pe(rec, "nerve")) / 80
        local ms = Turned.HOLD[1] + (Turned.HOLD[2] - Turned.HOLD[1]) * max(0, min(1, v))
        if pe(rec, "nerve") >= 75 and pe(rec, "kindness") < 50 then ms = 0 end -- (so that nobody else has to)
        if ms > 0 then st.cant = { z = z, till = now + ms } end
    end
    Missed.say(rec, close and "turned.face" or "turned.knew", { missing = close and e.f or e.n })
    did(rec, "face", e.id, "sees what has become of " .. e.n)
    if not Missed.knows(rec, e.id, e.n) or rec.with ~= nil and rec.with[e.id] ~= nil then Missed.learn(rec, { id = e.id, n = e.n, f = e.f, x = floor(z:getX()), y = floor(z:getY()), z = floor(z:getZ()), up = true }) end
end

-- The "turned.look" job.
function Turned.look(now)
    if not Turned.ON or not Store.ready() then return end
    local l = Turned.list()
    if #l == 0 then return end
    local p = getSpecificPlayer(0)
    if p == nil then return end
    local px, py, key = p:getX(), p:getY(), Grudge.key(p)
    for k in pairs(Turned.found) do Turned.found[k] = nil end
    local list = getCell():getZombieList()
    for i = 0, list:size() - 1 do
        local z = list:get(i)
        if z ~= nil and HN.dist2(px, py, z:getX(), z:getY()) <= Turned.NEAR * Turned.NEAR and not z:isDead() and not HN.Body.isNpcBody(z) then
            local e = Turned.who(z)
            if e ~= nil then
                Turned.found[e.id] = z
                e.x, e.y, e.z = floor(z:getX()), floor(z:getY()), floor(z:getZ())
                for id, body in pairs(HN.RT.bodies) do
                    local rec, st = Store.get(id), HN.RT.walk[id]
                    if rec ~= nil and st ~= nil and not e.faces[id] and not st.asleep and HN.dist2(body:getX(), body:getY(), z:getX(), z:getY()) <= Turned.SEE_R * Turned.SEE_R
                        and Missed.knew(rec, e) and body:CanSee(z) == true then HN.tryOnce("turned.face", Turned.face, rec, st, e, z, now) end
                end
                if e.t ~= nil and e.t[key] and Missed.book(key).dead[e.id] == nil and HN.dist2(px, py, z:getX(), z:getY()) <= Turned.SEE_R * Turned.SEE_R then
                    local sq = z:getCurrentSquare()
                    if sq ~= nil and sq:isCanSee(0) then Missed.youSaw(e.id, e) end
                end
            end
        end
    end
end
-- For the name tag: the turned one you point at. fits: fn(zombie) -> is the mouse on it?
function Turned.near(px, py, pz, key, r, fits)
    local l = Turned.list()
    for i = 1, #l do
        local e = l[i]
        local z = Turned.found[e.id]
        if z ~= nil and e.t ~= nil and e.t[key] and not z:isDead() and floor(z:getZ()) == pz and HN.dist2(px, py, z:getX(), z:getY()) <= r * r and fits(z) then return z, e.n, e.id end
    end
    return nil
end

-- They cannot strike this one yet: a shove to keep it off is all. (That it is after them they know very
-- well, and they back away or run from it as from any other: HN_Flee.)
function Turned.cant(st, z)
    local c = st ~= nil and st.cant or nil
    if c == nil then return false end
    if HN.now() >= c.till then st.cant = nil return false end
    return c.z == z
end
local swing, finish, target = Fight.swing, Fight.finishOff, HN.Gun.target
Fight.swing = function(body, rec, st, z, led)
    if Turned.cant(st, z) then
        if HN.dist2(body:getX(), body:getY(), z:getX(), z:getY()) > Fight.START_REACH * Fight.START_REACH then return false, "cannot" end
        return Fight.shove(body, rec, st, z, led)
    end
    return swing(body, rec, st, z, led)
end
Fight.finishOff = function(body, rec, st, z, d2, now)
    if Turned.cant(st, z) then return false end
    return finish(body, rec, st, z, d2, now)
end
-- (a gun: the next one that is after them, not this one. Only while HN_Gun picks its target)
local skip = nil
local after = Fight.after
Fight.after = function(z, body, id) return z ~= skip and after(z, body, id) end
Flee.afterHook = Fight.after
HN.Gun.target = function(body, rec, st, now, h)
    if st == nil or st.cant == nil or not Turned.cant(st, st.cant.z) then return target(body, rec, st, now, h) end
    skip = st.cant.z
    local ok, z, d2 = pcall(target, body, rec, st, now, h)
    skip = nil
    if ok then return z, d2 end
    return nil
end

---------------------------------------------------------------------------
-- Put down
---------------------------------------------------------------------------

-- What somebody who loved them makes of whoever did it. who: your key or an id.
function Turned.judge(rec, e, who, asked)
    local love = Bond.love(rec, e.id)
    return (pe(rec, "nerve") - 50) * 0.3 + (pe(rec, "kindness") - 50) * 0.25 + (asked and Turned.ASKED or 0) + Bond.trust(rec, who) * 0.4 - love * 0.35 - (pe(rec, "temper") - 50) * 0.3 + 4
end
function Turned.down(z)
    if not Turned.ON or not Store.ready() or #Turned.list() == 0 then return end
    local e = Turned.who(z)
    if e == nil then return end
    Turned.count.down = Turned.count.down + 1
    local killer = z:getAttackedBy()
    local yours, kid = killer ~= nil and instanceof(killer, "IsoPlayer"), nil
    for id, b in pairs(HN.RT.bodies) do if b == killer then kid = id end end
    local who = yours and Grudge.key(killer) or kid
    local x, y, now = z:getX(), z:getY(), HN.now()
    HN.log(e.n .. " is at rest now")
    for id, body in pairs(HN.RT.bodies) do
        local rec, st = Store.get(id), HN.RT.walk[id]
        if rec ~= nil and st ~= nil and id ~= kid and not st.asleep and Missed.close(rec, e.id, e.hh) and HN.dist2(body:getX(), body:getY(), x, y) <= Turned.SEE_R * Turned.SEE_R and (e.faces[id] or body:CanSee(z) == true) then
            if not e.faces[id] then Turned.face(rec, st, e, z, now) end
            st.cant = nil
            if who ~= nil then
                local asked = yours and e.yes == who
                local v = Turned.judge(rec, e, who, asked)
                if v >= Turned.THANKS then
                    Grudge.deed(rec, who, "word", nil, { v = 6, stay = 0.4, words = "put " .. e.n .. " to rest" })
                    did(rec, "thanks", who, "is thankful that " .. e.n .. " is at rest")
                elseif v < Turned.THANKS - 10 then
                    Grudge.add(rec, who, min(Turned.CANT, 1 + (Turned.THANKS - v) * 0.2) * Bond.forgive(rec, who), nil, { k = "struck", what = "what had to be done to " .. e.n })
                    did(rec, "cant", who, "cannot look at whoever did it to " .. e.n)
                else did(rec, "quiet", who, "says nothing about " .. e.n) end
                if st.fare == nil then
                    st.fare = { id = e.id, n = e.n, f = e.f, x = floor(x), y = floor(y), z = floor(z:getZ()), at = now, word = v >= Turned.THANKS and "turned.rest" or v < Turned.THANKS - 10 and "turned.cant" or "missed.body" }
                    Goals.news(id)
                end
            end
        end
    end
    -- (they lie here now)
    Turned.drop(e)
    e.x, e.y, e.z, e.at, e.up, e.seen, e.faces, e.no = floor(x), floor(y), floor(z:getZ()), Places.now(), nil, e.faces or {}, nil, nil
    local l = Missed.fallen()
    for i = #l, 1, -1 do if l[i].id == e.id then table.remove(l, i) end end
    l[#l + 1] = e
    while #l > Missed.LIST do table.remove(l, 1) end
    if HN.Bury ~= nil then HN.tryOnce("bury.lies", HN.Bury.lies, e.id, e.n, e.skin, e.hair, e.hh, nil, x, y, e.z) end
end
Events.OnZombieDead.Add(function(z) HN.tryOnce("turned.down", Turned.down, z) end)

---------------------------------------------------------------------------
-- Getting up
---------------------------------------------------------------------------

function Turned.rises(corpse, r)
    local e = nil
    local l = Missed.fallen()
    for i = 1, #l do if l[i].id == r.id then e = l[i] end end
    if e == nil then return nil end
    corpse:getModData().HNTurned = r.id
    corpse:getModData().HNDead = r.id
    e.x, e.y, e.z = floor(r.x), floor(r.y), floor(r.z)
    local c = {}
    for k, v in pairs(e) do c[k] = v end -- (they lie there till then: that entry goes when the body does)
    return Turned.add(c)
end
function Turned.join()
    local RT, Trace = HN.RT, HN.Trace
    if RT ~= nil and not RT.__turned then
        RT.__turned = true
        local on = RT.onCorpse
        RT.onCorpse = function(corpse)
            local was = RT.risen
            on(corpse)
            if RT.risen ~= was and RT.risen ~= nil and RT.risen.corpse == corpse then HN.tryOnce("turned.rises", Turned.rises, corpse, RT.risen) end
        end
    end
    if Trace ~= nil and not Trace.__turned then
        Trace.__turned = true
        local make = Trace.MAKE.walker
        Trace.MAKE.walker = function(e)
            local ok = make(e)
            if ok and Turned.ON and e.rec ~= nil then
                local f = Missed.entry(e.rec, e.x, e.y, e.z)
                f.walk = true
                HN.tryOnce("turned.walker", Turned.add, f)
            end
            return ok
        end
    end
end
Events.OnGameStart.Add(function() Turned.found, Turned.last = {}, nil HN.tryOnce("turned.join", Turned.join) end)

function Turned.tidy()
    if not Store.ready() then return end
    local l, now = Turned.list(), Places.now()
    for i = #l, 1, -1 do if now - l[i].at > Turned.LONG * 1440 then table.remove(l, i) end end
    for _, rec in pairs(Store.records()) do if rec.sawTurn ~= nil and now - rec.sawTurn > Turned.NEVER then rec.sawTurn = nil end end
end

HN.Sched:add({ name = "turned.look", every = 2000, clock = "game", perNpc = false, fn = Turned.look, minRealMs = 250, why = "somebody sees a friend among the dead; one compare while nobody of ours has turned" })
HN.Sched:onClock("day", "turned.day", function() Turned.tidy() end, false)

return Turned
