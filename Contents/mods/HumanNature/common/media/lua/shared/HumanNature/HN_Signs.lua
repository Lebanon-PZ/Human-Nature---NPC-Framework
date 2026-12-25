-- HN_Signs.lua (v0.2.111, interaction-plan.md P4): signs without words, and a shout.
--
-- You have the game's own wheel (hold Q) and its shout (tap Q). Nothing is added to it: when
-- you use it (HN_SignWheel.lua, client, listens), whoever sees you do it makes something of it.
-- And survivors sign, with the game's own clips, through rule files of ours
-- (AnimSets/zombie/idle/HN_HumanSign*.xml), standing still.
--
-- Who reads a sign (Signs.fromPlayer): a survivor who sees you, within Signs.READ_R tiles, with
-- you in the front half of what they look at: behind their back it says nothing. A sign to
-- somebody (a wave, an insult, "come here") is for those you face. Hands up and "cease fire" are
-- for everybody who sees them.
--
-- What it does is weighed by what they make of you (HN_Stance), never obeyed like a switch:
--   hello     (wave, goodbye, salute) eases a wary one a little, once a meeting. At ease they wave
--             back; wary ones do if they are the kind to
--   kind      (thank you, thumbs up, clap) a kind word: a little for you, so much a day
--   insult, down   a small thing held against you; the hot-tempered give it back
--   stop      (stop, freeze) at ease or wary they stop where they are for a while and look at
--             you. Those set against you do not care
--   come      (come here, follow me, come) those who trust you come over and wait a moment; the
--             rest shrug or shake their head. (Following along is P7)
--   hands     (surrender) while they are up, your weapon and your running do not count
--             against you. A warning ends, somebody defending themselves stops; one hostile by
--             nature stops too unless there is little kindness in them (the rule for when you are
--             down: Defend.KIND_STOP)
--   cease     somebody defending themselves stops, unless their temper is hot. A hostile one
--             does not
-- The rest of the wheel (yes, no, move out, fire ...) says nothing to them yet: orders for a
-- squad wait for the tactics plan.
--
-- A shout (Signs.called): heard, it turns heads already (HN_Sound). A friend knows the voice,
-- and comes to see what you want when nothing is in the way.
--
-- When survivors sign by themselves: a greeting from some way off, or with zombies about, is a
-- wave and not words; "stop there" comes with a hand up; a thank-you for their life with a sign.
-- To you and to each other: a survivor waved at by another reads it by the same rules.
--
-- Call rate: on the sign: a few compares and two game calls for each survivor who has a body;
-- reading one, about twenty compares. "Hands still up?" is asked with what shows of you, at
-- most twice a second, and only after you have put them up. The end of a sign: four times a
-- second (the talk job), a look at an empty table when nobody is signing.
--
-- Data, for the session: st.sign = { move, till, body }; st.stance[who].waved, .eased.
--
-- Game calls (javap, 42.23): IsoGameCharacter getForwardDirectionX / Y, getVariableString,
-- getVariableBoolean, setVariable, faceLocationF, getDotWithForwardDirection. The game's own
-- sign: IsoGameCharacter.playEmote sets "emote" and "EmotePlaying", which stay set for as long
-- as hands are up (PlayerEmoteState clears both).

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
Signs.READ_R = 25          -- a sign can be made out this far
Signs.MEANT_COS = 0.5      -- and is for those within 60 degrees of where you face
Signs.EASE = 6             -- a friendly sign takes this off how uneasy you make them
Signs.INSULT, Signs.DOWN = 1.5, 0.75 -- held against you
Signs.AGAIN_MS = 10000     -- the same kind of sign to the same person counts again after this
Signs.TRUST, Signs.TRUST_GREY = 12, 4 -- trust from which they come when beckoned
Signs.HALT_MS = 5000       -- stopped by a sign: this long
Signs.WAIT_MS = 6000       -- come over: they wait this long with you
Signs.CEASE = 70           -- temper from which "cease fire" is not listened to
Signs.FAR = 5              -- a greeting from further than this is a wave
Signs.QUIET_R = 15         -- a zombie they know of this near: a wave and not words
Signs.CALL_R = 45          -- a friend's shout that feels this near
Signs.VAR, Signs.PLAYED = "HNSign", "HNSignPlayed"
-- the clips' lengths. A rule file for each (stop2h: with something in both hands)
Signs.MS = { wave = 1700, bye = 2850, stop = 2350, stop2h = 2000, thanks = 1500, up = 1700, insult = 1700, no = 2000, yes = 2000, shrug = 1700 }
-- the wheel's names -> what they are to somebody who sees them
Signs.KIND = { wavehi = "hello", wavebye = "bye", salute = "hello", thankyou = "kind", thumbsup = "kind", clap = "kind",
    insult = "insult", thumbsdown = "down", stop = "stop", freeze = "stop", comehere = "come", followme = "follow", comefront = "come",
    surrender = "hands", ceasefire = "cease" }
Signs.ALL = { hands = true, cease = true } -- for everybody who sees it
Signs.kindHook = nil       -- fn(sign) -> a kind, or nil: for signs of an add-on's own
Signs.more = {}            -- kind -> fn(body, rec, st, who, k): an add-on's own kinds
Signs.last = nil           -- the last sign read, for tests: { id, who, kind, did }
Signs.active = {}          -- record id -> true: signing now
local hands = nil          -- { at, player }: you put them up

---------------------------------------------------------------------------
-- Survivors sign
---------------------------------------------------------------------------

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

-- Four times a second, once for all.
function Signs.step(now)
    for id in pairs(Signs.active) do
        local st, rec = HN.RT.walk[id], Store.get(id)
        if st == nil or st.sign == nil or rec == nil or now >= st.sign.till or rec.goalX ~= nil or st.swinging or st.fleeing or st.down ~= nil or HN.RT.bodies[id] ~= st.sign.body then
            over(id, st)
            return -- (the table was changed: the others wait a quarter second)
        end
    end
end

-- An answer comes a moment after what it answers.
local function answer(id, move)
    HN.RT.after(0.5 + ZombRand(50) / 100, function()
        local body, rec = HN.RT.bodies[id], Store.get(id)
        if body ~= nil and rec ~= nil then Signs.show(body, rec, HN.RT.walkState(id), move) end
    end)
end

---------------------------------------------------------------------------
-- Somebody reads a sign
---------------------------------------------------------------------------

local function face(body, x, y)
    if HN.dist2(body:getX(), body:getY(), x, y) > 0.01 then HN.tryOnce("signs.face", function() body:faceLocationF(x, y) end) end
end

-- Is (x, y) in the front half of what they look at?
function Signs.inView(body, x, y)
    return (x - body:getX()) * body:getForwardDirectionX() + (y - body:getY()) * body:getForwardDirectionY() >= 0
end

local function busy(st)
    local g = st.goal
    return st.talk ~= nil or st.asleep or st.swinging or st.down ~= nil or st.meal ~= nil or st.treat ~= nil or st.fetch ~= nil or st.chal ~= nil
        or Goals.urgent(st) or Goals.fixed(st) or (g ~= nil and (g.useAt ~= nil or g.lying ~= nil))
end

-- They leave what they were doing for a while (it waits), and stay near (x, y) until "ms" on.
local function hold(body, rec, st, who, now, ms)
    local w = Stance.watch(body, rec, st, who, now)
    w.till = now + ms
    w.hold = w.till
    return w
end

-- What does this person make of who, now?
local function stanceTo(body, rec, st, who, player, d, now)
    if player == nil then return Stance.toward(st, who) or "wary" end
    if Stance.test ~= nil then return Stance.test end
    local v = Stance.weigh(body, rec, st, who, Stance.testYou or Stance.you(player, now), d, false)
    return Stance.kind(body, rec, st, v, player, now)
end

-- kind: Signs.KIND's. who: the signer's key; x, y: where they stand; player: when it is you.
-- Returns what came of it, as a word.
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
        if rec.goalX ~= nil then Walk.halt(body, rec) end -- (they were stopped already, and giving room)
        face(body, x, y)
        HN.log(name .. (went and " stops at the sign" or " stays where they are at the sign"))
        return "halts"
    end
    if kind == "follow" and player ~= nil and HN.Party ~= nil then -- (v0.2.113)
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

-- They walk over to (x, y), stop a step short, and wait a moment there.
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

---------------------------------------------------------------------------
-- You sign (HN_SignWheel tells)
---------------------------------------------------------------------------

function Signs.fromPlayer(player, sign)
    if not Signs.ON or player == nil or player:isDead() then return 0 end
    -- (v0.3.4) those who go with you take it as an order (HN_Order); the others read it as ever
    local ordered = HN.Order ~= nil and HN.tryOnce("order.sign", HN.Order.sign, player, sign) == true
    local kind = Signs.KIND[sign] or Signs.kindHook ~= nil and HN.tryOnce("signs.kind", Signs.kindHook, sign) or nil
    if kind == nil then return 0 end
    if kind == "hands" then
        hands = { at = HN.now(), player = player }
        Stance.reset() -- (what shows of you is read again)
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

-- Are your hands still up? (asked by HN_Stance with what shows of you)
function Signs.handsUp(player, now)
    if hands == nil or hands.player ~= player then return false end
    if now - hands.at < 1000 then return true end -- (the game takes a moment to start it)
    if player:getVariableBoolean("EmotePlaying") == true and player:getVariableString("emote") == "surrender" then return true end
    hands = nil
    return false
end

---------------------------------------------------------------------------
-- Their own use of it
---------------------------------------------------------------------------

local function spot(who)
    local o = HN.RT.bodies[who]
    if o ~= nil then return o:getX(), o:getY(), o end
    local p = getSpecificPlayer(0)
    if p ~= nil and Grudge.key(p) == who then return p:getX(), p:getY(), nil end
    return nil
end

-- A greeting: a wave from further off, or when it had better be quiet. True: it was one.
function Signs.greet(body, rec, st, who)
    if not Signs.can(body, rec, st) then return false end
    local x, y, o = spot(who)
    if x == nil then return false end
    local now, bx, by = HN.now(), body:getX(), body:getY()
    local d = math.sqrt(HN.dist2(bx, by, x, y))
    if not Goals.zombieNear(st, now, bx, by, Signs.QUIET_R) and not Grey.over(rec, st, "signs.far", d - Signs.FAR, 2, now) then return false end
    face(body, x, y)
    if not Signs.show(body, rec, st, "wave") then return false end
    if o ~= nil then -- (another survivor: they read it if they see it)
        local ost = HN.RT.walkState(who)
        if Meet.sees(ost, rec.id, now) and Signs.inView(o, bx, by) then
            HN.tryOnce("signs.read", Signs.read, o, Store.get(who), ost, rec.id, "hello", bx, by, nil)
        end
    end
    return true
end

-- Your shout (HN_Sound). A friend knows the voice. Returns the end of the console line, or nil.
function Signs.called(body, rec, st, now, x, y, z, felt)
    if HN.Order ~= nil and HN.Order.said ~= nil and now - HN.Order.said < 6000 and HN.Party.with(rec, Grudge.key(getSpecificPlayer(0))) then return "" end -- (v0.3.4: it was an order, and they have it)
    if not Signs.ON or felt > Signs.CALL_R or busy(st) or Goals.busy(st) then return nil end
    local player = getSpecificPlayer(0)
    if player == nil then return nil end
    local who = Grudge.key(player)
    if not Bond.friend(rec, who) or math.floor(body:getZ()) ~= z then return nil end
    if Goals.zombieNear(st, now, body:getX(), body:getY(), Signs.QUIET_R) then return nil end
    if felt <= 3 then return nil end
    if Signs.goTo(body, rec, st, who, x + 0.5, y + 0.5, now, "to see what you shouted for") then
        Signs.last = { id = rec.id, who = who, kind = "shout", did = "comes" }
        return " and comes to see what you want"
    end
    return nil
end
Sound.callHook = Signs.called

function Signs.reset() Signs.active, Signs.last, hands = {}, nil, nil end

return Signs
