local HN = require "HumanNature/HN_Core"

local Import = {}
HN.AlifeImport = Import

Import.TABLE = "ProjectALife.World.v1"
Import.THEM = "sp:0"
Import.NEAR = 300
Import.HATES = -50
Import.WARM, Import.WARM_MOST = 0.3, 25
Import.COLD, Import.COLD_MOST = 0.25, 20
Import.MATE = 30
Import.FILE = "HumanNature_alife.txt"
Import.NAME_MOST = 60

local floor = math.floor
local function num(v) return type(v) == "number" and v == v and v > -1e9 and v < 1e9 end
local function word(v) return type(v) == "string" and string.find(v, "%S") ~= nil and #v <= Import.NAME_MOST end
local function tab(v) return type(v) == "table" and v or nil end
local function empty(t) for _ in pairs(t) do return false end return true end

function Import.there() return ModData.exists(Import.TABLE) == true end
function Import.isOn() return ProjectALife ~= nil end
function Import.state()
    local s = HN.Store.houses("alife")
    if s.ids == nil then s.ids = {} end
    return s
end
local function source()
    if not Import.there() then return nil end
    return tab(ModData.get(Import.TABLE))
end

function Import.wrong(r)
    if type(r) ~= "table" then return "not a record" end
    if not word(r.uid) then return "no id" end
    local m, p = tab(r.memory), tab(r.worldPosition)
    if m == nil then return "nothing is known of them" end
    if not word(m.personFirst) then return "no name" end
    if m.personLast ~= nil and not word(m.personLast) then return "a last name that is none" end
    if p == nil or not num(p.x) or not num(p.y) then return "no place" end
    if not HN.Roads.inMap(p.x, p.y) then return "a place that is not on the map" end
    if p.z ~= nil and (not num(p.z) or p.z < -32 or p.z > 31) then return "a floor that is none" end
    return nil
end

local function groupOf(m)
    if word(m.groupId) then return m.groupId end
    if word(m.squadId) then return m.squadId end
    return nil
end
local function opinion(m)
    local o = tab(m.opinion)
    o = o ~= nil and tab(o[Import.THEM]) or nil
    return o ~= nil and num(o.v) and o.v or 0
end
local function hates(m)
    local h = tab(m.hostileToPlayerKeys)
    return h ~= nil and h[Import.THEM] == true or opinion(m) <= Import.HATES
end

function Import.look(x, y)
    local out = { all = {}, n = {} }
    local src = source()
    local snap = src ~= nil and tab(src.snapshot) or nil
    local list = snap ~= nil and tab(snap.records) or nil
    if list == nil then return out end
    local stores = tab(src.stores) or {}
    local party = tab(stores.party) or {}
    local mine = (tab(party.byPlayer) or {})[Import.THEM]
    local ids = {}
    for uid, id in pairs(Import.state().ids) do ids[uid] = id end
    for id, r in pairs(HN.Store.records()) do if r.alife ~= nil then ids[r.alife] = id end end
    local seen, close = {}, {}
    for k, r in pairs(list) do
        local bad = Import.wrong(r)
        local e = { uid = type(r) == "table" and word(r.uid) and r.uid or "record " .. tostring(k), r = r }
        out.all[#out.all + 1] = e
        if bad == nil and seen[e.uid] then bad = "the same id twice" end
        seen[e.uid] = true
        if type(r) == "table" and r.lifecycle == "dead" then e.why = "dead"
        elseif bad ~= nil then e.why, e.say = "broken", bad
        else
            local m, p = r.memory, r.worldPosition
            e.g, e.d = groupOf(m), math.sqrt(HN.dist2(p.x, p.y, x, y))
            local c = tab(m.companion)
            if ids[e.uid] ~= nil then e.why, e.id = HN.Store.get(ids[e.uid]) ~= nil and "here" or "gone", ids[e.uid]
            elseif hates(m) then e.why = "hates"
            elseif c ~= nil and c.owner == Import.THEM then e.why = "mate"
            elseif mine ~= nil and e.g == mine then e.why = "joined"
            elseif e.d <= Import.NEAR then
                e.why = "near"
                if e.g ~= nil then close[e.g] = true end
            else e.why = "far" end
        end
    end
    for _, e in ipairs(out.all) do if e.why == "far" and e.g ~= nil and close[e.g] then e.why = "group" end end
    local ORDER = { mate = 1, joined = 2, near = 3, group = 4 }
    table.sort(out.all, function(a, b)
        local p, q = ORDER[a.why] or 9, ORDER[b.why] or 9
        if p ~= q then return p < q end
        if a.d ~= b.d and a.d ~= nil and b.d ~= nil then return a.d < b.d end
        if (a.d == nil) ~= (b.d == nil) then return a.d ~= nil end
        return a.uid < b.uid
    end)
    for _, e in ipairs(out.all) do out.n[e.why] = (out.n[e.why] or 0) + 1 end
    out.come = (out.n.mate or 0) + (out.n.joined or 0) + (out.n.near or 0) + (out.n.group or 0)
    return out
end

local lines = nil
local function log(text)
    lines[#lines + 1] = text
    HN.log("A-Life: " .. text)
end
local function write()
    local ok = pcall(function()
        local w = getModStorage():appender(Import.FILE)
        for i = 1, #lines do w:write(lines[i] .. "\r\n") end
        w:write("\r\n")
        w:close()
    end)
    if not ok then HN.say("the log of the A-Life converter could not be written") end
    return ok
end

function Import.female(first)
    local w, m = false, false
    local N = HN.Names
    if N ~= nil then
        for i = 1, #N.WOMEN do if N.WOMEN[i] == first then w = true end end
        for i = 1, #N.MEN do if N.MEN[i] == first then m = true end end
    end
    if w == m then
        pcall(function()
            w, m = SurvivorFactory.FemaleForenames:contains(first) == true, SurvivorFactory.MaleForenames:contains(first) == true
        end)
    end
    if w == m then return nil end
    return w
end

local function give(rec, t)
    if type(t) ~= "table" or not word(t.type) then return "unknown" end
    if num(t.condition) and t.condition <= 0 then return "broken" end
    local ok, e = pcall(function()
        local item = instanceItem(t.type)
        if item == nil then return nil end
        local most = item:getConditionMax()
        if num(t.condition) and most ~= nil and most > 0 then item:setCondition(math.min(most, floor(t.condition))) end
        if instanceof(item, "HandWeapon") and item:isRanged() then
            if num(t.ammo) then item:setCurrentAmmoCount(math.max(0, math.min(item:getMaxAmmo(), floor(t.ammo)))) end
            item:setRoundChambered(t.roundChambered == true)
            item:setJammed(t.jammed == true)
            item:setContainsClip(t.containsClip == true)
        end
        return HN.Carry.read(item)
    end)
    if not ok or e == nil then return "unknown" end
    if not HN.Carry.fits(rec, e) then return "heavy" end
    HN.Carry.put(rec, e)
    return nil
end

function Import.check(rec, uid)
    local S = HN.Store
    if rec == nil or S.get(rec.id) ~= rec then return "not in the world" end
    if rec.alife ~= uid then return "whose they are is lost" end
    if not word(rec.first) or not word(rec.last) then return "no name" end
    if not num(rec.x) or not num(rec.y) or not num(rec.z) then return "no place" end
    if type(rec.skin) ~= "string" or rec.outfit == nil or type(rec.female) ~= "boolean" then return "no look" end
    if type(rec.pe) ~= "table" then return "nobody in particular" end
    if rec.hh ~= nil and S.houses("hh")[rec.hh] == nil then return "a household that is none" end
    if rec.party ~= nil and S.get(rec.party.w) == nil and not HN.Party.isYou(rec.party.w) then return "with somebody who is not there" end
    return nil
end
local function undo(rec)
    if rec == nil then return end
    HN.Store.remove(rec.id)
    HN.Needs.forget(rec.id) HN.Carry.forget(rec.id) HN.Skills.forget(rec.id)
    HN.Party.touch()
end

local function make(e, key, player, now, run)
    local m, p, rec = e.r.memory, e.r.worldPosition, nil
    local ok, err = pcall(function()
        rec = HN.Spawn.person(p.x, p.y, p.z or 0, "alife")
        if rec.pe == nil then HN.Traits.morePersonality(rec) end
        local f = Import.female(m.personFirst)
        for _ = 1, 60 do
            if f == nil or rec.female == f then break end
            HN.Look.newLook(rec)
        end
        rec.first = m.personFirst
        if m.personLast ~= nil then rec.last = m.personLast else e.lastName = rec.last end
        rec.alife = e.uid
        if HN.Names ~= nil then HN.Names.note(rec) end
        local s = tab(m.shellState) or {}
        e.had, e.got, e.lost = 0, 0, {}
        for _, l in ipairs({ tab(s.weapons) or {}, tab(s.carried) or {} }) do
            for i = 1, #l do
                local why = give(rec, l[i])
                e.had = e.had + 1
                if why == nil then e.got = e.got + 1
                else
                    e.lost[#e.lost + 1] = tostring(type(l[i]) == "table" and l[i].type or "?") .. " (" .. why .. ")"
                    run.lost[why] = (run.lost[why] or 0) + 1
                end
            end
        end
        local v = opinion(m)
        if e.why == "mate" then v = math.max(v, Import.MATE / Import.WARM) end
        if v > 0 then HN.Grudge.deed(rec, key, "told", now, { v = math.min(e.why == "mate" and Import.MATE or Import.WARM_MOST, v * Import.WARM) })
        elseif v < 0 then HN.Grudge.add(rec, key, math.min(Import.COLD_MOST, -v * Import.COLD), now, { k = "told", what = "what they were told" }) end
        e.feel = v > 0 and "likes you" or v < 0 and "wary of you" or "no opinion of you"
        local known = tab(m.introducedTo)
        if known ~= nil and known[Import.THEM] ~= nil and known[Import.THEM] ~= false then HN.Talk.knowName(rec, player) end
        local bad = Import.check(rec, e.uid)
        if bad ~= nil then error(bad, 0) end
    end)
    if ok then return rec end
    undo(rec)
    return nil, tostring(err)
end

local function house(gid, members)
    local src = source()
    local byId = tab((tab((tab(src.stores) or {}).havens) or {}).byId) or {}
    local hv = nil
    for i = 1, #members do
        local id = members[i].r.memory.havenId
        if hv == nil and id ~= nil then hv = tab(byId[id]) end
    end
    if hv == nil then for _, h in pairs(byId) do if type(h) == "table" and h.groupId == gid and gid ~= nil and h.state == "active" then hv = h end end end
    if hv == nil or hv.state ~= "active" or hv.kind ~= "house" or not num(hv.x) or not num(hv.y) then return nil, "none" end
    local def = getWorld():getMetaGrid():getBuildingAt(floor(hv.x), floor(hv.y))
    local h = def ~= nil and HN.Paper.read(def) or nil
    if h == nil then return nil, "not on this map" end
    for _, r in pairs(HN.Store.records()) do if r.home ~= nil and r.home.b == h.b then return nil, "somebody lives there now" end end
    for _, o in pairs(HN.Store.houses("hh")) do if o.b == h.b then return nil, "somebody lives there now" end end
    if HN.Base.at(h.x, h.y) ~= nil or HN.Base.at(hv.x, hv.y) ~= nil then return nil, "it is part of a base now" end
    return h
end
local function youLive(key)
    for _, h in pairs(HN.Store.houses("hh")) do if h.you ~= nil and h.you[key] then return true end end
    return false
end

local function together(gid, l, here, key, now, run)
    local lead = here
    if lead == nil then
        for i = 1, #l do if l[i].r.memory.groupRole == "leader" then lead = l[i].rec end end
        lead = lead or l[1].rec
    end
    local h, no = nil, nil
    if here == nil then
        h, no = house(gid, l)
        if h ~= nil then
            local x, y, z = lead.x, lead.y, lead.z
            HN.Spawn.settle(lead, h, now)
            HN.Store.setPos(lead, x, y, z)
            run.homes = run.homes + 1
        end
    end
    local yours = l[1].why == "joined"
    local hid = lead.hh
    if hid == nil and h ~= nil and (#l > 1 or yours) then hid = HN.House.found(lead.home, lead) end
    if hid ~= nil and yours and here == nil and not youLive(key) then HN.Store.houses("hh")[hid].you = { [key] = true } HN.House.touch() end
    for i = 1, #l do
        local r = l[i].rec
        l[i].home = h ~= nil and "their house" or no == "none" and "none" or no ~= nil and "not given back, " .. no or here ~= nil and lead.home ~= nil and "their house" or "none"
        if r ~= lead then
            if hid ~= nil then HN.House.moveIn(r, hid, "love", lead.id)
            elseif lead.party == nil then HN.Party.join(r, lead.id, "love")
            else l[i].alone = true end
        end
    end
    if yours and hid == nil and here == nil then for i = 1, #l do
        l[i].rec.party = nil
        HN.Party.touch()
        HN.Party.join(l[i].rec, key, "love")
    end end
    if #l > 1 or here ~= nil then run.groups = run.groups + 1 end
end

local LEFT = { here = "came over before; left as they are now", gone = "came over before, and is not alive any more; not brought back", dead = "left: dead in A-Life",
    hates = "left: hates you", far = "left: too far away", broken = "left: the record is not whole", full = "left: the world is full", failed = "left: could not be made whole" }

local function all(player)
    local Spawn, Store = HN.Spawn, HN.Store
    local s, key, now = Import.state(), HN.Grudge.key(player), HN.Places.now()
    local run = { brought = {}, n = {}, lost = {}, groups = 0, homes = 0 }
    local plan = Import.look(player:getX(), player:getY())
    local date = nil
    pcall(function() date = os.date("!%Y-%m-%d %H:%M") .. " UTC" end)
    log("=== Human Nature " .. HN.VERSION .. ", people from A-Life, world " .. tostring(getWorld ~= nil and getWorld():getWorld() or "?") .. ", " .. tostring(date or "no date"))
    local sp = Spawn.state()
    local room = Spawn.MOST - Store.count()
    if not sp.done and sp.want == nil then sp.want, sp.made, sp.houses, sp.near, sp.sx, sp.sy = Spawn.want(), 0, 0, 0, floor(player:getX()), floor(player:getY()) end
    local came, groups, order = {}, {}, {}
    for _, e in ipairs(plan.all) do
        if e.why == "mate" or e.why == "joined" or e.why == "near" or e.why == "group" then
            if room <= 0 then e.why = "full"
            else
                local rec, bad = make(e, key, player, now, run)
                if rec == nil then e.why, e.say = "failed", bad
                else
                    room = room - 1
                    e.rec, s.ids[e.uid] = rec, rec.id
                    came[#came + 1] = e
                    run.brought[#run.brought + 1] = Store.fullName(rec)
                end
            end
        end
    end
    if not sp.done then sp.want = math.max(sp.made or 0, math.min(sp.want - #came, Spawn.MOST - (Store.count() - (sp.made or 0)))) end
    run.fill = not sp.done and sp.want - (sp.made or 0) or 0
    for _, e in ipairs(came) do
        if e.why == "mate" then HN.Party.join(e.rec, key, "love")
        else
            local g = e.g or e.uid
            if groups[g] == nil then groups[g] = {} order[#order + 1] = g end
            groups[g][#groups[g] + 1] = e
        end
    end
    for _, g in ipairs(order) do
        local here = nil
        for _, e in ipairs(plan.all) do
            local r = e.why == "here" and e.g == g and Store.get(e.id) or nil
            if r ~= nil and (here == nil or r.hh ~= nil and here.hh == nil or r.hh == here.hh and r.party == nil and here.party ~= nil) then here = r end
        end
        local ok, err = pcall(together, g, groups[g], here, key, now, run)
        if not ok then log("a group could not be put together again, and each goes their own way: " .. tostring(err)) end
    end
    HN.House.touch() HN.Party.touch() HN.Group.touch()
    HN.Group.sync()
    for _, e in ipairs(came) do
        local bad = Import.check(e.rec, e.uid)
        if bad ~= nil then log("WARNING: " .. e.uid .. " came over, and is not right: " .. bad) end
    end
    for _, e in ipairs(plan.all) do
        run.n[e.why] = (run.n[e.why] or 0) + 1
        local m = type(e.r) == "table" and tab(e.r.memory) or {}
        local head = e.uid .. " | " .. tostring(m.personName or m.personFirst or "no name") .. " | "
        if e.rec ~= nil then
            log(head .. "brought as " .. e.rec.id .. " at " .. e.rec.x .. "," .. e.rec.y .. "," .. e.rec.z .. " | things: " .. e.got .. " of " .. e.had .. (#e.lost > 0 and ", not " .. table.concat(e.lost, ", ") or "") ..
                " | " .. e.feel .. " | home: " .. tostring(e.home or "none") .. " | " .. (e.why == "mate" and "goes with you" or e.alone and "on their own" or e.rec.grp ~= nil and "group " .. e.rec.grp or "alone") ..
                (e.lastName ~= nil and " | no last name in A-Life, given " .. e.lastName or ""))
        else log(head .. (LEFT[e.why] or e.why) .. (e.say ~= nil and ": " .. e.say or "")) end
    end
    local lost = 0
    for _, n in pairs(run.lost) do lost = lost + n end
    run.things = lost
    log("in all: " .. #plan.all .. " in A-Life's data; " .. #came .. " brought, " .. run.groups .. " groups, " .. run.homes .. " houses; " .. (run.n.here or 0) .. " were here already, " .. (run.n.gone or 0) .. " have died since; left: " ..
        (run.n.far or 0) .. " too far, " .. (run.n.hates or 0) .. " hate you, " .. (run.n.dead or 0) .. " dead, " .. (run.n.full or 0) .. " no room, " .. ((run.n.broken or 0) + (run.n.failed or 0)) .. " not whole; " .. lost .. " things not brought. A-Life's data was only read. " .. (run.fill > 0 and "The world itself now gets " .. run.fill .. " more people of its own" or "The world has its own people already"))
    s.runs, s.at = (s.runs or 0) + 1, floor(now)
    return run
end
function Import.run()
    local player = getSpecificPlayer(0)
    if not HN.RT.active or not HN.Store.ready() or player == nil then return nil, "off" end
    if not Import.there() then return nil, "none" end
    if Import.isOn() then return nil, "on" end
    lines = {}
    local ok, run = pcall(all, player)
    if not ok then log("STOPPED: " .. tostring(run) .. ". Who came over before this is here; nobody is made twice when it is tried again") end
    local logged = write()
    lines = nil
    if not ok then HN.say("bringing people over from A-Life stopped: " .. tostring(run)) return nil, "failed" end
    run.logged = logged
    Import.last = run
    return run
end

return Import
