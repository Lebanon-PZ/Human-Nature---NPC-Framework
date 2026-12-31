require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"

local HN = HumanNature
local RT, Store = HN.RT, HN.Store

local NT = {}
HN.NoticeTest = NT
NT.OFF = 110
NT.MOST = 240

function NT.run(player, how)
    player = player or getSpecificPlayer(0)
    local N = HN.Notice
    if N == nil then return RT.say(player, "NOTICE TEST NOT RUN: HN_Notice is not there") end
    if NT.on then return RT.say(player, "NOTICE TEST NOT RUN: one is still going") end
    how = how or "saw"
    local rec = { id = Store.newId() }
    HN.Look.newLook(rec) HN.Look.newName(rec)
    rec.x, rec.y, rec.z, rec.born = math.floor(player:getX()) + NT.OFF, math.floor(player:getY()), 0, HN.Places.now()
    Store.add(rec)
    HN.Traits.makePerson(rec)
    rec.tr, rec.inv = rec.tr or {}, rec.inv or {}
    HN.Needs.ensure(rec, HN.Needs.now())
    for _, k in ipairs({ "hunger", "thirst", "fatigue" }) do HN.Needs.set(rec, k, 0) end
    NT.on = true
    local want, luck, say = N.wantHook, N.luckHook, HN.Talk.say
    local words, raw, bodyAt, t0 = nil, nil, nil, HN.now()
    N.wantHook = function(r, who, h, v) if r == rec then return 10 end return v end
    N.luckHook = function() return 0 end
    HN.Talk.say = function(id, body, key, args)
        if id == rec.id and string.find(key, "_day_", 1, true) ~= nil then
            words = HN.Talk.text(key, args)
            if words == key then raw = key end
        end
        return say(id, body, key, args)
    end
    local key = HN.Grudge.key(player)
    N.learn(rec, key, player:getX(), player:getY(), how)
    N.wantHook, N.luckHook = want, luck
    local function finish(ok, text)
        HN.Talk.say = say
        NT.on = nil
        local fact = HN.Thread.facts["they.came.look"]({ rec = rec }) == true
        RT.dropPeople({ rec.id })
        RT.say(player, "NOTICE TEST " .. (ok and fact and raw == nil and "PASS: " or "FAIL: ") .. text .. (fact and "" or "; the talk does not know why they came") .. (raw ~= nil and "; words missing: " .. raw or ""))
    end
    if rec.come == nil or rec.come.why ~= "look" then return finish(false, Store.fullName(rec) .. " did not set out") end
    local function look(k)
        if Store.get(rec.id) == nil then return finish(false, "they are gone (dead?)") end
        if bodyAt == nil and RT.bodies[rec.id] ~= nil then
            local b = RT.bodies[rec.id]
            bodyAt = math.sqrt(HN.dist2(b:getX(), b:getY(), player:getX(), player:getY()))
            HN.log("notice test: " .. Store.fullName(rec) .. " has a body, " .. HN.round(bodyAt) .. " tiles from you")
        end
        if rec.cameLook ~= nil then
            return finish(bodyAt ~= nil and words ~= nil, Store.fullName(rec) .. " came " .. NT.OFF .. " tiles to look in " .. HN.round((HN.now() - t0) / 1000) .. " s, in person from " ..
                tostring(bodyAt ~= nil and HN.round(bodyAt) or "nowhere") .. " tiles, and said: " .. tostring(words))
        end
        if rec.come == nil then return finish(false, "they gave it up on the way") end
        if k >= NT.MOST * 2 then return finish(false, "not here after " .. NT.MOST .. " s; they are at " .. tostring(rec.x) .. "," .. tostring(rec.y) .. ", body " .. tostring(RT.bodies[rec.id] ~= nil)) end
        RT.after(0.5, function() look(k + 1) end)
    end
    look(1)
end

local Win = HN.TestWindow
if Win ~= nil and Win.ACTIONS ~= nil and Win.ACTIONS.notice == nil then
    for _, r in ipairs({
        { tab = "Finding", head = "People who find you: open ground, Invisible off, no zombies about" },
        { "Notice test: somebody far off saw you, and comes to look (two minutes)", "notice", sp = true },
        { "Notice test, shots: the same, for somebody who heard you shoot", "noticeShots", sp = true },
    }) do Win.ROWS[#Win.ROWS + 1] = r end
    Win.ACTIONS.notice = function(_, p) NT.run(p, "saw") return "Notice test: stand still; the answer shows over your head in about two minutes" end
    Win.ACTIONS.noticeShots = function(_, p) NT.run(p, "shots") return "Notice test, shots: stand still; the answer shows over your head in about two minutes" end
end

return NT
