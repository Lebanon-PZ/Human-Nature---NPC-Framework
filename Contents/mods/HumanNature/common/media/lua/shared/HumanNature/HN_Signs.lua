local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Body = require "HumanNature/HN_Body"
local Walk = require "HumanNature/HN_Walk"
local Traits = require "HumanNature/HN_Traits"
local Places = require "HumanNature/HN_Places"
local Goals = require "HumanNature/HN_Goals"
local Fight = require "HumanNature/HN_Fight"
local Grey = require "HumanNature/HN_Grey"
local Grudge = require "HumanNature/HN_Grudge"
local Defend = require "HumanNature/HN_Defend"
local Meet = require "HumanNature/HN_Meet"
local Stance = require "HumanNature/HN_Stance"
local Bond = require "HumanNature/HN_Bond"
local Sound = require "HumanNature/HN_Sound"

local Signs = {}
HN.Signs = Signs

Signs.ON = true
Signs.READ_R = 25
Signs.MEANT_COS = 0.5
Signs.EASE = 6
Signs.INSULT, Signs.DOWN = 1.5, 0.75
Signs.AGAIN_MS = 10000
Signs.TRUST, Signs.TRUST_GREY = 12, 4
Signs.HALT_MS = 5000
Signs.WAIT_MS = 6000
Signs.CEASE = 70
Signs.FAR = 5
Signs.QUIET_R = 15
Signs.CALL_R = 45
Signs.CALL_LOUD = 12
Signs.CALL_BY = 8
Signs.CALL_MS = 10000
Signs.LISTEN_MS = 5000
Signs.ANSWERS = 2
Signs.HUSH, Signs.HUSH_GREY = 70, 10
Signs.VAR, Signs.PLAYED = "HNSign", "HNSignPlayed"
Signs.MS = { wave = 1700, bye = 2850, stop = 2350, stop2h = 2000, thanks = 1500, up = 1700, insult = 1700, no = 2000, yes = 2000, shrug = 1700 }
Signs.KIND = { wavehi = "hello", wavebye = "bye", salute = "hello", thankyou = "kind", thumbsup = "kind", clap = "kind",
    insult = "insult", thumbsdown = "down", stop = "stop", freeze = "stop", comehere = "come", followme = "follow", comefront = "come",
    surrender = "hands", ceasefire = "cease" }
Signs.ALL = { hands = true, cease = true }
Signs.kindHook = nil
Signs.givesHook = nil
Signs.more = {}
Signs.last = nil
Signs.active = {}
local hands = nil

function Signs.can(body, rec, st)
    if not Signs.ON or body == nil or not Body.isAlive(body) then return false end
    if rec.goalX ~= nil or (Body.paces[body] or 0) ~= 0 or st.sign ~= nil or st.asleep or st.swinging or st.down ~= nil or st.fleeing then return false end
    if st.meal ~= nil or st.treat ~= nil or st.fetch ~= nil or st.climbing ~= nil or st.smash ~= nil or st.foe ~= nil or st.away ~= nil then return false end
    if st.gun ~= nil and st.gun.doing ~= nil or st.ill ~= nil and st.ill.till ~= nil then return false end
    local g = st.goal
    return not (g ~= nil and (g.useAt ~= nil or g.lying ~= nil) or Goals.fixed(st))
end

function Signs.show(body, rec, st, move)
    if not Signs.can(body, rec, st) then return false end
    if move == "stop" then
        local h = Fight.weapon(rec.id, body)
        if h ~= nil and (h.gun or Fight.stance(h) == "2h") then move = "stop2h" end
    end
    local ok = HN.tryOnce("signs.show", function()
        body:setVariable(Signs.PLAYED, false)
        body:setVariable(Signs.VAR, move)
        return true
    end)
    if ok ~= true then return false end
    st.sign = { move = move, till = HN.now() + Signs.MS[move], body = body }
    Signs.active[rec.id] = true
    HN.dlog(Store.fullName(rec) .. " signs: " .. move)
    return true
end

local function over(id, st)
    Signs.active[id] = nil
    local s = st ~= nil and st.sign or nil
    if s == nil then return end
    st.sign = nil
    if s.body:getCurrentSquare() == nil then return end
    HN.tryOnce("signs.over", function() s.body:setVariable(Signs.VAR, "") end)
end
Signs.over = over

function Signs.step(now)
    for id in pairs(Signs.active) do
        local st, rec = HN.RT.walk[id], Store.get(id)
        if st == nil or st.sign == nil or rec == nil or now >= st.sign.till or rec.goalX ~= nil or st.swinging or st.fleeing or st.down ~= nil or HN.RT.bodies[id] ~= st.sign.body then
            over(id, st)
            return
        end
    end
end

local function answer(id, move)
    HN.RT.after(0.5 + ZombRand(50) / 100, function()
        local body, rec = HN.RT.bodies[id], Store.get(id)
        if body ~= nil and rec ~= nil then Signs.show(body, rec, HN.RT.walkState(id), move) end
    end)
end

local function face(body, x, y)
    if HN.dist2(body:getX(), body:getY(), x, y) > 0.01 then HN.tryOnce("signs.face", function() body:faceLocationF(x, y) end) end
end

function Signs.inView(body, x, y)
    return (x - body:getX()) * body:getForwardDirectionX() + (y - body:getY()) * body:getForwardDirectionY() >= 0
end

local function busy(st)
    local g = st.goal
    return st.talk ~= nil or st.asleep or st.swinging or st.down ~= nil or st.meal ~= nil or st.treat ~= nil or st.fetch ~= nil or st.chal ~= nil
        or Goals.urgent(st) or Goals.fixed(st) or (g ~= nil and (g.useAt ~= nil or g.lying ~= nil))
end

local function hold(body, rec, st, who, now, ms)
    local w = Stance.watch(body, rec, st, who, now)
    w.till = now + ms
    w.hold = w.till
    return w
end

local function stanceTo(body, rec, st, who, player, d, now)
    if player == nil then return Stance.toward(st, who) or "wary" end
    if Stance.test ~= nil then return Stance.test end
    local v = Stance.weigh(body, rec, st, who, Stance.testYou or Stance.you(player, now), d, false)
    return Stance.kind(body, rec, st, v, player, now)
end

function Signs.read(body, rec, st, who, kind, x, y, player)
    local now = HN.now()
    local name = Store.fullName(rec)
    local e = Stance.entry(st, who)
    local d = math.sqrt(HN.dist2(body:getX(), body:getY(), x, y))
    if kind == "hands" or kind == "cease" then
        if player == nil then return nil end
        if kind == "hands" then
            local m = Meet.face(rec, who, Places.now())
            m.calm = Places.now()
        end
        if st.foe == nil and (st.warn == nil or kind == "cease") then return kind == "hands" and "sees" or nil end
        local hostile = st.foe ~= nil and st.foe.hostile or st.warn ~= nil and not st.warn.guard and not st.warn.threat
        local stops
        if hostile then stops = kind == "hands" and Traits.personality(rec, "kindness") >= Defend.KIND_STOP
        elseif kind == "hands" then stops = true
        else stops = Grey.over(rec, st, "signs.cease", Signs.CEASE - Traits.personality(rec, "temper"), 10, now) end
        if kind == "hands" and Signs.givesHook ~= nil and st.foe ~= nil and HN.tryOnce("signs.gives", Signs.givesHook, body, rec, st, player, now) == true then return "stops" end
        if stops then
            Defend.yield(body, rec, st, kind == "hands" and "you put your hands up" or "you signed to stop")
            return "stops"
        end
        HN.log(name .. " sees your " .. (kind == "hands" and "hands up" or "sign to stop") .. " and does not care")
        return "ignores"
    end
    if busy(st) then return nil end
    if e.signs == nil then e.signs = {} end
    local again = e.signs[kind] ~= nil and now - e.signs[kind] < Signs.AGAIN_MS
    e.signs[kind] = now
    if kind == "hello" or kind == "bye" then
        if not e.waved and kind == "hello" then
            e.waved = true
            e.eased = Signs.EASE
        end
        local k = stanceTo(body, rec, st, who, player, d, now)
        if k ~= "ease" and k ~= "wary" then return "ignores" end
        face(body, x, y)
        if again then return "seen" end
        if k == "wary" and not Grey.over(rec, st, "signs.wave", Traits.personality(rec, "kindness") - Traits.personality(rec, "loner"), 10, now) then
            HN.dlog(name .. " sees the wave, and is a little easier")
            return "seen"
        end
        e.greeted = true
        answer(rec.id, kind == "bye" and "bye" or "wave")
        return "waves"
    end
    local k = stanceTo(body, rec, st, who, player, d, now)
    if kind == "kind" then
        if k == "against" or k == "afraid" then return "ignores" end
        if again then return "seen" end
        Bond.deed(rec, who, "word", player ~= nil and "you" or "them")
        if k ~= "ease" then return "seen" end
        face(body, x, y)
        answer(rec.id, "up")
        return "likes"
    end
    if kind == "insult" or kind == "down" then
        if again then return "seen" end
        Grudge.add(rec, who, (kind == "insult" and Signs.INSULT or Signs.DOWN) * Bond.forgive(rec, who), nil, { k = "struck", what = "an insult" })
        face(body, x, y)
        HN.log(name .. " does not take that sign kindly")
        if kind == "insult" and k ~= "afraid" and Grey.over(rec, st, "signs.back", Traits.personality(rec, "temper") - 50, 10, now) then
            answer(rec.id, "insult")
            return "returns"
        end
        return "minds"
    end
    if kind == "stop" then
        if k ~= "ease" and k ~= "wary" then return "ignores" end
        local went = rec.goalX ~= nil
        hold(body, rec, st, who, now, Signs.HALT_MS)
        if rec.goalX ~= nil then Walk.halt(body, rec) end
        face(body, x, y)
        HN.log(name .. (went and " stops at the sign" or " stays where they are at the sign"))
        return "halts"
    end
    if kind == "follow" and player ~= nil and HN.Party ~= nil then
        local p = rec.party
        if p ~= nil and p.w == who and p.lost == nil then
            if p.stay == nil then return "seen" end
            HN.Party.stay(rec, nil)
            return "comes"
        end
        local ok, why = false, nil
        if k == "ease" then ok, why = HN.Party.would(rec, st, who) end
        if ok then
            face(body, x, y)
            HN.Party.join(rec, who, why)
            answer(rec.id, "up")
            return "comes"
        end
        kind = "come"
    end
    if kind == "come" then
        if k ~= "ease" and k ~= "wary" then return "ignores" end
        face(body, x, y)
        if k == "ease" and Grey.over(rec, st, "signs.come", Bond.trust(rec, who) - Signs.TRUST, Signs.TRUST_GREY, now) then
            if Signs.goTo(body, rec, st, who, x, y, now, "over to somebody who beckoned") then
                HN.log(name .. " comes over at the sign")
                return "comes"
            end
            return "seen"
        end
        if not again then answer(rec.id, k == "ease" and "shrug" or "no") end
        HN.log(name .. " does not come: they do not know them well enough")
        return "refuses"
    end
    if Signs.more[kind] ~= nil then return HN.tryOnce("signs.more", Signs.more[kind], body, rec, st, who, k) end
    return nil
end

function Signs.goTo(body, rec, st, who, x, y, now, why)
    local bx, by, z = body:getX(), body:getY(), math.floor(body:getZ())
    local d = math.sqrt(HN.dist2(bx, by, x, y))
    if d <= 2 then
        hold(body, rec, st, who, now, Signs.WAIT_MS)
        return true
    end
    local sq = Body.findFreeSquare(math.floor(x + (bx - x) / d * 1.5), math.floor(y + (by - y) / d * 1.5), z, 0, 1)
    if sq == nil then return false end
    hold(body, rec, st, who, now, Signs.WAIT_MS + d * 1000)
    Walk.go(body, rec, st, sq:getX(), sq:getY(), z, nil, nil, why)
    return true
end

function Signs.fromPlayer(player, sign)
    if not Signs.ON or player == nil or player:isDead() then return 0 end
    local ordered = HN.Order ~= nil and HN.tryOnce("order.sign", HN.Order.sign, player, sign) == true
    local kind = Signs.KIND[sign] or Signs.kindHook ~= nil and HN.tryOnce("signs.kind", Signs.kindHook, sign) or nil
    if kind == nil then return 0 end
    if kind == "hands" then
        hands = { at = HN.now(), player = player }
        Stance.reset()
    end
    local x, y, z = player:getX(), player:getY(), math.floor(player:getZ())
    local who, n = Grudge.key(player), 0
    for id, body in pairs(HN.RT.bodies) do
        local st, bx, by = HN.RT.walkState(id), body:getX(), body:getY()
        if st.seesPlayer and not st.asleep and math.floor(body:getZ()) == z and HN.dist2(x, y, bx, by) <= Signs.READ_R * Signs.READ_R
            and Body.isAlive(body) and Signs.inView(body, x, y) and not (ordered and Store.get(id).party ~= nil and Store.get(id).party.w == who)
            and (Signs.ALL[kind] or player:getDotWithForwardDirection(bx, by) >= Signs.MEANT_COS) then
            local did = HN.tryOnce("signs.read", Signs.read, body, Store.get(id), st, who, kind, x, y, player)
            Signs.last = { id = id, who = who, kind = kind, did = did }
            n = n + 1
        end
    end
    return n
end

function Signs.handsUp(player, now)
    if hands == nil or hands.player ~= player then return false end
    if now - hands.at < 1000 then return true end
    if player:getVariableBoolean("EmotePlaying") == true and player:getVariableString("emote") == "surrender" then return true end
    hands = nil
    return false
end

local function spot(who)
    local o = HN.RT.bodies[who]
    if o ~= nil then return o:getX(), o:getY(), o end
    local p = getSpecificPlayer(0)
    if p ~= nil and Grudge.key(p) == who then return p:getX(), p:getY(), nil end
    return nil
end

function Signs.greet(body, rec, st, who)
    if not Signs.can(body, rec, st) then return false end
    local x, y, o = spot(who)
    if x == nil then return false end
    local now, bx, by = HN.now(), body:getX(), body:getY()
    local d = math.sqrt(HN.dist2(bx, by, x, y))
    if not Goals.zombieNear(st, now, bx, by, Signs.QUIET_R) and not Grey.over(rec, st, "signs.far", d - Signs.FAR, 2, now) then return false end
    face(body, x, y)
    if not Signs.show(body, rec, st, "wave") then return false end
    if o ~= nil then
        local ost = HN.RT.walkState(who)
        if Meet.sees(ost, rec.id, now) and Signs.inView(o, bx, by) then
            HN.tryOnce("signs.read", Signs.read, o, Store.get(who), ost, rec.id, "hello", bx, by, nil)
        end
    end
    return true
end

local function callBack(id, thought, loud)
    HN.RT.after(0.6 + ZombRand(80) / 100, function()
        local body, rec = HN.RT.bodies[id], Store.get(id)
        if body == nil or rec == nil or not Body.isAlive(body) then return end
        local st, now = HN.RT.walkState(id), HN.now()
        if st.talk ~= nil or st.asleep or Goals.urgent(st) then return end
        local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
        if Goals.zombieNear(st, now, x, y, Signs.QUIET_R) then return end
        HN.Talk.say(id, body, HN.Talk.wording(thought, HN.Talk.manner(rec, st)))
        if loud then HN.tryOnce("signs.voice", HN.Voice.say, body, rec, "ShoutHey") end
        HN.tryOnce("signs.callNoise", Sound.make, body, rec, st, loud and "shout" or "call", now, x, y, z, false)
    end)
end

local shout = { at = nil, n = 0 }
function Signs.called(body, rec, st, now, x, y, z, felt)
    local player = getSpecificPlayer(0)
    if HN.Order ~= nil and HN.Order.said ~= nil and now - HN.Order.said < 6000 and HN.Party.with(rec, Grudge.key(player)) then return "" end
    if not Signs.ON or player == nil or felt > Signs.CALL_R then return nil end
    if st.talk ~= nil or st.asleep or st.swinging or st.down ~= nil or st.chal ~= nil or Goals.urgent(st) then return nil end
    local who = Grudge.key(player)
    local bx, by = body:getX(), body:getY()
    local e = Stance.entry(st, who)
    local friend, sees = Bond.friend(rec, who), st.seesPlayer == true
    local with = HN.Party ~= nil and HN.Party.with(rec, who) == true
    local d = math.sqrt(HN.dist2(bx, by, player:getX(), player:getY()))
    if Goals.zombieNear(st, now, bx, by, Signs.QUIET_R) then
        if sees and (friend or with) then answer(rec.id, "wave") return " and waves: the dead are too near to answer" end
        return nil
    end
    local again = e.shoutAt ~= nil and now - e.shoutAt < Signs.CALL_MS
    local wary = st.wary
    st.wary = nil
    local hands = busy(st) or Goals.busy(st)
    st.wary = wary
    local loud = felt > Signs.CALL_LOUD
    local function reply(thought)
        if again then return end
        e.shoutAt = now
        callBack(rec.id, thought, loud)
    end
    local function look()
        if hands then return end
        if not with then
            local w = hold(body, rec, st, who, now, Signs.LISTEN_MS)
            if rec.goalX ~= nil and w ~= nil then Walk.halt(body, rec) end
        end
        if rec.goalX == nil then face(body, x + 0.5, y + 0.5) st.senseAt = now end
    end
    local function did(what) Signs.last = { id = rec.id, who = who, kind = "shout", did = what } end
    local k = sees and stanceTo(body, rec, st, who, player, d, now) or Stance.toward(st, who)
    if not with and (k == "against" or k == "afraid" or k == "shun") then
        look()
        did("silent")
        return " and looks that way, but gives no answer"
    end
    if friend or with then
        reply("callcoming")
        if hands or with and felt <= Signs.CALL_BY or felt <= 3 or math.floor(body:getZ()) ~= z then
            look()
            did("answers")
            return " and answers"
        end
        if Signs.goTo(body, rec, st, who, x + 0.5, y + 0.5, now, "to see what you shouted for") then
            did("comes")
            return " and comes to see what you want"
        end
        look()
        did("answers")
        return " and answers"
    end
    look()
    if shout.at == nil or now < shout.at or now - shout.at > 3000 then shout.at, shout.n = now, 0 end
    if again or shout.n >= Signs.ANSWERS or Grey.over(rec, st, "signs.shout", Traits.personality(rec, "caution") - Signs.HUSH, Signs.HUSH_GREY, now) then
        did("looks")
        return " and looks that way"
    end
    shout.n = shout.n + 1
    reply((sees or Meet.met(rec, who) ~= nil) and "callwhat" or "callwho")
    did("answers")
    return " and calls back"
end
Sound.callHook = Signs.called

function Signs.reset() Signs.active, Signs.last, hands = {}, nil, nil shout.at, shout.n = nil, 0 end

return Signs
