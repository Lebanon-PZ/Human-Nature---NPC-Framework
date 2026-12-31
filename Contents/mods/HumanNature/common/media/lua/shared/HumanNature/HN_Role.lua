local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Traits = require "HumanNature/HN_Traits"
local Skills = require "HumanNature/HN_Skills"
local Carry = require "HumanNature/HN_Carry"
local Fight = require "HumanNature/HN_Fight"
local Gun = require "HumanNature/HN_Gun"
local Treat = require "HumanNature/HN_Treat"
local Bond = require "HumanNature/HN_Bond"
local Goals = require "HumanNature/HN_Goals"
local Talk = require "HumanNature/HN_Talk"
local Party = require "HumanNature/HN_Party"
local Form = require "HumanNature/HN_Form"

local Role = {}
HN.Role = Role

Role.ON = true
Role.MS = 10000
Role.LIST = { "point", "rear", "medic", "shooter", "lookout", "carrier" }
Role.LEAST = 0.35
Role.HELD = 0.6
Role.KEEP = 0.08
Role.PULL = 5
Role.LONG = 0.12
Role.CALM = 0.35
Role.STILL = 0.5
Role.SCOUTS = { 1, 5 }
Role.EYES = { ["base:eagleeyed"] = 0.45, ["base:keenhearing"] = 0.45, ["base:nightvision"] = 0.1, ["base:shortsighted"] = -0.4, ["base:hardofhearing"] = -0.3, ["base:deaf"] = -0.6 }
Role.FULL = 0.75
Role.LOAD_R = 10
Role.OWN = 3
Role.LOAD_LEAST = 0.4
Role.HAVE = -8
Role.more = nil
Role.groups = {}

local function part(v, from, to) return math.max(0, math.min(1, (v - from) / (to - from))) end

function Role.fit(rec, st)
    local function pe(k) return Traits.personality(rec, k) end
    local f = {}
    local whole = Form.bad(rec) and 0.2 or 1
    local gun = Gun.has(rec)
    local bat = Carry.best(rec, function(e) if e.wd ~= nil and not e.g then return e.wd end return nil end) ~= nil
    local quiet = ((Skills.level(rec, "Sneak") or 0) + (Skills.level(rec, "Lightfoot") or 0)) / 20
    f.point = whole * (0.65 * part(pe("nerve"), 30, 80) + (bat and 0.25 or 0) + quiet * 0.3)
    f.rear = whole * (0.4 * part(pe("nerve"), 25, 70) + 0.35 * part(pe("caution"), 30, 75) + 0.25 * part(pe("loyalty"), 30, 75))
    local ready, spare = 0, 0
    if gun ~= nil then ready, spare = Gun.stock(rec, gun) end
    f.shooter = ready + spare > 0 and whole * (0.4 + 0.2 * part(ready + spare, 0, 20) + 0.04 * (Skills.level(rec, "Aiming") or 0)) or 0
    local eyes = 0.2 + 0.2 * part(pe("caution"), 30, 80)
    for t, v in pairs(Role.EYES) do if Traits.has(rec, t) then eyes = eyes + v end end
    f.lookout = eyes
    local aid = Skills.level(rec, "Doctor") or 0
    f.medic = Treat.pick(rec, false) ~= nil and 0.3 + 0.07 * aid or 0.05 * aid
    f.carrier = whole * (0.07 * (Skills.level(rec, "Strength") or 0) + (Carry.bag(rec) ~= nil and 0.3 or 0))
    for i = 1, #Role.LIST do
        local r = Role.LIST[i]
        if Role.more ~= nil then f[r] = f[r] + (HN.tryOnce("role.more", Role.more, rec, r) or 0) end
        f[r] = math.max(0, math.min(1, f[r]))
    end
    return f
end

function Role.think(w, ids, now)
    local old = Role.groups[w]
    local g = { at = now, by = {}, of = {}, fit = {}, n = #ids }
    for i = 1, #ids do
        local rec = Store.get(ids[i])
        g.fit[ids[i]] = Role.fit(rec, HN.RT.walkState(ids[i]))
        g.of[ids[i]] = {}
    end
    for k = 1, #Role.LIST do
        local r, best, bestV = Role.LIST[k], nil, nil
        for i = 1, #ids do
            local id = ids[i]
            local held, v = 0, g.fit[id][r]
            for _ in pairs(g.of[id]) do held = held + 1 end
            if v >= Role.LEAST then
                v = v * Role.HELD ^ held + (old ~= nil and old.by[r] == id and Role.KEEP or 0)
                if bestV == nil or v > bestV then best, bestV = id, v end
            end
        end
        if best ~= nil then g.by[r], g.of[best][r] = best, true end
    end
    local new = old == nil
    if old ~= nil then
        for i = 1, #Role.LIST do if old.by[Role.LIST[i]] ~= g.by[Role.LIST[i]] then new = true end end
    end
    g.new = new
    Role.groups[w] = g
    if new then
        local t = {}
        for i = 1, #Role.LIST do local id = g.by[Role.LIST[i]] if id ~= nil then t[#t + 1] = Role.LIST[i] .. " " .. Store.fullName(Store.get(id)) end end
        HN.dlog("who does what: " .. table.concat(t, ", "))
    end
    return g
end

function Role.who(w, role) local g = Role.groups[w] return g ~= nil and g.by[role] or nil end
function Role.has(rec, role)
    local p = rec.party
    return p ~= nil and p.lost == nil and Role.who(p.w, role) == rec.id
end

function Role.nature(kind, i, n, p)
    if p ~= nil and p.guard then return "rear" end
    if kind == "line" then return i <= 2 and "front" or "wing" end
    if kind == "flank" then return i <= 2 and "front" or i == 3 and "mid" or "wing" end
    if kind == "diamond" then return i <= 2 and "wing" or i == n and "rear" or i == 3 and n == 3 and "rear" or "mid" end
    if kind == "box" then return i <= 3 and "mid" or "rear" end
    if kind == "boxed" then return i == 1 and "mid" or i == 2 and "wing" or i == 4 and "front" or "rear" end
    if kind == "screen" then return i == 1 and "front" or i == n and "rear" or "wing" end
    if kind == "wedge" then return i <= 2 and (i == 1 and "front" or "mid") or i == n and "rear" or "wing" end
    if kind == "ring" then return "wing" end
    if kind == "door" then return i == 1 and "front" or i <= 3 and "wing" or "mid" end
    if n == 1 then return "mid" end
    return i == 1 and "front" or i == n and "rear" or "mid"
end
Role.WANTS = {
    point = { front = 1, mid = -0.5, rear = -0.3 },
    shooter = { wing = 1, front = 0.1 },
    rear = { rear = 1, front = -0.2 },
    lookout = { wing = 0.7, rear = 0.25 },
    medic = { mid = 1, front = -1, rear = -0.5, wing = -0.3 },
    carrier = { mid = 0.8, front = -0.4, rear = -0.2 },
}
function Role.pull(g, id, nature)
    local v = 0
    for r in pairs(g.of[id] or {}) do v = v + (Role.WANTS[r][nature] or 0) * g.fit[id][r] end
    return v * Role.PULL
end
function Role.deal(w, kind, places, from, free, dist, has, slot, calm)
    local g = Role.ON and Role.groups[w] or nil
    if g == nil then return false end
    local open, n = {}, #places
    for k = from, n do open[k] = true end
    local val = {}
    for id in pairs(free) do
        val[id] = {}
        for k = from, n do
            local d = dist(id, k)
            val[id][k] = d ~= nil and Role.pull(g, id, Role.nature(kind, k, n, places[k])) - (calm and d * Role.CALM or d + d * d * Role.LONG) + (has ~= nil and has[id] == k and Role.STILL or 0) or nil
        end
    end
    while true do
        local bi, bk, bv = nil, nil, nil
        for id in pairs(free) do
            for k = from, n do
                local v = open[k] and val[id][k] or nil
                if v ~= nil and (bv == nil or v > bv or v == bv and id < bi) then bi, bk, bv = id, k, v end
            end
        end
        if bi == nil then break end
        slot[bi], free[bi], open[bk] = bk, nil, nil
    end
    for _ = 1, 3 do
        local any = false
        for a, ka in pairs(slot) do
            for b, kb in pairs(slot) do
                if a < b and val[a] ~= nil and val[b] ~= nil and slot[a] == ka and slot[b] == kb and val[a][kb] ~= nil and val[b][ka] ~= nil and val[a][kb] + val[b][ka] > val[a][ka] + val[b][kb] + 0.01 then
                    slot[a], slot[b], ka, any = kb, ka, kb, true
                end
            end
        end
        if not any then break end
    end
    for a, ka in pairs(slot) do
        for b, kb in pairs(slot) do
            if a < b and val[a] ~= nil and val[b] ~= nil and slot[a] == ka and slot[b] == kb and places[ka].back ~= nil and places[ka].back == places[kb].back and places[ka].side == -places[kb].side
                and dist(a, kb) + dist(b, ka) < dist(a, ka) + dist(b, kb) - 0.5 then slot[a], slot[b], ka = kb, ka, kb end
        end
    end
    return true
end

function Role.send(l, kind, who)
    local all = {}
    for i = 1, #l do
        local m = l[i]
        local rec, st = Store.get(m.id), HN.RT.walkState(m.id)
        local v, cost = HN.Order.weigh(rec, st, who, kind, m)
        local f = Role.fit(rec, st)
        all[i] = { m = m, v = (v - cost >= 0 and 1 or 0) + f.point - (Role.has(rec, "medic") and 0.3 or 0) }
    end
    table.sort(all, function(a, b) return a.v > b.v end)
    local n = Role.SCOUTS[1] + (#all >= Role.SCOUTS[2] - 1 and 1 or 0)
    local out, rest = {}, {}
    for i = 1, #all do if i <= n then out[i] = all[i].m else rest[#rest + 1] = all[i].m end end
    for i = 1, #out do out[i].others = rest end
    return out
end
function Role.next(m, now)
    local q = m.others ~= nil and table.remove(m.others, 1) or nil
    if q == nil then return false end
    q.others, q.at, q.miss = m.others, now + 600, nil
    if m.trip ~= nil then q.trip, q.gx, q.gy, q.door = m.trip, m.gx, m.gy, nil end
    HN.Order.pending[#HN.Order.pending + 1] = q
    return true
end
function Role.spare(l)
    if not Role.ON or #l < 3 then return end
    for i = #l, 1, -1 do
        local rec = Store.get(l[i].id)
        if rec ~= nil and Role.has(rec, "medic") then
            HN.Order.last[rec.id] = { what = "stays", why = "medic" }
            table.remove(l, i)
            return
        end
    end
end

function Role.aidWait(rec, ms, of)
    if not Role.ON or rec.party == nil and Party.of(rec.id) == nil then return ms end
    if Role.has(rec, "medic") then return ms * 0.4 end
    local w = rec.party ~= nil and rec.party.w or rec.id
    local m = Role.who(w, "medic")
    local mb, mst = m ~= nil and HN.RT.bodies[m] or nil, m ~= nil and HN.RT.walkState(m) or nil
    if mb == nil or m == of or mst.asleep or Goals.busy(mst) and not (mst.help ~= nil and mst.help.id == of) then return ms end
    local ob = of ~= nil and HN.RT.bodies[of] or nil
    if ob ~= nil and (math.floor(ob:getZ()) ~= math.floor(mb:getZ()) or HN.dist2(ob:getX(), ob:getY(), mb:getX(), mb:getY()) > HN.Tend.HELP_R * HN.Tend.HELP_R) then return ms end
    return ms * 3
end

local function shots(e)
    local t = tostring(e.t)
    return string.find(t, "Bullets", 1, true) ~= nil or string.find(t, "Shells", 1, true) ~= nil or string.find(t, "Rounds", 1, true) ~= nil
end
function Role.toSpare(rec)
    local mine = Carry.best(rec, function(e) if e.wd ~= nil and not e.g then return e.wd end return nil end)
    local food, drink, gun = 0, 0, Gun.has(rec) ~= nil
    Carry.best(rec, function(e)
        if (e.h or 0) < 0 or e.cn ~= nil then food = food + 1 end
        if (e.fp or 0) > 0 and (e.fl or 0) > 0.05 then drink = drink + 1 end
        return nil
    end)
    return Carry.best(rec, function(e)
        if e == mine or e.g or e.am ~= nil or e.bp ~= nil or e.cap ~= nil or e.worn or e.wear or Treat.isTool(e) then return nil end
        if e.op ~= nil or e.fc ~= nil and drink < Role.OWN and (e.fp or 0) > 0 or ((e.h or 0) < 0 or e.cn ~= nil) and food < Role.OWN then return nil end
        if gun and shots(e) then return nil end
        local w = Carry.weight(e)
        return w >= Role.LOAD_LEAST and w or nil
    end)
end
function Role.unload(w, ids, now)
    local cid = Role.who(w, "carrier")
    local c, cb = cid ~= nil and Store.get(cid) or nil, cid ~= nil and HN.RT.bodies[cid] or nil
    if c == nil or cb == nil then return nil end
    local cst = HN.RT.walkState(cid)
    if Goals.busy(cst) or cst.asleep then return nil end
    for i = 1, #ids do
        local rec, b = Store.get(ids[i]), HN.RT.bodies[ids[i]]
        local st = HN.RT.walkState(ids[i])
        if ids[i] ~= cid and rec ~= nil and b ~= nil and Carry.level(rec) >= 1 and (st.loadNo == nil or now >= st.loadNo) then
            local e = Role.toSpare(rec)
            if e ~= nil and not Goals.busy(st) and not st.asleep and st.meal == nil and math.floor(b:getZ()) == math.floor(cb:getZ()) and HN.dist2(b:getX(), b:getY(), cb:getX(), cb:getY()) <= Role.LOAD_R * Role.LOAD_R
                and Carry.load(c) + Carry.weight(e) <= Carry.limit(c) * Role.FULL then
                st.help = { id = cid, kind = "load", e = e, at = now }
                HN.log(Store.fullName(rec) .. " carries too much, and takes " .. tostring(e.d) .. " over to " .. Store.fullName(c))
                return ids[i]
            end
        end
    end
    return nil
end

function Role.step(w, ids, halt, alert, now)
    if not Role.ON then return false end
    local g = Role.groups[w]
    local same = g ~= nil and g.n == #ids
    if same then for i = 1, #ids do if g.of[ids[i]] == nil then same = false end end end
    if same and now >= g.at and now - g.at < Role.MS then return false end
    g = Role.think(w, ids, now)
    if halt and not alert then HN.tryOnce("role.unload", Role.unload, w, ids, now) end
    return true
end

function Role.second(ids)
    local best, bestV = nil, nil
    for i = 1, #ids do
        local c = Store.get(ids[i])
        if c ~= nil then
            local v = Traits.personality(c, "nerve") * 0.1 + Traits.personality(c, "ambition") * 0.1
            local n = 0
            for k = 1, #ids do
                local o = Store.get(ids[k])
                if o ~= nil and k ~= i then v, n = v + Bond.trust(o, ids[i]), n + 1 end
            end
            if n > 0 then v = v / n + (Traits.personality(c, "nerve") + Traits.personality(c, "ambition")) * 0.1 * (1 - 1 / n) end
            if bestV == nil or v > bestV or v == bestV and ids[i] < best then best, bestV = ids[i], v end
        end
    end
    return best
end
function Role.takeOver(w)
    local l = Party.of(w)
    if not Role.ON or l == nil or Party.isYou(w) then return nil end
    local ids, near = {}, {}
    for i = 1, #l do
        local r = Store.get(l[i])
        if r ~= nil and r.party ~= nil and r.party.lost == nil then
            ids[#ids + 1] = l[i]
            if HN.RT.bodies[l[i]] ~= nil then near[#near + 1] = l[i] end
        end
    end
    if #near > 0 then ids = near end
    Role.groups[w] = nil
    if #ids < 2 then return nil end
    local s = Role.second(ids)
    if s == nil then return nil end
    local lead = Store.get(s)
    local at = lead.party.at
    lead.party = nil
    HN.Order.free(s)
    Party.touch()
    local n = 0
    for i = 1, #ids do
        local r = Store.get(ids[i])
        if ids[i] ~= s and r ~= nil and r.party ~= nil then
            local v = Party.weigh(r, HN.RT.walkState(ids[i]), s, true)
            if (v >= Party.STAY or r.party.why == "fear" and Bond.trust(r, s) >= 0) and Bond.trust(lead, ids[i]) >= Role.HAVE then
                r.party = { w = s, at = math.max(at, r.party.at), why = "need" }
                HN.Order.free(ids[i])
                local st = HN.RT.walk[ids[i]]
                if st ~= nil then
                    st.pk, st.pwait = nil, nil
                    if st.goal ~= nil and st.goal.name == "company" then Goals.drop(st, "somebody else leads") end
                end
                n = n + 1
            else Party.leave(r, "they will not follow " .. Store.fullName(lead), true) end
        end
    end
    Party.touch()
    for i = 1, #ids do Goals.news(ids[i]) end
    HN.log(Store.fullName(lead) .. " takes over: " .. n .. " go on with them")
    local b, st = HN.RT.bodies[s], HN.RT.walkState(s)
    if b ~= nil and n > 0 and not Goals.urgent(st) and not st.asleep then Talk.say(s, b, Talk.wording("takeover", Talk.manner(lead, st))) end
    Role.last = { who = s, n = n, at = HN.now() }
    return s, n
end

function Role.reset()
    for k in pairs(Role.groups) do Role.groups[k] = nil end
    Role.last = nil
end

return Role
