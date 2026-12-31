require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_TalkUI"
require "HumanNature/HN_Captive"
require "TimedActions/ISBaseTimedAction"
require "TimedActions/ISInventoryTransferAction"
require "TimedActions/ISEquipWeaponAction"
require "TimedActions/ISGrabItemAction"
require "TimedActions/ISWearClothing"
require "TimedActions/ISAttachItemHotbar"
require "Vehicles/TimedActions/ISEnterVehicle"

local HN = HumanNature
local RT, UI, Held, Store = HN.RT, HN.TalkUI, HN.Held, HN.Store

local Tie = {}
HN.Tie = Tie
Tie.TICKS = 120
Tie.real = false

local Act = ISBaseTimedAction:derive("HNTieAction")
Tie.Act = Act
function Act:isValid()
    local body = RT.bodies[self.id]
    return body ~= nil and math.floor(body:getZ()) == math.floor(self.character:getZ())
        and HN.dist2(body:getX(), body:getY(), self.character:getX(), self.character:getY()) <= 9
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
    if HN.Talk.held[self.id] then HN.Talk.renew(self.id) end
end
function Act:start()
    self:setActionAnim("Loot")
    local st = RT.walkState(self.id)
    self.character:SetVariable("LootPosition", st.down ~= nil and "Low" or "Mid")
    self:setOverrideHandModels(nil, nil)
end
function Act:stop()
    HN.log("The tying is broken off")
    ISBaseTimedAction.stop(self)
end
function Act:perform()
    ISBaseTimedAction.perform(self)
    HN.tryOnce("tie.done", self.done)
end
function Act:new(player, id, done)
    local a = ISBaseTimedAction.new(self, player)
    a.id, a.done = id, done
    a.stopOnWalk, a.stopOnRun = true, true
    a.forceProgressBar = true
    a.maxTime = not Tie.real and player:isTimedActionInstant() and 1 or Tie.TICKS
    return a
end
function Tie.hands(player, id, done)
    if player == nil then return done() end
    local body = RT.bodies[id]
    local sq = body ~= nil and body:getCurrentSquare() or nil
    if sq ~= nil and luautils ~= nil and not luautils.walkAdj(player, sq) then return HN.log("The tying comes to nothing: no way to stand beside them") end
    ISTimedActionQueue.add(Act:new(player, id, done))
end
Held.handsHook = Tie.hands

function Tie.canDown(id)
    local rec, p = Store.get(id or ""), getSpecificPlayer(0)
    if rec == nil or p == nil then return false end
    local st = RT.walkState(id)
    return st.down ~= nil and rec.held == nil and Held.canTie(rec, p) == nil
end
local ask = UI.ask
UI.ask = function(thread)
    if UI.open == nil and UI.who ~= nil and Tie.canDown(UI.who) then
        local rec, p = Store.get(UI.who), getSpecificPlayer(0)
        return Tie.hands(p, rec.id, function() Held.tie(rec, p) end)
    end
    return ask(thread)
end
local look = UI.lookRound
UI.lookRound = function(now)
    look(now)
    local id = UI.who
    if id ~= nil and RT.bodies[id] ~= nil and RT.walkState(id).down ~= nil and (Tie.saidAt == nil or now - Tie.saidAt > 6000) and Tie.canDown(id) then
        Tie.saidAt = now
        HN.tryOnce("tie.hint", function() HaloTextHelper.addText(getSpecificPlayer(0), getText("IGUI_HN_held_tie") .. " (" .. getKeyName(HN.Options.talkKey()) .. ")") end)
    end
end

local function bound(action)
    if action.character == nil or action.character ~= getSpecificPlayer(0) or not HN.Captive.bound() then return false end
    local now = getTimestampMs()
    if Tie.boundAt == nil or now - Tie.boundAt > 4000 then
        Tie.boundAt = now
        HN.tryOnce("tie.bound", function() HaloTextHelper.addBadText(action.character, getText("IGUI_HN_held_nohands")) end)
    end
    return true
end
for _, name in ipairs({ "transfer", "equip", "grab", "wear", "attach", "car" }) do
    local A = ({ transfer = ISInventoryTransferAction, equip = ISEquipWeaponAction, grab = ISGrabItemAction, wear = ISWearClothing, attach = ISAttachItemHotbar, car = ISEnterVehicle })[name]
    if A ~= nil and A.isValid ~= nil then
        local valid = A.isValid
        A.isValid = function(self)
            if bound(self) then return false end
            return valid(self)
        end
    end
end
Events.OnGameStart.Add(function() Tie.saidAt, Tie.boundAt = nil, nil end)

return Tie
