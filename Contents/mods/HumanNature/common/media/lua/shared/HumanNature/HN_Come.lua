-- HN_Come.lua (radio-plan.md R2): somebody sets out for a place because of what they were told.
--
-- You call for help, or for them to come; somebody says there is food; somebody who means harm has
-- heard where you are. Whoever makes up their mind to go, goes: on foot, at a walk, as long as it
-- takes. Nobody is put anywhere.
--
--   far away    on paper (HN_Paper): along a line to the place, by the clock. Their other hours
--               wait while they walk; very hungry or parched they give it up
--   near you    in person, by the goal "come" (HN_Goals): hunger, thirst and sleep can come first,
--               zombies always do
-- The change from one to the other is where the loaded ground begins, never in your sight.
--
-- There: they are there. Somebody of yours who had lost you is with you again; somebody fond of you
-- who came to help stays with you for as long as anything holds them (HN_Party's own weighing);
-- with others it is a meeting like any (HN_FarFolk). Nobody there: they wait Come.WAIT game
-- minutes, go home, and hold it a little against whoever called them out.
--
-- rec.come = { x, y, z = where to; who = your key or an id; why = "help", "call", "food" (offered to
-- them), "aid" (they bring some), "rob"; at = game minute they set out; fx, fy = where they are, to
-- a fraction; wait = since when they stand there } (saved with them)
--
-- Hook: Come.hook, fn(rec, c) -> true: somebody else moves them (a travel module). It calls
-- Come.there(rec) when they have arrived.
--
-- Call rate: Come.step once a game second, once for all: one compare while nobody is on their way;
-- for each who is, one sum far away and nothing near (the goal has them: once a second, a dozen
-- compares; a walk order only when the last one is over). All numbers are Joe's to change.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Body = require "HumanNature/HN_Body"
local Needs = require "HumanNature/HN_Needs"
local Traits = require "HumanNature/HN_Traits"
local Health = require "HumanNature/HN_Health"
local Places = require "HumanNature/HN_Places"
local Paper = require "HumanNature/HN_Paper"
local Goals = require "HumanNature/HN_Goals"
local Grudge = require "HumanNature/HN_Grudge"
local Bond = require "HumanNature/HN_Bond"
local Talk = require "HumanNature/HN_Talk"
local Party = require "HumanNature/HN_Party"

local Come = {}
HN.Come = Come

Come.ON = true
Come.SCORE = { help = 62, call = 40, food = 34, aid = 50, rob = 40 } -- as a goal (hunger 30 to 92, HN_Goals)
Come.TILE = 0.012            -- against going: each tile of the way (100 tiles: 1.2)
Come.THERE = 7               -- this near they are there
Come.WAIT = 60               -- game minutes they wait for somebody
Come.LONG = 3 * 1440         -- on their way for so long: enough
Come.LEG = 38                -- a walk at a time, near you
Come.TRIES = 5               -- walks that led nowhere
Come.NOBODY = 3              -- held against whoever called them out for nothing
Come.STAY = 12               -- trust from which somebody who came to help stays with you
Come.FOLLOW = 250            -- tiles: so far they go after somebody in need who had to move on
Come.YOURS = 62               -- as a goal, when it is you who call one of yours (going along with you: 45)
Come.WORSE = 3               -- hunger or thirst of this level: they give it up
Come.hook = nil
Come.last = nil              -- for tests: { id, what, why }
Paper.WORD.come = "luck"     -- (should a walk be lost: HN_Paper has a word for it)

local on, n = {}, 0          -- record id -> true: on their way
Come.on = on

local function name(rec) return Store.fullName(rec) end
local function did(rec, what, why)
    Come.last = { id = rec.id, what = what, why = why }
    HN.log(name(rec) .. " " .. what .. (why ~= nil and " (" .. why .. ")" or ""))
end
local function add(id) if not on[id] then on[id] = true n = n + 1 end end
local function off(id) if on[id] then on[id] = nil n = n - 1 end end

-- How far it is, and what the way weighs against going.
function Come.far(rec, x, y) return math.sqrt(HN.dist2(rec.x, rec.y, x, y)) end
function Come.cost(rec, x, y)
    local v = Come.far(rec, x, y) * Come.TILE
    v = v + math.max(0, 80 - Health.overall(rec)) * 0.3
    v = v + math.max(0, Needs.level(rec, "hunger") - 1) * 8 + math.max(0, Needs.level(rec, "thirst") - 1) * 10
    v = v + Needs.level(rec, "fatigue") * 5
    if Goals.isNight() then v = v + 6 - (Traits.personality(rec, "nerve") - 50) * 0.1 end
    return v
end
-- Game minutes till they are there.
function Come.minutes(rec, x, y) return Paper.walkMinutes(Come.far(rec, x, y)) end

function Come.start(rec, x, y, z, who, why)
    if not Come.ON or x == nil then return false end
    if rec.come ~= nil then Come.stop(rec, "somewhere else to go") end
    if why ~= "rob" and rec.party ~= nil and rec.party.w == who then rec.party.stay = nil end -- (told to wait before: this is newer)
    rec.come = { x = math.floor(x), y = math.floor(y), z = z or 0, who = who, why = why, at = Places.now(), fx = rec.x, fy = rec.y }
    if HN.RT.bodies[rec.id] == nil then
        if Needs.asleep(rec) then Needs.wake(rec, Needs.now()) end
        rec.pp = { k = "come", til = Needs.now() + Come.LONG * 2 }
    else Goals.news(rec.id) end
    add(rec.id)
    did(rec, "sets out", why .. ", " .. HN.round(Come.far(rec, x, y)) .. " tiles")
    return true
end
function Come.stop(rec, why)
    local c = rec.come
    if c == nil then return end
    rec.come = nil
    -- (you offered food, and it is they who turned back: you have broken no promise)
    if c.why == "food" and why ~= nil and why ~= "nobody came" and Party.isYou(c.who) then
        local w = HN.Word.of(rec, c.who)
        if w ~= nil and w.p ~= nil and w.p.k == "food" then w.p = nil end
    end
    if rec.pp ~= nil and rec.pp.k == "come" then rec.pp = nil end
    off(rec.id)
    Goals.news(rec.id)
    if why ~= nil then did(rec, "gives it up", why) end
end

-- Whoever they came for: where they are now, if they are to be seen from there.
local function them(rec)
    local c = rec.come
    if Party.isYou(c.who) then
        local p = getSpecificPlayer(0)
        if p == nil or p:isDead() then return nil end
        return p:getX(), p:getY(), math.floor(p:getZ())
    end
    local o = Store.get(c.who)
    if o == nil then return nil end
    return o.x, o.y, o.z
end

-- They are there.
function Come.there(rec)
    local c = rec.come
    if c == nil then return end
    local x, y = them(rec)
    if x == nil or HN.dist2(x, y, rec.x, rec.y) > (Come.THERE + 8) * (Come.THERE + 8) then
        if c.wait == nil then c.wait = Places.now() did(rec, "is there, and sees nobody") return end
        if Places.now() - c.wait < Come.WAIT then return end
        if c.why ~= "rob" and c.why ~= "food" and Party.isYou(c.who) then -- (food: the promise sees to that. Another survivor in need may have had to go)
            Grudge.add(rec, c.who, Come.NOBODY * Bond.forgive(rec, c.who), nil, { k = "struck", what = "calling them out for nothing" })
        end
        Come.stop(rec, "nobody came")
        return
    end
    local why, who, body = c.why, c.who, HN.RT.bodies[rec.id]
    Come.stop(rec)
    did(rec, "has come", why)
    if Party.isYou(who) then
        if why == "rob" then return end -- (what they are does the rest)
        local st = HN.RT.walkState(rec.id)
        if body ~= nil then Talk.say(rec.id, body, Talk.wording(why == "food" and "air.camefood" or "air.came", Talk.manner(rec, st))) end
        local p = rec.party
        if p ~= nil and p.w == who then p.lost, p.stay = nil, nil
        elseif p == nil and why ~= "food" and Party.of(rec.id) == nil and Bond.trust(rec, who) >= Come.STAY then Party.join(rec, who, "love") end
        Goals.news(rec.id)
        return
    end
    local o = Store.get(who)
    if o == nil or body ~= nil or HN.RT.bodies[who] ~= nil then return end -- (in person they deal with each other as they do)
    if why == "aid" and HN.FarFolk ~= nil then
        HN.FarFolk.count.met = HN.FarFolk.count.met + 1
        HN.Meet.face(rec, o.id, Places.now()) HN.Meet.face(o, rec.id, Places.now())
        return HN.FarFolk.well(rec, o)
    end
    if HN.FarFolk ~= nil then HN.FarFolk.meet(rec, o) end
end

---------------------------------------------------------------------------
-- Far away
---------------------------------------------------------------------------

local function ground(x, y) return HN.RT.edgeDist(x, y) >= HN.RT.EDGE_BUILD and getCell():getGridSquare(math.floor(x), math.floor(y), 0) ~= nil end

function Come.paper(rec, c, nowMin)
    if rec.pp == nil or rec.pp.k ~= "come" then rec.pp = { k = "come", til = nowMin + Come.LONG * 2 } end
    if nowMin - c.at > Come.LONG then return Come.stop(rec, "too long on the road") end
    if Needs.level(rec, "hunger") >= Come.WORSE or Needs.level(rec, "thirst") >= Come.WORSE then
        HN.tryOnce("come.eat", function() Paper.drink(rec, nowMin) Paper.eat(rec, nowMin) end)
        if Needs.level(rec, "hunger") >= Come.WORSE or Needs.level(rec, "thirst") >= Come.WORSE then return Come.stop(rec, "too hungry or thirsty to go on") end
    end
    if Come.hook ~= nil and HN.tryOnce("come.hook", Come.hook, rec, c) == true then return end
    local dt = nowMin - (c.t or nowMin)
    c.t = nowMin
    c.fx, c.fy = c.fx or rec.x, c.fy or rec.y
    -- (one who called for help tells whoever is coming when they have to move on)
    if c.why == "aid" then
        local o = Store.get(c.who)
        if o ~= nil and o.x ~= nil and (o.x ~= c.x or o.y ~= c.y) and HN.dist2(o.x, o.y, c.x, c.y) <= Come.FOLLOW * Come.FOLLOW and HN.Radio ~= nil and HN.Radio.set(o) ~= nil then c.x, c.y, c.z, c.wait = o.x, o.y, o.z or 0, nil end
    end
    local dx, dy = c.x - c.fx, c.y - c.fy
    local d = math.sqrt(dx * dx + dy * dy)
    if d <= Come.THERE then return Come.there(rec) end
    if dt <= 0 then return end
    local step = math.min(d, dt / math.max(0.0001, Paper.walkMinutes(1)))
    c.fx, c.fy = c.fx + dx / d * step, c.fy + dy / d * step
    local x, y, z = c.fx, c.fy, 0
    if ground(x, y) then -- (here they are seen: on a spot where somebody can stand)
        local sq = Body.findFreeSquare(math.floor(x), math.floor(y), 0, 0, 4)
        if sq == nil then return end
        x, y, z = sq:getX(), sq:getY(), sq:getZ()
        c.fx, c.fy = x, y
    end
    Store.setPos(rec, x, y, z)
    -- (those who go with them come too)
    local l = Party.of(rec.id)
    for i = 1, l ~= nil and #l or 0 do
        local o = Store.get(l[i])
        if o ~= nil and HN.RT.bodies[o.id] == nil and o.pp == nil and o.party ~= nil and o.party.lost == nil and o.party.stay == nil then Store.setPos(o, x, y, z) end
    end
end

-- Once a game second, once for all.
function Come.step(now)
    if n == 0 then return end
    local nowMin = Needs.now()
    for id in pairs(on) do
        local rec = Store.get(id)
        if rec == nil or rec.come == nil then off(id) return end -- (the table was changed: the rest in a second)
        if HN.RT.bodies[id] == nil then
            HN.tryOnce("come.paper", Come.paper, rec, rec.come, nowMin)
            if rec.come == nil then return end
        elseif nowMin - rec.come.at > Come.LONG then Come.stop(rec, "too long on the road") return
        else rec.come.t, rec.come.fx, rec.come.fy = nil, nil, nil end
    end
end

---------------------------------------------------------------------------
-- Near you: a goal like any other
---------------------------------------------------------------------------

function Come.score(rec, st)
    local c = rec.come
    if c == nil or not Come.ON or st == nil or st.asleep then return 0 end
    local v = Come.SCORE[c.why] or 40
    if rec.party ~= nil and rec.party.w == c.who then v = math.max(v, Come.YOURS) end
    return v
end
function Come.own(body, rec, st, g, now)
    local c = rec.come
    if c == nil then return "is where they wanted to be" end
    local x, y = body:getX(), body:getY()
    local tx, ty, tz = c.x, c.y, c.z
    -- (they see you: to you)
    if Party.isYou(c.who) and st.seesPlayer and st.seenX ~= nil then tx, ty, tz = st.seenX, st.seenY, math.floor(st.seenZ or 0) end
    local d = math.sqrt(HN.dist2(x, y, tx, ty))
    if d <= Come.THERE and math.floor(body:getZ()) == tz or d <= 2.5 then
        rec.x, rec.y = math.floor(x), math.floor(y)
        Come.there(rec)
        if rec.come == nil then return "has come" end
        return nil
    end
    if rec.goalX ~= nil or (g.goAt ~= nil and now - g.goAt < 2500) then return nil end
    g.goAt = now
    -- (no nearer than before the last walk: another try, and then no more)
    if g.best ~= nil and d > g.best - 2 then
        g.tries = (g.tries or 0) + 1
        if g.tries > Come.TRIES then Come.stop(rec, "no way there") return "finds no way there" end
    else g.tries = 0 end
    g.best = math.min(g.best or d, d)
    local sq = nil
    if d <= Come.LEG then sq = Body.findFreeSquare(math.floor(tx), math.floor(ty), tz, 0, 3) end
    -- (a long way: a leg of it; shorter and shorter where the ground ahead is not loaded, so that they
    -- get to its edge and go on from there on paper)
    local leg = Come.LEG
    while sq == nil and leg >= 4 do
        if leg < d then sq = Body.findFreeSquare(math.floor(x + (tx - x) / d * leg), math.floor(y + (ty - y) / d * leg), 0, 0, leg > 12 and 5 or 2) end
        leg = leg - 7
    end
    if sq ~= nil then Goals.go(body, rec, st, g, sq:getX(), sq:getY(), sq:getZ()) end
    return nil
end
Goals.add({ name = "come", kind = "come", word = "whoever called", keep = 10, score = Come.score, own = Come.own, setOut = function(rec) return "is on their way to where they were called" end })
-- (with somebody else, they do not run off to a stranger's call; to one of their own they do)

-- A world is loaded: those who were on their way still are.
function Come.reset()
    for id in pairs(on) do on[id] = nil end
    n = 0
    if not Store.ready() then return end
    for id, rec in pairs(Store.records()) do if rec.come ~= nil then rec.come.t = nil add(id) end end
end
Events.OnGameStart.Add(function() HN.tryOnce("come.reset", Come.reset) end)
HN.Sched:add({ name = "come.step", every = 1000, clock = "game", perNpc = false, fn = Come.step, minRealMs = 100, why = "somebody on their way to where they were called" })

return Come
