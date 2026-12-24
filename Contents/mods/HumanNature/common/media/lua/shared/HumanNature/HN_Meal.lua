-- HN_Meal.lua (v0.2.94, living-plan.md L3): eating, drinking, filling and can opening shown.
--
-- Joe (2026-12-23, after the Drink and Eat tests): "no animation". Until now a survivor
-- stood still for as long as a meal takes. Now they make the player's own move for it,
-- with the thing in their hand.
--
-- The game's rules, read from 42.23 (ISEatFoodAction, ISDrinkFluidAction,
-- ISTakeWaterAction, AnimSets/player/actions):
--  * Each food names how it is eaten (EatType): one hand, two hands, a small bite, out of
--    a box, off a stick, a bowl, a pot ... Nothing named: one hand.
--  * A drink is a bottle unless its EatType says otherwise. Food that the game's menu
--    offers as "Drink" (a hot drink) uses the drinking moves.
--  * The thing is in the left hand (the game's Prop2), a pot of food in the right.
--  * From a tap: cupped hands, nothing in them. Filling: the bottle in the left hand.
--  * A closed can is opened first: the opener or the knife right, the can left.
-- Our rules idle/HN_HumanMeal*.xml play them (the player's clips, at the player's speed)
-- while Meal.VAR names the move. Priority 28: over a held stance (25), under anything
-- that matters more (a swing, a shove, a bandage: 30).
--
-- What is in the hand is a stand-in made for the show: the real thing stays in the
-- cupboard or on their list until it is eaten, so nothing is lost or doubled if a
-- zombie turns up half way. Their weapon is put out of sight meanwhile and is back
-- the moment it stops (what they hold, Fight.held, never changes).
--
--  * (v0.2.97) Taking things out of a cupboard: high, low or in between.
--
-- Not yet: a fork or a spoon; sitting down to eat.
--
-- Call rate: a start and a stop per meal, drink or bottle (about 8 body calls each and
-- one or two items made), and one compare a game second while an opened can waits.

local HN = require "HumanNature/HN_Core"

local Meal = {}
HN.Meal = Meal

Meal.ON = true
Meal.VAR = "HNMeal"             -- which move plays ("" = none)
Meal.PLAYED_VAR = "HNMealPlayed" -- set by the rule a quarter of the way through, so a test can tell it played
Meal.OPEN_SOUND = { "OpenCannedFoodWithCanOpener", "OpenCannedFoodWithKnife" }
Meal.seen = nil                 -- a test's list: { id, move, played } for every move that ended

-- The game's EatType (lower case) -> our move
Meal.EAT = { ["2hand"] = "twohand", ["2handforced"] = "twohand", ["2handbowl"] = "bowl", eatsmall = "small", eatbox = "box", eatoffstick = "stick",
    pizza = "pizza", plate = "plate", candrink = "tin", glugfood = "tin", pot = "pot", bucket = "bucket" }
Meal.DRINK = { bourbon = "bourbon", popcan = "popcan", teacup = "teacup", bowl = "bowl", bucket = "bucket", pot = "pot", saucepan = "saucepan" }

local function eatType(item)
    local t = item:getEatType()
    return type(t) == "string" and string.lower(t) or ""
end

-- How this food is eaten: { move, item, right = in the right hand }.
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

-- A closed can: opened with the tool for ms, then what comes after (from Meal.food).
-- op = 1 an opener, 2 a knife.
function Meal.can(closed, tool, op, ms, after)
    return { move = op == 2 and "openknife" or "open", item = closed, tool = tool, ms = ms, sound = Meal.OPEN_SOUND[op] or Meal.OPEN_SOUND[1], after = after }
end

-- (v0.2.97) Going through a cupboard: the player's move for its height (the container says
-- High or Low; ISInventoryTransferAction). What they hold stays in their hands.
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

-- Begin. what = Meal.food, Meal.drink, Meal.can, or { move = "tap" }.
function Meal.start(body, rec, st, what, now)
    Meal.stop(st)
    if not Meal.ON or what == nil or body:getCurrentSquare() == nil then return false end
    if HN.Fight ~= nil and not HN.Fight.equipGuarded then HN.tryOnce("fight.guardEquip", HN.Fight.guardEquip) end
    st.meal = { body = body, id = rec.id }
    if HN.tryOnce("meal.show", show, st.meal, what, now) == true then
        if HN.Gab ~= nil and what.item ~= nil then HN.tryOnce("gab.saw", HN.Gab.saw, rec.id, 1) end -- (v0.3.1)
        return true
    end
    Meal.stop(st)
    return false
end

-- Once a game second while they eat: the can is open, on to eating it. True when that
-- has just happened.
function Meal.step(st, now)
    local m = st.meal
    if m == nil or m.what == nil or m.what.after == nil or now - m.at < m.what.ms then return false end
    note(m)
    if HN.tryOnce("meal.show", show, m, m.what.after, now) ~= true then Meal.stop(st) end
    return true
end
-- A can being opened still?
function Meal.opening(st) return st.meal ~= nil and st.meal.what ~= nil and st.meal.what.after ~= nil end

-- Over, for whatever reason: the move ends and what they hold is back in their hand.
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
