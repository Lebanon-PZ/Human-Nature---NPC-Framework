local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Dice = require "HumanNature/HN_Dice"
local Traits = require "HumanNature/HN_Traits"
local Grey = require "HumanNature/HN_Grey"
local Health = require "HumanNature/HN_Health"
local Carry = require "HumanNature/HN_Carry"
local Grudge = require "HumanNature/HN_Grudge"
local Meet = require "HumanNature/HN_Meet"
local Bond = require "HumanNature/HN_Bond"
local Party = require "HumanNature/HN_Party"
local House = require "HumanNature/HN_House"
local Paper = require "HumanNature/HN_Paper"

local Group = {}
HN.Group = Group

Group.ON = true
Group.MIN = 2
Group.NEAR = 12
Group.SHARE = 0.6
Group.HEARD = 0.6
Group.LEAST = 0.5
Group.REASONS = 16
Group.MERGE_MIN = 1440
Group.SAME_MIN = 2
Group.FADE_MIN, Group.FADE_AT = 14 * 1440, 20
Group.DEEP, Group.KEEP = 40, 0.5
Group.FEAR_MIN = 4 * 1440
Group.FEAR_REST = 0.25
Group.SAY = { base = 10, trust = 1, fear = 1.5, ambition = 0.2, nerve = 0.1 }
Group.LINES = { friends = 25, good = 8, wary = -4, odds = -12, enemies = -30, afraid = 15 }
Group.GREY, Group.GREY_MIN = 4, 7 * 1440
Group.SMALL = { time = true, word = true, told = true }
Group.YOU = 70
Group.THINK = { 7, 18 }
Group.needHook = nil
Group.last = nil

local lists, youOf = nil, nil
local says = {}
local heard = {}
local greys = {}
local hourFns, thinkFns, changeFns = {}, {}, {}
local lastHour = nil

function Group.onHour(fn) hourFns[#hourFns + 1] = fn end
function Group.onThink(fn) thinkFns[#thinkFns + 1] = fn end
function Group.onChange(fn) changeFns[#changeFns + 1] = fn end
local function changed(what, gid, other, ids)
    Group.last = { what = what, gid = gid, other = other, ids = ids }
    for i = 1, #changeFns do HN.tryOnce("group.change" .. i, changeFns[i], what, gid, other, ids) end
end

function Group.now() return Grudge.now() end
function Group.all() return Store.houses("grp") end
function Group.get(gid) return gid ~= nil and Group.all()[gid] or nil end
function Group.isId(s) return type(s) == "string" and string.find(s, "^grp%d+$") ~= nil end
local function isPerson(s) return type(s) == "string" and string.find(s, "^n%d+$") ~= nil end

local function ensure()
    if lists ~= nil then return end
    lists, youOf = {}, {}
    local all = Group.all()
    for id, r in pairs(Store.records()) do
        if r.grp ~= nil and all[r.grp] ~= nil then
            if lists[r.grp] == nil then lists[r.grp] = {} end
            lists[r.grp][#lists[r.grp] + 1] = id
        end
    end
    for _, l in pairs(lists) do table.sort(l) end
    for gid, g in pairs(all) do
        if g.you ~= nil then for key in pairs(g.you) do youOf[key] = gid end end
    end
end
function Group.touch() lists, youOf, says = nil, nil, {} end

function Group.members(gid)
    ensure()
    return lists[gid] or {}
end
function Group.keys(gid)
    local g, out = Group.get(gid), {}
    if g ~= nil and g.you ~= nil then
        for key in pairs(g.you) do out[#out + 1] = key end
        table.sort(out)
    end
    return out
end
function Group.size(gid) return #Group.members(gid) + #Group.keys(gid) end
function Group.isYours(gid)
    local g = Group.get(gid)
    if g == nil or g.you == nil then return false end
    for _ in pairs(g.you) do return true end
    return false
end
Group.leadHook = nil
function Group.youLead(gid)
    if not Group.isYours(gid) then return false end
    if Group.leadHook ~= nil then
        local who = Group.leadHook(gid, Group.now())
        if who ~= nil then return not isPerson(who) end
    end
    return true
end
function Group.of(who)
    if type(who) == "table" then
        if who.grp ~= nil and Group.all()[who.grp] ~= nil then return who.grp end
        return nil
    end
    local r = Store.get(who)
    if r ~= nil then
        if r.grp ~= nil and Group.all()[r.grp] ~= nil then return r.grp end
        return nil
    end
    ensure()
    return youOf[who]
end
function Group.side(who)
    if Group.isId(who) then return who end
    return Group.of(who) or who
end
function Group.people(side)
    if not Group.isId(side) then return { side } end
    local out = {}
    for _, id in ipairs(Group.members(side)) do out[#out + 1] = id end
    for _, key in ipairs(Group.keys(side)) do out[#out + 1] = key end
    return out
end
function Group.home(gid)
    local g = Group.get(gid)
    if g == nil or g.hh == nil then return nil end
    return Store.houses("hh")[g.hh]
end

local function fade(h, at, now, span, deep)
    local a = math.abs(h or 0)
    if a <= 0 then return 0 end
    local keep = (deep and a > Group.DEEP) and (a - Group.DEEP) * Group.KEEP or 0
    local t = (now - at) / (span * math.max(0.25, a / Group.FADE_AT))
    local v = a * (1 - t)
    if v < keep then v = keep end
    if v < 0 then v = 0 end
    if h < 0 then return -v end
    return v
end
function Group.left(r, now)
    return fade(r.v, r.at, now, Group.FADE_MIN, true), fade(r.f, r.at, now, Group.FEAR_MIN, false)
end

local function memOf(g, side, make)
    if g.mem == nil then
        if not make then return nil end
        g.mem = {}
    end
    local m = g.mem[side]
    if m == nil and make then
        m = { l = {}, at = Group.now() }
        g.mem[side] = m
    end
    return m
end

local function put(g, side, r, now)
    local m = memOf(g, side, true)
    if r.k == "saw" or r.k == "struck" then
        for i = #m.l, 1, -1 do
            local o = m.l[i]
            if o.by == r.by and o.src ~= r.src and (o.k == "saw" or o.k == "struck") and (o.k == "saw" or r.k == "saw") and math.abs(now - o.at) < Group.SAME_MIN and (o.v or 0) < 0 and (r.v or 0) < 0 then
                if r.k == "struck" and o.k == "saw" then
                    o.k, o.src, o.told, o.what = "struck", r.src, r.told, r.what or o.what
                    if r.v < o.v then o.v, o.top = r.v, math.abs(r.v) end
                elseif o.k == "saw" and r.v < o.v then o.v, o.top, o.what = r.v, math.abs(r.v), r.what or o.what end
                return o
            end
        end
    end
    if r.k == "fear" and (r.v or 0) == 0 then
        for i = #m.l, 1, -1 do
            local o = m.l[i]
            if o.by == r.by and o.src == r.src and now - o.at < Group.MERGE_MIN and (o.told == true) == (r.told == true) then
                local _, f = Group.left(o, now)
                local v = Group.left(o, now)
                o.v, o.f, o.at = v, f + (r.f or 0), now
                return o
            end
        end
    end
    for i = 1, #m.l do
        local o = m.l[i]
        if o.k == r.k and o.by == r.by and o.src == r.src and now - o.at < Group.MERGE_MIN and (o.told == true) == (r.told == true) then
            local v, f = Group.left(o, now)
            if math.abs(r.v or 0) >= math.abs(o.top or 0) then o.top, o.what = math.abs(r.v or 0), r.what or o.what end
            o.v, o.f, o.at, o.n = v + (r.v or 0), f + (r.f or 0), now, (o.n or 1) + 1
            return o
        end
    end
    r.v, r.f, r.at, r.n, r.top = r.v or 0, r.f or 0, r.at or now, r.n or 1, math.abs(r.v or 0)
    m.l[#m.l + 1] = r
    while #m.l > Group.REASONS do
        local worst, wv = nil, nil
        for i = 1, #m.l do
            local v, f = Group.left(m.l[i], now)
            local s = math.abs(v) + f
            if m.l[i] ~= r and (wv == nil or s < wv) then worst, wv = i, s end
        end
        table.remove(m.l, worst or 1)
    end
    return r
end

function Group.note(gid, side, r, now)
    local g = Group.get(gid)
    if g == nil or side == nil or side == gid then return nil end
    now = now or Group.now()
    if math.abs(r.v or 0) < 0.2 and (r.f or 0) < 0.2 then return nil end
    if r.src == nil or not isPerson(r.src) then r.told = true
    elseif #Group.members(gid) <= 1 then r.told = true end
    if Group.weighHook ~= nil then HN.tryOnce("group.weighHook", Group.weighHook, gid, side, r, now) end
    local out = put(g, side, r, now)
    heard[gid] = nil
    if Group.noteHook ~= nil then HN.tryOnce("group.noteHook", Group.noteHook, gid, side, out, now) end
    return out
end
Group.noteHook = nil
Group.weighHook = nil
Group.toldHook = nil

function Group.slot(gid, side)
    local g = Group.get(gid)
    if g == nil then return nil end
    local m = memOf(g, side, true)
    m.keep = true
    return m
end

function Group.noted(rec, who, v, f, what, kind, now)
    local gid = Group.of(rec)
    if gid == nil or who == nil then return end
    local side = Group.side(who)
    if side == gid then return end
    Group.note(gid, side, { k = kind, v = v * Group.SHARE, f = f * Group.SHARE, by = who, src = rec.id, what = what }, now)
end

function Group.reasons(gid, side, now)
    local g, out = Group.get(gid), {}
    local m = g ~= nil and memOf(g, side, false) or nil
    now = now or Group.now()
    for i = 1, m ~= nil and #m.l or 0 do
        local v, f = Group.left(m.l[i], now)
        out[#out + 1] = { r = m.l[i], v = v, f = f }
    end
    table.sort(out, function(a, b)
        local x, y = math.abs(a.v) + a.f, math.abs(b.v) + b.f
        if x ~= y then return x > y end
        return a.r.at > b.r.at
    end)
    return out
end

local function heardOf(gid, side, now)
    local hour = math.floor(now / 60)
    local h = heard[gid]
    if h == nil then
        h = {}
        heard[gid] = h
    end
    local e = h[side]
    if e ~= nil and e.hour == hour then return e end
    e = { v = 0, f = 0, by = {}, hour = hour }
    h[side] = e
    local g = Group.get(gid)
    local m = g ~= nil and memOf(g, side, false) or nil
    local top = 0
    for i = 1, m ~= nil and #m.l or 0 do
        local r = m.l[i]
        if r.told then
            local v, f = Group.left(r, now)
            e.v, e.f = e.v + v, e.f + f
            if f > top then top = f end
            if r.src ~= nil then e.by[r.src] = (e.by[r.src] or 0) + v end
        end
    end
    e.f = top + (e.f - top) * Group.FEAR_REST
    return e
end
function Group.memory(gid, side, now)
    local e = heardOf(gid, side, now or Group.now())
    return e.v, e.f
end
function Group.heard(rec, side, now)
    local gid = rec.grp
    if gid == nil or side == gid or Group.all()[gid] == nil then return 0 end
    local e = heardOf(gid, side, now or Group.now())
    return (e.v - (e.by[rec.id] or 0)) * Group.HEARD
end

local more = Bond.more
Bond.more = function(rec, who, now)
    local v = more ~= nil and more(rec, who, now) or 0
    if not Group.ON or rec.grp == nil then return v end
    return v + Group.heard(rec, Group.side(who), now)
end

local add, deed, scare = Grudge.add, Grudge.deed, Grudge.scare
Grudge.add = function(rec, who, harm, now, how)
    local out = add(rec, who, harm, now, how)
    if Group.ON and rec.grp ~= nil and harm ~= nil and harm > 0 and not (how ~= nil and how.k == "told") then
        HN.tryOnce("group.noted", Group.noted, rec, who, -harm, 0, how ~= nil and how.what or nil, how ~= nil and how.k or "struck", now)
    end
    return out
end
Grudge.deed = function(rec, who, kind, now, m)
    local got, off = deed(rec, who, kind, now, m)
    if Group.ON and rec.grp ~= nil and (got or 0) + (off or 0) > 0 and not Group.SMALL[kind] then
        local d = Grudge.DEEDS[kind]
        HN.tryOnce("group.noted", Group.noted, rec, who, (got or 0) + (off or 0), 0, m ~= nil and m.words or d ~= nil and d.words or nil, kind, now)
    end
    return got, off
end
Grudge.scare = function(rec, who, amount, now)
    local out = scare(rec, who, amount, now)
    if Group.ON and rec.grp ~= nil and amount ~= nil and amount > 0 and (out or 0) > 0 then
        HN.tryOnce("group.noted", Group.noted, rec, who, 0, amount, nil, "fear", now)
    end
    return out
end

function Group.passOn(gid, now)
    local g = Group.get(gid)
    if g == nil or g.mem == nil then return end
    local l = Group.members(gid)
    local dirty = false
    for side, m in pairs(g.mem) do
        for i = #m.l, 1, -1 do
            local r = m.l[i]
            if not r.told then
                local src = Store.get(r.src)
                if src == nil or src.grp ~= gid then
                    table.remove(m.l, i)
                    dirty = true
                else
                    for j = 1, #l do
                        local o = l[j] ~= r.src and Store.get(l[j]) or nil
                        if o ~= nil and o.x ~= nil and src.x ~= nil and HN.dist2(src.x, src.y, o.x, o.y) <= Group.NEAR * Group.NEAR then
                            r.told, dirty = true, true
                            break
                        end
                    end
                    if not r.told and #l <= 1 then r.told, dirty = true, true end
                    if r.told and Group.toldHook ~= nil then HN.tryOnce("group.toldHook", Group.toldHook, gid, side, r, now) end
                end
            else
                local v, f = Group.left(r, now)
                if math.abs(v) < Group.LEAST and f < Group.LEAST and now - r.at >= Group.MERGE_MIN then
                    table.remove(m.l, i)
                    dirty = true
                end
            end
        end
    end
    for side, m in pairs(g.mem) do
        if #m.l == 0 and m.keep == nil then g.mem[side] = nil end
    end
    if dirty then heard[gid] = nil end
end

local function newId()
    local t = Store.houses("grpN")
    t.n = math.floor((t.n or 0) + 1)
    return "grp" .. tostring(t.n)
end

local function copyReason(r)
    local c = {}
    for k, v in pairs(r) do c[k] = v end
    return c
end

local function inherit(into, from, only, now)
    if from.mem == nil then return end
    for side, m in pairs(from.mem) do
        if side ~= into.id then
            for i = 1, #m.l do
                local r, had = m.l[i], false
                for _, o in ipairs(into.mem ~= nil and into.mem[side] ~= nil and into.mem[side].l or {}) do
                    if o.k == r.k and o.by == r.by and o.src == r.src and math.abs(o.at - r.at) < Group.MERGE_MIN then had = true end
                end
                if not had and (only == nil or only(r)) then put(into, side, copyReason(r), now) end
            end
        end
    end
end

local function resettle(gone, now)
    local all = Group.all()
    for gid, g in pairs(all) do
        local moves = {}
        for side, m in pairs(g.mem or {}) do
            if not Group.isId(side) then
                local to = Group.side(side)
                if to ~= side then
                    for i = 1, #m.l do moves[#moves + 1] = { r = m.l[i], to = to } end
                    m.l, m.keep = {}, nil
                end
            else
                for i = #m.l, 1, -1 do
                    local r = m.l[i]
                    local to = r.by ~= nil and Group.side(r.by) or side
                    if r.by ~= nil and Store.get(r.by) == nil and not Party.isYou(r.by) then to = side end
                    if to ~= side then
                        moves[#moves + 1] = { r = r, to = to }
                        table.remove(m.l, i)
                    end
                end
                if gone[side] ~= nil or all[side] == nil then
                    local seen = {}
                    for _, id in ipairs(gone[side] or {}) do
                        local to = Group.side(id)
                        if not seen[to] and (Store.get(id) ~= nil or Party.isYou(id)) then
                            seen[to] = true
                            for i = 1, #m.l do moves[#moves + 1] = { r = copyReason(m.l[i]), to = to } end
                        end
                    end
                    m.l = {}
                end
            end
        end
        for i = 1, #moves do
            if moves[i].to ~= gid then put(g, moves[i].to, moves[i].r, now) end
        end
        for side, m in pairs(g.mem or {}) do
            if #m.l == 0 and m.keep == nil then g.mem[side] = nil end
        end
    end
end

local function sets(recs)
    local parent = {}
    local function find(x)
        if parent[x] == nil then parent[x] = x end
        while parent[x] ~= x do
            parent[x] = parent[parent[x]]
            x = parent[x]
        end
        return x
    end
    local function link(a, b)
        local ra, rb = find(a), find(b)
        if ra ~= rb then parent[ra] = rb end
    end
    for id, r in pairs(recs) do
        if r.hh ~= nil then link(id, "H:" .. r.hh) end
        local p = r.party
        if p ~= nil and p.w ~= nil then
            if recs[p.w] ~= nil then link(id, p.w)
            elseif Party.isYou(p.w) then link(id, "Y:" .. p.w) end
        end
    end
    for hid, h in pairs(Store.houses("hh")) do
        if h.you ~= nil then for key in pairs(h.you) do link("H:" .. hid, "Y:" .. key) end end
    end
    local comps, order = {}, {}
    for node in pairs(parent) do
        local root = find(node)
        local c = comps[root]
        if c == nil then
            c = { ids = {}, you = {}, hh = {} }
            comps[root] = c
        end
        local pre = string.sub(node, 1, 2)
        if pre == "H:" then c.hh[#c.hh + 1] = string.sub(node, 3)
        elseif pre == "Y:" then c.you[#c.you + 1] = string.sub(node, 3)
        else c.ids[#c.ids + 1] = node end
    end
    for _, c in pairs(comps) do
        if #c.ids + #c.you >= Group.MIN and #c.ids >= 1 then
            table.sort(c.ids)
            table.sort(c.you)
            table.sort(c.hh)
            order[#order + 1] = c
        end
    end
    table.sort(order, function(a, b)
        local na, nb = #a.ids + #a.you, #b.ids + #b.you
        if na ~= nb then return na > nb end
        return a.ids[1] < b.ids[1]
    end)
    return order
end
local function same(order, all, was, wasYou)
    local claimed, olds = {}, {}
    for _, gid in pairs(was) do olds[gid] = (olds[gid] or 0) + 1 end
    for _, gid in pairs(wasYou) do olds[gid] = (olds[gid] or 0) + 1 end
    local function older(x, y) return all[x].at < all[y].at or (all[x].at == all[y].at and x < y) end
    local byHouse = {}
    for gid, g in pairs(all) do
        if g.hh ~= nil and (byHouse[g.hh] == nil or older(gid, byHouse[g.hh])) then byHouse[g.hh] = gid end
    end
    for _, c in ipairs(order) do
        for _, hid in ipairs(c.hh) do
            local gid = byHouse[hid]
            if gid ~= nil and not claimed[gid] and (c.gid == nil or older(gid, c.gid)) then c.gid = gid end
        end
        if c.gid ~= nil then claimed[c.gid] = true end
    end
    local hhs = Store.houses("hh")
    for _, c in ipairs(order) do
        if c.gid == nil then
            local votes = {}
            local function vote(gid)
                if gid ~= nil and all[gid] ~= nil and not claimed[gid] and (all[gid].hh == nil or hhs[all[gid].hh] == nil) then votes[gid] = (votes[gid] or 0) + 1 end
            end
            for _, id in ipairs(c.ids) do vote(was[id]) end
            for _, key in ipairs(c.you) do vote(wasYou[key]) end
            local best, bn = nil, 0
            for gid, n in pairs(votes) do
                if n * 2 > (olds[gid] or 0) and (n > bn or (n == bn and older(gid, best))) then best, bn = gid, n end
            end
            c.gid = best
            if best ~= nil then claimed[best] = true end
        end
    end
    return claimed, olds, hhs
end
function Group.sync(now)
    now = now or Group.now()
    local recs, all = Store.records(), Group.all()
    local order = sets(recs)
    local was, wasYou = {}, {}
    for id, r in pairs(recs) do if r.grp ~= nil and all[r.grp] ~= nil then was[id] = r.grp end end
    for gid, g in pairs(all) do if g.you ~= nil then for key in pairs(g.you) do wasYou[key] = gid end end end
    local claimed, olds, hhs = same(order, all, was, wasYou)
    local any = false
    local born, gone, moved = {}, {}, {}
    for _, c in ipairs(order) do
        if c.gid == nil then
            c.gid = newId()
            all[c.gid] = { id = c.gid, at = now }
            born[c.gid] = c
            any = true
        end
        local g = all[c.gid]
        local hh = c.hh[1]
        if g.hh ~= nil then for _, hid in ipairs(c.hh) do if hid == g.hh then hh = g.hh end end end
        local nb = hh ~= nil and hhs[hh] ~= nil and hhs[hh].b or nil
        if g.hh ~= hh or (nb ~= nil and g.b ~= nil and g.b ~= nb) then
            local before = g.hh
            g.hh, any = hh, true
            if born[c.gid] == nil then moved[#moved + 1] = { c.gid, before } end
        end
        g.b = nb or (hh ~= nil and g.b or nil)
        local you = nil
        for _, key in ipairs(c.you) do
            you = you or {}
            you[key] = true
            if wasYou[key] ~= c.gid then any = true end
        end
        for key in pairs(g.you or {}) do if you == nil or not you[key] then any = true end end
        g.you = you
        for _, id in ipairs(c.ids) do
            if recs[id].grp ~= c.gid then
                recs[id].grp = c.gid
                any = true
            end
        end
    end
    local inGroup = {}
    for _, c in ipairs(order) do for _, id in ipairs(c.ids) do inGroup[id] = true end end
    for id, r in pairs(recs) do
        if r.grp ~= nil and not inGroup[id] then
            r.grp = nil
            any = true
        end
    end
    for gid in pairs(all) do
        if not claimed[gid] and born[gid] == nil then
            gone[gid] = {}
            any = true
        end
    end
    if not any then return false end
    Group.touch()
    says, heard = {}, {}
    for id, gid in pairs(was) do if gone[gid] ~= nil then gone[gid][#gone[gid] + 1] = id end end
    for key, gid in pairs(wasYou) do if gone[gid] ~= nil then gone[gid][#gone[gid] + 1] = key end end
    for _, l in pairs(gone) do table.sort(l) end
    for _, c in ipairs(order) do
        local g, from = all[c.gid], {}
        for _, id in ipairs(c.ids) do
            local old = was[id]
            if old ~= nil and old ~= c.gid then
                if from[old] == nil then from[old] = {} end
                from[old][id] = true
            end
        end
        for old, ids in pairs(from) do
            local o = all[old]
            local withHouse = o.hh == nil
            for _, hid in ipairs(c.hh) do if hid == o.hh then withHouse = true end end
            local n = 0
            for _ in pairs(ids) do n = n + 1 end
            if n >= (olds[old] or 0) then withHouse = true end
            if gone[old] ~= nil and withHouse then
                inherit(g, o, nil, now)
                changed("merged", c.gid, old, gone[old])
            else
                inherit(g, o, function(r) return r.told or ids[r.src] == true end, now)
                changed(born[c.gid] ~= nil and "split" or "joined", c.gid, old, c.ids)
            end
        end
        if born[c.gid] ~= nil then
            HN.log(Group.name(c.gid) .. " stand together now (" .. (#c.ids + #c.you) .. ")")
            changed("born", c.gid, nil, c.ids)
        end
    end
    for id, gid in pairs(was) do
        if recs[id] ~= nil and recs[id].grp ~= gid and gone[gid] == nil then changed("left", gid, recs[id].grp, { id }) end
    end
    for i = 1, #moved do changed("moved", moved[i][1], moved[i][2], nil) end
    resettle(gone, now)
    for gid, ids in pairs(gone) do
        changed("gone", gid, nil, ids)
        all[gid] = nil
        says[gid], heard[gid], greys[gid] = nil, nil, nil
    end
    Group.touch()
    return true
end

function Group.says(gid, now)
    local s = says[gid]
    if s ~= nil then return s end
    s = { v = {} }
    says[gid] = s
    local ids, S = Group.members(gid), Group.SAY
    local function one(who, rec)
        local t, f, n = 0, 0, 0
        for i = 1, #ids do
            local o = ids[i] ~= who and Store.get(ids[i]) or nil
            if o ~= nil then
                t, f, n = t + math.max(0, Bond.trust(o, who, now)), f + Bond.fear(o, who, now), n + 1
            end
        end
        local v = S.base
        if n > 0 then v = v + t / n * S.trust + f / n * S.fear end
        if rec ~= nil then v = v + (Traits.personality(rec, "ambition") - 50) * S.ambition + (Traits.personality(rec, "nerve") - 50) * S.nerve end
        if v < 1 then v = 1 end
        s.v[who] = v
        if isPerson(who) and (s.top == nil or v > s.v[s.top]) then s.top = who end
    end
    for i = 1, #ids do one(ids[i], Store.get(ids[i])) end
    for _, key in ipairs(Group.keys(gid)) do one(key, nil) end
    return s
end
function Group.voice(gid, now)
    if Group.leadHook ~= nil then
        local who = Group.leadHook(gid, now or Group.now())
        if who ~= nil then return who end
    end
    local keys = Group.keys(gid)
    if #keys > 0 then return keys[1] end
    return Group.says(gid, now).top
end

function Group.view(rec, side, now)
    now = now or Group.now()
    local sum, n, fear = 0, 0, 0
    for _, who in ipairs(Group.people(side)) do
        if Meet.met(rec, who) ~= nil or (rec.gr ~= nil and rec.gr[who] ~= nil) then
            sum, n = sum + Bond.trust(rec, who, now), n + 1
            fear = math.max(fear, Bond.fear(rec, who, now))
        end
    end
    local like
    if n == 0 then like = Bond.rest(rec) + Group.heard(rec, side, now) else like = sum / n end
    if rec.grp ~= nil and Group.all()[rec.grp] ~= nil then
        local _, f = Group.memory(rec.grp, side, now)
        fear = math.max(fear, f * Group.HEARD)
    end
    return like, fear, n > 0
end

function Group.knows(gid, side)
    local theirs = Group.people(side)
    for _, id in ipairs(Group.members(gid)) do
        local r = Store.get(id)
        for i = 1, r ~= nil and #theirs or 0 do
            if Meet.met(r, theirs[i]) ~= nil then return true end
        end
    end
    return false
end
function Group.knowsHome(gid, side)
    local home = Group.isId(side) and Group.home(side) or nil
    if home == nil and isPerson(side) then
        local r = Store.get(side)
        home = r ~= nil and r.home or nil
    end
    if home == nil then return nil end
    local theirs = Group.people(side)
    for _, id in ipairs(Group.members(gid)) do
        local r = Store.get(id)
        for i = 1, r ~= nil and #theirs or 0 do
            local m = Meet.met(r, theirs[i])
            if m ~= nil and m.h == home.b then return home end
        end
    end
    return nil
end

local function over(gid, key, side, x, now)
    local st = greys[gid]
    if st == nil then
        st = {}
        greys[gid] = st
    end
    return Grey.over({ id = gid }, st, "group." .. key .. "|" .. tostring(side), x, Group.GREY, now / Group.GREY_MIN * Grey.PERIOD_MS)
end
Group.over = over

function Group.word(gid, side, like, fear, now)
    local L = Group.LINES
    now = now or Group.now()
    if fear > like and over(gid, "afraid", side, fear - L.afraid, now) then return "afraid" end
    if over(gid, "friends", side, like - L.friends, now) then return "friends" end
    if over(gid, "good", side, like - L.good, now) then return "good" end
    if not over(gid, "enemies", side, like - L.enemies, now) then return "enemies" end
    if not over(gid, "odds", side, like - L.odds, now) then return "odds" end
    if not over(gid, "wary", side, like - L.wary, now) then return "wary" end
    return "nothing"
end
Group.WORDS = { friends = "are friends of", good = "are on good terms with", nothing = "have nothing either way with", wary = "are wary of",
    afraid = "are afraid of", odds = "are at odds with", enemies = "are enemies of" }

function Group.standing(gid, side, now)
    now = now or Group.now()
    local s = Group.says(gid, now)
    local like, fear, w = 0, 0, 0
    for _, id in ipairs(Group.members(gid)) do
        local r = Store.get(id)
        if r ~= nil then
            local l, f = Group.view(r, side, now)
            local say = s.v[id] or 1
            like, fear, w = like + l * say, fear + f * say, w + say
        end
    end
    if w > 0 then like, fear = like / w, fear / w end
    local need = Group.needHook ~= nil and HN.tryOnce("group.needHook", Group.needHook, gid, side, now) or 0
    return { like = like, fear = fear, need = need, word = Group.word(gid, side, like, fear, now), known = Group.knows(gid, side) }
end

function Group.might(rec)
    local wd = 0
    Carry.best(rec, function(x)
        if x.wd ~= nil and x.wd > wd then wd = x.wd end
        if x.g then wd = math.max(wd, 3) end
        return nil
    end)
    return math.max(5, wd * 12 + Health.overall(rec) * 0.4 + (Traits.personality(rec, "nerve") - 50) * 0.3)
end
function Group.strength(side, by)
    local v, n = 0, 0
    for _, who in ipairs(Group.people(side)) do
        local seen = by == nil
        if not seen then
            for _, id in ipairs(Group.members(by)) do
                local r = Store.get(id)
                if r ~= nil and Meet.met(r, who) ~= nil then seen = true break end
            end
        end
        if seen then
            local r = Store.get(who)
            if r ~= nil then v, n = v + Group.might(r), n + 1 elseif not isPerson(who) then v, n = v + Group.YOU, n + 1 end
        end
    end
    return v, n
end

function Group.name(gid)
    if Group.isYours(gid) then return "your people" end
    local l = Group.members(gid)
    if #l == 0 then return "nobody" end
    if #l == 2 then return Store.fullName(Store.get(l[1])) .. " and " .. Store.fullName(Store.get(l[2])) end
    local v = Group.voice(gid) or l[1]
    local r = Store.get(v)
    return (r ~= nil and Store.fullName(r) or "somebody") .. "'s people"
end
function Group.sideName(side)
    if Group.isId(side) then return Group.name(side) end
    local r = Store.get(side)
    if r ~= nil then return Store.fullName(r) end
    return isPerson(side) and "somebody gone" or "you"
end

function Group.describe(rec, me)
    local gid = Group.of(rec)
    if gid == nil then return nil end
    local out = {}
    local v = Group.voice(gid)
    out[1] = "One of " .. Group.name(gid) .. " (" .. Group.size(gid) .. "); " .. (v == rec.id and "speaks for them" or v == me and "you speak for them" or (Group.sideName(v) .. " speaks for them"))
    local side = Group.side(me)
    if side ~= gid then
        local s = Group.standing(gid, side)
        local line = "They " .. Group.WORDS[s.word] .. " " .. (Group.isId(side) and "your people" or "you")
        local why = Group.reasons(gid, side)[1]
        if why ~= nil and why.r.what ~= nil then line = line .. " (" .. tostring(why.r.what) .. ")" end
        out[2] = line
    end
    return out
end

local waiting, waitAt = {}, 1
function Group.thinkStep()
    if waiting[waitAt] == nil then return end
    local t0, all = getTimestampMs(), Group.all()
    repeat
        local w = waiting[waitAt]
        waiting[waitAt] = nil
        waitAt = waitAt + 1
        local g = all[w[1]]
        if g ~= nil then for j = 1, #thinkFns do HN.tryOnce("group.think" .. j, thinkFns[j], w[1], g, w[2]) end end
    until waiting[waitAt] == nil or getTimestampMs() - t0 >= 1
    if waiting[waitAt] == nil then waiting, waitAt = {}, 1 end
end
function Group.hour(now, later)
    now = now or Group.now()
    Group.sync(now)
    says = {}
    local all = Group.all()
    local ids = {}
    for gid in pairs(all) do ids[#ids + 1] = gid end
    table.sort(ids)
    for i = 1, #ids do Group.passOn(ids[i], now) end
    for i = 1, #hourFns do HN.tryOnce("group.hour" .. i, hourFns[i], now) end
    local day, hour, n = math.floor(now / 1440), HN.hourOfDay(), 0
    while waiting[waitAt + n] ~= nil do n = n + 1 end
    for i = 1, #ids do
        local g = all[ids[i]]
        if g ~= nil and g.thought ~= day then
            local at = Group.THINK[1] + math.floor(Dice.roll01(ids[i] .. "|think") * (Group.THINK[2] - Group.THINK[1] + 1))
            if hour >= at then
                g.thought = day
                if later then waiting[waitAt + n] = { ids[i], now } n = n + 1
                else for j = 1, #thinkFns do HN.tryOnce("group.think" .. j, thinkFns[j], ids[i], g, now) end end
            end
        end
    end
end

function Group.tick()
    local now = Group.now()
    local h = math.floor(now / 60)
    if h == lastHour then return end
    lastHour = h
    Group.hour(now, true)
end
HN.Sched:add({ name = "group.think", every = 250, clock = "game", perNpc = false, minRealMs = 20, fn = function() Group.thinkStep() end, why = "groups whose hour to think it is, a millisecond at a time; nothing while none waits" })
local onHour = Paper.onHour
Paper.onHour = function(id)
    if Group.ON then Paper.lap() HN.tryOnce("group.tick", Group.tick) Paper.lap("the groups") end
    return onHour(id)
end

local remove = Store.remove
Store.remove = function(id)
    remove(id)
    Group.touch()
    says = {}
end

function Group.reset()
    lists, youOf, says, heard, greys, lastHour = nil, nil, {}, {}, {}, nil
end
if Events ~= nil and Events.OnInitGlobalModData ~= nil then Events.OnInitGlobalModData.Add(function() Group.reset() end) end

return Group
