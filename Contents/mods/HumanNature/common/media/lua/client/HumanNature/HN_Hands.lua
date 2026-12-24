-- HN_Hands.lua (v0.2.112, interaction-plan.md P5): what you do to a survivor with your hands.
--
-- Three of the game's timed actions of our own, so that they take their time, show on your body,
-- have the game's progress bar and stop when you walk or run, as everything a player does:
--   look     looking somebody over before the medical panel shows: the game's Medical check
--            (its move, its time: 150 less 2.5 for each level of First Aid)
--   treat    one treatment: the game's time for it, the move it uses for treating another player
--            ("Loot", at the middle height), its sound; what it does is HN_Tend's
--   hand     handing a thing over: a second, the same move; what comes of it is HN_Give's
-- A thing in a bag is taken out first, by the game's own transfer.
--
-- Call rate: once per act; while one runs the game calls isValid and update each frame, as for
-- any action: a distance, and turning to face them.

require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "TimedActions/ISBaseTimedAction"
require "TimedActions/ISInventoryTransferUtil"

local HN = HumanNature
local RT, Treat, Tend, Give, Talk = HN.RT, HN.Treat, HN.Tend, HN.Give, HN.Talk

local Hands = {}
HN.Hands = Hands

Hands.LOOK, Hands.LOOK_SKILL = 150, 2.5
Hands.GIVE = 50
Hands.now = nil -- the act in hand, for the panel's bar: { action, id }

local Act = ISBaseTimedAction:derive("HNHandsAction")
Hands.Act = Act

function Act:isValid()
    local body = RT.bodies[self.id]
    if body == nil or not Talk.held[self.id] then return false end
    if math.floor(body:getZ()) ~= math.floor(self.character:getZ()) then return false end
    local r = Tend.REACH + 1
    if HN.dist2(body:getX(), body:getY(), self.character:getX(), self.character:getY()) > r * r then return false end
    if not Tend.touch(self.character, body) then return false end
    for i = 1, #self.things do if not self.character:getInventory():containsRecursive(self.things[i]) then return false end end
    return true
end
function Act:waitToStart()
    local body = RT.bodies[self.id]
    if body == nil then return false end
    self.character:faceThisObject(body)
    return self.character:shouldBeTurning()
end
function Act:update()
    local body = RT.bodies[self.id]
    if body ~= nil then self.character:faceThisObject(body) end
end
function Act:start()
    Hands.queuedAt = nil
    Hands.now = { action = self, id = self.id, what = self.what }
    if self.anim == "Loot" then
        self:setActionAnim("Loot")
        self.character:SetVariable("LootPosition", "Mid")
        self.character:reportEvent("EventLootItem")
        self:setOverrideHandModels(nil, nil)
    else
        self:setActionAnim(self.anim)
    end
    if self.snd ~= nil then self.playing = self.character:playSound(self.snd) end
end
local function over(self)
    Hands.now = nil
    if self.playing ~= nil and self.character:getEmitter():isPlaying(self.playing) then self.character:stopOrTriggerSound(self.playing) end
    self.playing = nil
end
function Act:stop()
    over(self)
    ISBaseTimedAction.stop(self)
    if self.fail ~= nil then HN.tryOnce("hands.fail", self.fail) end
end
function Act:forceCancel()
    Hands.queuedAt = nil
    if self.fail ~= nil then HN.tryOnce("hands.fail", self.fail) end
end
function Act:perform()
    over(self)
    ISBaseTimedAction.perform(self)
    HN.tryOnce("hands." .. self.what, self.done)
end

-- what: the word; o: { ticks, anim, snd, things, legs = stops when you walk, done, fail }.
function Act:new(player, id, what, o)
    local a = ISBaseTimedAction.new(self, player)
    a.id, a.what, a.anim, a.snd, a.done, a.fail = id, what, o.anim, o.snd, o.done, o.fail
    a.things = o.things or {}
    a.stopOnWalk, a.stopOnRun = true, true
    a.forceProgressBar = true
    a.maxTime = player:isTimedActionInstant() and 1 or o.ticks
    return a
end

local function queue(player, id, what, o)
    -- (v0.2.124) dragging a body: the game takes on nothing else, and tells nobody it has not
    if player:isDraggingCorpse() then
        HaloTextHelper.addBadText(player, getText("IGUI_CantDoWhileDragging"))
        if o.fail ~= nil then o.fail() end
        return
    end
    for i = 1, #(o.things or {}) do
        local item = o.things[i]
        if item:getContainer() ~= player:getInventory() then
            ISTimedActionQueue.add(ISInventoryTransferUtil.newInventoryTransferAction(player, item, item:getContainer(), player:getInventory()))
        end
    end
    ISTimedActionQueue.add(Act:new(player, id, what, o))
    Hands.queuedAt = HN.now()
end

function Hands.look(player, id, done, fail)
    queue(player, id, "look", { ticks = Hands.LOOK - Hands.LOOK_SKILL * player:getPerkLevel(Perks.Doctor), anim = "MedicalCheck", done = done, fail = fail })
end

-- One of Tend.options, with the hands it was made with.
function Hands.treat(player, id, a, H, done, fail)
    local time = a.kind
    if time == "stitch" and a.tool == nil then time = "suture" elseif time == "glass" and a.tool == nil then time = "glasshand" end
    local t = Treat.TIMES[time]
    local things = {}
    for _, e in ipairs({ a.e or false, a.e2 or false, a.tool or false }) do if e and e.item ~= nil then things[#things + 1] = e.item end end
    local snd = Treat.SOUNDS[a.kind]
    if a.kind == "disinfect" and a.e.mw then snd = "FirstAidApplyAlcoholWipes" end
    queue(player, id, "treat", { ticks = math.max(1, t[1] - t[2] * H.doc), anim = "Loot", snd = snd, things = things, fail = fail, done = function()
        local ok, why = Tend.done(id, a, H, HN.Grudge.key(player), "You", "you")
        done(ok, why)
    end })
end

function Hands.give(player, id, item, done, fail)
    queue(player, id, "hand", { ticks = Hands.GIVE, anim = "Loot", things = { item }, fail = fail, done = function()
        local ok, why, need = Give.fromYou(id, player, item)
        done(ok, why, need)
    end })
end

-- (v0.2.117) The two of you hand things over: what is in a bag of yours comes out first.
function Hands.swap(player, id, items, done, fail)
    queue(player, id, "swap", { ticks = Hands.GIVE + 10 * math.min(10, #items), anim = "Loot", things = items, fail = fail, done = done })
end

-- One queued and not begun yet (something is being taken out of a bag, or you are turning).
Hands.queuedAt = nil
function Hands.waiting() return Hands.queuedAt ~= nil and HN.now() - Hands.queuedAt <= 5000 end
function Hands.busy(id) return Hands.now ~= nil and (id == nil or Hands.now.id == id) end

return Hands
