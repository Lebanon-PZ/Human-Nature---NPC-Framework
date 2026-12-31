require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_BaseMode"

local HN = HumanNature
local BM, Base, Watch, Work, Zone, Ghost, Store, Places, Pack, Style, RT = HN.BaseMode, HN.Base, HN.Watch, HN.Work, HN.Zone, HN.Ghost, HN.Store, HN.Places, HN.Pack, HN.Style, HN.RT
local T = BM.T

local Home = {}
HN.BaseHome = Home

function Home.sums(id)
    local s = Work.supply[id]
    if s == nil then return {}, {} end
    if s.sums == nil or s.sumsAt ~= s.at then
        local n, rounds = {}, {}
        for t, l in pairs(s.list) do
            local k, many = Zone.sortOf(t), 0
            for i = 1, #l do many = many + l[i].n end
            n[k] = (n[k] or 0) + many
            if k == "ammo" then rounds[#rounds + 1] = { t = t, n = many } end
        end
        table.sort(rounds, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.t < b.t end)
        s.sums, s.rounds, s.sumsAt = n, rounds, s.at
    end
    return s.sums, s.rounds
end
function Home.days(id, people)
    local s = Work.supply[id]
    return s ~= nil and (s.food or 0) / ((people + 1) * Pack.FOOD_DAY) or 0
end

BM.tabs.home = { rows = 1, fill = function(add)
    local b, id = BM.base, BM.id
    local people = BM.living()
    local sums, rounds = Home.sums(id)
    local s = Work.supply[id] or {}
    local hurt, asleep, away = 0, 0, 0
    for _, r in ipairs(people) do
        if HN.Health.overall(r) < 70 then hurt = hurt + 1 end
        if RT.bodies[r.id] == nil then away = away + 1 elseif HN.Needs.asleep(r) then asleep = asleep + 1 end
    end
    local function num(v) return tostring(math.floor(v)) end
    local function tile(k, pic, big, to, card, bad) add({ key = "h_" .. k, pic = pic, big = big, bad = bad, name = T("home_" .. k), act = to, card = function(c) c.title(T("home_" .. k)) card(c) end }) end
    local function go(tab, more) return function() BM.go(tab) if more ~= nil then more() BM.fill() end end end
    tile("people", "people", num(#people), go("people"), function(c)
        c.line(T("home_about_people"))
        c.need(nil, T("home_asleep"), num(asleep)) c.need(nil, T("home_away"), num(away)) c.need(nil, T("home_hurt"), num(hurt), hurt > 0)
    end)
    local days = Home.days(id, #people)
    tile("food", "food", days >= 10 and num(days) or tostring(math.floor(days * 10 + 0.5) / 10), go("stores", function() BM.sort = "food" end), function(c) c.line(T("home_about_food")) c.need(nil, T("stores_food"), num(sums.food or 0)) end, days < 1 and #people > 0)
    local short = Zone.has(b, "beds") and s.short or math.max(0, #people - (s.beds or 0))
    tile("beds", "beds", num(s.beds or 0), go("zones"), function(c) c.line(T("home_about_beds")) if short > 0 then c.line(T("warn_beds", num(short)), true) end end, short > 0)
    local posts, on = Watch.posts(b), 0
    for _ in pairs(Watch.there(b)) do on = on + 1 end
    tile("guard", "post", on .. " / " .. #posts, go("zones"), function(c) c.line(T("home_about_guard")) end)
    tile("arms", "arms", num(sums.arms or 0), go("stores", function() BM.sort = "arms" end), function(c) c.line(T("home_about_arms")) end)
    local all = 0
    for i = 1, #rounds do all = all + rounds[i].n end
    tile("ammo", "ammo", num(all), go("stores", function() BM.sort = "ammo" end), function(c) for i = 1, math.min(6, #rounds) do local e = BM.item(rounds[i].t) c.need(e.tex, e.name, num(rounds[i].n)) end if #rounds == 0 then c.line(T("home_none")) end end)
    tile("meds", "meds", num(sums.meds or 0), go("stores", function() BM.sort = "meds" end), function(c) c.line(T("home_about_meds")) end)
    local plans = 0
    for _, q in pairs(Ghost.all()) do if Work.baseOf(q.e, q.f, q.x, q.y) == id then plans = plans + 1 end end
    tile("plans", "plans", num(plans), go("plans"), function(c) c.line(T("home_about_plans")) end)
    local cars = HN.CarInfo ~= nil and HN.tryOnce("carinfo.here", HN.CarInfo.here, b, people) or {}
    tile("cars", "car", num(#cars), nil, function(c)
        c.line(T(#cars > 0 and "home_about_cars" or "home_about_nocars"))
        for i = 1, math.min(6, #cars) do local q = cars[i] c.need(nil, q.who ~= nil and T("home_car_of", q.name, q.who) or q.name, q.out and T("home_car_out") or T("home_car_tank", num(q.tank * 100) .. "%"), not q.out and q.tank < 0.15) end
    end)
    local dead = 0
    for _, q in ipairs(s.dead or {}) do if not q.gone and not Zone.dumpNear(b, q.x, q.y, q.z) then dead = dead + 1 end end
    tile("dead", "dump", num(dead), go("zones"), function(c) c.line(T(Zone.has(b, "dump") and "home_about_dead" or "home_about_nodump")) end, dead > 0)
    tile("mats", "mats", num(sums.mats or 0), go("stores", function() BM.sort = "mats" end), function(c) c.line(T("home_about_mats")) end)
    Home.lines = nil
end }

local function ago(at)
    local h = (Places.now() - at) / 60
    if h < 1 then return T("ago_now") elseif h < 24 then return T("ago_hours", math.floor(h)) end
    return T("ago_days", math.floor(h / 24))
end
Home.ago = ago
local function lines(w)
    local out, l = { news = {}, folk = {} }, BM.base.news or {}
    local now, off, was = Places.now(), BM.base.out, BM.base.was
    if off ~= nil then out.news[1] = { text = BM.cut(T("home_away_line"), BM.SMALL, w - 24), v = "" } end
    for i = #l, 1, -1 do
        local e = l[i]
        if off == nil or e.at < off then
        local rec = e.who ~= nil and Store.get(e.who) or nil
        local n = rec ~= nil and HN.Talk.nameFor(rec, BM.me()) or e.n or T("news_somebody")
        local v = ago(e.at)
        out.news[#out.news + 1] = { text = BM.cut(T("news_" .. e.k, n, e.k == "wish" and T("wish_" .. tostring(e.x)) or e.x or "") .. ((e.c or 1) > 1 and "  x " .. math.floor(e.c) or ""), BM.SMALL, w - BM.width(v, BM.SMALL) - 24), v = v, bad = e.k == "alarm_main" or string.sub(e.k, 1, 4) == "died", new = off == nil and was ~= nil and e.at >= was[1] and e.at <= was[2] and now - was[2] < 720 }
        end
    end
    for _, r in ipairs(BM.living()) do
        local v = BM.doing(r, RT.walkState(r.id))
        out.folk[#out.folk + 1] = { text = BM.cut(HN.Talk.nameFor(r, BM.me()), BM.SMALL, w - BM.width(v, BM.SMALL) - 24), v = v, hp = HN.Health.overall(r) / 100 }
    end
    return out
end
Home.top, Home.side = { news = 0, folk = 0 }, "news"
BM.tabs.home.wheel = function(by) Home.top[Home.side] = Home.top[Home.side] + by * 3 end
BM.tabs.home.padList = function(by)
    if by < 0 and Home.top[Home.side] <= 0 then return false end
    BM.tabs.home.wheel(by)
    return true
end
BM.tabs.home.padSide = function() Home.side = Home.side == "news" and "folk" or "news" end
BM.tabs.home.paint = function(ui, x, y, w, h)
    local S, L = BM.S, BM.L
    local half = math.floor((w - L.pad * 2) / 2)
    if Home.lines == nil or Home.linesW ~= half then Home.lines, Home.linesW = lines(half), half end
    local rh = L.s + 5
    local pad = HN.Pad ~= nil and HN.Pad.on() and BM.byPad()
    if not pad then Home.side = ui:getMouseX() > x + half + L.pad and "folk" or "news" end
    local function list(k, l, x0, title, none)
        Style.text(ui, S, pad and Home.side == k and S.text or S.dim, title, x0, y, BM.SMALL)
        local n = math.floor((h - L.head) / rh)
        if #l == 0 then Style.text(ui, S, S.dim, none, x0, y + L.head, BM.SMALL) end
        local top = math.max(0, math.min(#l - n, Home.top[k]))
        Home.top[k] = top
        if #l > n then
            local v = math.floor(top + 1) .. " - " .. math.floor(math.min(#l, top + n)) .. " / " .. #l
            Style.text(ui, S, S.dim, v, x0 + half - 8 - BM.width(v, BM.SMALL), y, BM.SMALL)
        end
        for i = 1, math.min(n, #l) do
            local e, ey = l[i + top], y + L.head + (i - 1) * rh
            ui:drawRect(x0, ey - 2, half, rh - 1, HN.mod(i, 2) == 0 and 0.03 or 0.07, S.line[1], S.line[2], S.line[3])
            if e.new then ui:drawRect(x0, ey - 2, 3, rh - 1, 1, S.rowHot[1], S.rowHot[2], S.rowHot[3]) end
            if e.hp ~= nil then
                ui:drawRect(x0, ey - 2, 3, rh - 1, 0.25, S.line[1], S.line[2], S.line[3])
                local bh = math.floor((rh - 1) * math.max(0, math.min(1, e.hp)))
                local c = e.hp < 0.6 and { 0.86, 0.32, 0.24 } or { 0.55, 0.74, 0.45 }
                ui:drawRect(x0, ey - 2 + rh - 1 - bh, 3, bh, 1, c[1], c[2], c[3])
            end
            Style.text(ui, S, e.bad and { 1, 0.55, 0.45, 1 } or S.text, e.text, x0 + 9, ey, BM.SMALL)
            Style.text(ui, S, S.dim, e.v, x0 + half - 8 - BM.width(e.v, BM.SMALL), ey, BM.SMALL)
        end
    end
    local any = false
    for i = 1, #Home.lines.news do if Home.lines.news[i].new then any = true end end
    list("news", Home.lines.news, x, T(any and "home_news_out" or "home_news"), T("home_nonews"))
    list("folk", Home.lines.folk, x + half + L.pad * 2, T("home_now"), T("none_people"))
end

Home.HOURS = { "a", "w", "f", "s" }
Home.COLOUR = { a = { 0.55, 0.54, 0.48 }, w = { 0.80, 0.58, 0.26 }, f = { 0.45, 0.66, 0.44 }, s = { 0.36, 0.48, 0.72 } }
Home.brush = "w"
Home.first, Home.row, Home.col = 0, 1, 0

BM.tabs.hours = { rows = 0, none = "none_people", kinds = function() BM.brush = Home.brush return Home.HOURS, "hour_" end, kindKey = "brush", pickKind = function(k) Home.brush = k BM.brush = k end, fill = function() end }
local tab = BM.tabs.hours
local function grid(w, h)
    local L = BM.L
    local name = math.floor(L.f * 7.5)
    local cw = math.floor((w - name) / 24)
    local rh = L.f + 9
    return name, cw, rh, math.max(1, math.floor((h - L.s - 6) / rh))
end
local function cell(x, y)
    local name, cw, rh, n = grid(BM.ownAt[3], BM.ownAt[4])
    local r, c = math.floor((y - BM.L.s - 6) / rh) + 1, math.floor((x - name) / cw)
    if y < BM.L.s + 6 or r > n then return nil end
    return r + Home.first, c
end
local function at(r) return BM.living()[r] end
function tab.press(x, y)
    local r, c = cell(x, y)
    if r == nil or at(r) == nil then return end
    if c < 0 then return Zone.setHours(at(r), 0, 23, Home.brush) end
    if c <= 23 then Home.drag = { rec = at(r), from = c, last = nil } end
end
function tab.release() Home.drag = nil end
function tab.wheel(by) Home.first = math.max(0, math.min(math.max(0, #BM.living() - 1), Home.first + by)) end
function tab.padMove(dx, dy)
    Home.col = HN.mod(Home.col + dx, 24)
    Home.row = math.max(1, math.min(math.max(1, #BM.living()), Home.row + dy))
    local _, _, _, n = grid(BM.ownAt[3], BM.ownAt[4])
    if Home.row <= Home.first then Home.first = Home.row - 1 elseif Home.row > Home.first + n then Home.first = Home.row - n end
end
function tab.padA() if at(Home.row) ~= nil then Zone.setHours(at(Home.row), Home.col, Home.col, Home.brush) end end
tab.paint = function(ui, x, y, w, h, over)
    local S, L = BM.S, BM.L
    local people = BM.living()
    BM.none = #people == 0 and T("none_people") or nil
    if #people == 0 then return end
    local name, cw, rh, n = grid(w, h)
    local top = L.s + 6
    local now = math.floor(HN.hourOfDay())
    local mx, my = ui:getMouseX() - x, ui:getMouseY() - y
    local hr, hc = nil, nil
    if over then hr, hc = cell(mx, my) end
    local d = Home.drag
    if d ~= nil and d.from ~= nil then
        local c = math.max(0, math.min(23, math.floor((mx - name) / cw)))
        if c ~= d.last then d.last = c Zone.setHours(d.rec, d.from, c, Home.brush) end
    end
    for i = 0, 23 do
        local v = tostring(i)
        if HN.mod(i, 2) == 0 or cw > L.s * 2 then Style.text(ui, S, i == now and S.text or S.dim, v, x + name + i * cw + math.floor((cw - BM.width(v, BM.SMALL)) / 2), y, BM.SMALL) end
    end
    local pad = HN.Pad ~= nil and HN.Pad.on()
    for i = 1, math.min(n, #people - Home.first) do
        local r = people[i + Home.first]
        local ry, s = y + top + (i - 1) * rh, r.hours or string.rep("a", 24)
        local hot = hr == i + Home.first
        ui:drawRect(x, ry, name - 6, rh - 3, hot and hc ~= nil and hc < 0 and 0.18 or 0.06, S.line[1], S.line[2], S.line[3])
        Style.text(ui, S, S.text, BM.cut(HN.Talk.nameFor(r, BM.me()), BM.SMALL, name - 20), x + 7, ry + math.floor((rh - 3 - L.s) / 2), BM.SMALL)
        for c = 0, 23 do
            local k = Home.COLOUR[string.sub(s, c + 1, c + 1)] or Home.COLOUR.a
            local cx = x + name + c * cw
            ui:drawRect(cx, ry, cw - 2, rh - 3, 0.85, k[1] * 0.8, k[2] * 0.8, k[3] * 0.8)
            if hot and hc == c or pad and Home.row == i + Home.first and Home.col == c then ui:drawRectBorder(cx - 1, ry - 1, cw, rh - 1, 1, S.line[1], S.line[2], S.line[3]) end
        end
    end
    ui:drawRect(x + name + now * cw - 1, y + top - 3, cw, 2, 1, S.rowHot[1], S.rowHot[2], S.rowHot[3])
end

function Home.where()
    local p = BM.me()
    if p == nil or not RT.active or Store.houseCount("base") == 0 then return end
    for _, id in ipairs(Base.of(BM.key())) do
        local back, n = Base.whereYou(id, p:getX(), p:getY(), Places.now())
        if back then
            p:setHaloNote(HN.Pad ~= nil and HN.Pad.on() and T("pad_home_again", math.floor(n)) or T("home_again", math.floor(n), HN.Options.keyName(HN.Options.baseKey())), 235, 229, 210, 500)
            if HN.proof ~= nil then HN.proof("home again, told what happened", { x = p:getX(), y = p:getY(), z = p:getZ() }, math.floor(n) .. " things") end
        end
    end
end
Events.EveryTenMinutes.Add(function() HN.tryOnce("basehome.where", Home.where) end)

Home.WHY = { watch = true, build = true, sort = true, clear = true, chop = true, gear = true, trek = true, farm = true, company = true, cook = true, draw = true, boilfire = true, gen = true, genfetch = true, genset = true }
function Home.why(rec, st)
    local g = st.goal
    if RT.bodies[rec.id] == nil or g == nil or st.asleep then return nil end
    if g.name == "stock" then
        local _, word = HN.Stock.short(rec)
        for k, w in pairs(HN.Stock.WORDS) do if w == word then return T("why_stock", T("why_lack_" .. k)) end end
        return nil
    end
    if g.name == "watch" then for _, q in ipairs(Watch.posts(BM.base)) do if q.by == rec.id then return T("why_watch_own") end end end
    return Home.WHY[g.name] and T("why_" .. g.name) or nil
end

local lacks, lacksAt, lacksOf, full, stray, pile, pileAt = {}, nil, nil, {}, 0, nil, nil
BM.alerts[#BM.alerts + 1] = function(b, id, add)
    local now = getTimestampMs()
    if lacksAt == nil or lacksOf ~= id or now - lacksAt > 3000 then
        lacks, lacksAt, lacksOf = {}, now, id
        full, stray = Zone.stuck(b)
        pile, pileAt = nil, nil
        if HN.Pyre ~= nil then pile, pileAt = HN.Pyre.waits(b) end
        for _, r in ipairs(BM.living()) do
            if RT.bodies[r.id] ~= nil and r.party == nil then
                local h = HN.Stock.have(r)
                for i = 1, #Zone.FETCHES do local k = Zone.FETCHES[i] if not lacks[k] and Zone.lacks(r, b, k, h) then lacks[k] = true end end
            end
        end
    end
    for i = 1, #Zone.FETCHES do if lacks[Zone.FETCHES[i]] then add(T("warn_lack_" .. Zone.FETCHES[i]), nil, nil, "lack") end end
    if full[1] ~= nil then add(T("warn_full", T("zone_" .. (full[1].s or "store"))), full, nil, "full") end
    if pile ~= nil then add(T("warn_pyre_" .. pile), { { x = pileAt.x, y = pileAt.y, z = 0 } }, nil, "pyre_" .. pile) end
    if stray > 0 then add(T("warn_stray", math.floor(stray)), nil, nil, "stray") end
end

table.insert(BM.order, 1, "home")
for i, k in ipairs(BM.order) do if k == "people" then table.insert(BM.order, i + 1, "hours") break end end

return Home
