require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"

local HN = HumanNature
local RT, Store, Forage, Goals, Meal = HN.RT, HN.Store, HN.Forage, HN.Goals, HN.Meal

local FT = {}
HN.ForageTest = FT
FT.MOST_S, FT.SPOTS = 150, 4
local busy = RT.testBusy
RT.testBusy = function() return FT.on or busy() end

local function floorOf(sq)
    local f = sq ~= nil and sq:getFloor() or nil
    local s = f ~= nil and f:getSprite() or nil
    return s ~= nil and tostring(s:getName()) or "nothing"
end

function FT.run(player)
    player = player or getSpecificPlayer(0)
    if FT.on then return RT.say(player, "FORAGE TEST NOT RUN: one is still going") end
    if not Forage.day() then return RT.say(player, "FORAGE TEST NOT RUN: not at night") end
    local x0, y0, z0 = player:getX(), player:getY(), player:getZ()
    local sq = HN.Body.findFreeSquare(math.floor(x0), math.floor(y0), 0, 2, 8)
    local rec = sq ~= nil and RT.newPerson(sq) or nil
    local body = rec ~= nil and RT.bodies[rec.id] or nil
    if body == nil then return RT.say(player, "FORAGE TEST NOT RUN: no room for anybody") end
    local id, st = rec.id, RT.walkState(rec.id)
    FT.on = true
    local out, road = 0, 0
    for dx = -20, 20, 2 do
        for dy = -20, 20, 2 do
            local q = getCell():getGridSquare(sq:getX() + dx, sq:getY() + dy, 0)
            if q ~= nil and q:isOutside() and HN.Body.isStandable(q) then
                out = out + 1
                if not q:hasNaturalFloor() then road = road + 1 end
            end
        end
    end
    HN.log("forage test: of " .. out .. " squares outside round here " .. road .. " are road or the like")
    local goal = Goals.byName.forage
    local score, spot, say = goal.score, Forage.SPOT, HN.Talk.say
    goal.score = function(r, ...) if r == rec then return 5000 end return score(r, ...) end
    Forage.SPOT = 3
    local told, bad = {}, 0
    HN.Talk.say = function(i, b, key, args)
        if i == id and string.find(key, "foraging", 1, true) ~= nil then told[#told + 1] = HN.Talk.text(key) if told[#told] == key then bad = bad + 1 end end
        return say(i, b, key, args)
    end
    st.gThinkAt = nil
    Goals.pending[id] = true
    local spots, wrong, shown, was, why, last = 0, 0, 0, false, nil, nil
    local begun = HN.now()
    local function finish(text)
        goal.score, Forage.SPOT, HN.Talk.say, FT.on = score, spot, say, nil
        RT.dropPeople({ id })
        player:teleportTo(x0, y0, z0)
        RT.say(player, "FORAGE TEST " .. text)
    end
    local function handing()
        Goals.drop(st, "the test")
        st.ord = { k = "food", giveAt = HN.now() }
        Meal.start(body, rec, st, { move = "loot", keep = true }, HN.now())
        local before = body:getVariableString(Meal.VAR)
        HN.Order.free(id)
        local after = body:getVariableString(Meal.VAR)
        return before == "loot" and (after == nil or after == ""), tostring(before) .. ", then " .. tostring(after)
    end
    local function look()
        if RT.bodies[id] ~= body then return finish("NOT RUN: their body is gone") end
        local on = body:getVariableString(Meal.VAR) == "forage"
        if on then
            if not was then
                spots = spots + 1
                local at = body:getCurrentSquare()
                local ok = at ~= nil and at:hasNaturalFloor() and at:isOutside()
                if not ok then wrong = wrong + 1 end
                last = "spot " .. spots .. ": " .. at:getX() .. "," .. at:getY() .. " on " .. floorOf(at) .. (ok and "" or " (WRONG)")
                HN.log("forage test: " .. last)
                if spots == 1 then
                    player:teleportTo(at:getX() + 3.5, at:getY() + 0.5, 0)
                    st.seesPlayer = false
                    RT.after(4, function() if HN.Auto ~= nil and HN.Auto.run ~= nil then getCore():TakeFullScreenshot("HN_forage.png") end end)
                end
            end
            if body:getVariableBoolean(Meal.PLAYED_VAR) == true and not FT.seen then FT.seen = true shown = shown + 1 end
        else FT.seen = nil end
        was = on
        if st.goal == nil or st.goal.name ~= "forage" then
            if spots == 0 and st.gLast ~= nil and st.gLast.name == "forage" then why = tostring(st.gLast.text) end
        end
        if spots > FT.SPOTS or why ~= nil or HN.now() - begun > FT.MOST_S * 1000 then
            if spots == 0 then return finish("NOT RUN: nobody foraged (" .. tostring(why or "the time is up") .. ")") end
            local ended, words = handing()
            for i = 1, #told do HN.log("forage test: said: " .. told[i]) end
            local text = spots .. " spots, " .. wrong .. " on a road, the move showed at " .. shown .. ", told " .. #told .. " time(s), handing over: " .. words
            return finish((wrong == 0 and spots >= FT.SPOTS and shown >= FT.SPOTS and #told == 1 and bad == 0 and ended) and "PASS: " .. text or "FAIL: " .. text)
        end
        RT.after(0.25, look)
    end
    look()
end

return FT
