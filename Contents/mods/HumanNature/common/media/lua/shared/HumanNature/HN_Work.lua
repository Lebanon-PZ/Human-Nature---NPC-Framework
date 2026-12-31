local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Places = require "HumanNature/HN_Places"
local Goals = require "HumanNature/HN_Goals"
local Health = require "HumanNature/HN_Health"
local Skills = require "HumanNature/HN_Skills"
local Traits = require "HumanNature/HN_Traits"
local Carry = require "HumanNature/HN_Carry"
local Pack = require "HumanNature/HN_Pack"
local Meal = require "HumanNature/HN_Meal"
local Walk = require "HumanNature/HN_Walk"
local Body = require "HumanNature/HN_Body"
local Talk = require "HumanNature/HN_Talk"
local Base = require "HumanNature/HN_Base"
local Watch = require "HumanNature/HN_Watch"
local Build = require "HumanNature/HN_Build"
local Ghost = require "HumanNature/HN_Ghost"

local Work = {}
HN.Work = Work

Work.ON = true
Work.SCORE = 24
Work.DAY = { 6, 21 }
Work.HP = 60
Work.FRESH_MS = 120000
Work.OLD_MS = 5000
Work.SQUARES = 250
Work.UNIT_MS = 20
Work.NOISE = { 20, 15 }
Work.SOUND_MS = 6000
Work.TAKEN_MIN = 3
Work.WAIT_MS = 30000
Work.ROOM = 160
Work.REST_MIN = 30
Work.supply = {}
Work.skip = {}
Work.why = {}

local function name(rec) return Store.fullName(rec) end

local function val(item, q) return q.uses and instanceof(item, "DrainableComboItem") and item:getCurrentUses() or 1 end
local function have(rec, q)
    local n = 0
    Carry.best(rec, function(e)
        for i = 1, #q.types do if q.types[i] == e.t then n = n + (q.uses and e.u or 1) end end
        return nil
    end)
    return n
end
local function piled(sq, q)
    if sq == nil then return 0 end
    local n, w, types = 0, sq:getWorldObjects(), q.types
    for i = 0, w:size() - 1 do
        local it = w:get(i):getItem()
        local t = it ~= nil and it:getFullType() or nil
        for k = 1, #types do if types[k] == t then n = n + val(it, q) end end
    end
    return n
end
function Work.missing(rec, thing, sq)
    local out = {}
    for i = 1, #thing.needs do
        local q = thing.needs[i]
        local n = (q.keep and 1 or q.n) - have(rec, q) - (q.keep and 0 or piled(sq, q))
        if n > 0 then out[#out + 1] = { need = q, n = n } end
    end
    return out
end
function Work.knows(rec, thing)
    for i = 1, #thing.skills do if Skills.level(rec, thing.skills[i].id) < thing.skills[i].level then return false, thing.skills[i] end end
    return true
end

local function note(list, item, x, y, z, box, own)
    local t = item:getFullType()
    list[t] = list[t] or {}
    local l, u = list[t], instanceof(item, "DrainableComboItem") and item:getCurrentUses() or 1
    local e = l[#l]
    if e ~= nil and e.x == x and e.y == y and e.z == z and e.box == box then e.n, e.u = e.n + 1, e.u + u return end
    l[#l + 1] = { x = x, y = y, z = z, box = box, n = 1, u = u, own = own }
end
function Work.worth(e, q) return q ~= nil and q.uses and e.u or e.n end
local function look(sq, x, y, z, list, own, g)
    local function fill(it) if g ~= nil and not own and instanceof(it, "Food") and not it:isRotten() then g.food = (g.food or 0) + math.max(0, -it:getHungerChange()) end end
    local w = sq:getWorldObjects()
    for i = 0, w:size() - 1 do
        local it = w:get(i):getItem()
        if it ~= nil then note(list, it, x, y, z, false, own) fill(it) end
    end
    local o = sq:getObjects()
    for i = 0, o:size() - 1 do
        local cs = Places.containers(o:get(i))
        for k = 1, cs ~= nil and #cs or 0 do
            local items = cs[k]:getItems()
            for j = 0, items:size() - 1 do note(list, items:get(j), x, y, z, true, own) fill(items:get(j)) end
        end
    end
end
function Work.lived(base)
    local out, seen = {}, {}
    for _, r in pairs(Store.records()) do
        local h = r.home
        if h ~= nil and base.b[h.b] == nil and not seen[h.b] and Base.at(h.x, h.y) ~= nil and not Base.theirs(r, base) then
            seen[h.b] = true
            local sq = getCell():getGridSquare(h.x, h.y, h.z)
            local def = sq ~= nil and Places.buildingOf(sq) or nil
            if def ~= nil then out[#out + 1] = { def:getX(), def:getY(), def:getX2() - 1, def:getY2() - 1 } end
        end
    end
    return out
end
function Work.scan(id, base, now, fresh)
    local s = Work.supply[id]
    if s == nil then s = { list = {}, at = 0 } Work.supply[id] = s end
    if s.go == nil then
        if s.done and now - s.at < (fresh or Work.FRESH_MS) then return true end
        s.go = { list = {}, a = 1, i = 0, bedList = {}, dead = {} }
        local floors = { [0] = true, [1] = true }
        for i = 1, HN.Zone ~= nil and base.parts ~= nil and #base.parts or 0 do
            local p = base.parts[i]
            if p.k == "mineonly" then s.go.mine = true end
            if p.k == "store" and p.s == "trade" then
                s.go.stall = s.go.stall or {}
                s.go.stall[p.x .. "," .. p.y .. "," .. p.z] = true
            end
            if not p.far then floors[p.z] = true end
        end
        s.go.floors = {}
        for z in pairs(floors) do s.go.floors[#s.go.floors + 1] = z end
        table.sort(s.go.floors)
        s.go.lived = Work.lived(base)
    end
    if s.last == now then return false end
    s.last = now
    local g, left, cell = s.go, Work.SQUARES, getCell()
    while left > 0 do
        local a = base.areas[g.a]
        if a == nil then s.food, s.done, s.at, s.list, s.beds, s.bedList, s.dead, s.go = g.food or 0, true, now, g.list, #g.bedList, g.bedList, g.dead, nil return true end
        local w, h = a[3] - a[1] + 1, a[4] - a[2] + 1
        if g.i >= w * h then g.a, g.i = g.a + 1, 0 else
            local x, y = a[1] + HN.mod(g.i, w), a[2] + math.floor(g.i / w)
            g.i, left = g.i + 1, left - 1
            local twice = false
            for j = 1, g.a - 1 do local b = base.areas[j] if x >= b[1] and x <= b[3] and y >= b[2] and y <= b[4] then twice = true end end
            local theirs = nil
            for j = 1, #g.lived do local b = g.lived[j] if x >= b[1] and x <= b[3] and y >= b[2] and y <= b[4] then theirs = true end end
            for q = 1, twice and 0 or #g.floors do
                local z = g.floors[q]
                local sq = cell:getGridSquare(x, y, z)
                if sq ~= nil then
                    look(sq, x, y, z, g.list, theirs or g.stall ~= nil and g.stall[x .. "," .. y .. "," .. z] or g.mine and HN.Zone.inRoom(base, "mineonly", x, y, z) ~= nil or nil, g)
                    local dead = sq:getDeadBodys()
                    if dead ~= nil and dead:size() > 0 then g.dead[#g.dead + 1] = { x = x, y = y, z = z } end
                    local bed = Places.onSquare(sq, "bed")
                    if bed ~= nil and not theirs and Places.restRank(bed) == Places.REAL_BED then
                        g.half = g.half or {}
                        local face = Places.faces(bed)
                        local kx, ky = x - 1 .. "," .. y .. "," .. z, x .. "," .. y - 1 .. "," .. z
                        local k = face ~= "ns" and g.half[kx] ~= nil and kx or face ~= "ew" and g.half[ky] ~= nil and ky or nil
                        if k ~= nil then g.half[k].hx, g.half[k].hy, g.half[k] = x, y, nil
                        else
                            local q2 = { x = x, y = y, z = z }
                            g.half[x .. "," .. y .. "," .. z], g.bedList[#g.bedList + 1] = q2, q2
                        end
                    end
                end
            end
        end
    end
    return false
end
local changed = Base.changed
function Work.again(id)
    local s = Work.supply[id]
    if s ~= nil then s.at, s.go = -1000000000, nil end
end
Base.changed = function(id) if id ~= nil then if Base.get(id) == nil then Work.supply[id] = nil else Work.again(id) end end if changed ~= nil then changed(id) end end
local function find(id, need, x, y, px, py)
    local types = need.types
    local s, best, bestD = Work.supply[id], nil, nil
    if s == nil then return nil end
    for i = 1, #types do
        local l = s.list[types[i]]
        for k = 1, l ~= nil and #l or 0 do
            local d = HN.dist2(x, y, l[k].x, l[k].y) + l[k].z * 100
            if l[k].n > 0 and not l[k].own and (need.keep or not (not l[k].box and l[k].x == px and l[k].y == py)) and (bestD == nil or d < bestD) then best, bestD = { at = l[k], t = types[i], x = l[k].x, y = l[k].y, z = l[k].z, box = l[k].box }, d end
        end
    end
    return best
end
local function enough(id, rec, thing)
    local miss = Work.missing(rec, thing)
    local s = Work.supply[id]
    for i = 1, #miss do
        local n = 0
        for k = 1, #miss[i].need.types do
            local l = s ~= nil and s.list[miss[i].need.types[k]] or nil
            for j = 1, l ~= nil and #l or 0 do if not l[j].own then n = n + Work.worth(l[j], miss[i].need) end end
        end
        if n < miss[i].n then return false end
    end
    return true
end
Work.enough, Work.find = enough, find

function Work.baseOf(e, f, x, y)
    local id = Base.at(x, y)
    if id ~= nil then return id end
    local thing = Build.get(e)
    if thing == nil or not Build.EDGE[thing.kind] then return nil end
    if f == "n" then return Base.at(x, y - 1) elseif f == "w" then return Base.at(x - 1, y) end
    return nil
end
local at, atN = {}, nil
function Work.open(id, me)
    local out = {}
    if atN ~= Base.n then at, atN = {}, Base.n end
    for pid, p in pairs(Ghost.all()) do if at[pid] == nil or at[pid].p ~= p then at[pid] = { p = p, b = Work.baseOf(p.e, p.f, p.x, p.y) } end end
    for pid, p in pairs(Ghost.all()) do
        if (Ghost.work[pid] == nil or Ghost.work[pid] == me) and at[pid].b == id then
            local thing = Build.get(p.e)
            if thing ~= nil then out[#out + 1] = { id = pid, p = p, thing = thing } end
        end
    end
    return out
end
function Work.choose(rec, id, x, y, known)
    local l, now = Work.open(id, rec.id), Places.now()
    for i = 1, #l do
        local q = l[i]
        local why = not Work.knows(rec, q.thing) and "skill" or known and not enough(id, rec, q.thing) and "stuff" or nil
        if Work.skip[q.id] ~= nil and now < Work.skip[q.id] then Work.why[q.id] = "blocked"
        elseif why == nil then
            if Work.why[q.id] ~= "blocked" then Work.why[q.id] = nil end
            q.d = HN.dist2(x, y, q.p.x, q.p.y) + q.p.z * 200 - (q.p.laid ~= nil and 100000 or 0)
        elseif why == "stuff" or Work.why[q.id] == nil then Work.why[q.id] = why end
    end
    local low = {}
    while true do
        local best = nil
        for i = 1, #l do
            local q = l[i]
            if q.d ~= nil and (best == nil or q.d < best.d) then
                local g = q.p.g
                if g ~= nil and low[g] == nil then low[g] = Ghost.low(g) or false end
                if g == nil or low[g] == false or q.p.o <= low[g] then best = q end
            end
        end
        if best == nil then return nil end
        best.d = nil
        local bad = Ghost.bad(best.p, best.thing) ~= nil or not Ghost.ready(best.p) and Ghost.lost(best.p, best.thing)
        local was = Work.why[best.id]
        Work.why[best.id] = bad and "blocked" or nil
        if best.p.g ~= nil and was ~= Work.why[best.id] then low[best.p.g] = nil end
        if not bad and Ghost.ready(best.p) and (best.p.g == nil or best.p.o <= (Ghost.low(best.p.g) or best.p.o)) then return best end
    end
end

function Work.score(rec, st, nowMin, x, y)
    if not Work.ON or Store.houseCount("plan") == 0 or rec.party ~= nil or st ~= nil and st.asleep then return 0 end
    if rec.gNo ~= nil and rec.gNo.build ~= nil and nowMin < rec.gNo.build then return 0 end
    local h = HN.hourOfDay()
    if h < Work.DAY[1] or h >= Work.DAY[2] or Health.overall(rec) < Work.HP then return 0 end
    local id = Watch.base(rec)
    if id == nil or Work.choose(rec, id, x, y, false) == nil then return 0 end
    return Work.SCORE
end

local function free(g)
    if g.plan ~= nil and Ghost.work[g.plan] == g.who then Ghost.work[g.plan] = nil end
    if g.st ~= nil and g.stage == "work" then Meal.stop(g.st) end
    if g.st ~= nil and g.takeAt ~= nil then Meal.stop(g.st) end
    if g.snd ~= nil and g.body ~= nil and g.body:getCurrentSquare() ~= nil then HN.tryOnce("work.hush", function() g.body:getEmitter():stopSound(g.snd) end) end
    g.plan, g.snd, g.src, g.takeAt, g.goAt, g.tries, g.stage = nil, nil, nil, nil, nil, 0, "pick"
end
local function rest(rec, min)
    rec.gNo = rec.gNo or {}
    rec.gNo.build = Places.now() + min
end

local function pass(rec, g, id, why)
    free(g)
    Work.skip[id] = Places.now() + Work.REST_MIN * 2
    HN.log(name(rec) .. " leaves it for now: " .. why)
    return nil
end

local function to(body, rec, st, g, x, y, z, r, now)
    if math.floor(body:getZ()) == z and HN.dist2(body:getX(), body:getY(), x + 0.5, y + 0.5) <= r * r then
        if rec.goalX ~= nil then Walk.halt(body, rec) end
        g.tries, g.goAt = 0, nil
        return "there"
    end
    if rec.goalX == x and rec.goalY == y then return "way" end
    if g.goAt ~= nil and now - g.goAt < 2000 then return "way" end
    g.goAt, g.tries = now, (g.tries or 0) + 1
    if g.tries > 4 then g.tries, g.goAt = 0, nil return "no" end
    if Goals.go(body, rec, st, g, x, y, z) == true then g.tries, g.goAt = 0, nil return "there" end
    return "way"
end

local function take(body, rec, st, src)
    local sq = getCell():getGridSquare(src.x, src.y, src.z)
    if sq == nil then return false end
    if not src.box then
        local w = sq:getWorldObjects()
        for i = 0, w:size() - 1 do
            local it = w:get(i):getItem()
            if it ~= nil and it:getFullType() == src.t then
                local e = Carry.take(body, rec, st, w:get(i))
                if e == nil then return nil end
                return true
            end
        end
        return false
    end
    local o = sq:getObjects()
    for i = 0, o:size() - 1 do
        local cs = Places.containers(o:get(i))
        for k = 1, cs ~= nil and #cs or 0 do
            local items = cs[k]:getItems()
            for j = 0, items:size() - 1 do
                local it = items:get(j)
                if it:getFullType() == src.t then
                    local e = Carry.read(it)
                    if not Carry.fits(rec, e) then return nil end
                    cs[k]:DoRemoveItem(it)
                    cs[k]:setDrawDirty(true)
                    Carry.put(rec, e)
                    Carry.mood(rec, st)
                    return true
                end
            end
        end
    end
    return false
end

Work.to, Work.take = to, take
local function emptied(t)
    local si = getScriptManager():getItem(t)
    return si ~= nil and si:getReplaceOnDeplete() or nil, si ~= nil and si:isKeepOnDeplete() or false
end
local function full(r, t) return string.find(r, ".", 1, true) ~= nil and r or string.match(t, "^[^%.]+") .. "." .. r end
local function useUp(rec, thing, sq)
    for i = 1, #thing.needs do
        local q = thing.needs[i]
        if not q.keep then
            local left = q.n
            local w = sq ~= nil and sq:getWorldObjects() or nil
            for j = w ~= nil and w:size() - 1 or -1, 0, -1 do
                local o = w:get(j)
                local it = o:getItem()
                for k = 1, #q.types do
                    if left > 0 and it ~= nil and it:getFullType() == q.types[k] then
                        local n = val(it, q)
                        if n > left then it:setCurrentUses(n - left) left = 0 break end
                        left = left - n
                        local rest, keep = nil, false
                        if n > 0 and q.uses and instanceof(it, "DrainableComboItem") then rest, keep = emptied(q.types[k]) end
                        if keep then it:setCurrentUses(0) elseif n > 0 then
                            sq:transmitRemoveItemFromSquare(o)
                            o:removeFromWorld()
                            o:removeFromSquare()
                            if rest ~= nil then sq:AddWorldInventoryItem(instanceItem(full(rest, q.types[k])), 0.5, 0.5, 0) end
                        end
                        break
                    end
                end
            end
            for k = 1, #q.types do
                while left > 0 do
                    local e = Carry.best(rec, function(x) return x.t == q.types[k] and (not q.uses or x.u == nil or x.u > 0) and 1 or nil end)
                    if e == nil then break end
                    local n = q.uses and e.u or 1
                    if n > left then e.u = n - left left = 0 Carry.touch(rec) break end
                    left = left - n
                    local rest, keep = nil, false
                    if q.uses and e.u ~= nil then rest, keep = emptied(e.t) end
                    if keep then e.u = 0 Carry.touch(rec) else
                        Carry.drop(rec, e)
                        if rec.lent ~= nil and rec.lent[e.t] ~= nil then rec.lent[e.t] = rec.lent[e.t] > 1 and rec.lent[e.t] - 1 or nil end
                        if rest ~= nil then Carry.put(rec, Carry.read(instanceItem(full(rest, e.t)))) end
                    end
                end
            end
        end
    end
end
Work.useUp = useUp

local function layDown(rec, st, thing, sq)
    local n = 0
    for i = 1, #thing.needs do
        local q = thing.needs[i]
        for k = 1, q.keep and 0 or #q.types do
            while true do
                local e = Carry.remove(rec, q.types[k])
                if e == nil then break end
                if rec.lent ~= nil then rec.lent[e.t] = nil end
                local item = Carry.make(e)
                if item ~= nil then sq:AddWorldInventoryItem(item, ZombRandFloat(0.2, 0.8), ZombRandFloat(0.2, 0.8), 0) n = n + 1 end
            end
        end
    end
    if n > 0 then Carry.mood(rec, st) end
    return n
end

function Work.giveBack(body, rec, st)
    local lent, sq, n = rec.lent, body:getCurrentSquare(), 0
    if lent == nil or sq == nil then return 0 end
    rec.lent = nil
    for t, k in pairs(lent) do
        for _ = 1, k do
            local e = Carry.remove(rec, t)
            local item = e ~= nil and Carry.make(e) or nil
            if item ~= nil then sq:AddWorldInventoryItem(item, ZombRandFloat(0.2, 0.8), ZombRandFloat(0.2, 0.8), 0) n = n + 1 end
        end
    end
    if n > 0 then
        Carry.mood(rec, st)
        local id = Watch.base(rec)
        if id ~= nil then Work.again(id) end
    end
    return n
end
local function tool(rec, thing)
    for i = 1, #thing.needs do
        local q = thing.needs[i]
        if q.keep then
            for k = 1, #q.types do if string.find(string.lower(q.types[k]), "hammer", 1, true) ~= nil and Carry.count(rec, q.types[k]) > 0 then return q.types[k] end end
        end
    end
    return nil
end

local site
site = function(p, thing, x, y, no, body, low)
    if low == nil and thing.kind == "floor" and p.z > 0 then
        local sx, sy, sz = site(p, thing, x, y, no, body, true)
        if sx ~= nil then return sx, sy, sz end
        low = false
    end
    local l = {}
    local at = p.z - (low and 1 or 0)
    local function try(sx, sy)
        local sq = getCell():getGridSquare(sx, sy, at)
        if sq == nil or not Body.isStandable(sq) or no ~= nil and no[sx .. " " .. sy .. (low and " low" or "")] then return end
        local m = body ~= nil and sq:getMovingObjects() or nil
        for i = 0, m ~= nil and m:size() - 1 or -1 do if m:get(i) ~= body then return end end
        l[#l + 1] = { sx, sy, HN.dist2(sx + 0.5, sy + 0.5, x, y) }
    end
    if Build.EDGE[thing.kind] then
        try(p.x, p.y)
        if p.f == "n" or p.f == "s" then try(p.x, p.y - 1) else try(p.x - 1, p.y) end
        if thing.kind ~= "board" and thing.kind ~= "door" then
            local shut = {}
            for i = 1, #l do shut[i] = Work.shutIn(l[i][1], l[i][2], p.z) end
            if #l == 1 and shut[1] and not Work.shutIn(l[1][1] == p.x and l[1][2] == p.y and (p.f == "n" or p.f == "s") and p.x or l[1][1] == p.x and l[1][2] == p.y and p.x - 1 or p.x,
                l[1][1] == p.x and l[1][2] == p.y and (p.f == "n" or p.f == "s") and p.y - 1 or p.y, p.z) then return nil end
            if #l == 2 and shut[1] ~= shut[2] then table.remove(l, shut[1] and 1 or 2) end
        end
    else
        local f = thing.faces[p.f]
        for i = -1, f.w do for j = -1, f.h do if i < 0 or j < 0 or i >= f.w or j >= f.h or thing.kind == "floor" then try(p.x + i, p.y + j) end end end
    end
    table.sort(l, function(a, b) if a[3] ~= b[3] then return a[3] < b[3] end if a[1] ~= b[1] then return a[1] < b[1] end return a[2] < b[2] end)
    if l[1] == nil then
        return nil
    end
    return l[1][1], l[1][2], at
end
function Work.shutIn(x, y, z)
    local cell, todo, seen, n = getCell(), { { x, y } }, { [x .. " " .. y] = true }, 0
    while #todo > 0 do
        local c = table.remove(todo)
        n = n + 1
        if n > Work.ROOM then return false end
        local sq = cell:getGridSquare(c[1], c[2], z)
        for i = 1, 4 do
            local dx, dy = i == 1 and 1 or i == 2 and -1 or 0, i == 3 and 1 or i == 4 and -1 or 0
            local nx, ny = c[1] + dx, c[2] + dy
            local k = nx .. " " .. ny
            if not seen[k] and sq ~= nil then
                local o = cell:getGridSquare(nx, ny, z)
                if o == nil or z > 0 and o:getFloor() == nil then return false end
                local ex, ey, f = math.max(c[1], nx), math.max(c[2], ny), dx ~= 0 and "w" or "n"
                if not Ghost.walled(ex, ey, z, f) and (sq:getDoorTo(o) ~= nil or not sq:isBlockedTo(o)) then seen[k] = true todo[#todo + 1] = { nx, ny } end
            end
        end
    end
    return true
end

Work.site = site

function Work.clear(p, thing, id, now)
    if Build.EDGE[thing.kind] or thing.kind == "floor" or thing.board ~= nil then return true end
    local free, taken = true, {}
    local f = thing.faces[p.f]
    for i = 1, #f.tiles do taken[(p.x + f.tiles[i].x) .. " " .. (p.y + f.tiles[i].y)] = true end
    for i = 1, #f.tiles do
        local q = f.tiles[i]
        local sq = q.z == 0 and getCell():getGridSquare(p.x + q.x, p.y + q.y, p.z) or nil
        local m = sq ~= nil and sq:getMovingObjects() or nil
        for k = 0, m ~= nil and m:size() - 1 or -1 do
            local o = m:get(k)
            free = false
            for other, b in pairs(HN.RT.bodies) do
                local r = b == o and other ~= id and Store.get(other) or nil
                if r ~= nil and r.goalX == nil then
                    local st = HN.RT.walkState(other)
                    if st.asideAt == nil or now - st.asideAt > 4000 then
                        st.asideAt = now
                        local bx, by, bd = nil, nil, nil
                        for dx = -3, 3 do for dy = -3, 3 do
                            local x, y = p.x + q.x + dx, p.y + q.y + dy
                            local s = not taken[x .. " " .. y] and getCell():getGridSquare(x, y, p.z) or nil
                            local d = dx * dx + dy * dy
                            if s ~= nil and (bd == nil or d < bd) and Body.isStandable(s) and s:getMovingObjects():size() == 0 and not sq:isBlockedTo(s) then bx, by, bd = x, y, d end
                        end end
                        if bx ~= nil then Walk.go(b, r, st, bx, by, p.z, nil, nil, "aside") HN.log(name(r) .. " steps out of the way") end
                    end
                end
            end
        end
    end
    return free
end

function Work.own(body, rec, st, g, now)
    local text = Work.doing(body, rec, st, g, now)
    if text ~= nil then
        HN.log(name(rec) .. " " .. text)
        HN.tryOnce("work.back", Work.giveBack, body, rec, st)
    end
    return text
end
function Work.doing(body, rec, st, g, now)
    local id, base = Watch.base(rec)
    if id == nil then free(g) return "has nothing to build here" end
    g.st, g.body, g.who = st, body, rec.id
    local x, y = body:getX(), body:getY()
    if g.plan == nil or Ghost.get(g.plan) == nil then free(g) end
    if g.stage == nil or g.stage == "pick" then
        if not Work.scan(id, base, now) then return nil end
        local q = Work.choose(rec, id, x, y, true)
        if q == nil then
            free(g)
            local s = Work.supply[id]
            if not g.again and s ~= nil and now - s.at > Work.OLD_MS then
                g.again, Work.supply[id] = true, nil
                return nil
            end
            rest(rec, Work.REST_MIN)
            return "can do no more of what is planned"
        end
        local sx, sy, sz = Work.site(q.p, q.thing, x, y, nil, body)
        if sx == nil then
            if Work.site(q.p, q.thing, x, y, nil, nil) ~= nil then
                free(g)
                rest(rec, Work.TAKEN_MIN)
                return "leaves it to whoever stands there"
            end
            return pass(rec, g, q.id, "can't get at it")
        end
        g.again = nil
        g.plan, g.thing, g.stage, g.bad, g.sx, g.sy, g.no = q.id, q.thing, "fetch", g.bad or 0, sx, sy, {}
        g.sz = sz or q.p.z
        Ghost.work[q.id] = rec.id
        HN.log(name(rec) .. " sets about building: " .. q.thing.label)
    end
    local p, thing = Ghost.get(g.plan), g.thing
    local pile = getCell():getGridSquare(g.sx, g.sy, g.sz or p.z)
    if g.stage == "bring" then
        local how = to(body, rec, st, g, g.sx, g.sy, g.sz or p.z, 1.2, now)
        if how == "way" then return nil end
        g.stage = "fetch"
        if how == "no" or pile == nil or layDown(rec, st, thing, pile) == 0 then return pass(rec, g, g.plan, "can't carry all that it takes") end
        return nil
    end
    if g.stage == "fetch" then
        local miss = Work.missing(rec, thing, pile)
        if #miss == 0 then g.stage, g.src = "go", nil
        else
            if g.src == nil then
                g.src = find(id, miss[1].need, x, y, g.sx, g.sy)
                if g.src == nil then
                    local was = g.plan
                    free(g)
                    Work.again(id)
                    g.stage, g.bad = "pick", (g.bad or 0) + 1
                    if g.bad > 2 then g.bad = 0 return pass(rec, g, was, "can't find what it takes") end
                    return nil
                end
                g.src.sx, g.src.sy = Places.standBeside(g.src.x, g.src.y, g.src.z, x, y)
                if g.src.sx == nil then g.src.at.n, g.src = 0, nil return nil end
            end
            local how = to(body, rec, st, g, g.src.sx, g.src.sy, g.src.z, 1.3, now)
            if how == "no" then g.src.at.n, g.src = 0, nil return nil end
            if how == "way" then return nil end
            if g.takeAt == nil then
                g.takeAt = now
                body:faceLocationF(g.src.x + 0.5, g.src.y + 0.5)
                Meal.start(body, rec, st, { move = g.src.box and "loot" or "lootlow", keep = true }, now)
                return nil
            end
            if now - g.takeAt < 900 then return nil end
            g.takeAt = nil
            Meal.stop(st)
            local got = take(body, rec, st, g.src)
            if got == true then
                g.bad = 0
                g.src.at.u = g.src.at.u ~= nil and g.src.at.u * (g.src.at.n - 1) / g.src.at.n or nil
                g.src.at.n = g.src.at.n - 1
                rec.lent = rec.lent or {}
                rec.lent[g.src.t] = (rec.lent[g.src.t] or 0) + 1
            elseif got == false then g.src.at.n = 0
            else g.stage = "bring" end
            g.src = nil
            return nil
        end
    end
    if g.stage == "go" then
        local how = to(body, rec, st, g, g.sx, g.sy, g.sz or p.z, 0.9, now)
        if how == "no" then
            g.no[g.sx .. " " .. g.sy .. ((g.sz or p.z) < p.z and " low" or "")] = true
            local sx, sy, sz = Work.site(p, thing, x, y, g.no, body)
            if sx == nil then return pass(rec, g, g.plan, "can't get there") end
            g.sx, g.sy, g.sz = sx, sy, sz or p.z
            return nil
        end
        if how == "way" then return nil end
        if Ghost.bad(p, thing) ~= nil or not Ghost.ready(p) then free(g) g.stage = "pick" return nil end
        local fx, fy = p.x + 0.5, p.y + 0.5
        if Build.EDGE[thing.kind] then if p.f == "n" or p.f == "s" then fy = p.y else fx = p.x end end
        body:faceLocationF(fx, fy)
        local t = tool(rec, thing)
        g.stage, g.till, g.hammer = "work", now + math.max(20, thing.time - (Traits.has(rec, "base:handy") and 50 or 0)) * Work.UNIT_MS, t ~= nil
        Meal.start(body, rec, st, { move = t == nil and "loothigh" or thing.kind == "floor" and "hammerlow" or "hammer", item = t ~= nil and instanceItem(t) or nil, right = true, keep = t == nil }, now)
        g.sndAt = nil
        return nil
    end
    if g.stage == "work" then
        if g.sndAt == nil or now - g.sndAt >= Work.SOUND_MS then
            g.sndAt = now
            HN.tryOnce("work.sound", function()
                g.snd = body:getEmitter():playSound(g.hammer and "Hammering" or "BuildingGeneric")
                addSound(body, math.floor(x), math.floor(y), p.z, Work.NOISE[g.hammer and 1 or 2], Work.NOISE[g.hammer and 1 or 2])
            end)
        end
        if now < g.till then return nil end
        if not Work.clear(p, thing, rec.id, now) then
            if now - g.till < Work.WAIT_MS then return nil end
            return pass(rec, g, g.plan, "somebody is in the way")
        end
        Meal.stop(st)
        if #Work.missing(rec, thing, pile) > 0 then free(g) g.stage = "pick" return nil end
        local pid, lv = g.plan, 0
        for i = 1, #thing.skills do lv = math.max(lv, Skills.level(rec, thing.skills[i].id)) end
        local made = HN.tryOnce("work.put", Build.put, p.e, p.f, p.x, p.y, p.z, lv, body)
        free(g)
        if made == nil then
            rest(rec, Work.REST_MIN)
            return "can't get it to stand"
        end
        useUp(rec, thing, pile)
        Carry.mood(rec, st)
        for i = 1, #thing.xp do Skills.gain(rec, thing.xp[i].id, thing.xp[i].n, "building") end
        HN.tryOnce("work.done", function() body:getEmitter():playSound("BuildWoodenStructureMedium") end)
        Ghost.drop(pid)
        HN.log(name(rec) .. " has built: " .. thing.label)
        g.made, g.stage = (g.made or 0) + 1, "pick"
        Base.tell(id, "built", rec, thing.label)
        if Work.built ~= nil then HN.tryOnce("work.built", Work.built, body, rec, st, p, thing) end
    end
    return nil
end

Goals.add({
    name = "build", kind = "build", word = "something to build", keep = 4,
    score = Work.score, own = Work.own, ownStop = free,
    setOut = function() return "gets to work on what is planned" end,
})

local n0 = nil
function Work.step(now)
    if n0 == Ghost.n then return end
    n0 = Ghost.n
    local about = Ghost.news
    Ghost.news = {}
    local bases = {}
    for i = 1, #about do local p = about[i] local id = Work.baseOf(p.e, p.f, p.x, p.y) if id ~= nil then bases[id] = true end end
    Work.why = {}
    if Store.houseCount("plan") == 0 then return end
    for id, r in pairs(Store.records()) do
        if r.home ~= nil and r.party == nil and HN.RT.bodies[id] ~= nil and bases[Base.house(r.home.b, nil) or ""] then
            if r.gNo ~= nil then r.gNo.build = nil end
            Goals.news(id)
        end
    end
end
function Work.reset() Work.supply, Work.why, Work.skip, n0 = {}, {}, {}, nil end

return Work
