-- HN_FlowTest.lua (v0.3.0): the one-press test of how a talk goes on and how it ends (test window,
-- People page). Debug tool: a player never runs this.
--
-- Flow test. Somebody who thinks well of you is made beside you. The window opens and the test talks,
-- always taking what the last answer leads to, if there is any:
--   1. at least one conversation leads on to another;
--   2. sooner or later being here is worth less to them than what else they could do: they round it
--      off, with why, and small talk is no longer offered;
--   3. the test says nothing more: they go by themselves;
--   4. asked again at once, they have nothing new to say.
--  * PASS / FAIL: which; the way the talk went is said. NOT RUN: no open ground, or they can't talk.
--
-- Call rate: on command only; a step every 1.2 s for under a minute and a half.

require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_PeopleTest"

local HN = HumanNature
local RT, Store, Talk, Flow, Grudge = HN.RT, HN.Store, HN.Talk, HN.Flow, HN.Grudge
local PT = HN.PeopleTest

local FT = {}
HN.FlowTest = FT
FT.STEP_S, FT.STEPS, FT.GO_S = 1.2, 70, 20

local function shot(name) if HN.Auto ~= nil and HN.Auto.run ~= nil then getCore():TakeFullScreenshot("HN_" .. name .. ".png") end end

local function step()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "flow" then return end
    local UI = HN.TalkUI
    local rec, st = Store.get(c.id), RT.walkState(c.id)
    local function stop(text)
        HN.Stance.testYou, HN.Chat.ON = nil, c.chat
        if UI.open ~= nil then UI.close("closed") end
        PT.finish(c, text)
    end
    local function way() return table.concat(c.way, " > ") end
    if RT.bodies[c.id] == nil or rec == nil then return stop("FLOW TEST NOT RUN: they went away") end
    c.n = c.n + 1
    if c.n == 1 then rec.tk = {} end -- (from here they may bring things up themselves)
    if c.n > FT.STEPS then return stop("FLOW TEST FAIL: they never had enough (" .. way() .. ")") end
    if c.again then
        local v = Talk.view(c.id)
        if v == nil then return stop("FLOW TEST FAIL: they would not stop for you a second time") end
        if not c.seen then c.seen = true shot("flow3") return RT.after(FT.STEP_S, step) end
        if string.find(v.line or "", "HNT_flow_", 1, true) == nil then return stop("FLOW TEST FAIL: opened again at once, and they said " .. tostring(v.line)) end
        for _, p in ipairs(v.picks) do
            if p.thread ~= nil and not Flow.free(p.thread, p.press or p.v) then return stop("FLOW TEST FAIL: opened again at once, and small talk is on offer (" .. p.thread .. ")") end
        end
        return stop("FLOW TEST PASS: " .. c.leads .. " times on from what they said, " .. c.turns .. " times they went on by themselves (" .. way() .. "); then they rounded it off (" .. tostring(c.why) .. "), went by themselves, and had nothing new when asked again at once")
    end
    if st.talk == nil and c.went == nil then return stop("FLOW TEST FAIL: the talk broke off (" .. way() .. ")") end
    local v = Talk.view(c.id)
    if st.talk ~= nil and st.talk.over then
        if v.also == nil or string.find(v.also, "HNT_flow_", 1, true) == nil then return stop("FLOW TEST FAIL: they have had enough, and did not say so") end
        if not c.wrapped then c.wrapped = true shot("flow2") return RT.after(FT.STEP_S, step) end
        if c.leads < 1 then return stop("FLOW TEST FAIL: nothing led on to anything (" .. way() .. ")") end
        c.why = st.talk.why
        c.went = c.went or HN.now()
        if (HN.now() - c.went) / 1000 > FT.GO_S then return stop("FLOW TEST FAIL: they said goodbye, and still stand there") end
        return RT.after(FT.STEP_S / 2, step)
    end
    if c.went ~= nil then -- (gone by themselves)
        if UI.open ~= nil then return stop("FLOW TEST FAIL: they went, and the window stayed") end
        c.again = true
        local why = UI.talkTo(c.id)
        if why == "danger" or why == "busy" then return stop("FLOW TEST NOT RUN: something came up as they went (" .. why .. "). Press again") end
        if why ~= nil then return stop("FLOW TEST FAIL: a second talk is refused (" .. why .. ")") end
        return RT.after(FT.STEP_S, step)
    end
    if v.also ~= nil and st.talk.cur ~= nil and c.at ~= st.talk.cur[1] then c.turns = c.turns + 1 c.way[#c.way + 1] = "(they) " .. st.talk.cur[1] c.at = st.talk.cur[1] end
    -- the next thing to say: what it leads to; else, in the middle, any answer but one that hurts; else off the list
    local best, more = nil, nil
    for i, p in ipairs(v.picks) do
        if p.act == "more" or p.act == "else" then more = i end
        if p.lead then best = i if not c.shotLead then c.shotLead = true shot("flow1") return RT.after(FT.STEP_S, step) end break end
        if best == nil and p.act == nil then
            local hurts = false
            for _, e in ipairs(p.does or {}) do if e[1] == "slight" then hurts = true end end
            if not hurts and (p.to ~= nil or not Flow.free(p.thread, p.press or p.v)) then best = i end
        end
    end
    if best == nil and more ~= nil then UI.win:pick(more) return RT.after(FT.STEP_S / 3, step) end -- (leaf through the list to something small)
    if best == nil then return stop("FLOW TEST FAIL: nothing left to say (" .. way() .. ")") end
    local p = v.picks[best]
    if p.to == nil then
        c.way[#c.way + 1] = p.thread
        c.at = p.thread
        if p.lead then c.leads = c.leads + 1 end
    end
    UI.win:pick(best)
    RT.after(FT.STEP_S, step)
end

function FT.flow(player)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, "Flow test: a test is already running") end
    local rec = RT.spawnInSight(player, 2)
    if rec == nil then return RT.say(player, "Flow test NOT RUN: no open ground beside you") end
    PT.quiet(rec)
    for k, v in pairs({ trust = 60, kindness = 60, caution = 40, loner = 40, nerve = 60, temper = 30, pride = 40, honesty = 70 }) do rec.pe[k] = v end
    rec.voice = nil
    local who = Grudge.key(player)
    for _ = 1, 2 do Grudge.deed(rec, who, "saved") end
    for _, k in ipairs({ "hunger", "thirst", "fatigue" }) do HN.Needs.set(rec, k, 0) end
    rec.hp = nil
    rec.tw, rec.tkn = nil, nil
    Flow.glad[rec.id] = nil
    RT.standBy(rec.id)
    RT.walkState(rec.id).gThinkAt = HN.now() + 120000
    HN.Defend.testHostile, HN.Stance.testYou = false, {}
    local c = { kind0 = "flow", player = player, made = { rec.id }, id = rec.id, n = 0, leads = 0, turns = 0, way = {}, chat = HN.Chat.ON }
    HN.Chat.ON = false
    RT.talkTesting = c
    RT.say(player, "Flow test: stand still; the talk goes by itself")
    RT.after(1, function()
        local why = HN.TalkUI.talkTo(rec.id)
        if why ~= nil then HN.Chat.ON, HN.Stance.testYou = c.chat, nil return PT.finish(c, "FLOW TEST NOT RUN: they can't talk now (" .. why .. ")") end
        RT.after(FT.STEP_S, step)
    end)
end

return FT
