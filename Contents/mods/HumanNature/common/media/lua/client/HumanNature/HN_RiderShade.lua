-- HN_RiderShade.lua (v0.3.46): somebody of ours in a car is seen as a dark shape in their seat.
--
-- Joe, 2026-12-25: "even something as simple as a silhouette will work for the driver". The game
-- draws nobody who sits in a car, a player neither, and our people's bodies in a car are not
-- drawn at all (HN_Ride). So a head and shoulders in one dark tone is drawn where each of them
-- sits: the driver, and whoever rides. It is a picture laid over the world, not a body: it does
-- not hide behind the car's roof, and it takes no click.
--
-- Where a seat is: BaseVehicle.getPassengerWorldPos(seat, Vector3f) (what the game itself uses to
-- carry a passenger along), put on the screen with isoToScreenX / isoToScreenY and Core.getZoom.
--
-- Call rate: one screen element, put up while anybody of ours sits in a car and taken down when
-- nobody does (looked at four times a second, with the talk window's look). While it is up, each
-- frame: three game calls and one picture for each one in a car. It has to be each frame, or the
-- shape trails behind a car that moves. With nobody in a car: nothing at all.

require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_TalkUI"
require "HumanNature/HN_NameTag"
require "ISUI/ISPanel"

local HN = HumanNature
local Ride, Store, UI = HN.Ride, HN.Store, HN.TalkUI

local Shade = {}
HN.RiderShade = Shade
Shade.ON = true
Shade.W, Shade.H = 26, 28     -- how big the shape is on the screen at full zoom
Shade.UP = 34                 -- how far over the seat's spot on the ground it is drawn, at full zoom: a seated head
Shade.ALPHA = 0.85
Shade.drawn = 0               -- how many were drawn in the last frame (for tests)

local Box = ISPanel:derive("HNRiderShade")
function Box:new()
    local o = ISPanel.new(self, 0, 0, 10, 10)
    o.background = false
    return o
end
local function no() return false end
Box.onMouseDown, Box.onMouseUp, Box.onMouseMove, Box.onMouseMoveOutside, Box.onMouseUpOutside = no, no, no, no, no
Box.onRightMouseDown, Box.onRightMouseUp, Box.onMouseWheel = no, no, no

local vec, tex = nil, nil
function Shade.draw(self)
    if vec == nil then vec = Vector3f.new() end
    if tex == nil then tex = getTexture("media/ui/HumanNature/rider.png") or false end
    local size = 1 / getCore():getZoom(0)
    local w, h = Shade.W * size, Shade.H * size
    local n = 0
    for id in pairs(Ride.on) do
        local rec, v = Store.get(id), Ride.cars[id]
        if rec ~= nil and rec.ride ~= nil and v ~= nil and not v:isRemovedFromWorld() then
            v:getPassengerWorldPos(rec.ride.seat, vec)
            local sx, sy = isoToScreenX(0, vec:x(), vec:y(), vec:z()), isoToScreenY(0, vec:x(), vec:y(), vec:z())
            if tex and sx > -w and sy > -h and sx < getCore():getScreenWidth() + w and sy < getCore():getScreenHeight() + h * 3 then
                self:drawTextureScaled(tex, sx - w / 2 - self.x, sy - Shade.UP * size - h - self.y, w, h, Shade.ALPHA, 1, 1, 1)
                n = n + 1
            end
        end
    end
    Shade.drawn = n
end
function Box:prerender() HN.tryOnce("ridershade.draw", Shade.draw, self) end
function Box:render() end

-- Four times a second: is anybody of ours in a car? The element is up exactly then.
function Shade.look()
    local any = false
    if Shade.ON then for _ in pairs(Ride.on) do any = true break end end
    if any == (Shade.up == true) then return end
    Shade.up = any
    if any then
        if Shade.box == nil then
            Shade.box = Box:new()
            Shade.box:initialise()
        end
        Shade.box:addToUIManager()
        Shade.box:setWantMouseEvents(false)
        Shade.box:setVisible(true)
        Shade.box:backMost()
    elseif Shade.box ~= nil then
        Shade.box:setVisible(false)
        Shade.box:removeFromUIManager()
    end
end

-- (with the look round for the talk buttons: one job, not two)
local tick = UI.tick
function UI.tick(now)
    tick(now)
    if HN.RT.active then HN.tryOnce("ridershade.look", Shade.look) end
end
HN.Sched:add({ name = "talk.ui", every = UI.LOOK_MS, clock = "game", perNpc = false, fn = UI.tick, minRealMs = HN.RT.FAST_CAP_MS,
    why = "who are you facing, and pointing at; is the open talk window still wanted; is anybody of ours in a car" })

Events.OnGameStart.Add(function() Shade.up, Shade.box = nil, nil end)

return Shade
