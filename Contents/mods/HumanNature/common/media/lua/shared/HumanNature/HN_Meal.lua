local HN = require "HumanNature/HN_Core"

local Meal = {}
HN.Meal = Meal

Meal.ON = true
Meal.VAR = "HNMeal"
Meal.PLAYED_VAR = "HNMealPlayed"
Meal.OPEN_SOUND = { "OpenCannedFoodWithCanOpener", "OpenCannedFoodWithKnife" }
Meal.FOR = { "goal", "ord", "help", "tend" }
Meal.seen = nil

Meal.EAT = { ["2hand"] = "twohand", ["2handforced"] = "twohand", ["2handbowl"] = "bowl", eatsmall = "small", eatbox = "box", eatoffstick = "stick",
    pizza = "pizza", plate = "plate", candrink = "tin", glugfood = "tin", pot = "pot", bucket = "bucket" }
Meal.DRINK = { bourbon = "bourbon", popcan = "popcan", teacup = "teacup", bowl = "bowl", bucket = "bucket", pot = "pot", saucepan = "saucepan" }

local function eatType(item)
    local t = item:getEatType()
    return type(t) == "string" and string.lower(t) or ""
end

function Meal.food(item)
    if item == nil then return nil end
    local t = eatType(item)
    local menu = item:getCustomMenuOption()
    if menu ~= nil and t ~= "2handbowl" and menu == getText("ContextMenu_Drink") then return Meal.drink(item) end
    local move = Meal.EAT[t] or "eat"
    return { move = move, item = item, right = move == "pot" }
end
function Meal.drink(item)
    if item == nil then return nil end
    return { move = Meal.DRINK[eatType(item)] or "bottle", item = item }
end

function Meal.can(closed, tool, op, ms, after)
    return { move = op == 2 and "openknife" or "open", item = closed, tool = tool, ms = ms, sound = Meal.OPEN_SOUND[op] or Meal.OPEN_SOUND[1], after = after }
end

function Meal.loot(c)
    local at = c:getContainerPosition()
    if c:getType() == "freezer" and c:getFreezerPosition() ~= nil then at = c:getFreezerPosition() end
    if at == "High" then return { move = "loothigh", keep = true } end
    if at == "Low" then return { move = "lootlow", keep = true } end
    return { move = "loot", keep = true }
end

local function show(m, what, now)
    local body = m.body
    m.what, m.move, m.at = what, what.move, now
    local left, right = what.item, what.tool
    if what.right then left, right = nil, what.item end
    body:setVariable(Meal.PLAYED_VAR, false)
    if not what.keep then
        body:setPrimaryHandItem(right)
        body:setSecondaryHandItem(left)
    end
    body:setVariable(Meal.VAR, what.move)
    return true
end
local function note(m)
    if Meal.seen == nil then return end
    Meal.seen[#Meal.seen + 1] = { id = m.id, move = m.move, played = m.body:getVariableBoolean(Meal.PLAYED_VAR) == true }
end

function Meal.start(body, rec, st, what, now)
    Meal.stop(st)
    if not Meal.ON or what == nil or body:getCurrentSquare() == nil then return false end
    if HN.Fight ~= nil and not HN.Fight.equipGuarded then HN.tryOnce("fight.guardEquip", HN.Fight.guardEquip) end
    st.meal = { body = body, id = rec.id, goal = st.goal, ord = st.ord, help = st.help, tend = st.tend }
    if HN.tryOnce("meal.show", show, st.meal, what, now) == true then
        if HN.Gab ~= nil and what.item ~= nil then HN.tryOnce("gab.saw", HN.Gab.saw, rec.id, 1) end
        return true
    end
    Meal.stop(st)
    return false
end

function Meal.step(st, now)
    local m = st.meal
    if m == nil or m.what == nil or m.what.after == nil or now - m.at < m.what.ms then return false end
    note(m)
    if HN.tryOnce("meal.show", show, m, m.what.after, now) ~= true then Meal.stop(st) end
    return true
end
function Meal.opening(st) return st.meal ~= nil and st.meal.what ~= nil and st.meal.what.after ~= nil end

function Meal.orphan(st)
    local m = st.meal
    if m == nil or st.dress ~= nil then return false end
    local had = false
    for _, k in ipairs(Meal.FOR) do
        if m[k] ~= nil then
            if m[k] == st[k] then return false end
            had = true
        end
    end
    if not had then return false end
    HN.dlog("the move " .. tostring(m.move) .. " had nobody to end it")
    Meal.stop(st)
    return true
end

function Meal.stop(st)
    local m = st.meal
    if m == nil then return end
    st.meal = nil
    if m.body:getCurrentSquare() == nil then return end
    HN.tryOnce("meal.stop", function()
        note(m)
        m.body:setVariable(Meal.VAR, "")
        if not (m.what ~= nil and m.what.keep) then HN.Fight.showHeld(m.body, m.id) end
    end)
end

return Meal
