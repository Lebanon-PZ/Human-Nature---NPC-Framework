local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Sched = require "HumanNature/HN_Sched"
local Places = require "HumanNature/HN_Places"
local Travel = require "HumanNature/HN_Travel"
local Traits = require "HumanNature/HN_Traits"
local Goals = require "HumanNature/HN_Goals"
local Grudge = require "HumanNature/HN_Grudge"
local Talk = require "HumanNature/HN_Talk"
local Thread = require "HumanNature/HN_Thread"
local Sound = require "HumanNature/HN_Sound"
local Mission = require "HumanNature/HN_Mission"

local Street = {}
HN.Street = Street

Street.ON = true
Street.WISH = 60
Street.TRUST, Street.KIND, Street.NERVE, Street.CAUTION, Street.LONER = 0.25, 0.15, 0.2, 0.3, 0.35
Street.LONELY = 0.12
Street.REST = 1.2
Street.STALE = 14
Street.TO = 16
Street.STOPS = 3
Street.WIDE = 330
Street.STEP = { 60, 260 }
Street.CALL_MIN = 12
Street.CALL_CAUTION = 60
Street.rollHook = nil
Street.count = { rounds = 0, calls = 0, saw = 0 }

local floor = math.floor
local function roll()
    if Street.rollHook ~= nil then return Street.rollHook() end
    return ZombRand(10000) / 10000
end

local walkers, walkN = {}, 0
local function walking(id) if walkers[id] == nil then walkers[id], walkN = 0, walkN + 1 end end
local function home(id) if walkers[id] ~= nil then walkers[id], walkN = nil, walkN - 1 end end
local function pe(rec, k) return Traits.personality(rec, k) end

function Street.wish(rec, now)
    local v = Street.WISH + (pe(rec, "trust") - 50) * Street.TRUST + (pe(rec, "kindness") - 50) * Street.KIND + (pe(rec, "nerve") - 50) * Street.NERVE
        - (pe(rec, "caution") - 50) * Street.CAUTION - (pe(rec, "loner") - 50) * Street.LONER
    if HN.Mood ~= nil then v = v + HN.Mood.lonely(rec) * Street.LONELY end
    if rec.rnd ~= nil then v = v * (1 - 0.5 ^ (math.max(0, now - rec.rnd.at) / 1440 / Street.REST)) - rec.rnd.n * Street.STALE end
    return v
end
function Street.round(rec)
    local w = getWorld ~= nil and getWorld() or nil
    local grid = w ~= nil and w:getMetaGrid() or nil
    local out, h, R = {}, rec.home, Street.WIDE
    if grid == nil or HN.Spawn == nil then return out end
    local all = HN.Spawn.buildingsIn(grid, math.max(0, floor(h.x) - R), math.max(0, floor(h.y) - R), R * 2, R * 2)
    local x, y, n = h.x, h.y, #all
    for _ = 1, n > 0 and Street.STOPS * 8 or 0 do
        local def = all[math.min(n, 1 + floor(roll() * n))]
        local hx, hy = floor((def:getX() + def:getX2()) / 2), floor(def:getY2()) + 3
        local d2 = HN.dist2(x, y, hx, hy)
        if d2 >= Street.STEP[1] ^ 2 and d2 <= Street.STEP[2] ^ 2 and HN.dist2(h.x, h.y, hx, hy) <= R * R and not def:isUserDefined() then
            out[#out + 1], out[#out + 2] = hx, hy
            x, y = hx, hy
            if #out >= Street.STOPS * 2 then break end
        end
    end
    return out
end
Mission.add({ name = "round", word = "round the houses, to see who is left", why = "to see who is left", most = 1, rare = 0.5,
    wish = function(rec, c)
        if not Street.ON or c.hour >= Street.TO then return nil end
        return Street.wish(rec, c.now)
    end,
    plan = function(rec, c)
        local l = Street.round(rec)
        if #l == 0 then return nil end
        rec.rnd = { at = floor(c.now), n = (rec.rnd ~= nil and rec.rnd.n or 0) + 1 }
        Street.count.rounds = Street.count.rounds + 1
        return { x = rec.home.x, y = rec.home.y, via = l, loop = true }
    end,
    along = function(...) if HN.Missions ~= nil then HN.Missions.look(...) end end,
})
local start = Travel.start
Travel.start = function(rec, why, x, y, more, now)
    local tv = start(rec, why, x, y, more, now)
    if tv ~= nil and tv.mis ~= nil then walking(rec.id) end
    return tv
end

local function call(rec, body, st, now)
    local x, y = body:getX(), body:getY()
    if pe(rec, "caution") >= Street.CALL_CAUTION or st.asleep or st.talk ~= nil or Goals.zombieNear(st, now, x, y, 15) or body:isOutside() ~= true then return false end
    Street.count.calls = Street.count.calls + 1
    local word = Thread.data ~= nil and Thread.data.count["day.anybody"] ~= nil and "day.anybody" or "groupcall"
    Talk.say(rec.id, body, Talk.wording(word, Talk.manner(rec, st)))
    if HN.Voice ~= nil then HN.tryOnce("street.voice", HN.Voice.say, body, rec, "ShoutHey") end
    HN.tryOnce("street.noise", Sound.make, body, rec, st, "call", now, floor(x), floor(y), floor(body:getZ()), false)
    if HN.proof ~= nil then HN.proof("called at the doors near you", rec) end
    return true
end
function Street.see(now)
    if walkN == 0 then return end
    local mins, p = Places.now(), getSpecificPlayer(0)
    for id, at in pairs(walkers) do
        local rec = Store.get(id)
        local tv = rec ~= nil and rec.tv or nil
        if tv == nil or tv.mis == nil then
            home(id)
            return
        end
        local body, st = HN.RT.bodies[id], HN.RT.walk[id]
        if body ~= nil and st ~= nil and rec.come == nil then
            if st.seesPlayer and p ~= nil and not p:isDead() then
                if HN.Notice ~= nil and not tv.saw then
                    tv.saw = true
                    Street.count.saw = Street.count.saw + 1
                    HN.tryOnce("street.notice", HN.Notice.learn, rec, Grudge.key(p), p:getX(), p:getY(), "saw", mins)
                end
            elseif tv.why == "round" and tv.st == "go" and mins - at >= Street.CALL_MIN then
                walkers[id] = mins
                call(rec, body, st, now)
            end
        end
    end
end
Sched:add({ name = "street.see", every = 2000, clock = "game", perNpc = false, minRealMs = 300, fn = function() Street.see(HN.now()) end,
    why = "neighbors out in your street call at the doors, and see you; one compare while there are none" })

function Street.reset()
    for k in pairs(Street.count) do Street.count[k] = 0 end
    for id in pairs(walkers) do walkers[id] = nil end
    walkN = 0
    for id, rec in pairs(Store.ready() and Store.records() or {}) do
        if rec.tv ~= nil and rec.tv.mis ~= nil then walking(id) end
    end
end
Events.OnGameStart.Add(function() HN.tryOnce("street.reset", Street.reset) end)

return Street
