local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Body = require "HumanNature/HN_Body"
local Walk = require "HumanNature/HN_Walk"
local Goals = require "HumanNature/HN_Goals"
local Needs = require "HumanNature/HN_Needs"
local Health = require "HumanNature/HN_Health"
local Traits = require "HumanNature/HN_Traits"
local Fight = require "HumanNature/HN_Fight"
local Flee = require "HumanNature/HN_Flee"
local Grey = require "HumanNature/HN_Grey"
local Grudge = require "HumanNature/HN_Grudge"
local Defend = require "HumanNature/HN_Defend"
local Thread = require "HumanNature/HN_Thread"

local Talk = {}
HN.Talk = Talk

Talk.SHOW = 8
Talk.HEARD = 25
Talk.SOUR = 20
Talk.REACH = 6
Talk.LEAVE = 9
Talk.HANDS = 3
Talk.SIDE_COS = 0.34
Talk.CLOSE = 1.2
Talk.SIDE = 5
Talk.KEEP = 0.85
Talk.HOLD_MS = 3000
Talk.ZOMBIE_R = 8
Talk.FACE_MOVE = 0.2
Talk.HURT = 75
Talk.MANNER = 10
Talk.MANNER_GREY = 6
Talk.REFUSE_MS = 4000

Talk.held = {}
Talk.endHook = nil
Talk.willingHook = nil
Talk.mannerHook = nil
Talk.lastSaid = {}

Talk.MANNERS = Thread.VOICES
Talk.NOTES = { "armed", "hurt", "hungry", "thirsty", "tired", "rough", "plain", "sweet" }

local function dist2To(body, player)
    return HN.dist2(body:getX(), body:getY(), player:getX(), player:getY())
end

function Talk.pick(px, py, pz, fx, fy, bodies, cur, seen)
    local fl = math.sqrt(fx * fx + fy * fy)
    if fl < 0.001 then fx, fy, fl = 0, 1, 1 end
    local best, bestScore, bestD2 = nil, nil, nil
    local show2 = Talk.SHOW * Talk.SHOW
    for id, body in pairs(bodies) do
        local dx, dy = body:getX() - px, body:getY() - py
        local d2 = dx * dx + dy * dy
        if d2 <= show2 and math.floor(body:getZ()) == math.floor(pz) then
            local d = math.sqrt(d2)
            local cos = 1
            if d > 0.05 then cos = (dx * fx + dy * fy) / (d * fl) end
            if cos >= Talk.SIDE_COS or (d <= Talk.CLOSE and cos >= 0) then
                local score = d + Talk.SIDE * (1 - cos)
                if id == cur then score = score * Talk.KEEP end
                if (bestScore == nil or score < bestScore) and Body.isAlive(body) and seen(body) then
                    best, bestScore, bestD2 = id, score, d2
                end
            end
        end
    end
    return best, bestD2
end

local function inDanger(st, now, x, y)
    return Goals.urgent(st) or st.swinging == true
        or Goals.zombieNear(st, now, x, y, Talk.ZOMBIE_R)
end

function Talk.inCar(rec, player)
    if rec.ride == nil or HN.Ride == nil or player == nil or player.getVehicle == nil then return false end
    local v = player:getVehicle()
    return v ~= nil and HN.Ride.cars[rec.id] == v
end

function Talk.can(body, rec, st, player, now)
    if math.floor(body:getZ()) ~= math.floor(player:getZ()) or dist2To(body, player) > Talk.REACH * Talk.REACH then return "far" end
    if st.asleep then return "asleep" end
    if inDanger(st, now, body:getX(), body:getY()) and not Talk.inCar(rec, player) then return "danger" end
    local came = Talk.cameHook ~= nil and HN.tryOnce("talk.came", Talk.cameHook, rec, st) == true
    if not came and (Grudge.level(rec, Grudge.key(player)) > Grudge.goodLevel(rec, Grudge.key(player)) + Talk.SOUR or Defend.isHostile(rec, st) and Defend.kills(rec)) then return "wont" end
    if HN.Stance ~= nil and not came then
        local no = HN.tryOnce("talk.stance", HN.Stance.refuses, body, rec, st, player)
        if no ~= nil then return no end
    end
    if Talk.willingHook ~= nil and HN.tryOnce("talk.willing", Talk.willingHook, body, rec, st, player) == false then return "wont" end
    local g = st.goal
    if st.help ~= nil or st.tend ~= nil or st.tended ~= nil then return "busy" end
    if st.fetch ~= nil or st.treat ~= nil or st.meal ~= nil and st.meal.move ~= "forage" and not (rec.held ~= nil and rec.held.gang ~= nil) or st.climbing ~= nil or st.smash ~= nil or st.gun ~= nil and st.gun.doing ~= nil
        or g ~= nil and (g.useAt ~= nil or g.lying ~= nil) or Goals.fixed(st) then return "busy" end
    return nil
end

function Talk.near(body, player)
    if HN.Tend ~= nil and HN.Tend.sameCar(body, player) then return true end
    return math.floor(body:getZ()) == math.floor(player:getZ()) and dist2To(body, player) <= Talk.HANDS * Talk.HANDS
end
Talk.HANDY = {
    hand = true, yield = true, swap = true, tend = true, open = true,
    demand = { food = true, water = true, weapon = true },
    envoy = { give = true, lend = true, take = true, pay = true, less = true, store = true, look = true, yes = true },
    parley = { buyback = true, askfood = true, askwater = true, askcare = true },
    held = { tie = true, untie = true, rescue = true },
    heldwork = { arm = true, disarm = true },
    captive = { untie = true },
}
local function handy(c, does)
    for i = 1, #(does or {}) do
        local e = does[i]
        local h = Talk.HANDY[e[1]]
        if h ~= nil and (h == true or h[e[2]]) and Thread.holds(c, e.cond) then return true end
    end
    return false
end
function Talk.needsHands(c, p)
    if handy(c, p.does) then return true end
    if p.thread == nil then return false end
    local id, step = p.thread, p.to
    if step ~= nil then
        local other, s = string.match(step, "^(.-)/(.*)$")
        if other ~= nil then id, step = other, s end
    end
    local t = Thread.data.threads[id]
    if t == nil then return false end
    if step == nil or step == "" then step = t.start end
    local s = t.steps[step]
    return s ~= nil and handy(c, s.does)
end
Talk.closerHook = nil
Talk.relistHook = nil

function Talk.manner(rec, st)
    if Talk.mannerHook ~= nil then
        local m = HN.tryOnce("talk.manner", Talk.mannerHook, rec, st)
        if m ~= nil then return m end
    end
    local d = Traits.personality(rec, "kindness") - Traits.personality(rec, "temper") + Grey.own(rec, st, "talk.manner") * Talk.MANNER_GREY
    if d >= Talk.MANNER then return "sweet" end
    if d <= -Talk.MANNER then return "rough" end
    return "plain"
end

function Talk.wording(thought, manner)
    local c = Thread.data.count[thought]
    if HN.Manner == nil then return "IGUI_HNT_" .. thought .. "_" .. manner .. "_1" end
    manner = Thread.voiceOf(c, manner)
    local n = c ~= nil and c[manner] or 1
    local keys = {}
    local name = string.gsub(thought, "%.", "_")
    for i = 1, n do keys[i] = "IGUI_HNT_" .. name .. "_" .. manner .. "_" .. math.floor(i) end
    local key = keys[HN.Manner.fresh(keys)]
    HN.Manner.note(key)
    return key
end

function Talk.state(rec)
    if Health.overall(rec) < Talk.HURT then return "hurt" end
    if Needs.level(rec, "thirst") >= 2 then return "thirsty" end
    if Needs.level(rec, "hunger") >= 2 then return "hungry" end
    if Needs.level(rec, "fatigue") >= 2 then return "tired" end
    return "ok"
end

Talk.SHOWS = { { "shaken", "shaken" }, { "they.fear.you", "afraid" }, { "they.grudge", "angry" }, { "they.fond", "fond" }, { "grief.fresh", "grief" }, { "feels.low", "low" }, { "they.wary", "guard" }, { "they.bitten", "hides" }, { "they.ill", "ill" }, { "raining", "wet" } }
function Talk.note(body, rec, st, cur)
    local list = {}
    local h = Fight.weapon(rec.id, body)
    local arm = nil
    if h ~= nil and h.item ~= nil then
        arm = HN.tryOnce("talk.arm", function() return h.item:getDisplayName() end)
        if arm ~= nil then list[#list + 1] = "armed" end
    end
    local how = Talk.state(rec)
    if how ~= "ok" then list[#list + 1] = how end
    local p = st.talk ~= nil and st.talk.player or nil
    if p ~= nil then
        local c = Thread.context(rec.id, rec, st, body, p)
        for _, x in ipairs(Talk.SHOWS) do if Thread.fact(c, x[1]) then list[#list + 1] = x[2] end end
    end
    list[#list + 1] = Talk.manner(rec, st)
    if #list > 1 then
        for i = #list, 1, -1 do if list[i] == cur then table.remove(list, i) end end
    end
    local n = list[ZombRand(#list) + 1]
    if n ~= "armed" then arm = nil end
    return n, arm, "IGUI_HNT_note_" .. n .. "_" .. math.floor(ZombRand(3) + 1)
end

function Talk.text(key, args)
    if args == nil then return getText(key) end
    local w
    if #args == 1 then w = getText(key, args[1]) elseif #args == 2 then w = getText(key, args[1], args[2])
    elseif #args == 3 then w = getText(key, args[1], args[2], args[3]) else w = getText(key, args[1], args[2], args[3], args[4]) end
    return string.upper(string.sub(w, 1, 1)) .. string.sub(w, 2)
end

function Talk.say(id, body, key, args)
    if Talk.held[id] then return false end
    HN.tryOnce("talk.say", function()
        local t = Talk.text(key, args)
        body:addLineChatElement(t, 0.93, 0.90, 0.82)
        if HN.Ride ~= nil and HN.Ride.spoke ~= nil then HN.Ride.spoke(body) end
        local p = args ~= nil and getSpecificPlayer(0) or nil
        if p ~= nil and HN.Chauffeur ~= nil and dist2To(body, p) <= 144 then HN.Chauffeur.heard(t) end
    end)
    return true
end

function Talk.knowsName(rec, player)
    return rec ~= nil and rec.told ~= nil and rec.told[Grudge.key(player)] == true
end
function Talk.knowName(rec, player)
    if Talk.knowsName(rec, player) then return end
    rec.told = rec.told or {}
    rec.told[Grudge.key(player)] = true
    HN.log("you know the name of " .. Store.fullName(rec) .. " now")
end
function Talk.nameFor(rec, player)
    if Talk.knowsName(rec, player) then return Store.fullName(rec) end
    return getText("IGUI_HNT_stranger")
end

Talk.PIN = { "road.come" }
function Talk.pin(c, picks, all)
    for _, id in ipairs(Talk.PIN) do
        local there = false
        for i = 1, #picks do if picks[i].thread == id then there = true end end
        if not there and not Thread.grave(c) then
            for i = 1, #all do if all[i].thread == id then picks[#picks + 1] = all[i] break end end
        end
    end
end
Talk.TAG = { ["road.part"] = "part", ["roof.moveout"] = "evict" }
Talk.TAGS = {
    join = "come", movein = "live", part = "part", evict = "evict", wait = "wait", resume = "resume", gap = "gap", tend = "tend",
    threaten = "threat", demand = "threat", promise = "promise", sorry = "sorry", swap = "swap", name = "name",
    mark = "map", open = { trade = "trade", give = "give", medical = "heal" }, hand = "askfor", heartsaid = "love", recruit = { leave = "leave" },
}
local function tagIn(does)
    for i = 1, #(does or {}) do
        local w = Talk.TAGS[does[i][1]]
        if type(w) == "table" then w = w[does[i][2]] end
        if w ~= nil then return w end
    end
    return nil
end
function Talk.tagOf(p)
    if p.thread == nil then return nil end
    if p.to ~= nil then return tagIn(p.does) end
    if Talk.TAG[p.thread] ~= nil then return Talk.TAG[p.thread] end
    local t = Thread.data.threads[p.thread]
    local s = t ~= nil and t.steps[t.start] or nil
    return s ~= nil and tagIn(s.does) or nil
end
function Talk.hint(c, p)
    if p.to ~= nil or p.thread ~= "road.come" or c.asked == nil or c.asked.ok then return nil end
    local why = c.asked.why
    if HN.Want ~= nil then why = HN.tryOnce("talk.hint", HN.Want.deed, c.rec, c.st, c.who) or why end
    return "IGUI_HNT_hint_" .. tostring(why)
end

local function show(c, key, args, picks, also, alsoArgs)
    local rec, st = c.rec, c.st
    local t = st.talk
    local v = t.view
    v.note, v.arm, v.noteKey = Talk.note(c.body, rec, st, v.note)
    if t.hint ~= nil then v.arm, v.noteKey, t.hint = nil, t.hint, nil end
    v.line, v.args, v.also, v.alsoArgs = key, args, also, alsoArgs
    if HN.Chauffeur ~= nil then
        HN.tryOnce("talk.towns", function()
            HN.Chauffeur.heard(Talk.text(key, args))
            if also ~= nil then HN.Chauffeur.heard(Talk.text(also, alsoArgs)) end
        end)
    end
    v.who = Talk.nameFor(rec, t.player)
    t.list = picks == nil
    if picks == nil then
        picks = {}
        local all = Thread.gather(c, t.said)
        if t.over then
            local l, full = {}, all
            for i = 1, #all do if HN.Flow.free(all[i].thread, all[i].press or all[i].v) then l[#l + 1] = all[i] end end
            for _, id in ipairs(Talk.PIN) do
                for i = 1, #full do if full[i].thread == id and not HN.Flow.free(id, full[i].press or full[i].v) then l[#l + 1] = full[i] end end
            end
            all = l
        end
        local from = t.from or 0
        if from >= #all then from = 0 end
        for i = from + 1, math.min(#all, from + Thread.TOP) do picks[#picks + 1] = all[i] end
        if from == 0 then Talk.pin(c, picks, all) end
        t.from = from
        if #all > Thread.TOP then picks[#picks + 1] = { act = "more", key = "IGUI_HNT_more" } end
        picks[#picks + 1] = { act = "bye", key = "IGUI_HNT_bye" }
    end
    v.picks = picks
    v.n = (v.n or 0) + 1
end

local function goOn(c, key, args)
    local Flow, t, rec, who = HN.Flow, c.st.talk, c.rec, c.who
    local cur, also, alsoArgs, picks = t.cur, nil, nil, nil
    local margin, why = Flow.margin(c.body, rec, c.st, who)
    if t.over then
        t.saidAt = HN.now()
    elseif margin < (Flow.roll() * 2 - 1) * Flow.GREY then
        t.over, t.why = true, why
        also, alsoArgs = Thread.enter(c, "flow.wrap", nil, t.manner)
        t.cur = cur
        HN.log(Store.fullName(rec) .. " has other things to do than talk (" .. tostring(why) .. ")")
    else
        local on = Flow.turn(c, cur, t.said, t.manner, margin)
        if on ~= nil then
            t.said[on] = true
            also, alsoArgs, picks = Thread.enter(c, on, nil, t.manner)
            if also ~= nil then cur = t.cur Flow.took(c, on, Thread.press(c, on), "theirs") end
        end
        if picks == nil then
            picks = Flow.leads(c, cur, t.said)
            if picks ~= nil then
                picks[#picks + 1] = { act = "else", key = "IGUI_HNT_more" }
                picks[#picks + 1] = { act = "bye", key = "IGUI_HNT_bye" }
            end
        end
    end
    c.known = {}
    show(c, key, args, picks, also, alsoArgs)
end

local function holdOn(c)
    local Flow, t = HN.Flow, c.st.talk
    if t.over or t.held or not Flow.ON or Flow.glad[c.rec.id] then return false end
    t.held = true
    local margin = Flow.margin(c.body, c.rec, c.st, c.who)
    if margin < Flow.HOLD or Flow.roll() >= (Flow.CHAT[t.manner] or 0.4) then return false end
    local id, press = Thread.raise(c, t.said)
    if id == nil then return false end
    local key, args = Thread.enter(c, "flow.holdon", nil, t.manner)
    local also, alsoArgs, picks = Thread.enter(c, id, nil, t.manner)
    if key == nil or also == nil or picks == nil then return false end
    t.said[id] = true
    Flow.took(c, id, press, "theirs")
    c.known = {}
    show(c, key, args, picks, also, alsoArgs)
    return true
end

function Talk.begin(id, player)
    local RT = HN.RT
    local body, rec, st = RT.bodies[id], Store.get(id), RT.walkState(id)
    if body == nil or rec == nil or not Body.isAlive(body) then return "far" end
    if st.talk ~= nil then return "busy" end
    local now = HN.now()
    local why = Talk.can(body, rec, st, player, now)
    if why ~= nil then
        if (why == "wont" or why == "weapon" or why == "busy" or why == "danger") and (st.refusedAt == nil or now - st.refusedAt >= Talk.REFUSE_MS) then
            st.refusedAt = now
            Talk.say(id, body, Talk.wording(why == "wont" and "wont" or why == "weapon" and "putaway" or why == "danger" and "notnowdead" or "notnow", Talk.manner(rec, st)))
            HN.log(Store.fullName(rec) .. " will not talk now (" .. why .. ")")
        end
        return why
    end
    local t = { player = player, at = now, till = now + Talk.HOLD_MS, manner = Talk.manner(rec, st), said = {}, view = {} }
    local stepping = st.wary ~= nil
    if HN.Stance ~= nil then t.back = HN.Stance.drop(body, rec, st, now) end
    local g = st.goal
    if st.meal ~= nil and st.meal.move == "forage" and HN.Meal ~= nil then HN.Meal.stop(st) end
    if g ~= nil then
        g.paused = true
        Goals.stopUse(g)
    elseif rec.goalX ~= nil and t.back == nil and not stepping then
        t.back = { x = rec.goalX, y = rec.goalY, z = rec.goalZ }
    end
    st.talk = t
    Talk.held[id] = true
    if rec.goalX ~= nil and not (Talk.walks(rec, st, player) and HN.Party.moving(rec.party.w, now)) then
        Walk.halt(body, rec)
        HN.tryOnce("talk.stop", function() body:setMoving(false) end)
    end
    Talk.face(body, t)
    local first = "open"
    local m = HN.Meet.met(rec, Grudge.key(player))
    if Talk.knowsName(rec, player) or m ~= nil and (m.n or 1) > 1 then first = "again" end
    if HN.Word ~= nil then HN.tryOnce("word.again", HN.Word.again, rec, Grudge.key(player), body, st) end
    local c = Thread.context(id, rec, st, body, player)
    local raised, press = Thread.raise(c)
    local margin, why = HN.Flow.margin(body, rec, st, Grudge.key(player))
    if margin < 0 then
        t.over, t.why = true, why
        if raised ~= nil and not HN.Flow.free(raised, press) then raised = nil end
    end
    local key, args, picks = nil, nil, nil
    local cutT, cutS, danger = HN.Manner.resume(rec, Grudge.key(player))
    if cutT ~= nil then
        t.said[cutT] = true
        key, args, picks = Thread.enter(c, cutT, cutS, t.manner, true)
        if picks ~= nil then key, args = Talk.wording(danger and "whereleft" or "yousaid", t.manner), nil else key = nil end
    elseif raised ~= nil then
        t.said[raised] = true
        if string.sub(raised, 1, 5) == "help." and HN.Word ~= nil then HN.Word.mark(rec, Grudge.key(player), "want") end
        key, args, picks = Thread.enter(c, raised, nil, t.manner)
        HN.Flow.took(c, raised, press, "theirs")
    elseif t.over then
        key, args = Thread.enter(c, why == "out" and "flow.rested" or "flow.wrap", nil, t.manner)
        t.cur = nil
    end
    if key == nil then key, args, picks = Talk.wording(first, t.manner), nil, nil end
    show(c, key, args, picks)
    if HN.Stance ~= nil then HN.Stance.entry(st, Grudge.key(player)).greeted = true end
    HN.log(Store.fullName(rec) .. " stops to talk to you (" .. t.manner .. (t.back ~= nil and "; was on the way somewhere" or "") .. ")")
    return nil
end

Talk.TRAIL = 18
function Talk.walks(rec, st, player)
    local p, g = rec.party, st.goal
    return p ~= nil and p.lost == nil and p.stay == nil and rec.ride == nil and g ~= nil and g.name == "company" and p.w == Grudge.key(player) and st.ord == nil
end
function Talk.along(body, rec, st, now)
    local t = st.talk
    if not Talk.walks(rec, st, t.player) then t.walking = nil return false end
    local far = dist2To(body, t.player)
    if HN.Party.moving(rec.party.w, now) or far > 3.2 * 3.2 then
        t.walking, t.fx = true, nil
        if t.walkAt == nil or now - t.walkAt >= 1000 or now < t.walkAt then
            t.walkAt = now
            HN.tryOnce("talk.along", HN.Party.follow, body, rec, st, st.goal, now)
        end
        return true
    end
    if t.walking then
        t.walking = nil
        st.goal.keep, st.goal.paused = nil, true
        if rec.goalX ~= nil then Walk.halt(body, rec) end
        HN.Party.setPace(body, st, st.goal, 0)
    end
    return false
end

function Talk.face(body, t)
    local x, y = t.player:getX(), t.player:getY()
    if t.fx ~= nil and HN.dist2(x, y, t.fx, t.fy) < Talk.FACE_MOVE * Talk.FACE_MOVE and HN.now() - t.faceAt < 1000 then return end
    if HN.dist2(x, y, body:getX(), body:getY()) < 0.01 then return end
    t.fx, t.fy, t.faceAt = x, y, HN.now()
    HN.tryOnce("talk.face", function() body:faceLocationF(x, y) end)
end

function Talk.renew(id)
    local st = HN.RT.walk[id]
    if st == nil or st.talk == nil then return false end
    st.talk.till = HN.now() + Talk.HOLD_MS
    return true
end

function Talk.view(id)
    local st = HN.RT.walk[id]
    return st ~= nil and st.talk ~= nil and st.talk.view or nil
end

function Talk.choose(id, i)
    local body, rec, st = HN.RT.bodies[id], Store.get(id), HN.RT.walkState(id)
    if body == nil or rec == nil or st.talk == nil then return nil end
    local t = st.talk
    local p = t.view.picks[i]
    if p == nil then return nil end
    local c = Thread.context(id, rec, st, body, t.player)
    t.saidAt = HN.now()
    if p.act == "bye" then
        if HN.tryOnce("talk.holdOn", holdOn, c) == true then return true end
        Talk.finish(id, "bye")
        return "end"
    end
    if p.act == "more" or p.act == "else" then
        t.from = p.act == "more" and (t.from or 0) + Thread.TOP or 0
        show(c, t.view.line, t.view.args, nil, t.view.also, t.view.alsoArgs)
        return true
    end
    if not Talk.near(body, t.player) and Talk.needsHands(c, p) then
        if Talk.closerHook ~= nil then HN.tryOnce("talk.closer", Talk.closerHook, t.player) end
        return true
    end
    local key, args, picks, leaves
    if p.to == nil then
        t.said[p.thread], t.from = true, 0
        HN.Flow.took(c, p.thread, p.press or p.v, p.lead and "lead" or nil)
        if p.thread == "road.come" then
            local ok, why = HN.Party.would(rec, st, c.who)
            c.asked = { ok = ok, why = why }
            c.comes = c.asked
        end
        key, args, picks, leaves = Thread.enter(c, p.thread, nil, t.manner)
        t.hint = Talk.hint(c, p)
    else
        key, args, picks, leaves = Thread.pick(c, p, t.manner)
        if t.cur ~= nil and t.cur[1] ~= p.thread and not t.said[t.cur[1]] then
            t.said[t.cur[1]] = true
            HN.Flow.took(c, t.cur[1], Thread.press(c, t.cur[1]), "lead")
        end
        HN.Flow.felt(st, "deep")
    end
    if key == nil then key, args = Talk.wording("again", t.manner), nil end
    if leaves then
        t.last, t.lastArgs = key, args
        Talk.finish(id, "cut")
        return "end"
    end
    c.known = {}
    if picks == nil then goOn(c, key, args) else show(c, key, args, picks) end
    if picks == nil and Talk.chimeHook ~= nil then HN.tryOnce("talk.chime", Talk.chimeHook, id, t) end
    return true
end

function Talk.bring(id, thread)
    local body, rec, st = HN.RT.bodies[id], Store.get(id), HN.RT.walkState(id)
    if body == nil or rec == nil or st.talk == nil then return false end
    local t = st.talk
    local c = Thread.context(id, rec, st, body, t.player)
    t.said[thread], t.from = true, 0
    local key, args, picks = Thread.enter(c, thread, nil, t.manner)
    if key == nil then return false end
    c.known = {}
    show(c, key, args, picks)
    return true
end

function Talk.tell(id, thought)
    local body, rec, st = HN.RT.bodies[id], Store.get(id), HN.RT.walkState(id)
    if body == nil or rec == nil then return end
    local key = Talk.wording(thought, Talk.manner(rec, st))
    if st.talk == nil then return Talk.say(id, body, key) end
    st.talk.saidAt = HN.now()
    if thought == "gift" or thought == "giftneed" then HN.Flow.felt(st, "gift") elseif thought == "treated" then HN.Flow.felt(st, "care") elseif thought == "swapdone" or thought == "swaprichdone" then HN.Flow.felt(st, "deal") end
    show(Thread.context(id, rec, st, body, st.talk.player), key, nil, nil)
end
Talk.chimeHook = nil
Talk.panelHook = nil

Talk.LAST_WORD = { bye = "bye", danger = "danger", left = "left" }

function Talk.finish(id, why)
    local st = HN.RT.walk[id]
    Talk.held[id] = nil
    if st == nil or st.talk == nil then return end
    local t = st.talk
    st.talk = nil
    local body, rec = HN.RT.bodies[id], Store.get(id)
    if body ~= nil and rec ~= nil and Body.isAlive(body) then
        local word = Talk.LAST_WORD[why]
        if word == "bye" and t.over then word, t.last = nil, nil end
        if word == "bye" and HN.Party.kin(rec, Grudge.key(t.player)) and ZombRand(3) ~= 0 then word = nil end
        if word ~= nil then Talk.say(id, body, Talk.wording(word, t.manner)) elseif t.last ~= nil then Talk.say(id, body, t.last, t.lastArgs) end
        local back = t.back
        if back ~= nil and rec.goalX == nil and st.goal == nil and st.down == nil then
            Walk.go(body, rec, st, back.x, back.y, back.z, nil, nil, "on after a talk")
        elseif back ~= nil and st.fleeing and st.prevGoalX == nil then
            st.prevGoalX, st.prevGoalY, st.prevGoalZ = back.x, back.y, back.z
        end
        if st.goal == nil then Goals.news(id) end
        HN.log(Store.fullName(rec) .. " is done talking to you (" .. why .. ")" .. (back ~= nil and " and goes on to " .. back.x .. "," .. back.y or ""))
    end
    if rec ~= nil then HN.tryOnce("manner.over", HN.Manner.over, rec, t, why) end
    if why == "left" and HN.Word ~= nil and rec ~= nil then HN.Word.mark(rec, Grudge.key(t.player), "left") end
    if HN.Press ~= nil and body ~= nil and rec ~= nil and Body.isAlive(body) then HN.tryOnce("press.after", HN.Press.after, id, t, body, rec, st) end
    if Talk.endHook ~= nil then HN.tryOnce("talk.end", Talk.endHook, id, why) end
end

function Talk.breaks(body, rec, st, now)
    local t = st.talk
    if body == nil or rec == nil or not Body.isAlive(body) or t.player:isDead() then return "gone" end
    if now > t.till then return "lost" end
    if st.foe ~= nil or st.away ~= nil or st.warn ~= nil and st.warn.guard then return "you" end
    if inDanger(st, now, body:getX(), body:getY()) and not Talk.inCar(rec, t.player) then return "danger" end
    if st.treat ~= nil then return "wound" end
    if math.floor(body:getZ()) ~= math.floor(t.player:getZ()) or dist2To(body, t.player) > (t.walking and Talk.TRAIL * Talk.TRAIL or Talk.LEAVE * Talk.LEAVE) then return "left" end
    if rec.goalX ~= nil and not t.walking or st.fetch ~= nil or st.asleep then return "sent" end
    return nil
end

function Talk.waits(id, body, rec, st, now)
    local t, Flow = st.talk, HN.Flow
    if not Flow.ON or t.waitAt ~= nil and now < t.waitAt then return nil end
    t.waitAt = now + Flow.LOOK_MS
    t.saidAt = t.saidAt or t.at
    if st.tend ~= nil or Talk.busyHook ~= nil and Talk.busyHook(id) == true then t.saidAt = now return nil end
    if t.over then return now - t.saidAt > Flow.GO_MS and "theirs" or nil end
    local quiet = math.max(0, now - t.saidAt - Flow.GRACE_MS) / 1000 * Flow.SILENCE
    if quiet <= 0 and now - t.saidAt < Flow.GRACE_MS / 2 then return nil end
    local margin, why = Flow.margin(body, rec, st, Grudge.key(t.player))
    if margin - quiet >= 0 then return nil end
    t.why = why
    local c = Thread.context(id, rec, st, body, t.player)
    t.last, t.lastArgs = Thread.enter(c, "flow.wrap", nil, t.manner)
    return "theirs"
end
Talk.busyHook = nil

function Talk.step(now)
    for id, _ in pairs(Talk.held) do
        local st = HN.RT.walk[id]
        if st ~= nil and st.talk ~= nil and st.talk.walking == nil and Store.get(id) ~= nil and Store.get(id).goalX ~= nil and Talk.walks(Store.get(id), st, st.talk.player) then st.talk.walking = true end
        if st == nil or st.talk == nil then
            Talk.finish(id, "gone")
            if Talk.endHook ~= nil then HN.tryOnce("talk.end", Talk.endHook, id, "gone") end
            return
        end
        local why = Talk.breaks(HN.RT.bodies[id], Store.get(id), st, now) or HN.tryOnce("talk.waits", Talk.waits, id, HN.RT.bodies[id], Store.get(id), st, now)
        if why ~= nil then
            Talk.finish(id, why)
            return
        end
        if not HN.tryOnce("talk.walk", Talk.along, HN.RT.bodies[id], Store.get(id), st, now) then Talk.face(HN.RT.bodies[id], st.talk) end
        HN.tryOnce("talk.relist", Talk.relist, id, HN.RT.bodies[id], Store.get(id), st)
    end
end

function Talk.relist(id, body, rec, st)
    local t = st.talk
    local near = Talk.near(body, t.player)
    if t.near == nil or t.near == near then t.near = near return end
    if not t.list or t.over or st.tend ~= nil or Talk.busyHook ~= nil and Talk.busyHook(id) == true then return end
    t.near = near
    show(Thread.context(id, rec, st, body, t.player), t.view.line, t.view.args, nil, t.view.also, t.view.alsoArgs)
    if Talk.relistHook ~= nil then Talk.relistHook(id) end
end

function Talk.reset()
    Talk.held, Talk.lastSaid = {}, {}
end

return Talk
