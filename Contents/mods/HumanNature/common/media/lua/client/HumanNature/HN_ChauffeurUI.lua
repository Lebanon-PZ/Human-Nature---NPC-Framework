require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "ISUI/Maps/ISWorldMap"
require "ISUI/ISTextBox"

local HN = HumanNature

local UI = {}
HN.ChauffeurUI = UI
UI.NEAR = 60

local function note(player, key, a) HN.tryOnce("chauffeurui.note", function() player:setHaloNote(a ~= nil and getText(key, a) or getText(key)) end) end

function UI.onDrive(map, player, wx, wy)
    local Ch = HN.Chauffeur
    local id = Ch.driverOf(player)
    if id == nil then return note(player, "IGUI_HN_map_nodriver") end
    local ok, why = Ch.go(player, { x = wx, y = wy, name = "a spot on the map" })
    if not ok and Ch.sayHook ~= nil then
        local thought = ({ fuel = "ridenofuel", battery = "ridenobattery", engine = "ridenoengine", key = "ridenokey", there = "ridethere" })[why] or "ridecant"
        HN.tryOnce("chauffeurui.say", Ch.sayHook, id, thought)
    end
end

function UI.onStop(map, player) HN.Chauffeur.stop(player) end

function UI.onMarked(target, button, player, wx, wy)
    if button.internal ~= "OK" then return end
    local text = button.parent.entry:getText()
    local ok, why = HN.Chauffeur.mark(player, text, wx, wy)
    if not ok then
        if why == "full" then note(player, "IGUI_HN_map_full") end
        return
    end
    HN.tryOnce("chauffeurui.symbol", function()
        local map = ISWorldMap_instance
        if map == nil or map.mapAPI == nil then return end
        local s = map.mapAPI:getSymbolsAPI():addUntranslatedText(text, UIFont.Handwritten, wx, wy)
        if s ~= nil then
            s:setRGBA(0.1, 0.1, 0.1, 1)
            s:setAnchor(0, 0.5)
            s:setScale(ISMap ~= nil and ISMap.SCALE or 0.666)
        end
    end)
end

function UI.onMark(map, player, wx, wy)
    local w, h = 280, 130
    local box = ISTextBox:new((getCore():getScreenWidth() - w) / 2, (getCore():getScreenHeight() - h) / 2, w, h, getText("IGUI_HN_map_mark_ask"), "", nil, UI.onMarked, player:getPlayerNum(), player, wx, wy)
    box:initialise()
    box:addToUIManager()
    box:bringToTop()
end

function UI.onForget(map, player, text) HN.Chauffeur.unmark(player, text) end

function UI.onMeet(map, player, wx, wy) HN.tryOnce("chauffeurui.onMeet", HN.MeetAt.all, player, wx, wy) end

function UI.fill(map, x, y)
    local player = getSpecificPlayer(0)
    local Ch = HN.Chauffeur
    if player == nil or Ch == nil or not Ch.ON or HN.RT == nil or not HN.RT.active then return false end
    local wx, wy = map.mapAPI:uiToWorldX(x, y), map.mapAPI:uiToWorldY(x, y)
    local own = getDebug() or (isClient() and getAccessLevel() == "admin")
    local context = own and getPlayerContextMenu(0) or ISContextMenu.get(0, x + map:getAbsoluteX(), y + map:getAbsoluteY())
    if context == nil then return false end
    local id = Ch.driverOf(player)
    if id ~= nil then
        context:addOption(getText("IGUI_HN_map_drive"), map, UI.onDrive, player, wx, wy)
        if HN.Drive.driving(id) ~= nil or Ch.jobs[id] ~= nil then context:addOption(getText("IGUI_HN_map_stop"), map, UI.onStop, player) end
    end
    local hear = HN.MeetAt ~= nil and HN.tryOnce("chauffeurui.meet", HN.MeetAt.who, player) or {}
    if #hear > 0 then context:addOption(getText("IGUI_HN_map_meet"), map, UI.onMeet, player, wx, wy) end
    context:addOption(getText("IGUI_HN_map_mark"), map, UI.onMark, player, wx, wy)
    local l = Ch.marks(player)
    for i = 1, #l do
        if HN.dist2(l[i].x, l[i].y, wx, wy) <= UI.NEAR * UI.NEAR then context:addOption(getText("IGUI_HN_map_forget", l[i].n), map, UI.onForget, player, l[i].n) end
    end
    return true
end

require "ISUI/ISPanel"
local Mark = ISPanel:derive("HNDriverMark")
UI.HIGH = 150
UI.car = nil
UI.POP_S, UI.POP_PX = 0.35, 18
UI.EDGE = { { -2, 0 }, { 2, 0 }, { 0, -2 }, { 0, 2 } }

function Mark:new()
    local o = ISPanel.new(self, 0, 0, 28, getTextManager():getFontHeight(UIFont.Title) + 4)
    o.background = false
    return o
end
local function no() return false end
Mark.onMouseDown, Mark.onMouseUp, Mark.onMouseMove, Mark.onMouseMoveOutside, Mark.onMouseUpOutside = no, no, no, no, no
Mark.onRightMouseDown, Mark.onRightMouseUp, Mark.onMouseWheel = no, no, no
function Mark.draw(self)
    local v = UI.car
    if v == nil or v:isRemovedFromWorld() then return end
    local x, y, z = v:getX(), v:getY(), v:getZ()
    local size = 1 / getCore():getZoom(0)
    local t = (getTimestampMs() - (UI.markAt or 0)) / 1000
    local jump = t < UI.POP_S and math.sin(t / UI.POP_S * math.pi) * UI.POP_PX or 0
    self:setX(math.floor(isoToScreenX(0, x, y, z) - self.width / 2))
    self:setY(math.floor(isoToScreenY(0, x, y, z) - UI.HIGH * size - self.height - jump))
    local cx = self.width / 2
    for _, o in ipairs(UI.EDGE) do self:drawTextCentre("!", cx + o[1], 1 + o[2], 0.08, 0.02, 0.02, 1, UIFont.Title) end
    self:drawTextCentre("!", cx, 1, 0.95, 0.12, 0.1, 1, UIFont.Title)
end
function Mark:prerender() HN.tryOnce("chauffeurui.mark", Mark.draw, self) end
function Mark:render() end

function UI.showMark(v)
    local m = UI.mark
    if m == nil then
        m = Mark:new()
        m:initialise()
        UI.mark = m
    end
    if UI.car == nil then
        UI.markAt = getTimestampMs()
        m:addToUIManager()
        m:setWantMouseEvents(false)
        m:setVisible(true)
        m:backMost()
    end
    UI.car = v
end
function UI.hideMark()
    if UI.car == nil then return end
    UI.car = nil
    if UI.mark ~= nil then
        UI.mark:setVisible(false)
        UI.mark:removeFromUIManager()
    end
end

if HN.Chauffeur ~= nil then
    local was = HN.Chauffeur.changed
    HN.Chauffeur.changed = function(what, id, more)
        if was ~= nil then was(what, id, more) end
        if what == "cant" then
            local w = HN.Chauffeur.cant[id]
            if w ~= nil then UI.showMark(w.v) end
        elseif what == "clear" then
            local any = false
            for _ in pairs(HN.Chauffeur.cant) do any = true break end
            if not any then UI.hideMark() end
        end
    end
end

if ISWorldMap ~= nil and ISWorldMap.onRightMouseUp ~= nil and not ISWorldMap.hnDrive then
    ISWorldMap.hnDrive = true
    local own = ISWorldMap.onRightMouseUp
    ISWorldMap.onRightMouseUp = function(self, x, y)
        local r = own(self, x, y)
        if r == true then return r end
        if HN.tryOnce("chauffeurui.menu", UI.fill, self, x, y) == true then return true end
        return r
    end
end

return UI
