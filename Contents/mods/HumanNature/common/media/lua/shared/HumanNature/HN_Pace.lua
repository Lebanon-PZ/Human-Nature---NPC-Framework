-- HN_Pace.lua (v0.3.2, tactics-plan.md stage T1): keeping pace with each other.
--
-- HN_Party knows who goes with whom and what ground was walked. This is how fast: the one behind
-- holds their place, and the one in front goes easy, looks round and waits, or does not.
--
-- The one behind (Pace.behind):
--   * runs when the one in front runs, and stops running when they do;
--   * left behind by somebody walking, they jog until they are in their place again (not until
--     they are merely less far off: two who walk at one speed never close a gap);
--   * in their place they walk easier, so they do not tread on heels and stop and start;
--   * who cannot keep up (hurt, winded) calls out, unless they are creeping, know of the dead
--     near by, or are there out of fear. Zombies hear it as well.
--
-- The one in front (Pace.lead), a survivor. They have eyes in front and ears all round, no more:
--   * with somebody behind them they walk a little easier than alone;
--   * someone they know to be dropping back makes them slow down, and then stand and wait; each
--     time they had to wait they go slower after it, till they go at the pace of the slow one, and pick up again when all keep up;
--   * somebody waited for in vain is not waited for again until they are back;
--   * nobody stops to wait in a doorway;
--   * steps they no longer hear make them stop and look round. Seen coming, they are waited for.
--   * how much of that they do is weighed (Pace.care): what they make of the other, how kind and
--     how loyal they are, against the dead they know of near by. Somebody they care nothing for
--     hears no steps slow down; and remembers that.
--
-- st.ease = the share of a full walk (1: all of it), put on the body with the wounds' own share
-- (HN_Runtime, "health.move"). st.pwait = standing and waiting, till when. st.lead = for the
-- session: { heardAt = { [id] = when last seen or heard }, called, waits = how often on this walk, gone = { [id]: waited for in vain } }.
--
-- All numbers are Joe's to change. Hook: Pace.more (fn(rec, st, id) -> points of care).
--
-- Call rate: once a second, one who follows and is on the move (a few compares), and one who
-- leads (a few compares for each who goes with them; a wall is never asked about: the looks of
-- HN_Meet are used). A call: at most one in Pace.CALL_REST for each. Nobody with anybody: nothing.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Body = require "HumanNature/HN_Body"
local Walk = require "HumanNature/HN_Walk"
local Health = require "HumanNature/HN_Health"
local Traits = require "HumanNature/HN_Traits"
local Breath = require "HumanNature/HN_Breath"
local Goals = require "HumanNature/HN_Goals"
local Sound = require "HumanNature/HN_Sound"
local Grudge = require "HumanNature/HN_Grudge"
local Meet = require "HumanNature/HN_Meet"
local Bond = require "HumanNature/HN_Bond"
local Talk = require "HumanNature/HN_Talk"

local Pace = {}
HN.Pace = Pace

Pace.ON = true
-- the one behind: tiles behind their place
Pace.JOG, Pace.IN = 3.5, 0.8          -- jog from this far behind, until this near
Pace.WITH = 1.2                       -- the one in front runs: so do they, from here
Pace.SPRINT, Pace.SPRINT_END = 14, 7
Pace.EASY = 0.8                       -- in their place: this share of a full walk
Pace.CALL, Pace.CALL_REST = 7, 30000  -- cannot keep up and this far behind: they call out
Pace.CALL_LIMP = 0.3                  -- a limp this bad (the game's number): cannot keep up a run
Pace.HOBBLE = 0.5                     -- a run worth less than this share of a whole one is slower than walking: they walk
Pace.CALL_QUIET = 15                  -- not with the dead known this near
Sound.RADIUS.call = 15                -- Joe's number for a voice raised a little (talk 15, shout 30)
Pace.WALK, Pace.SLOW_WALK = 2.24, 0.55 -- (v0.3.3) tiles a second at a whole walk (measured in game), and what the game's slow walk is of it
-- the one in front (distances for the first behind them; each one further back in the file is
-- allowed Party.EACH more, or somebody in their right place would be waited for)
Pace.LEAD = 0.9                       -- with somebody behind them they walk at this share
Pace.SLOW, Pace.SLOW_SHARE = 4.5, 0.6  -- somebody this far behind: this share
Pace.SLOWER, Pace.SLOWEST = 0.15, 0.3  -- each time they had to wait on this walk: so much slower from then on ...
Pace.PICK_UP_MS = 10000               -- ... and a step faster again for each time this long with everybody in place
Pace.DROP, Pace.CRAWL = 0.3, 0.3        -- (v0.3.3) slower by this for each tile the furthest one is behind their place, down to this
Pace.WAIT, Pace.WAIT_END = 7, 4       -- this far: stand and wait, until this near
Pace.HEAR = 9                         -- steps behind them are heard this far
Pace.SEEN_MS = 2500                   -- seen this lately: they know where
Pace.EDGE = 1.5                       -- nobody is let go nearer than this to the end of earshot
Pace.QUIET_MS = 2500                  -- no steps heard for so long: look round
Pace.LOOK_MS = 3500                   -- a look round takes this
Pace.WAIT_MS, Pace.WAIT_CARE = 12000, 900  -- they wait this long, and this much more for each point of care
Pace.WAIT_MOST = 60000
Pace.KIND, Pace.LOYAL = 0.3, 0.3      -- care: each point of kindness, loyalty over 50
Pace.DEAD = 25                        -- against: the dead known near by
Pace.CARES = 0                        -- under this they do not wait
Pace.LEFT = 2                         -- called out to and gone on: held against them, once a day
Pace.more = nil
Pace.count = { calls = 0, waits = 0, looks = 0, left = 0 } -- since the session began

---------------------------------------------------------------------------
-- The one behind
---------------------------------------------------------------------------

-- How fast the one in front goes: 0 walk, 1 run, 2 sprint.
function Pace.of(front, fr)
    if fr ~= nil then return Body.paces[front] or 0 end
    if front:isSprinting() == true then return 2 end
    if front:isRunning() == true then return 1 end
    return 0
end

-- The pace for one who is so many tiles behind their place (under 0: too close). cur: the pace
-- they are at. moving: the one in front is on the move.
function Pace.behind(front, fr, behind, cur, moving)
    local with = moving and Pace.of(front, fr) or 0
    if with > 0 then
        if behind > Pace.SPRINT then return 2 end
        if behind > (cur > 0 and 0 or Pace.WITH) then return with end
        return 0
    end
    if behind > (cur >= 2 and Pace.SPRINT_END or Pace.SPRINT) then return 2 end
    if behind > (cur > 0 and Pace.IN or Pace.JOG) then return 1 end
    return 0
end

-- Is a run any use to them, with those legs?
function Pace.runs(rec) return Health.runPace(rec) >= Pace.HOBBLE end

-- Can they keep up with somebody who walks?
function Pace.able(rec, st)
    return Breath.maxPace(st) > 0 and math.abs(Health.walkInjury(rec)) < Pace.CALL_LIMP
end

-- "Wait!" Heard by the one in front, and by the dead.
function Pace.call(body, rec, st, w, front, fr, d, now)
    if st.callAt ~= nil and now - st.callAt < Pace.CALL_REST then return false end
    if d < Pace.CALL or Pace.able(rec, st) or rec.party == nil or rec.party.why == "fear" then return false end
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    if fr == nil and front:isSneaking() == true or Goals.zombieNear(st, now, x, y, Pace.CALL_QUIET) then return false end
    st.callAt = now
    Pace.count.calls = Pace.count.calls + 1
    Talk.say(rec.id, body, Talk.wording("waitup", Talk.manner(rec, st)))
    HN.tryOnce("pace.noise", Sound.make, body, rec, st, "call", now, x, y, z, false)
    if fr ~= nil then
        local fst = HN.RT.walkState(w)
        if d <= Sound.RADIUS.call and not fst.asleep then
            fst.lead = fst.lead or { heardAt = {}, gone = {} }
            fst.lead.called, fst.lead.calledAt = rec.id, now
            fst.lead.heardAt[rec.id] = now
        end
    end
    HN.log(Store.fullName(rec) .. " can't keep up, and calls out")
    return true
end

---------------------------------------------------------------------------
-- The one in front
---------------------------------------------------------------------------

-- How much it matters to them that this one keeps up.
function Pace.care(rec, st, id, body, now)
    local v = Bond.trust(rec, id) + (Traits.personality(rec, "kindness") - 50) * Pace.KIND + (Traits.personality(rec, "loyalty") - 50) * Pace.LOYAL
    if Goals.zombieNear(st, now, body:getX(), body:getY(), Pace.CALL_QUIET) then v = v - Pace.DEAD end
    if Pace.more ~= nil then v = v + (HN.tryOnce("pace.more", Pace.more, rec, st, id) or 0) end
    return v
end

-- How far off this one is, as far as they know: heard close by, or seen just now; or nil.
local function knows(st, body, id, b, now)
    local d = math.sqrt(HN.dist2(body:getX(), body:getY(), b:getX(), b:getY()))
    if d <= Pace.HEAR and math.abs(math.floor(b:getZ()) - math.floor(body:getZ())) <= 1 then return d end
    local e = st.ppl ~= nil and st.ppl[id] or nil
    if e ~= nil and now - e.at <= Pace.SEEN_MS then return d end
    return nil
end

local function goOn(st) st.pwait, st.pwaitFor = nil, nil end
local function plain(body, st) if st.stride ~= nil then HN.tryOnce("pace.stride", Body.setStride, body, st, 1) end end

-- Back along the way they came.
local function lookBack(body, rec)
    local t = HN.Party.trails[rec.id]
    if t == nil or t.last <= t.first then return end
    local n = math.max(t.first, t.last - 5)
    body:faceLocationF(t.x[n], t.y[n])
end

-- Once a second for somebody who does not go with anybody (HN_Party.step). l: who goes with them.
function Pace.lead(body, rec, st, l, now)
    if l == nil or #l == 0 or not Pace.ON then
        if st.lead ~= nil then st.lead, st.ease = nil, nil goOn(st) plain(body, st) end
        return
    end
    local L = st.lead
    if L == nil then L = { heardAt = {} } st.lead = L end
    if L.gone == nil then L.gone = {} end
    if Goals.urgent(st) then goOn(st) plain(body, st) st.ease, L.called, L.go = nil, nil, nil return end
    if rec.goalX == nil and st.pwait == nil then -- (standing about: nobody is left behind)
        st.ease, L.called, L.waits, L.go = nil, nil, nil, nil
        plain(body, st)
        for i = 1, #l do L.heardAt[l[i]] = now end
        return
    end
    local far, farId, farCare = 0, nil, nil      -- the furthest behind their place they know of
    local late = nil                             -- one who is too far behind
    local missing, missCare = nil, nil           -- one whose steps they no longer hear
    local all = true
    for i = 1, #l do
        local id = l[i]
        local o, b, ost = Store.get(id), HN.RT.bodies[id], HN.RT.walk[id]
        local p = o ~= nil and o.party or nil
        if ost ~= nil and ost.post ~= nil and b ~= nil and ost.goal ~= nil and ost.goal.name == "company" and HN.dist2(b:getX(), b:getY(), body:getX(), body:getY()) <= HN.Flank.LEASH * HN.Flank.LEASH then L.heardAt[id] = now -- (v0.3.9: out on the flank, where they ought to be)
        elseif p ~= nil and b ~= nil and ost ~= nil and p.lost == nil and p.stay == nil and p.why ~= "fear" and not ost.asleep and not Goals.busy(ost) then
            local d = knows(st, body, id, b, now)
            if d ~= nil then
                L.heardAt[id] = now
                -- (v0.3.3: how far off their place in the shape is, so a rear guard is no straggler)
                local far0 = HN.Form ~= nil and HN.Form.reach(rec.id, id) or nil
                local off = far0 ~= nil and math.max(0, far0 - HN.Party.GAP) or (i - 1) * HN.Party.EACH
                if d > math.max(math.min(Pace.WAIT + off, Pace.HEAR - Pace.EDGE), math.min(off + HN.Party.GAP + 3, Pace.HEAR - 0.1)) and not L.gone[id] then late = id end
                d = d - off
                if d <= Pace.WAIT_END + (far0 ~= nil and HN.Form.LOOSE + HN.Form.BAND or 0) then L.gone[id] = nil end
            end
            if L.gone[id] then -- (off on business of their own, or lost: they have waited once)
            elseif d ~= nil then
                if d > Pace.WAIT_END + (far0 ~= nil and HN.Form.LOOSE + HN.Form.BAND or 0) then all = false end -- (in their place, as well as they keep it)
                if d > far then far, farId = d, id end
            else
                all = false
                if L.heardAt[id] == nil then L.heardAt[id] = now end
                if now - L.heardAt[id] >= Pace.QUIET_MS then missing = id end
            end
        end
    end
    if late ~= nil then farId = late end
    if farId ~= nil then farCare = Pace.care(rec, st, farId, body, now) end
    if missing ~= nil then missCare = Pace.care(rec, st, missing, body, now) end
    -- standing and waiting
    if st.pwait ~= nil then
        L.called = nil -- (they are waiting already)
        if all then return goOn(st) end
        if st.pwaitFor == "look" then
            if missing == nil and farId ~= nil then -- (there they are)
                st.pwaitFor = farId
                st.pwait = now + math.min(Pace.WAIT_MOST, Pace.WAIT_MS + farCare * Pace.WAIT_CARE)
                return
            end
            if now < st.pwait then return end
            st.pwaitFor = missing or "gone"
            st.pwait = now + math.min(Pace.WAIT_MOST, Pace.WAIT_MS + (missCare or 0) * Pace.WAIT_CARE) - Pace.LOOK_MS
        end
        if now >= st.pwait then
            if farId ~= nil and far > Pace.WAIT_END then L.gone[farId] = true end
            if missing ~= nil then L.gone[missing] = true end
            goOn(st)
            HN.dlog(Store.fullName(rec) .. " has waited long enough and goes on")
        end
        return
    end
    -- walking
    if all and L.waits ~= nil then
        if L.allAt == nil then L.allAt = now
        elseif now - L.allAt >= Pace.PICK_UP_MS then
            L.allAt = now
            L.waits = L.waits > 1 and L.waits - 1 or nil
        end
    else L.allAt = nil end
    if HN.Form ~= nil and HN.Form.ON then
        -- (v0.3.3) eased toward what the one furthest back can do, not by steps: no stop and start
        local v = Pace.LEAD
        if farId ~= nil and farCare >= Pace.CARES then v = math.max(Pace.CRAWL, math.min(Pace.LEAD, Pace.LEAD - (far - HN.Party.GAP - 0.6) * Pace.DROP)) end
        L.go = (L.go or 1) + (v - (L.go or 1)) * 0.35
        st.ease = math.max(Pace.SLOWEST, math.min(1, L.go))
        Body.setStride(body, st, L.go >= 0.75 and 1 or math.max(0.6, 0.6 + (L.go - Pace.CRAWL) * 0.9))
    elseif farId ~= nil and farCare < Pace.CARES then st.ease = Pace.LEAD
    elseif L.waits ~= nil then st.ease = math.max(Pace.SLOWEST, Pace.SLOW_SHARE - L.waits * Pace.SLOWER)
    elseif far > Pace.SLOW then st.ease = Pace.SLOW_SHARE else st.ease = Pace.LEAD end
    if (L.called ~= nil or late ~= nil or missing ~= nil) and HN.Turns.atDoor(body) then return end -- (not in a doorway: a step on)
    local called = L.called
    L.called = nil
    if called ~= nil then L.gone[called] = nil end
    if called ~= nil then
        local o = Store.get(called)
        local care = o ~= nil and Pace.care(rec, st, called, body, now) or Pace.CARES - 1
        if care < Pace.CARES then
            if o ~= nil and (o.leftBy == nil or Grudge.now() - o.leftBy >= 1440) then
                o.leftBy = Grudge.now()
                Pace.count.left = Pace.count.left + 1
                Grudge.add(o, rec.id, Pace.LEFT, nil, { k = "struck", what = "not waiting for them" })
                HN.log(Store.fullName(rec) .. " hears " .. Store.fullName(o) .. " call and goes on")
            end
            return
        end
    end
    local stop, care = nil, nil
    if called ~= nil then stop, care = called, Pace.care(rec, st, called, body, now)
    elseif late ~= nil and farCare >= Pace.CARES then stop, care = late, farCare
    elseif missing ~= nil and missCare >= Pace.CARES then stop = "look" end
    if stop == nil then return end
    st.pwaitFor = stop
    if stop == "look" then
        st.pwait = now + Pace.LOOK_MS
        Pace.count.looks = Pace.count.looks + 1
    else
        st.pwait = now + math.min(Pace.WAIT_MOST, Pace.WAIT_MS + care * Pace.WAIT_CARE)
        Pace.count.waits = Pace.count.waits + 1
        L.waits = (L.waits or 0) + 1
    end
    if called ~= nil then Talk.say(rec.id, body, Talk.wording("iwait", Talk.manner(rec, st))) end
    st.pwaitTurn = true -- (Walk.holdHook stands them still; then they turn round)
    HN.dlog(Store.fullName(rec) .. (stop == "look" and " no longer hears the others, and looks round" or " waits for " .. Store.fullName(Store.get(stop))))
end

-- Do they stand still where they are on their walk? (Walk.holdHook, with every step of a walk)
Walk.holdHook = function(body, rec, st)
    local now = HN.now()
    if st.pwait ~= nil then
        if Goals.urgent(st) or now > st.pwait + 5000 then goOn(st) else
            if st.pwaitTurn then
                st.pwaitTurn = nil
                body:setVariable("bPathfind", false)
                HN.tryOnce("pace.lookBack", lookBack, body, rec)
            end
            return true
        end
    end
    if HN.Turns ~= nil then return HN.Turns.step(body, rec, st, now) end
    return false
end

-- Whose steps and voice are those? (HN_Sound) One of those they go with.
Sound.oursHook = function(rec, who, id)
    if rec.party == nil and HN.Party.of(rec.id) == nil then return false end
    if who == Sound.PLAYER then
        local p = getSpecificPlayer(0)
        return p ~= nil and HN.Party.with(rec, Grudge.key(p))
    end
    return id ~= nil and HN.Party.with(rec, id)
end

-- A walk at this share of a whole one: the stride (Body.setStride), and the share of the game's own
-- slow walk to blend in (st.ease), or nil for none.
function Pace.stride(v)
    if v >= 0.8 then return v, nil end
    local ease = (v / 0.8 - Pace.SLOW_WALK) / (1 - Pace.SLOW_WALK)
    if ease >= 0.1 then return 0.8, HN.round(ease * 20) / 20 end
    return math.max(0.55, v / (Pace.SLOW_WALK + 0.1 * (1 - Pace.SLOW_WALK))), 0.1
end

-- Does the one in front (an id, or your key) stand waiting for somebody?
function Pace.waits(w)
    local st = Store.get(w) ~= nil and HN.RT.walk[w] or nil
    return st ~= nil and st.pwait ~= nil
end

function Pace.reset()
    for k in pairs(Pace.count) do Pace.count[k] = 0 end
end

return Pace
