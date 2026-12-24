-- HN_Talk.lua (v0.2.105, ui-plan.md U1 and dialogue-plan.md D1): the frame of a talk.
--
-- A player faces a survivor and talks to them. This file is everything about it that is not
-- drawn: who is meant, whether they can stop just now, the hold that keeps them standing with
-- you, what breaks it, and a few lines of small talk to prove it with. The buttons and the
-- window are HN_TalkUI.lua (client). The real talk engine (threads, facts, voices) is stage
-- D2 on; the small talk here is what it replaces.
--
-- Who is meant (Talk.pick): of the survivors within Talk.SHOW tiles on your floor whom you
-- can see, the one you face: the distance, and so many tiles on top the further they are off
-- to the side (seen in game: as a share of the distance, somebody at your elbow won over the
-- person you looked straight at). Whoever is picked already is let go of only for somebody clearly better, so the
-- buttons do not flicker between two people standing together.
--
-- May they stop (Talk.can)? nil when they may, else why not, as a word:
--   "far"     further than Talk.REACH, or another floor
--   "asleep"  asleep
--   "danger"  running, fighting, hiding, down, or a zombie they know of within Talk.ZOMBIE_R
--   "wont"    they hold something against you, kill on sight, or want nothing to do with you
--             (HN_Stance; the hook for more: Talk.willingHook)
--   "weapon"  they would, but not with that in your hand
--   "busy"    in the middle of eating, drinking, bandaging, climbing, picking a thing up
--
-- The hold (st.talk, for the session, never saved). They stop where they are and face you.
-- What they were doing waits: a goal is paused as for any reflex (Goals.busy) and picks up
-- by itself; a walk somebody ordered is kept in st.talk.back and given again at the end.
-- The open window renews the hold about once a second (Talk.renew). Not renewed for
-- Talk.HOLD_MS, it runs out: a window that is lost lets them go.
--
-- What ends it (Talk.step): you walk off past Talk.LEAVE tiles, you die, danger, a wound
-- that can't wait, somebody sends them walking, the hold runs out, or you close it. One
-- place decides, and tells the window through Talk.endHook(id, why).
--
-- (v0.2.110) What there is to say, and what they answer, is HN_Thread's: threads written in the
-- writing folder. Below is only how it is shown.
--
-- What is said. In the window, while it is open. Over their head only when no window is open
-- with them (Joe, 2026-12-23: "blurbs above their head should only pop up if you arent in a
-- dialogue window with them"): a refusal, a goodbye, a shout as they break off. By the game's
-- own bubble (addLineChatElement), so its rule for who can read it from where holds.
--
-- How somebody talks is theirs (Joe, 2026-12-23: "how they talk is a personality thing, not a
-- mod design thing. you can get anyone from a rough talker to a sweet talker"): Talk.manner,
-- from kindness against temper. Three ways now; the voices of stage D3 go in the same place.
-- What they say about themselves is true: hungry, thirsty, tired, hurt, zombies about.
--
-- Every wording is an entry of the game's translation file (IG_UI.json), found by key:
-- IGUI_HNT_<thought>_<manner>_<number>. Another language is a second file.
--
-- Call rate: "talk.step", four times a second, once for all: one look at an empty table when
-- nobody is being talked to; per talk under way about 20 compares and, when you moved, one
-- turn of the body. Talk.pick: from the window's own look (HN_TalkUI). The rest: once per
-- talk opened, per answer picked, per talk ended.
--
-- Game calls (javap, 42.23): IsoGameCharacter.addLineChatElement(String, float, float, float)
-- (its line is read within 30 tiles; "Say" refuses a zombie body, this does not ask),
-- faceLocationF, IsoGridSquare.isCanSee(int).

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
local Thread = require "HumanNature/HN_Thread" -- (v0.2.110: what there is to talk about)

local Talk = {}
HN.Talk = Talk

Talk.SHOW = 5          -- the buttons show for somebody this near ...
Talk.HEARD = 25          -- (v0.2.120) what presses this much is heard however tired of talking they are
Talk.SOUR = 20           -- (v0.2.118) held against you this much more than for you: they won't talk. Under it you can still say sorry
Talk.REACH = 3         -- ... and a talk can start this near
Talk.LEAVE = 5         -- you this far off: you walked away
Talk.SIDE_COS = 0.34   -- somebody more than about 70 degrees off to the side is not faced ...
Talk.CLOSE = 1.2       -- ... unless they are this near and not behind you
Talk.SIDE = 5          -- somebody off to the side counts as this many tiles further, times 1 - cos (30 degrees 0.7, 60 degrees 2.5)
Talk.KEEP = 0.85       -- whoever is picked already counts as this much nearer
Talk.HOLD_MS = 3000    -- the hold runs out this long after it was last renewed
Talk.ZOMBIE_R = 8      -- a zombie they know of this near: not now
Talk.FACE_MOVE = 0.2   -- you moved this far: they turn after you
Talk.HURT = 75         -- health under this shows, and they say so
Talk.MANNER = 10       -- kindness this far over temper: sweet; under it: rough
Talk.MANNER_GREY = 6   -- each person's own line sits this much either way
Talk.REFUSE_MS = 4000  -- asked again and again, they say no aloud this often at most

Talk.held = {}         -- record id -> true: being talked to
Talk.endHook = nil     -- fn(id, why): the window closes (HN_TalkUI)
Talk.willingHook = nil -- fn(body, rec, st, player) -> false: they will not talk to this one (Interaction P2)
Talk.mannerHook = nil  -- fn(rec, st) -> "rough", "plain", "sweet" or a voice of an add-on's own
Talk.lastSaid = {}     -- thought and manner -> the wording used last, so it is not used twice running

-- (v0.2.110) Every line is written in the writing folder and built by tools/talk.lua; what there
-- is to talk about, and what is answered, is HN_Thread's.
Talk.MANNERS = Thread.VOICES
-- Stage directions: what you notice about them. Not by manner, except the last three.
Talk.NOTES = { "armed", "hurt", "hungry", "thirsty", "tired", "rough", "plain", "sweet" }

local function dist2To(body, player)
    return HN.dist2(body:getX(), body:getY(), player:getX(), player:getY())
end

---------------------------------------------------------------------------
-- Who is meant
---------------------------------------------------------------------------

-- The survivor a player at (px, py, pz), facing (fx, fy), means; or nil. bodies: id -> body.
-- cur: whoever was meant last time. seen: fn(body) -> can the player see them?
-- Returns the id and the distance squared.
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

---------------------------------------------------------------------------
-- May they stop?
---------------------------------------------------------------------------

-- Something that will not wait has them (st.talk itself not counted).
local function inDanger(st, now, x, y)
    return Goals.urgent(st) or st.swinging == true
        or Goals.zombieNear(st, now, x, y, Talk.ZOMBIE_R)
end

function Talk.can(body, rec, st, player, now)
    if math.floor(body:getZ()) ~= math.floor(player:getZ()) or dist2To(body, player) > Talk.REACH * Talk.REACH then return "far" end
    if st.asleep then return "asleep" end
    if inDanger(st, now, body:getX(), body:getY()) then return "danger" end
    -- (v0.2.107) one who takes what they can is friendly until they have the edge; one who kills on sight has nothing to say
    if Grudge.level(rec, Grudge.key(player)) > Grudge.goodLevel(rec, Grudge.key(player)) + Talk.SOUR or Defend.isHostile(rec, st) and Defend.kills(rec) then return "wont" end
    if HN.Stance ~= nil then
        local no = HN.tryOnce("talk.stance", HN.Stance.refuses, body, rec, st, player)
        if no ~= nil then return no end
    end
    if Talk.willingHook ~= nil and HN.tryOnce("talk.willing", Talk.willingHook, body, rec, st, player) == false then return "wont" end
    local g = st.goal
    if st.help ~= nil or st.tend ~= nil or st.tended ~= nil then return "busy" end -- (v0.2.112: seeing to somebody, or being seen to)
    if st.fetch ~= nil or st.treat ~= nil or st.meal ~= nil or st.climbing ~= nil or st.smash ~= nil or st.gun ~= nil and st.gun.doing ~= nil
        or g ~= nil and (g.useAt ~= nil or g.lying ~= nil) or Goals.fixed(st) then return "busy" end
    return nil
end

---------------------------------------------------------------------------
-- What is said
---------------------------------------------------------------------------

-- Rough, plain or sweet: who they are.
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

-- The key of one wording of a thought, not the one used last: for what is said outside a
-- thread (greetings, refusals, goodbyes). In a thread: Thread.wording.
function Talk.wording(thought, manner)
    local c = Thread.data.count[thought]
    if HN.Manner == nil then return "IGUI_HNT_" .. thought .. "_" .. manner .. "_1" end
    manner = Thread.voiceOf(c, manner)
    local n = c ~= nil and c[manner] or 1
    local keys = {}
    for i = 1, n do keys[i] = "IGUI_HNT_" .. thought .. "_" .. manner .. "_" .. math.floor(i) end
    local key = keys[HN.Manner.fresh(keys)] -- (v0.2.120: the one you heard longest ago)
    HN.Manner.note(key)
    return key
end

-- How they are, as the thing that is worst: "hurt", "thirsty", "hungry", "tired" or "ok".
function Talk.state(rec)
    if Health.overall(rec) < Talk.HURT then return "hurt" end
    if Needs.level(rec, "thirst") >= 2 then return "thirsty" end
    if Needs.level(rec, "hunger") >= 2 then return "hungry" end
    if Needs.level(rec, "fatigue") >= 2 then return "tired" end
    return "ok"
end

-- (v0.2.120) What else shows: a fact, and the stage direction for it.
Talk.SHOWS = { { "shaken", "shaken" }, { "they.fear.you", "afraid" }, { "they.grudge", "angry" }, { "they.fond", "fond" }, { "grief.fresh", "grief" }, { "feels.low", "low" }, { "they.wary", "guard" }, { "they.bitten", "hides" }, { "they.ill", "ill" }, { "raining", "wet" } }
-- What you notice about them: the key, and the thing in their hand when it names one.
-- cur: what was noticed last, passed over when there is something else.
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
    -- (v0.2.120: how they take you, and what they have been through, shows)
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
    return n, arm, "IGUI_HNT_note_" .. n .. "_" .. math.floor(ZombRand(3) + 1) -- (v0.2.120: three of each)
end

-- The words of a line: its real things (at most four) filled in.
function Talk.text(key, args)
    if args == nil then return getText(key) end
    -- (as many as there are and no more: the game is not to be handed a nil)
    local w
    if #args == 1 then w = getText(key, args[1]) elseif #args == 2 then w = getText(key, args[1], args[2])
    elseif #args == 3 then w = getText(key, args[1], args[2], args[3]) else w = getText(key, args[1], args[2], args[3], args[4]) end
    return string.upper(string.sub(w, 1, 1)) .. string.sub(w, 2) -- (one may stand at the start: "north-east. ...")
end

-- Over their head: the game's own bubble. Not while a window is open with them.
function Talk.say(id, body, key, args)
    if Talk.held[id] then return false end
    HN.tryOnce("talk.say", function() body:addLineChatElement(Talk.text(key, args), 0.93, 0.90, 0.82) end)
    return true
end

---------------------------------------------------------------------------
-- Names (v0.2.108, ui-plan.md U2). A stranger is "Stranger" until you learn their name (Joe,
-- 2026-12-23): when they say it, when you ask, or when somebody says it within your hearing.
-- Asking is here. Kept with them: rec.told[your name] = true. The other ways call Talk.knowName.
---------------------------------------------------------------------------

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

---------------------------------------------------------------------------
-- The talk
---------------------------------------------------------------------------

-- Fill the view: what the window shows. key, args: their line; picks: what can be said to it
-- (nil: whatever there is to talk about). Each pick { key, args, lie, and thread and to, or do }.
local function show(c, key, args, picks)
    local rec, st = c.rec, c.st
    local t = st.talk
    local v = t.view
    v.note, v.arm, v.noteKey = Talk.note(c.body, rec, st, v.note)
    v.line, v.args = key, args
    v.who = Talk.nameFor(rec, t.player)
    if picks == nil then
        picks = {}
        local all = Thread.gather(c, t.said)
        local from = t.from or 0
        if from >= #all then from = 0 end
        for i = from + 1, math.min(#all, from + Thread.TOP) do picks[#picks + 1] = all[i] end
        t.from = from
        if #all > Thread.TOP then picks[#picks + 1] = { act = "more", key = "IGUI_HNT_more" } end
        picks[#picks + 1] = { act = "bye", key = "IGUI_HNT_bye" }
    end
    v.picks = picks
    v.n = (v.n or 0) + 1
end

-- They stop, face the player, and say the first thing. Returns nil, or why not.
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
            Talk.say(id, body, Talk.wording(why == "wont" and "wont" or why == "weapon" and "putaway" or "notnow", Talk.manner(rec, st)))
            HN.log(Store.fullName(rec) .. " will not talk now (" .. why .. ")")
        end
        return why
    end
    local t = { player = player, at = now, till = now + Talk.HOLD_MS, manner = Talk.manner(rec, st), said = {}, view = {} }
    -- (they had stopped to watch you: the walk that waited is what they go back to, not a step to one side)
    local stepping = st.wary ~= nil
    if HN.Stance ~= nil then t.back = HN.Stance.drop(body, rec, st, now) end
    local g = st.goal
    if g ~= nil then
        g.paused = true
        Goals.stopUse(g)
    elseif rec.goalX ~= nil and t.back == nil and not stepping then
        t.back = { x = rec.goalX, y = rec.goalY, z = rec.goalZ }
    end
    st.talk = t
    Talk.held[id] = true
    if rec.goalX ~= nil then
        Walk.halt(body, rec)
        HN.tryOnce("talk.stop", function() body:setMoving(false) end)
    end
    Talk.face(body, t)
    local first = "open"
    local m = HN.Meet.met(rec, Grudge.key(player))
    if Talk.knowsName(rec, player) or m ~= nil and (m.n or 1) > 1 then first = "again" end
    if HN.Word ~= nil then HN.tryOnce("word.again", HN.Word.again, rec, Grudge.key(player), body, st) end -- (v0.2.118: you said you would come back)
    local c = Thread.context(id, rec, st, body, player)
    local raised = Thread.raise(c) -- (v0.2.112: something of theirs comes before "yeah?")
    local key, args, picks = nil, nil, nil
    -- (v0.2.120: broken off last time: where were we?)
    local cutT, cutS, danger = HN.Manner.resume(rec, Grudge.key(player))
    if cutT ~= nil then
        t.said[cutT] = true
        key, args, picks = Thread.enter(c, cutT, cutS, t.manner, true)
        if picks ~= nil then key, args = Talk.wording(danger and "whereleft" or "yousaid", t.manner), nil else key = nil end
    elseif raised ~= nil then
        t.said[raised] = true
        if string.sub(raised, 1, 5) == "help." and HN.Word ~= nil then HN.Word.mark(rec, Grudge.key(player), "want") end
        key, args, picks = Thread.enter(c, raised, nil, t.manner)
    end
    if key == nil then key, args, picks = Talk.wording(first, t.manner), nil, nil end
    show(c, key, args, picks)
    HN.log(Store.fullName(rec) .. " stops to talk to you (" .. t.manner .. (t.back ~= nil and "; was on the way somewhere" or "") .. ")")
    return nil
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

-- You say the i-th thing. Returns "end" when that closes the talk, true when they answered.
function Talk.choose(id, i)
    local body, rec, st = HN.RT.bodies[id], Store.get(id), HN.RT.walkState(id)
    if body == nil or rec == nil or st.talk == nil then return nil end
    local t = st.talk
    local p = t.view.picks[i]
    if p == nil then return nil end
    if p.act == "bye" then
        Talk.finish(id, "bye")
        return "end"
    end
    local c = Thread.context(id, rec, st, body, t.player)
    if p.act == "more" then
        t.from = (t.from or 0) + Thread.TOP
        show(c, t.view.line, t.view.args, nil)
        return true
    end
    local key, args, picks, leaves
    if p.to == nil then -- (a new thing to talk about)
        t.said[p.thread], t.from = true, 0
        -- (v0.2.120: so much in a day and no more; a wound, a swap, a promise are always heard)
        if HN.Manner.tire(rec, Grudge.key(t.player)) and (p.v or 0) < Talk.HEARD then
            t.last, t.lastArgs = Talk.wording("enough", t.manner), nil
            Talk.finish(id, "cut")
            return "end"
        end
        key, args, picks, leaves = Thread.enter(c, p.thread, nil, t.manner)
    else
        key, args, picks, leaves = Thread.pick(c, p, t.manner)
    end
    if key == nil then key, args = Talk.wording("again", t.manner), nil end -- (a line gone missing: never an empty window)
    if leaves then
        t.last, t.lastArgs = key, args
        Talk.finish(id, "cut")
        return "end"
    end
    c.known = {}
    show(c, key, args, picks)
    if picks == nil and Talk.chimeHook ~= nil then HN.tryOnce("talk.chime", Talk.chimeHook, id, t) end -- (v0.2.119)
    return true
end

-- (v0.2.112) Straight to this thread, as if you had said it (the Medical button).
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

-- (v0.2.112) They say this now (a gift taken, a wound seen to). With no talk on: over their head.
function Talk.tell(id, thought)
    local body, rec, st = HN.RT.bodies[id], Store.get(id), HN.RT.walkState(id)
    if body == nil or rec == nil then return end
    local key = Talk.wording(thought, Talk.manner(rec, st))
    if st.talk == nil then return Talk.say(id, body, key) end
    show(Thread.context(id, rec, st, body, st.talk.player), key, nil, nil)
end
Talk.chimeHook = nil -- (v0.2.119) fn(id, talk): one thing said and done: somebody with them may put a word in (HN_WalkUp)
Talk.panelHook = nil -- fn(id, what): a panel opens beside the talk (HN_SidePanel)

-- What they say over their head once the window is gone, by how it ended.
Talk.LAST_WORD = { bye = "bye", danger = "danger", left = "left" }

-- The talk is over: they go back to what they were doing. why: "bye", "closed" (Esc), "left",
-- "danger", "you" (they are dealing with you another way), "wound", "sent", "lost", "gone".
function Talk.finish(id, why)
    local st = HN.RT.walk[id]
    Talk.held[id] = nil
    if st == nil or st.talk == nil then return end
    local t = st.talk
    st.talk = nil
    local body, rec = HN.RT.bodies[id], Store.get(id)
    if body ~= nil and rec ~= nil and Body.isAlive(body) then
        local word = Talk.LAST_WORD[why]
        if word == "bye" and HN.Party.kin(rec, Grudge.key(t.player)) and ZombRand(3) ~= 0 then word = nil end -- (v0.2.120: those you live with do not say goodbye every time)
        if word ~= nil then Talk.say(id, body, Talk.wording(word, t.manner)) elseif t.last ~= nil then Talk.say(id, body, t.last, t.lastArgs) end
        local back = t.back
        if back ~= nil and rec.goalX == nil and st.goal == nil and st.down == nil then
            Walk.go(body, rec, st, back.x, back.y, back.z, nil, nil, "on after a talk")
        elseif back ~= nil and st.fleeing and st.prevGoalX == nil then
            st.prevGoalX, st.prevGoalY, st.prevGoalZ = back.x, back.y, back.z -- (gone back to once they feel safe)
        end
        if st.goal == nil then Goals.news(id) end
        HN.log(Store.fullName(rec) .. " is done talking to you (" .. why .. ")" .. (back ~= nil and " and goes on to " .. back.x .. "," .. back.y or ""))
    end
    if rec ~= nil then HN.tryOnce("manner.over", HN.Manner.over, rec, t, why) end -- (v0.2.120: where were we?)
    if why == "left" and HN.Word ~= nil and rec ~= nil then HN.Word.mark(rec, Grudge.key(t.player), "left") end -- (v0.2.118)
    if HN.Press ~= nil and body ~= nil and rec ~= nil and Body.isAlive(body) then HN.tryOnce("press.after", HN.Press.after, id, t, body, rec, st) end
    if Talk.endHook ~= nil then HN.tryOnce("talk.end", Talk.endHook, id, why) end
end

-- Why this talk is over, or nil while it is not.
function Talk.breaks(body, rec, st, now)
    local t = st.talk
    if body == nil or rec == nil or not Body.isAlive(body) or t.player:isDead() then return "gone" end
    if now > t.till then return "lost" end
    if st.foe ~= nil or st.away ~= nil or st.warn ~= nil and st.warn.guard then return "you" end -- (v0.2.118: warned off, you may still talk it over)
    if inDanger(st, now, body:getX(), body:getY()) then return "danger" end
    if st.treat ~= nil then return "wound" end
    if math.floor(body:getZ()) ~= math.floor(t.player:getZ()) or dist2To(body, t.player) > Talk.LEAVE * Talk.LEAVE then return "left" end
    if rec.goalX ~= nil or st.fetch ~= nil or st.asleep then return "sent" end
    return nil
end

function Talk.step(now)
    for id, _ in pairs(Talk.held) do
        local st = HN.RT.walk[id]
        if st == nil or st.talk == nil then
            Talk.finish(id, "gone")
            if Talk.endHook ~= nil then HN.tryOnce("talk.end", Talk.endHook, id, "gone") end
            return -- (the table was changed: the others wait a quarter second)
        end
        local why = Talk.breaks(HN.RT.bodies[id], Store.get(id), st, now)
        if why ~= nil then
            Talk.finish(id, why)
            return
        end
        Talk.face(HN.RT.bodies[id], st.talk)
    end
end

function Talk.reset()
    Talk.held, Talk.lastSaid = {}, {}
end

return Talk
