-- HN_BasePlan.lua (v0.3.31): the floor plan of a base, seen from above, north at the top.
--
-- (Joe, 2026-12-25: "I want it more like jeems, but don't remove features. Needs to be pretty and
-- sleek".) It stands at the left of the base mode whatever tab is open: the land, the rooms of the
-- houses on the floor you look at, everything you marked in its own colour, your people, you. Point
-- at a spot and that spot lights up in the world.
--
-- What stands still (land, rooms, marks) is worked out once: when the base, the floor or the size of
-- the plan changes. People are looked up each time it is drawn.
--
-- Call rate: drawn each frame while the base mode is open: a rectangle for each piece of land, room
-- and mark (some dozens), and one compare for each body there is.
--
-- Game calls (javap, 42.23): IsoMetaGrid.getBuildingsIntersecting and those of Places.roomList.

require "HumanNature/HN_Core"
require "HumanNature/HN_Base"
require "HumanNature/HN_Places"

local HN = HumanNature
local Base, Places = HN.Base, HN.Places

local Plan = {}
HN.BasePlan = Plan

Plan.EDGE = 2                -- tiles of nothing round the land
Plan.YARD = { 0.62, 0.76, 0.46 }
Plan.MAIN = { 0.925, 0.898, 0.824 }
Plan.colour = nil            -- hook (HN_BaseMode): fn(part) -> { r, g, b }: a mark's colour

-- What there is to draw, in the plan's own pixels: { k, x, y, w, h, c }. Kept in Plan.now.
function Plan.make(id, base, z, w, h)
    local n = Plan.now
    if n ~= nil and n.id == id and n.z == z and n.w == w and n.h == h and n.n == Base.n then return n end
    local x1, y1, x2, y2 = Base.bounds(base)
    x1, y1, x2, y2 = x1 - Plan.EDGE, y1 - Plan.EDGE, x2 + 1 + Plan.EDGE, y2 + 1 + Plan.EDGE
    local k = math.min(w / (x2 - x1), h / (y2 - y1), 12)
    n = { id = id, z = z, w = w, h = h, n = Base.n, k = k, x1 = x1, y1 = y1, land = {}, rooms = {}, marks = {}, dots = {}, floors = { [0] = true } }
    n.ox, n.oy = math.floor((w - (x2 - x1) * k) / 2), math.floor((h - (y2 - y1) * k) / 2)
    local function box(a) -- (corners, both inside)
        local x, y = n.ox + math.floor((a[1] - x1) * k), n.oy + math.floor((a[2] - y1) * k)
        return { x = x, y = y, w = math.max(2, n.ox + math.floor((a[3] + 1 - x1) * k) - x), h = math.max(2, n.oy + math.floor((a[4] + 1 - y1) * k) - y) }
    end
    for pass = 1, 2 do -- (the yard under the main area)
        for i = 1, #base.areas do
            local a = base.areas[i]
            if (a.k == "yard") == (pass == 1) then
                local b = box(a)
                b.c, b.a = a.k == "yard" and Plan.YARD or Plan.MAIN, a.k == "yard" and 0.12 or 0.09
                n.land[#n.land + 1] = b
            end
        end
    end
    local grid = getWorld ~= nil and getWorld() ~= nil and getWorld():getMetaGrid() or nil
    if grid ~= nil then HN.tryOnce("baseplan.rooms", function()
        local all = ArrayList.new()
        grid:getBuildingsIntersecting(x1, y1, x2 - x1, y2 - y1, all)
        for i = 0, all:size() - 1 do
            local def = all:get(i)
            local mine = base.b[def:getIDString()] ~= nil
            if mine then for _, f in ipairs(Places.floors(def, -99)) do n.floors[f] = true end end
            for _, r in ipairs(Places.roomList(def, z)) do
                for _, q in ipairs(r.rects) do
                    local b = box({ math.max(x1, q[1]), math.max(y1, q[2]), math.min(x2, q[1] + q[3]) - 1, math.min(y2, q[2] + q[4]) - 1 })
                    b.mine = mine
                    n.rooms[#n.rooms + 1] = b
                end
            end
        end
    end) end
    for i = 1, base.parts ~= nil and #base.parts or 0 do
        local p = base.parts[i]
        local far = p.far or p.x < x1 or p.y < y1 or p.x >= x2 or p.y >= y2
        if p.z == z and p.pts ~= nil then -- (a patrol: its spots, and the way between them)
            local at = {}
            for j = 1, #p.pts do
                local b = box({ p.pts[j][1], p.pts[j][2], p.pts[j][1], p.pts[j][2] })
                b.x, b.y, b.w, b.h = b.x + math.floor((b.w - 5) / 2), b.y + math.floor((b.h - 5) / 2), 5, 5
                b.p, b.i, b.c = p, i, Plan.colour ~= nil and Plan.colour(p) or Plan.MAIN
                at[j], n.marks[#n.marks + 1] = b, b
            end
            for j = 1, #at > 1 and #at or 0 do -- (dots)
                local a, c = at[j], at[HN.mod(j, #at) + 1]
                local m = math.floor(math.sqrt((c.x - a.x) * (c.x - a.x) + (c.y - a.y) * (c.y - a.y)) / 6)
                for q = 1, m - 1 do n.dots[#n.dots + 1] = { x = math.floor(a.x + (c.x - a.x) * q / m) + 2, y = math.floor(a.y + (c.y - a.y) * q / m) + 2, c = a.c } end
            end
        elseif p.z == z and not far then
            local b = box(p.x2 ~= nil and { math.max(x1, p.x), math.max(y1, p.y), math.min(x2 - 1, p.x2), math.min(y2 - 1, p.y2) } or { p.x, p.y, p.x, p.y })
            b.p, b.i, b.c, b.area = p, i, Plan.colour ~= nil and Plan.colour(p) or Plan.MAIN, p.x2 ~= nil
            if not b.area then -- (a dot big enough to be seen)
                local s = math.max(7, b.w)
                b.x, b.y, b.w, b.h = b.x + math.floor((b.w - s) / 2), b.y + math.floor((b.h - s) / 2), s, s
            end
            n.marks[#n.marks + 1] = b
        end
    end
    table.sort(n.marks, function(a, b) if (a.area == true) ~= (b.area == true) then return a.area == true end return a.i < b.i end)
    Plan.now = n
    return n
end

-- The tile under this pixel of the plan.
function Plan.tile(n, x, y) return math.floor((x - n.ox) / n.k + n.x1), math.floor((y - n.oy) / n.k + n.y1) end
-- The mark under it, the topmost.
function Plan.markAt(n, x, y)
    for i = #n.marks, 1, -1 do
        local b = n.marks[i]
        if x >= b.x - 1 and x <= b.x + b.w and y >= b.y - 1 and y <= b.y + b.h then return b end
    end
    return nil
end

-- Something not marked yet, as an outline: corners, both inside.
function Plan.outline(ui, n, x, y, a, c, al)
    local px, py = n.ox + math.floor((a[1] - n.x1) * n.k), n.oy + math.floor((a[2] - n.y1) * n.k)
    local w, h = math.floor((a[3] - a[1] + 1) * n.k), math.floor((a[4] - a[2] + 1) * n.k)
    if w < 6 then px, w = px - math.floor((6 - w) / 2), 6 end
    if h < 6 then py, h = py - math.floor((6 - h) / 2), 6 end
    px, py, w, h = math.max(0, px), math.max(0, py), math.min(w, n.w), math.min(h, n.h)
    ui:drawRect(x + px, y + py, w, h, al * 0.5, c[1], c[2], c[3])
    ui:drawRectBorder(x + px, y + py, w, h, al, c[1], c[2], c[3])
end
-- people: { { x, y, z }, ... }; you: the player; bad: spots with the dead on them; hot: the mark pointed at.
function Plan.draw(ui, S, n, x, y, people, you, bad, hot)
    local l = S.line
    ui:drawRect(x, y, n.w, n.h, 0.28, 0, 0, 0)
    for i = 1, #n.land do
        local b = n.land[i]
        ui:drawRect(x + b.x, y + b.y, b.w, b.h, b.a, b.c[1], b.c[2], b.c[3])
        ui:drawRectBorder(x + b.x, y + b.y, b.w, b.h, 0.8, b.c[1], b.c[2], b.c[3])
    end
    for i = 1, #n.rooms do
        local b = n.rooms[i]
        ui:drawRect(x + b.x, y + b.y, b.w, b.h, b.mine and 0.10 or 0.04, l[1], l[2], l[3])
        ui:drawRectBorder(x + b.x, y + b.y, b.w, b.h, b.mine and 0.45 or 0.16, l[1], l[2], l[3])
    end
    for i = 1, #n.dots do local b = n.dots[i] ui:drawRect(x + b.x, y + b.y, 2, 2, 0.8, b.c[1], b.c[2], b.c[3]) end
    for i = 1, #n.marks do
        local b = n.marks[i]
        local on = hot == b
        ui:drawRect(x + b.x, y + b.y, b.w, b.h, b.area and (on and 0.6 or 0.32) or 1, b.c[1], b.c[2], b.c[3])
        if b.area then ui:drawRectBorder(x + b.x, y + b.y, b.w, b.h, 0.9, b.c[1], b.c[2], b.c[3])
        else ui:drawRectBorder(x + b.x - 1, y + b.y - 1, b.w + 2, b.h + 2, on and 1 or 0.7, on and 1 or 0, on and 1 or 0, on and 1 or 0) end
    end
    local function dot(px, py, s, c)
        local dx, dy = n.ox + (px - n.x1) * n.k, n.oy + (py - n.y1) * n.k
        if dx < 2 or dy < 2 or dx > n.w - 2 or dy > n.h - 2 then return end
        ui:drawRect(x + math.floor(dx - s / 2) - 1, y + math.floor(dy - s / 2) - 1, s + 2, s + 2, 0.8, 0, 0, 0)
        ui:drawRect(x + math.floor(dx - s / 2), y + math.floor(dy - s / 2), s, s, 1, c[1], c[2], c[3])
    end
    for i = 1, bad ~= nil and #bad or 0 do dot(bad[i].x, bad[i].y, 4, { 0.86, 0.22, 0.16 }) end
    for i = 1, #people do if people[i].z == n.z then dot(people[i].x, people[i].y, 4, { 1, 1, 1 }) end end
    if you ~= nil then dot(you:getX(), you:getY(), 6, S.rowHot) end
end

return Plan
