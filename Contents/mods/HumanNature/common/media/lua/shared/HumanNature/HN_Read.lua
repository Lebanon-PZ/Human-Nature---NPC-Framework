-- HN_Read.lua (tactics-plan.md stage T8): seeing what the other side is up to, and answering it.
--
-- Nobody knows a plan. They see this one move and that one shoot, and after a moment it looks like
-- something. Each reads for themselves, from what they have seen (Read.look); a sign adds up, and it can be
-- wrong. It goes faster for whoever is the lookout (HN_Role), for the careful, and for somebody it has been
-- done to before (rec.lived, saved). Then they shout it, and the friends who hear it do their part a moment
-- later (HN_Order.reach, delay): longer for the frightened and for those who are new to each other. What
-- nobody sees, nobody answers.
--
--   going round     one of them well out to a side, or behind   the nearest one or two turn on that one;
--                                                               the others look for cover from both
--   closing in      some of them on three sides                 out through the thinnest side, together
--   a rush          two or more with hand weapons, running      everybody takes the nearest of those
--   pinned down     bullets, and nothing gained                 enough of them: somebody goes round, at
--                                                               once; two or one: is it worth it at all?
--   shots, unseen   a bullet from nobody knows where            behind something, away from where they
--                                                               think it came from (that is a guess, and off)
--   an ambush       shots from two places, out of nothing       out of it, all one way, at a run; the
--                                                               shaky stand rooted a moment first
--
-- Both sides read by the same rules, so what one does about it the other can read in its turn.
-- You are read by where you are seen, and by nothing else. With people of yours beside you, you hear
-- what they shout.
-- Not here yet: being drawn on (nobody chases, so far), zombies brought down on them, a night raid.
--
-- For the session: st.rd = { at, ev = { [kind] = 0 to 1 }, pos = { [id] = { x, y, at } } }, st.readDo =
-- { k, at, ... } what they heard and will do, st.breakOut = { x, y, z, till }. All numbers are Joe's to change.
--
-- Call rate: once a second for each who fights a person: a few sums for each enemy in sight. A shout:
-- once, over the friends about. Nobody fighting: nothing. A shot that comes close to somebody who is in
-- no fight: once.
--
-- Game calls: those of HN_Skirmish and HN_Cover.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Body = require "HumanNature/HN_Body"
local Walk = require "HumanNature/HN_Walk"
local Traits = require "HumanNature/HN_Traits"
local Gun = require "HumanNature/HN_Gun"
local Meet = require "HumanNature/HN_Meet"
local Talk = require "HumanNature/HN_Talk"
local Sound = require "HumanNature/HN_Sound"
local Form = require "HumanNature/HN_Form"
local Order = require "HumanNature/HN_Order"
local Ask = require "HumanNature/HN_Ask"
local Feud = require "HumanNature/HN_Feud"
local Cover = require "HumanNature/HN_Cover"
local Skirmish = require "HumanNature/HN_Skirmish"

local Read = {}
HN.Read = Read

Read.ON = true
Read.MS = 1000
-- how much each second of it adds up (1: they are sure)
Read.SIGNS = { round = 0.3, ring = 0.45, rush = 0.55, pinned = 0.16 }
Read.FADE = 0.12               -- a second, when there is nothing of it to be seen
Read.LOOKOUT, Read.CARE = 1.6, 0.006 -- the lookout: so many times faster; each point of caution over 50
Read.LIVED = 0.3               -- each time it was done to them before
Read.SIDE, Read.BEHIND = 0.9, 2.4 -- (radians) this far off from where the fight is: out to a side; behind them
Read.R = 18                    -- nearer than this it matters
Read.RUSH_R, Read.RUSH_V = 12, 1.7 -- so near, and coming so many tiles a second
Read.AGAIN_MS = 14000          -- the same thing is not called again sooner
Read.HEAR_R = 25
Read.OUT, Read.OUT_MS = 12, 6000 -- out of it: so far, for so long at the most
Read.HIDE_MS = 7000
Read.GUESS = 0.35              -- where a shot came from: off by up to this share of how far it was
Read.ROOTED = 22               -- an ambush: rooted so many ms for each point of nerve under 100
Read.TWO_MS, Read.TWO_R = 4000, 16
Read.count = { round = 0, ring = 0, rush = 0, pinned = 0, shots = 0, ambush = 0, acted = 0 }
Read.SAY = { round = "readround", ring = "readring", rush = "readrush", pinned = "readpinned", shots = "readshots", ambush = "readambush" }
Read.last = nil                -- the last thing read, for tests: { id, k, at, heard }

local function angle(a, b) local d = HN.mod(a - b + math.pi, 2 * math.pi) - math.pi return math.abs(d) end

-- How fast this one catches on.
function Read.quick(rec, kind)
    local v = 1 + (Traits.personality(rec, "caution") - 50) * Read.CARE + math.min(4, rec.lived ~= nil and rec.lived[kind] or 0) * Read.LIVED
    if HN.Role ~= nil and HN.Role.has(rec, "lookout") then v = v * Read.LOOKOUT end
    return math.max(0.4, v)
end

---------------------------------------------------------------------------
-- Telling the others
---------------------------------------------------------------------------

-- Everybody near who is with this one: { rec, st, body }.
local function mates(rec, body)
    local l = {}
    for id, b in pairs(HN.RT.bodies) do
        local o = id ~= rec.id and Store.get(id) or nil
        if o ~= nil and HN.dist2(body:getX(), body:getY(), b:getX(), b:getY()) <= Read.HEAR_R * Read.HEAR_R and Feud.together(rec, id) then l[#l + 1] = { rec = o, st = HN.RT.walkState(id), body = b } end
    end
    return l
end

-- They are sure of it: out loud. d: what it is about. Returns how many others got it.
function Read.tell(body, rec, st, kind, d, now)
    Read.count[kind] = Read.count[kind] + 1
    rec.lived = rec.lived or {}
    rec.lived[kind] = math.min(9, (rec.lived[kind] or 0) + 1)
    Talk.say(rec.id, body, Talk.wording(Read.SAY[kind], Talk.manner(rec, st)))
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    HN.tryOnce("read.noise", Sound.make, body, rec, st, "call", now, x, y, z, false)
    local l, n, heard = mates(rec, body), 0, { { rec = rec, st = st, body = body, at = now + 200 } }
    for i = 1, #l do
        local p = l[i]
        local got = p.st.down == nil and not p.st.asleep and Order.reach(p.body, p.rec, p.st, rec.id, "shout", x, y, z, now) or 0
        if got > 0 and ZombRand(1000) < got * 1000 then
            n = n + 1
            heard[#heard + 1] = { rec = p.rec, st = p.st, body = p.body, at = now + Order.delay(p.rec, p.st, rec.id) }
        end
    end
    -- (who turns on the one that goes round: whoever is nearest to them, one of three)
    if kind == "round" then
        table.sort(heard, function(a, b) return HN.dist2(a.body:getX(), a.body:getY(), d.x, d.y) < HN.dist2(b.body:getX(), b.body:getY(), d.x, d.y) end)
        local turn = math.max(1, math.min(2, math.floor((#heard + 1) / 3)))
        for i = 1, #heard do heard[i].turn = i <= turn end
    end
    for i = 1, #heard do
        local h = heard[i]
        local at = h.at + (kind == "ambush" and (100 - Traits.personality(h.rec, "nerve")) * Read.ROOTED or 0)
        h.st.readDo = { k = kind, at = at, d = d, turn = h.turn }
        if h.st.rd ~= nil then h.st.rd.ev[kind], h.st.rd.no = 0, now + Read.AGAIN_MS end
        if h.st.feud == nil and h.st.foe == nil then Read.on[h.rec.id] = true end
    end
    Read.last = { id = rec.id, k = kind, at = now, heard = n }
    HN.log(Store.fullName(rec) .. " sees what they are up to (" .. kind .. "), and tells the others (" .. n .. " of " .. #l .. " get it)")
    return n
end
Read.on = {}

---------------------------------------------------------------------------
-- Looking
---------------------------------------------------------------------------

-- Once a second from their look at the fight. r: whom they see (Skirmish.read); (ex, ey): the one it is with.
function Read.look(body, rec, st, key, r, ex, ey, S, now)
    if not Read.ON then return end
    local q = st.rd
    if q == nil or q.key ~= key then q = { ev = {}, pos = {}, key = key } st.rd = q end
    if q.at ~= nil and now - q.at < Read.MS then return end
    local dt = q.at ~= nil and math.min(3, (now - q.at) / 1000) or 1
    q.at = now
    local x, y = body:getX(), body:getY()
    local main = math.atan2(ey - y, ex - x)
    local round, sides, rush = nil, { [0] = true }, {}
    local n = 0
    for i = 1, #r.foes do
        local f = r.foes[i]
        local dx, dy = f.x - x, f.y - y
        local d = math.sqrt(dx * dx + dy * dy)
        if d <= Read.R and d > 0.5 and not f.runs then
            n = n + 1
            local a = math.atan2(dy, dx)
            local off = angle(a, main)
            local was = q.pos[f.id]
            local v = was ~= nil and now > was.at and (was.d - d) * 1000 / (now - was.at) or 0
            if off >= Read.SIDE then
                local w = off >= Read.BEHIND and 1.6 or 1
                if round == nil or w > round.w then round = { id = f.id, x = f.x, y = f.y, w = w } end
            end
            sides[HN.mod(math.floor((a - main) / (math.pi / 2) + 0.5), 4)] = true
            if d <= Read.RUSH_R and v >= Read.RUSH_V and not Skirmish.shows(f.id) then rush[#rush + 1] = f.id end
            q.pos[f.id] = { d = d, at = now }
        end
    end
    -- (the one it is with counts among those who rush)
    local d0 = math.sqrt(HN.dist2(x, y, ex, ey))
    local was = q.pos[key]
    if was ~= nil and now > was.at and d0 <= Read.RUSH_R and (was.d - d0) * 1000 / (now - was.at) >= Read.RUSH_V and not Skirmish.shows(key, HN.RT.bodies[key] or getSpecificPlayer(0)) then rush[#rush + 1] = key end
    q.pos[key] = { d = d0, at = now }
    local many = 0
    for _ in pairs(sides) do many = many + 1 end
    local c = st.cov
    local seen = {
        round = round ~= nil and round.w or 0,
        ring = many >= 3 and n >= 2 and 1 or 0,
        rush = #rush >= 2 and 1 or 0,
        pinned = c ~= nil and Skirmish.underFire(st, now) and Skirmish.shaken(st, now) >= 12 and 1 or 0,
    }
    if q.no ~= nil and now < q.no then return end
    local sure, sureV = nil, 1
    for kind, s in pairs(Read.SIGNS) do
        local v = q.ev[kind] or 0
        if seen[kind] > 0 then v = v + s * seen[kind] * Read.quick(rec, kind) * dt else v = math.max(0, v - Read.FADE * dt) end
        q.ev[kind] = math.min(v, 1.5)
        if v >= sureV and seen[kind] > 0 then sure, sureV = kind, v end -- (only what is there to be seen now)
    end
    if sure == nil then return end
    q.ev[sure] = 0
    -- (somebody has called it just now)
    S.read = S.read or {}
    local who = sure .. " " .. (rec.party ~= nil and rec.party.w or rec.id)
    if S.read[who] ~= nil and now - S.read[who] < Read.AGAIN_MS then return end
    S.read[who] = now
    q.no = now + Read.AGAIN_MS
    local d = { x = ex, y = ey, ids = rush }
    if sure == "round" then d.x, d.y, d.id = round.x, round.y, round.id end
    if sure == "ring" then
        local foes = { { x = ex, y = ey } }
        for i = 1, #r.foes do foes[#foes + 1] = r.foes[i] end
        d.out = Read.wayOut(body, foes)
    end
    Read.tell(body, rec, st, sure, d, now)
end

-- The way with the fewest of them, and with room: a direction, or nil.
function Read.wayOut(body, foes)
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local best, bestV = nil, nil
    for k = 0, 15 do
        local a = k * math.pi / 8
        local dx, dy = math.cos(a), math.sin(a)
        local least = math.pi
        for i = 1, #foes do least = math.min(least, angle(math.atan2(foes[i].y - y, foes[i].x - x), a)) end
        local v = least * 4 + math.min(Read.OUT, Form.room(x, y, z, dx, dy, Read.OUT)) * 0.35
        if bestV == nil or v > bestV then best, bestV = { dx = dx, dy = dy }, v end
    end
    return best
end

---------------------------------------------------------------------------
-- Doing something about it
---------------------------------------------------------------------------

local function outTo(body, st, d, now)
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local best, bx, by = 2, nil, nil
    for i = 0, 4 do -- (that way, or round what stands there)
        local a = (i == 0 and 0 or i <= 2 and (i == 1 and 0.4 or -0.4) or (i == 3 and 0.8 or -0.8))
        local dx, dy = d.dx * math.cos(a) - d.dy * math.sin(a), d.dx * math.sin(a) + d.dy * math.cos(a)
        local got = Form.room(x, y, z, dx, dy, Read.OUT)
        if got > best + 2 then best, bx, by = got, x + dx * got, y + dy * got end
    end
    if bx == nil then return false end
    st.breakOut = { x = bx, y = by, z = z, till = now + Read.OUT_MS }
    st.cov, st.ring, st.goRound, st.kite = nil, nil, nil, nil
    return true
end

-- What somebody who is in the fight does about what they heard. True: that was this look.
function Read.act(body, rec, st, target, f, key, now)
    local o = st.breakOut
    if o ~= nil then
        if now > o.till or HN.dist2(body:getX(), body:getY(), o.x, o.y) <= 4 then st.breakOut, st.covAt = nil, nil return false end
        if rec.goalX == nil and (o.goAt == nil or now - o.goAt >= 1000) or o.goAt == nil then
            o.goAt, o.tries = now, (o.tries or 0) + 1
            if o.tries > 4 then st.breakOut = nil return false end
            Walk.go(body, rec, st, math.floor(o.x), math.floor(o.y), o.z, nil, nil, "out of it")
            Body.setPace(body, HN.Pace.runs(rec) and math.min(1, HN.Breath.maxPace(st)) or 0)
        end
        return true
    end
    local q = st.readDo
    if q == nil or now < q.at then return q ~= nil and q.k == "ambush" and now < q.at and q.at - now < 2500 end
    st.readDo = nil
    if now - q.at > 6000 then return false end
    Read.count.acted = Read.count.acted + 1
    if q.k == "round" then
        if q.turn and q.d.id ~= key and st.feud ~= nil then
            local b, r2, s2 = Feud.other(q.d.id)
            if b ~= nil and s2.down == nil then
                Feud.fightOn(body, rec, st, q.d.id, "that one is going round them", now, { kind = "side" })
                st.cov, st.covAt = nil, nil
                return true
            end
        end
        if st.cov ~= nil and not st.cov.car and Cover.clear(q.d.x, q.d.y, st.cov.x, st.cov.y, st.cov.z) then -- (this side is open to that one)
            st.covBad = { x = st.cov.x, y = st.cov.y, till = now + 12000 }
            st.cov, st.covAt = nil, nil
        end
        return false
    end
    if q.k == "ring" or q.k == "ambush" then return q.d.out ~= nil and outTo(body, st, q.d.out, now) end
    if q.k == "rush" then
        local best, bestD = nil, nil
        for i = 1, #q.d.ids do
            local b = HN.RT.bodies[q.d.ids[i]]
            if b ~= nil and HN.RT.walkState(q.d.ids[i]).down == nil then
                local d = HN.dist2(body:getX(), body:getY(), b:getX(), b:getY())
                if bestD == nil or d < bestD then best, bestD = q.d.ids[i], d end
            end
        end
        if best ~= nil and best ~= key and st.feud ~= nil then
            Feud.fightOn(body, rec, st, best, "they come at them in a body", now, { kind = "side" })
            return true
        end
        return false
    end
    if q.k == "pinned" then
        local S = Skirmish.side[key]
        local r = st.skRead
        if S ~= nil and r ~= nil and r.ups >= 2 then S.roundAt, S.thinkAt = nil, nil S.began = math.min(S.began, now - Skirmish.ROUND_AFTER) return false end
        return Skirmish.ask(body, rec, st, f, target, key, now, "pinned down, and getting nowhere", -8)
    end
    return false
end

-- Those who were in no fight at all: behind something, or out of it (st.part, HN_Ask.step).
local function hide(rec, body, st, o, now)
    if now > o.till or st.feud ~= nil or st.foe ~= nil or st.away ~= nil or st.fleeing or st.down ~= nil then return HN.Stand.release(rec.id, st) end
    if HN.dist2(body:getX(), body:getY(), o.x, o.y) <= 1.7 or (o.tries or 0) > 4 then
        if rec.goalX ~= nil then Walk.halt(body, rec) end
        Ask.pace(body, rec, st, o, 0)
        if o.fx ~= nil and (o.faceAt == nil or now - o.faceAt > 3000) then o.faceAt = now body:faceLocationF(o.fx, o.fy) end
        return
    end
    if rec.goalX == nil and (o.goAt == nil or now - o.goAt >= 900) or o.goAt == nil then
        o.goAt, o.tries = now, (o.tries or 0) + 1
        Walk.go(body, rec, st, math.floor(o.x), math.floor(o.y), math.floor(body:getZ()), nil, nil, "behind something")
        Ask.pace(body, rec, st, o, 1)
    end
end
Ask.parts.hide = function(rec, body, st, o, now) return hide(rec, body, st, o, now) end

-- Four times a second, only for those who heard something and were in no fight (HN_Runtime, "talk.step").
function Read.step(now)
    for id in pairs(Read.on) do
        local rec, body, st = Store.get(id), HN.RT.bodies[id], HN.RT.walk[id]
        local q = st ~= nil and st.readDo or nil
        if rec == nil or body == nil or q == nil or st.feud ~= nil or st.foe ~= nil then Read.on[id] = nil
        elseif now >= q.at then
            Read.on[id], st.readDo = nil, nil
            if not st.fleeing and st.down == nil and not st.asleep and st.part == nil and st.away == nil and now - q.at < 6000 and (q.d.x ~= nil or q.d.out ~= nil) then
                Read.count.acted = Read.count.acted + 1
                local x, y, till = nil, nil, now + Read.HIDE_MS + (100 - Traits.personality(rec, "nerve")) * 60
                if q.d.out ~= nil then
                    if outTo(body, st, q.d.out, now) then x, y, till = st.breakOut.x, st.breakOut.y, now + Read.OUT_MS end
                    st.breakOut = nil
                else
                    local c = HN.tryOnce("cover.find", Cover.find, body, rec, st, { { x = q.d.x, y = q.d.y } }, math.sqrt(HN.dist2(body:getX(), body:getY(), q.d.x, q.d.y)) + 3, now, { hide = true, r = Cover.R + 1 })
                    if c ~= nil then x, y = c.x, c.y end
                    if x == nil then local w = Read.wayOut(body, { { x = q.d.x, y = q.d.y } }) if w ~= nil and outTo(body, st, w, now) then x, y = st.breakOut.x, st.breakOut.y end st.breakOut = nil end
                end
                if x ~= nil then
                    if rec.goalX ~= nil then Walk.halt(body, rec) end
                    st.part = { k = "hide", plan = {}, x = x, y = y, till = till, fx = q.d.x, fy = q.d.y, at = now }
                    Ask.on[id] = st.part
                end
            end
        end
    end
end

---------------------------------------------------------------------------
-- A shot out of nowhere
---------------------------------------------------------------------------

-- With every shot of one of ours at a person (HN_Gun): does the one it was meant for know who that was?
local fired = Gun.firedHook
Gun.firedHook = function(body, rec, target, hit)
    fired(body, rec, target, hit)
    local id = Read.ON and HN.RT.idOf(target) or nil
    if id == nil then return end
    local o, st, now = Store.get(id), HN.RT.walkState(id), HN.now()
    if st.feud ~= nil and st.feud.mode == "fight" or st.foe ~= nil or st.asleep or st.down ~= nil or st.part ~= nil and st.part.k == "hide" then return end
    local g = o.party ~= nil and o.party.w or o.id
    -- (a fight they are in already is no surprise)
    local gl = HN.Party.of(g)
    for i = 0, gl ~= nil and #gl or 0 do
        local w = HN.RT.walk[i == 0 and g or gl[i]]
        if w ~= nil and (w.feud ~= nil or w.foe ~= nil) then return end
    end
    local s = Read.shots[g]
    if s == nil or now - s.at > Read.TWO_MS then s = { at = now, from = {}, n = 0 } Read.shots[g] = s end
    local x, y, tx, ty = body:getX(), body:getY(), target:getX(), target:getY()
    local d = math.sqrt(HN.dist2(x, y, tx, ty))
    if s.from[rec.id] == nil then s.from[rec.id] = { x = x, y = y, d = d } s.n = s.n + 1 end
    if s.told and (s.told == "ambush" or s.n < 2) then return end
    if s.n >= 2 and d <= Read.TWO_R then
        s.told = "ambush"
        local foes = {}
        for _, p in pairs(s.from) do foes[#foes + 1] = p end
        Read.tell(target, o, st, "ambush", { x = x, y = y, out = Read.wayOut(target, foes) }, now)
        return
    end
    if s.told ~= nil or Meet.sees(st, rec.id, now) then return end -- (they see who it was: that is for HN_Feud)
    s.told = "shots"
    -- (a guess: off to one side, and too near or too far)
    local a = math.atan2(y - ty, x - tx) + (ZombRand(200) - 100) / 100 * Read.GUESS
    local far = d * (1 + (ZombRand(200) - 100) / 100 * Read.GUESS)
    Read.tell(target, o, st, "shots", { x = tx + math.cos(a) * far, y = ty + math.sin(a) * far }, now)
end
Read.shots = {}

function Read.clear(st) st.rd, st.readDo, st.breakOut = nil, nil, nil end
function Read.reset()
    for k in pairs(Read.on) do Read.on[k] = nil end
    for k in pairs(Read.shots) do Read.shots[k] = nil end
    for k in pairs(Read.count) do Read.count[k] = 0 end
    Read.last = nil
end

return Read
