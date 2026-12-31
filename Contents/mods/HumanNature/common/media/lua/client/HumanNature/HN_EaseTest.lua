require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_Ease"
require "HumanNature/HN_TestWindow"

local HN = HumanNature
local RT, Ease = HN.RT, HN.Ease
local ET = {}
HN.EaseTest = ET

local function speed(k)
    UIManager.getSpeedControls():SetCurrentGameSpeed(k)
    getGameTime():setMultiplier(({ 1, 5, 20, 40 })[k])
end
function ET.go(player)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, "Company test: a test is already running") end
    if player:isGhostMode() then return RT.say(player, "Company test NOT RUN: switch Invisible off") end
    local rec = RT.spawnInSight(player, 3)
    if rec == nil then return RT.say(player, "Company test NOT RUN: no open ground") end
    local key, c = HN.Grudge.key(player), { kind0 = "ease", player = player }
    RT.talkTesting = c
    local was = { stance = HN.Stance.test, stock = HN.Stock.ON, home = HN.Home.ON }
    HN.Stance.test, HN.Stock.ON, HN.Home.ON = "ease", false, false
    rec.home, rec.gr = nil, nil
    HN.Party.join(rec, key, "for the test")
    local function over(text)
        speed(1)
        Ease.ON = true
        HN.Stance.test, HN.Stock.ON, HN.Home.ON = was.stance, was.stock, was.home
        RT.dropPeople({ rec.id })
        RT.talkTesting = nil
        RT.say(player, text)
    end
    local function look()
        local s, b = player:getStats(), RT.bodies[rec.id]
        local d = b ~= nil and math.sqrt(HN.dist2(b:getX(), b:getY(), player:getX(), player:getY())) or 99
        return { kept = getGameSpeed() == 3, near = d < 4, seen = s:getNumVisibleZombies(), close = s:getNumVeryCloseZombies(),
            text = "speed button " .. getGameSpeed() .. ", " .. HN.round(d * 10) / 10 .. " tiles off, zombies in view " .. s:getNumVisibleZombies() .. ", close by " .. s:getNumVeryCloseZombies() }
    end
    local function press(on, after)
        Ease.ON = on
        speed(3)
        local t0 = getTimestampMs()
        local function wait()
            if RT.bodies[rec.id] == nil then return over("COMPANY TEST NOT RUN: they are gone") end
            if getTimestampMs() - t0 < 2000 then return RT.after(0.2, wait) end
            after(look())
        end
        RT.after(0.2, wait)
    end
    RT.say(player, "Company test: stand still for ten seconds")
    RT.after(3, function()
        press(false, function(a)
            if not a.near then return over("COMPANY TEST NOT RUN: they walked off (" .. a.text .. ")") end
            if a.kept then return over("COMPANY TEST NOT PROVEN: the game stays on fast forward by itself (" .. a.text .. ")") end
            press(true, function(b)
                if not b.kept then return over("COMPANY TEST FAIL: a friend ends fast forward (" .. b.text .. "; without it: " .. a.text .. ")") end
                if b.seen > 0 or b.close > 0 then return over("COMPANY TEST FAIL: a friend counts as a zombie (" .. b.text .. ")") end
                HN.Grudge.add(rec, key, 40, nil, { k = "struck", what = "for the test" })
                press(true, function(e)
                    if e.near and e.kept then return over("COMPANY TEST FAIL: one who is angry with you doesn't end fast forward (" .. e.text .. ")") end
                    over("COMPANY TEST PASS: without it: " .. a.text .. "; with it: " .. b.text .. "; angry: " .. e.text)
                end)
            end)
        end)
    end)
end

local Win = HN.TestWindow
if Win.ACTIONS.ease == nil then Win.ROWS[#Win.ROWS + 1] = { "Company test: does a friend beside you leave fast forward and sleep alone? (Invisible off)", "ease", sp = true } end
Win.ACTIONS.ease = function(_, p) ET.go(p) return "Company test: the answer shows over your head in ten seconds" end

return ET
