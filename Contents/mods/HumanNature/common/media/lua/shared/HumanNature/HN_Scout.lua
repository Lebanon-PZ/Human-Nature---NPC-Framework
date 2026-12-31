local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Body = require "HumanNature/HN_Body"
local Walk = require "HumanNature/HN_Walk"
local Traits = require "HumanNature/HN_Traits"
local Grey = require "HumanNature/HN_Grey"
local Flee = require "HumanNature/HN_Flee"
local Pressure = require "HumanNature/HN_Pressure"
local Goals = require "HumanNature/HN_Goals"
local Thread = require "HumanNature/HN_Thread"
local Talk = require "HumanNature/HN_Talk"
local Party = require "HumanNature/HN_Party"
local Form = require "HumanNature/HN_Form"
local Order = require "HumanNature/HN_Order"

local Scout = {}
HN.Scout = Scout

Scout.ON = true
Scout.FAR = 50
Scout.LEAST = 24
Scout.EDGE = 20
Scout.SIDE = 5
Scout.AT = 2.5
Scout.LOOK_MS, Scout.TURN_MS = 6000, 1500
Scout.OUT_MS, Scout.MOST_MS = 150000, 330000
Scout.SEE_R = 45
Scout.SURE_MS = 2500
Scout.HOT, Scout.HOT_R = 7, 25
Scout.SHY_R, Scout.SHY = 16, 1.5
Scout.SHY_NERVE = 0.02
Scout.CREEP_R = 25
Scout.FIGHT = -7
Scout.BRAVE = 0.1
Scout.WORTH = 12
Scout.PLACE_R, Scout.HOME_R = 16, 22
Scout.TELL_R = 6
Scout.CALL_MS = 15000
Scout.LINE_MS = 3200
Scout.WAIT_MS = 60000
Scout.NEARER = 12
Scout.KEEP_MS = 600000
Scout.EXACT, Scout.MANY = 6, 25
Scout.on = {}
Scout.count = { trips = 0, told = 0, early = 0 }

Scout.KINDS = {
    { "police", { "police" } },
    { "gun", { "gunstore", "gunstorage", "armysurplus" } },
    { "army", { "army" } },
    { "hospital", { "hospital", "medical", "dentist" } },
    { "pharmacy", { "pharmacy" } },
    { "fire", { "firestorage", "firegarage" } },
    { "school", { "classroom", "school" } },
    { "church", { "church" } },
    { "gas", { "gasstore", "gasstorage", "fossoil" } },
    { "grocery", { "grocery", "gigamart", "generalstore", "conveniencestore", "cornerstore" } },
    { "tools", { "toolstore", "gardenstore" } },
    { "garage", { "mechanic", "carsupply" } },
    { "eat", { "restaurant", "diner", "spiffo", "pizza", "burger", "jayschicken", "cafe", "bakery", "barkitchen", "barcounter" } },
    { "motel", { "motel" } },
    { "warehouse", { "warehouse", "storageunit", "factory" } },
    { "farm", { "barn", "farmstorage" } },
    { "store", { "store", "shop" } },
    { "house", { "bedroom", "livingroom" } },
    { "office", { "office" } },
}

function Scout.away(st) return st ~= nil and st.ord ~= nil and st.ord.trip ~= nil end

function Scout.plan(w, x, y, z, dx, dy, n)
    if not Scout.ON or z ~= 0 then return nil end
    local l = math.sqrt((dx or 0) * (dx or 0) + (dy or 0) * (dy or 0))
    if l < 0.1 then return nil end
    dx, dy = dx / l, dy / l
    local cell = getCell()
    local function ground(px, py)
        local room = nil
        for try = 1, 4 do
            local sq = Body.findFreeSquare(math.floor(px), math.floor(py), 0, 0, 1 + try)
            if sq ~= nil then
                if sq:getRoom() == nil then return sq end
                room = room or sq
            end
        end
        return room
    end
    for far = Scout.FAR, Scout.LEAST, -5 do
        local px, py = x + dx * far, y + dy * far
        if HN.RT.edgeDist(px, py) >= Scout.EDGE and cell:getGridSquare(math.floor(px), math.floor(py), 0) ~= nil then
            local sq = ground(px, py)
            if sq ~= nil then
                local t = Party.trails[w]
                local trip = { hx = x, hy = y, dx = dx, dy = dy, far = far, n = t ~= nil and t.last or nil, seen = {}, ppl = {}, spots = { { sq:getX() + 0.5, sq:getY() + 0.5 } } }
                for i = 2, n do
                    local s2 = ground(px - dy * Scout.SIDE * (i - 1), py + dx * Scout.SIDE * (i - 1)) or sq
                    trip.spots[i] = { s2:getX() + 0.5, s2:getY() + 0.5 }
                end
                trip.mates = { trip }
                for i = 2, n do trip.mates[i] = { hx = x, hy = y, dx = dx, dy = dy, far = far, n = trip.n, seen = {}, ppl = {}, spots = trip.spots, mates = trip.mates } end
                return trip
            end
        end
    end
    return nil
end

local function see(rec, body, st, trip, now)
    local n, zx, zy, zz, zo = Flee.zombies()
    local x, y, z, near, close = body:getX(), body:getY(), math.floor(body:getZ()), 0, 0
    for i = 1, n or 0 do
        if zz[i] == z then
            local d2 = HN.dist2(x, y, zx[i], zy[i])
            if d2 <= Scout.SEE_R * Scout.SEE_R and Flee.knows(st, now, zx[i], zy[i], d2, Scout.SURE_MS) and not zo[i]:isDead() then
                trip.seen[zo[i]] = { zx[i], zy[i] }
                if d2 <= Scout.HOT_R * Scout.HOT_R then near = near + 1 end
                if d2 <= Scout.SHY_R * Scout.SHY_R then close = close + 1 end
            end
        end
    end
    for id, e in pairs(st.ppl or {}) do
        local o = Store.get(id)
        if o ~= nil and now - e.at <= Scout.SURE_MS and not (o.party ~= nil and o.party.w == rec.party.w) and id ~= rec.party.w then trip.ppl[id] = { e.x, e.y } end
    end
    return near, close
end

function Scout.kind(def)
    local names, rooms = {}, def:getRooms()
    for i = 0, rooms:size() - 1 do names[#names + 1] = string.lower(tostring(rooms:get(i):getName())) end
    for k = 1, #Scout.KINDS do
        for _, part in ipairs(Scout.KINDS[k][2]) do
            for i = 1, #names do if string.find(names[i], part, 1, true) ~= nil then return Scout.KINDS[k][1], k end end
        end
    end
    return "building", #Scout.KINDS + 1
end
local function places(trip, x, y)
    local world = getWorld ~= nil and getWorld() or nil
    local grid = world ~= nil and world:getMetaGrid() or nil
    if grid == nil then return end
    local all, by, r = ArrayList.new(), {}, Scout.PLACE_R
    trip.kinds = trip.kinds or {}
    for i = 1, #trip.kinds do by[trip.kinds[i].kind] = trip.kinds[i] end
    trip.had = trip.had or {}
    local home = HN.dist2(x, y, trip.hx, trip.hy) <= Scout.HOME_R * Scout.HOME_R
    grid:getBuildingsIntersecting(math.floor(x) - r, math.floor(y) - r, r * 2 + 1, r * 2 + 1, all)
    for i = 0, all:size() - 1 do
        local def = all:get(i)
        trip.built = true
        local cx, cy = (def:getX() + def:getX2()) / 2, (def:getY() + def:getY2()) / 2
        if HN.dist2(cx, cy, trip.hx, trip.hy) > Scout.HOME_R * Scout.HOME_R and not trip.had[def] then
            trip.had[def] = true
            local kind, rank = Scout.kind(def)
            if by[kind] == nil then
                by[kind] = { kind = kind, rank = rank, n = 0 }
                trip.kinds[#trip.kinds + 1] = by[kind]
            end
            by[kind].n = by[kind].n + 1
        end
    end
    if home and #trip.kinds == 0 then trip.kinds = nil return end
    table.sort(trip.kinds, function(a, b) return a.rank < b.rank end)
end

local function turnBack(rec, o, why)
    if o.phase == "back" then return end
    o.phase, o.goAt, o.tries, o.best = "back", nil, 0, nil
    if why ~= nil then
        o.trip.why = o.trip.why or why
        Scout.count.early = Scout.count.early + 1
    end
    HN.log(Store.fullName(rec) .. " turns back" .. (why ~= nil and " (" .. why .. ")" or ""))
end
Scout.turnBack = turnBack

local function to(body, rec, st, g, o, x, y, now)
    local d = math.sqrt(HN.dist2(body:getX(), body:getY(), x, y))
    if o.best == nil or d < o.best - 3 then o.best, o.tries = d, 0 end
    if rec.goalX ~= nil and o.goAt ~= nil then return true end
    if o.goAt ~= nil and now - o.goAt < 1500 then return true end
    o.tries = (o.tries or 0) + 1
    if o.tries > 4 then return false end
    o.goAt = now
    Goals.go(body, rec, st, g, math.floor(x), math.floor(y), 0)
    return true
end

function Scout.own(body, rec, st, g, now)
    local o = st.ord
    local trip = o.trip
    local x, y = body:getX(), body:getY()
    local front = Party.front(rec.party.w)
    g.keep = nil
    if o.phase == nil then
        o.phase = "out"
        Scout.on[rec.id] = true
        Scout.count.trips = Scout.count.trips + 1
        HN.log(Store.fullName(rec) .. " goes to look ahead, " .. trip.far .. " tiles out")
    end
    local out = math.sqrt(HN.dist2(x, y, trip.hx, trip.hy))
    if out >= Scout.WORTH then o.gone = true end
    if now - o.at > Scout.MOST_MS then Order.drop(rec, st) return false end
    if o.phase == "out" then
        if Form.bad(rec) then turnBack(rec, o, "hurt")
        elseif now - o.at > Scout.OUT_MS then o.phase = "look"
        elseif HN.dist2(x, y, o.x, o.y) <= Scout.AT * Scout.AT then o.phase = "look" end
    end
    local creeps = (o.near or 0) > 0 and (o.phase ~= "back" or not o.hunted)
    if o.phase == "out" then
        local want = 0
        if front ~= nil then
            local along = (x - front:getX()) * trip.dx + (y - front:getY()) * trip.dy
            if along >= Order.CLEAR_OF then o.clear = true end
            local on = (front:getX() - trip.hx) * trip.dx + (front:getY() - trip.hy) * trip.dy
            if o.clear and along < -1 and on > Order.CLEAR_OF then Order.drop(rec, st) return false end
            if Party.moving(rec.party.w, now) and HN.Pace.runs(rec) and not (Party.isYou(rec.party.w) and front:isSneaking() == true) then want = along < Order.CLEAR_OF and 2 or out < 12 and 1 or 0 end
        end
        Party.setPace(body, st, g, creeps and 0 or want)
        if not to(body, rec, st, g, o, o.x, o.y, now) then
            if out >= Scout.LEAST * 0.6 then o.phase = "look" else turnBack(rec, o, "noway") end
        end
    end
    if creeps ~= (g.quiet == true) then
        g.quiet, g.paceSt, g.paceBody = creeps or nil, st, body
        HN.tryOnce("scout.quiet", Body.setQuiet, body, creeps)
    end
    if o.phase == "look" then
        if o.lookAt == nil then
            o.lookAt, o.turns = now, 0
            if rec.goalX ~= nil then Walk.halt(body, rec) end
            Party.setPace(body, st, g, 0)
        end
        if now - o.lookAt >= Scout.LOOK_MS then
            HN.tryOnce("scout.places", places, trip, x, y)
            turnBack(rec, o)
        end
        return true
    end
    if o.phase == "back" then
        if st.pd ~= nil and st.pd <= Scout.TELL_R * 2 or out <= 3 then Order.drop(rec, st) return false end
        Party.setPace(body, st, g, not creeps and (o.hunted or o.edge or trip.why == "hot") and HN.Pace.runs(rec) and 1 or 0)
        if not to(body, rec, st, g, o, trip.hx, trip.hy, now) then Order.drop(rec, st) return false end
    end
    return true
end

function Scout.over(rec, st)
    local o = st.ord
    if o == nil or o.trip == nil then return end
    if st.pd == nil and o.trip.n ~= nil then
        st.pk = st.pk or {}
        if st.pk.n == nil or st.pk.n < o.trip.n then st.pk.n, st.pk.at = o.trip.n, HN.now() end
        if st.goal ~= nil then st.goal.lostAt = nil end
    end
    if st.goal ~= nil then st.goal.px = nil end
    o.trip.back = true
    if o.gone or o.trip.why ~= nil then st.scout = { trip = o.trip, at = HN.now() } else Scout.on[rec.id] = nil end
end

Pressure.more[#Pressure.more + 1] = function(_, _, st, _, on)
    if Scout.away(st) then on(Scout.FIGHT, "only came to look") end
end

function Scout.parked(rec, st, trip)
    trip.back = true
    st.scout = { trip = trip, at = HN.now() }
    st.pk = { n = trip.n or 1, at = HN.now() }
    Scout.on[rec.id] = true
end
function Scout.nearer(rec, st)
    if st == nil or st.scout == nil or rec.party == nil then return end
    local front = Party.front(rec.party.w)
    local tx, ty = st.scout.trip.hx, st.scout.trip.hy
    if front ~= nil then tx, ty = front:getX(), front:getY() end
    local dx, dy = tx - rec.x, ty - rec.y
    local d = math.sqrt(dx * dx + dy * dy)
    if d <= Scout.NEARER * 2 then return end
    local sq = Body.findFreeSquare(math.floor(rec.x + dx / d * Scout.NEARER), math.floor(rec.y + dy / d * Scout.NEARER), 0, 0, 4)
    if sq ~= nil then Store.setPos(rec, sq:getX() + 0.5, sq:getY() + 0.5, 0) end
end

local function middle(list, x, y)
    local n, sx, sy = 0, 0, 0
    for _, q in pairs(list) do n, sx, sy = n + 1, sx + q[1], sy + q[2] end
    if n == 0 then return 0, nil end
    return n, getText(Thread.way(sx / n - x, sy / n - y))
end
local function number(n)
    if n <= Scout.EXACT then return getText("IGUI_HNT_count_" .. math.floor(n)) end
    return getText("IGUI_HNT_count_about", tostring(math.floor(n / 5 + 0.5) * 5))
end

function Scout.lines(trip, x, y)
    local out = {}
    local function add(thought, slots) out[#out + 1] = { thought, slots or {} } end
    local n, way = middle(trip.seen, x, y)
    if trip.why == "noway" then add("scoutnoway") elseif trip.why == "hot" then add("scoutearly") elseif trip.why == "hurt" then add("scouthurt") end
    if n == 0 then if trip.why == nil or trip.why == "near" then add("scoutclear") end
    elseif n == 1 then add("scoutone", { way = way })
    elseif n > Scout.MANY then add("scoutmany", { way = way })
    else add("scoutdead", { count = number(n), way = way }) end
    if trip.why == "near" and n > 0 then add("scoutshy") end
    local p, pway = middle(trip.ppl, x, y)
    if p == 1 then add("scoutperson", { way = pway }) elseif p > 1 then add("scoutpeople", { count = number(p), way = pway }) end
    if trip.kinds ~= nil and (#trip.kinds > 0 or not trip.built) then
        local w = {}
        for i = 1, math.min(2, #trip.kinds) do
            local k = trip.kinds[i]
            w[i] = getText("IGUI_HNT_found_" .. k.kind .. ((k.kind == "house" or k.kind == "building") and k.n > 1 and "s" or ""))
        end
        if #w == 2 and trip.kinds[2].kind == "building" then w[2] = nil end
        if #w == 0 then add("scoutempty") else add("scoutplace", { found = #w == 2 and getText("IGUI_HNT_found_and", w[1], w[2]) or w[1] }) end
    end
    return out
end

local function merge(trip, id)
    for _, m in ipairs(trip.mates or {}) do
        if m ~= trip and m.back and m.told == nil then
            m.told = id
            for z, q in pairs(m.seen) do trip.seen[z] = trip.seen[z] or q end
            for w, q in pairs(m.ppl) do trip.ppl[w] = trip.ppl[w] or q end
            if trip.why == nil and (m.why == "near" or m.why == "hot") then trip.why = m.why end
            trip.built = trip.built or m.built
            if m.kinds ~= nil then
                if trip.kinds == nil then trip.kinds = m.kinds else
                    for _, k in ipairs(m.kinds) do
                        local had = nil
                        for _, h in ipairs(trip.kinds) do if h.kind == k.kind then had = h end end
                        if had == nil then trip.kinds[#trip.kinds + 1] = k else had.n = math.max(had.n, k.n) end
                    end
                    table.sort(trip.kinds, function(a, b) return a.rank < b.rank end)
                end
            end
        end
    end
end

local function tell(rec, body, st, now)
    local s = st.scout
    if s.trip.told ~= nil and s.trip.told ~= rec.id or now - s.at > Scout.KEEP_MS then
        st.scout, Scout.on[rec.id] = nil, nil
        return
    end
    if s.next ~= nil and now < s.next then return end
    local front = Party.front(rec.party.w)
    if front == nil or Goals.urgent(st) or st.asleep then return end
    local x, y = front:getX(), front:getY()
    if s.lines == nil then
        if math.floor(front:getZ()) ~= math.floor(body:getZ()) or HN.dist2(x, y, body:getX(), body:getY()) > (now - s.at > Scout.CALL_MS and 4 or 1) * Scout.TELL_R * Scout.TELL_R then return end
        for _, m in ipairs(s.trip.mates or {}) do if not m.back and m.told == nil and now - s.at < Scout.WAIT_MS then return end end
        merge(s.trip, rec.id)
        s.lines, s.i, s.trip.told = Scout.lines(s.trip, x, y), 0, rec.id
        Scout.count.told = Scout.count.told + 1
        Order.last[rec.id] = { what = "told", why = s.trip.why }
    end
    local e = s.lines[s.i + 1]
    if e == nil then st.scout, Scout.on[rec.id] = nil, nil return end
    local key = Talk.wording(e[1], Talk.manner(rec, st))
    local names, args = Thread.data.slots[key], nil
    if names ~= nil then args = {} for i = 1, #names do args[i] = e[2][names[i]] or "?" end end
    if Talk.say(rec.id, body, key, args) == false then return end
    if s.i == 0 and rec.goalX == nil then body:faceLocationF(x, y) end
    HN.log(Store.fullName(rec) .. " tells: " .. Talk.text(key, args))
    s.i, s.next = s.i + 1, now + Scout.LINE_MS
end

local function track(rec, body, st)
    local t = Party.trails[rec.party.w]
    if t == nil or t.last < t.first or st.pk == nil or st.pk.n == nil then return end
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    for i = t.last, math.max(t.first, st.pk.n), -1 do
        if t.z[i] == z and HN.dist2(x, y, t.x[i], t.y[i]) <= 9 then
            if i > st.pk.n then st.pk.n, st.pk.at = i, HN.now() end
            if st.goal ~= nil then st.goal.lostAt = nil end
            return
        end
    end
end

function Scout.step(now)
    for id in pairs(Scout.on) do
        local rec, body, st = Store.get(id), HN.RT.bodies[id], HN.RT.walk[id]
        if rec ~= nil and body == nil and st ~= nil and st.scout ~= nil and rec.party ~= nil and rec.party.lost == nil and now - st.scout.at <= Scout.KEEP_MS then
            st.pd = nil
        elseif rec == nil or body == nil or st == nil or rec.party == nil or not Scout.away(st) and st.scout == nil then
            if st ~= nil then st.scout = nil end
            Scout.on[id] = nil
        elseif st.scoutAt == nil or now - st.scoutAt >= 500 then
            st.scoutAt = now
            if Scout.away(st) then
                local o = st.ord
                local near, close = see(rec, body, st, o.trip, now)
                o.edge = HN.RT.edgeDist(body:getX(), body:getY()) < Scout.EDGE - 4
                if o.edge then turnBack(rec, o) end
                o.near, o.hunted = near, HN.Ask.hunted(body, rec, st, now, Scout.SHY_R)
                if o.phase ~= "back" and (st.fleeing or near >= Scout.HOT + (Traits.personality(rec, "nerve") - 50) * Scout.BRAVE) then
                    if not st.fleeing and rec.goalX ~= nil then Walk.halt(body, rec) end
                    turnBack(rec, o, "hot")
                elseif o.phase == "out" and Grey.over(rec, st, "scout.shy", close - Scout.SHY - (Traits.personality(rec, "nerve") - 50) * Scout.SHY_NERVE, 0.4, now) or o.phase == "look" and o.hunted then
                    if rec.goalX ~= nil and not Goals.busy(st) then Walk.halt(body, rec) end
                    o.trip.why = o.trip.why or "near"
                    if o.phase == "look" or o.hunted then turnBack(rec, o) else
                        o.phase = "look"
                        HN.log(Store.fullName(rec) .. " goes no nearer, and looks from there")
                    end
                elseif o.phase == "look" and o.lookAt ~= nil and now - o.lookAt >= o.turns * Scout.TURN_MS and not Goals.busy(st) then
                    local dx, dy, k = o.trip.dx, o.trip.dy, HN.mod(o.turns, 4)
                    if k == 1 then dx, dy = -dy, dx elseif k == 2 then dx, dy = dy, -dx end
                    body:faceLocationF(body:getX() + dx * 8, body:getY() + dy * 8)
                    o.turns = o.turns + 1
                end
            end
            if st.scout ~= nil and not Scout.away(st) then
                if st.pd == nil and rec.party.lost == nil then track(rec, body, st) end
                tell(rec, body, st, now)
            end
        end
    end
end

function Scout.reset()
    for id in pairs(Scout.on) do Scout.on[id] = nil end
    Scout.count.trips, Scout.count.told, Scout.count.early = 0, 0, 0
end

return Scout
