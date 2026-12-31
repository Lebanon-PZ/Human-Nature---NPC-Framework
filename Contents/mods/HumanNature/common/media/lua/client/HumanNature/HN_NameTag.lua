require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_Options"
require "HumanNature/HN_Style"
require "HumanNature/HN_TalkUI"
require "ISUI/ISPanel"

local HN = HumanNature
local RT, Talk, Style, Options, UI = HN.RT, HN.Talk, HN.Style, HN.Options, HN.TalkUI

local Tag = {}
HN.NameTag = Tag

Tag.NEAR = 5
Tag.FAR = 60
Tag.HIGH, Tag.HALF = 120, 26
Tag.OVER = 14
Tag.who, Tag.text = nil, nil
Tag.testMouse = nil
Tag.obj, Tag.lift = nil, nil
Tag.moreHook = nil

local FONT = UIFont.Small
local Box = ISPanel:derive("HNNameTag")

function Box:new()
    local o = ISPanel.new(self, 0, 0, 40, 16)
    o.background = false
    return o
end
local function no() return false end
Box.onMouseDown, Box.onMouseUp, Box.onMouseMove, Box.onMouseMoveOutside, Box.onMouseUpOutside = no, no, no, no, no
Box.onRightMouseDown, Box.onRightMouseUp, Box.onMouseWheel = no, no, no

function Tag.onScreen(body)
    local x, y, z = body:getX(), body:getY(), body:getZ()
    return isoToScreenX(0, x, y, z), isoToScreenY(0, x, y, z), 1 / getCore():getZoom(0)
end

function Box.draw(self)
    local body = Tag.obj or RT.bodies[Tag.who]
    if body == nil or Tag.text == nil then return end
    local sx, sy, size = Tag.onScreen(body)
    self:setX(math.floor(sx - self.width / 2))
    self:setY(math.floor(sy - (Tag.lift or Tag.HIGH) * size - Tag.OVER - self.height))
    Style.fill(self, self.S.chip, 0, 0, self.width, self.height, self.S.round)
    Style.text(self, self.S, self.S.text, Tag.text, self.pad, 2, FONT)
end
function Box:prerender() HN.tryOnce("nametag.draw", Box.draw, self) end
function Box:render() end

function Tag.hide()
    if Tag.who == nil then return end
    Tag.who, Tag.text, Tag.obj, Tag.lift = nil, nil, nil, nil
    if Tag.box ~= nil then
        Tag.box:setVisible(false)
        Tag.box:removeFromUIManager()
    end
end

function Tag.show(id, text, obj, lift)
    Tag.obj, Tag.lift = obj, lift
    if Tag.who == id and Tag.text == text and Tag.look == Options.look() then return end
    local b = Tag.box
    if b == nil then
        b = Box:new()
        b:initialise()
        Tag.box = b
    end
    if Tag.who == nil then
        b:addToUIManager()
        b:setWantMouseEvents(false)
        b:setVisible(true)
        b:backMost()
    end
    Tag.who, Tag.text, Tag.look = id, text, Options.look()
    local tm = getTextManager()
    local f = tm:getFontHeight(FONT)
    b.S, b.pad = Style.get(Tag.look), math.floor(f / 2)
    b:setWidth(tm:MeasureStringX(FONT, text) + b.pad * 2)
    b:setHeight(f + 4)
end

function Tag.under(mx, my, player)
    local px, py, pz = player:getX(), player:getY(), math.floor(player:getZ())
    local best, bestOff = nil, nil
    for id, body in pairs(RT.bodies) do
        local rec = HN.Store.get(id)
        local d2 = HN.dist2(px, py, body:getX(), body:getY())
        if rec ~= nil and d2 <= Tag.FAR * Tag.FAR and (d2 <= Tag.NEAR * Tag.NEAR and math.floor(body:getZ()) == pz or Talk.knowsName(rec, player)) then
            local sx, sy, size = Tag.onScreen(body)
            local dx, up = math.abs(mx - sx), sy - my
            if dx <= Tag.HALF * size and up >= -10 * size and up <= Tag.HIGH * size then
                local off = dx + math.abs(up - Tag.HIGH * size / 2) / 2
                if (best == nil or off < bestOff) and HN.Body.isAlive(body) and UI.seen(body) then best, bestOff = id, off end
            end
        end
    end
    return best
end

function Tag.look1(now)
    local any = false
    for _ in pairs(RT.bodies) do any = true break end
    local player = getSpecificPlayer(0)
    if not any and Tag.moreHook == nil or player == nil or player:isDead() or player:isAsleep() or UI.open ~= nil then return Tag.hide() end
    local id
    if JoypadState ~= nil and JoypadState.players[1] ~= nil and Tag.testMouse == nil then
        id = UI.who
    else
        local m = Tag.testMouse
        id = Tag.under(m ~= nil and m.x or getMouseX(), m ~= nil and m.y or getMouseY(), player)
    end
    if id == nil then
        local key, text, obj, lift = nil, nil, nil, nil
        if Tag.moreHook ~= nil then
            local m = Tag.testMouse
            local ok, a, b, c, d = pcall(Tag.moreHook, m ~= nil and m.x or getMouseX(), m ~= nil and m.y or getMouseY(), player)
            if ok then key, text, obj, lift = a, b, c, d else Tag.moreHook = nil HN.log("name tags for the dead are off: " .. tostring(a)) end
        end
        if key == nil then return Tag.hide() end
        return Tag.show(key, text, obj, lift)
    end
    Tag.show(id, Talk.nameFor(HN.Store.get(id), player))
end

local tick = UI.tick
function UI.tick(now)
    tick(now)
    if RT.active then HN.tryOnce("nametag.look", Tag.look1, now) end
end
HN.Sched:add({ name = "talk.ui", every = UI.LOOK_MS, clock = "game", perNpc = false, fn = UI.tick, minRealMs = RT.FAST_CAP_MS,
    why = "who are you facing, and pointing at; is the open talk window still wanted" })

Events.OnGameStart.Add(function()
    Tag.hide()
    Tag.box, Tag.testMouse = nil, nil
end)

return Tag
