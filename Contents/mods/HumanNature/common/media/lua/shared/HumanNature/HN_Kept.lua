local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Body = require "HumanNature/HN_Body"
local Walk = require "HumanNature/HN_Walk"
local Goals = require "HumanNature/HN_Goals"
local Places = require "HumanNature/HN_Places"

local Kept = {}
HN.Kept = Kept

Kept.FRAME_MS = 50
Kept.WAIT_MS = 2500
Kept.FORGET_MS = 60000
Kept.FIELDS = { "ord", "guns", "ordSaid", "post", "postOld", "postBad", "postAt", "postSaw", "postFlip", "postFails", "postGone",
    "scout", "pk", "pd", "callAt", "tiredAt", "rally" }

Kept.snap = {}
Kept.list = {}
Kept.from = nil

function Kept.reset() Kept.snap, Kept.list, Kept.from = {}, {}, nil end

function Kept.take(id, rec, body, st)
    if rec == nil or st == nil or not Body.isAlive(body) then return end
    local s = { at = HN.now(), x = body:getX(), y = body:getY(), z = math.floor(body:getZ()), f = {} }
    s.fx, s.fy = body:getForwardDirectionX(), body:getForwardDirectionY()
    for i = 1, #Kept.FIELDS do s.f[Kept.FIELDS[i]] = st[Kept.FIELDS[i]] end
    local trip = st.ord ~= nil and st.ord.trip or st.scout ~= nil and st.scout.trip or nil
    if trip ~= nil then s.trip, s.back = trip, trip.back end
    local g = st.goal
    s.stop = g ~= nil and not Goals.urgent(st)
    if g ~= nil and g.lying ~= nil then
        s.bed, s.x, s.y = g, g.lying.x, g.lying.y
    end
    Kept.snap[id], Kept.from = s, nil
    Kept.list[#Kept.list + 1] = id
end

local function order()
    local p = getSpecificPlayer(0)
    local x, y = p:getX(), p:getY()
    local d = {}
    for i = 1, #Kept.list do
        local id = Kept.list[i]
        local rec, s = Store.get(id), Kept.snap[id]
        d[id] = s ~= nil and HN.dist2(s.x, s.y, x, y) or 0
        if rec ~= nil and rec.party ~= nil and HN.Party.isYou(rec.party.w) then d[id] = d[id] - 1000000 end
    end
    table.sort(Kept.list, function(a, b) if d[a] ~= d[b] then return d[a] < d[b] end return a < b end)
end

function Kept.step()
    local RT, t0 = HN.RT, getTimestampMs()
    if getSpecificPlayer(0) == nil or getCell() == nil or RT.settling() then return false end
    if Kept.from == nil then
        Kept.from = t0
        HN.tryOnce("rt.sweep", RT.sweep)
        order()
    end
    RT.readPlayers()
    RT.swept = true
    repeat
        local id = table.remove(Kept.list, 1)
        local rec, s = Store.get(id), Kept.snap[id]
        if rec ~= nil and s ~= nil and RT.bodies[id] == nil then
            Store.setPos(rec, s.x, s.y, s.z)
            if RT.mayBuild(id, rec, HN.now(), RT.EDGE_PARK) then HN.tryOnce("kept.build", RT.buildBody, rec, false) end
        end
    until #Kept.list == 0 or getTimestampMs() - t0 >= Kept.FRAME_MS
    RT.swept = nil
    if #Kept.list == 0 then
        HN.dlog("after the save: everybody is back, " .. (getTimestampMs() - Kept.from) .. " ms")
        Kept.from = nil
        return true
    end
    return getTimestampMs() - Kept.from < Kept.WAIT_MS
end

local function lie(body, rec, st, g, now)
    st.goal, g.useAt, g.stepped, g.notBefore, g.waitSaid = g, nil, true, nil, nil
    if g.stage == "floor" then
        if g.name == "sleep" then st.sleepHere = true end
        local function no() st.goal = nil end
        Goals.floorStep(body, rec, st, g, now, Places.now(), no, no)
        return
    end
    local p = g.place
    local obj = g.obj or p ~= nil and Places.onSquare(getCell():getGridSquare(p.x, p.y, p.z), g.goal.kind, rec) or nil
    if obj == nil or g.goal.prepare(body, rec, st, g, obj) == nil then st.goal = nil return end
    g.useAt = now + (g.useFor or Goals.SLEEP_CHECK_MS)
end

function Kept.put(rec, body, st)
    local s = Kept.snap[rec.id]
    if s == nil then return end
    Kept.snap[rec.id] = nil
    local now = HN.now()
    if now - s.at > Kept.FORGET_MS or HN.dist2(rec.x, rec.y, s.x, s.y) > 9 then return end
    for i = 1, #Kept.FIELDS do st[Kept.FIELDS[i]] = s.f[Kept.FIELDS[i]] end
    if st.ord ~= nil then
        st.ord.goAt = nil
        st.ord.giveAt = nil
    end
    if s.trip ~= nil then
        s.trip.back = s.back
        HN.Scout.on[rec.id] = true
    end
    if s.stop and rec.goalX ~= nil then Walk.halt(body, rec) end
    if rec.ride ~= nil then return end
    if s.bed ~= nil then return lie(body, rec, st, s.bed, now) end
    if rec.goalX == nil and math.floor(body:getX()) == math.floor(s.x) and math.floor(body:getY()) == math.floor(s.y) then Goals.place(body, s.x, s.y) end
    body:faceLocationF(s.x + s.fx * 5, s.y + s.fy * 5)
end

return Kept
