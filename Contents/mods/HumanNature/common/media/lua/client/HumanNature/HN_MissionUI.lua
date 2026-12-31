require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_Options"
require "HumanNature/HN_TalkUI"
require "HumanNature/HN_MapMarks"
require "ISUI/ISPanel"

local HN = HumanNature
local RT, Marks, Send, Route, MM, Store = HN.RT, HN.Marks, HN.Send, HN.Route, HN.MapMarks, HN.Store

local UI = {}
HN.MissionUI = UI

UI.KEY = Keyboard.KEY_APOSTROPHE or 40
UI.WIDE = 31
UI.MOST_W = 0.42
UI.LOOK_MS, UI.WAY_MS = 500, 100
UI.IDEAS = 4
UI.PATH = "media/ui/HumanNature/"
UI.open, UI.view = false, "list"

local FONT, HEAD, BIG = UIFont.Small, UIFont.Medium, UIFont.Large or UIFont.Medium
local C = { back = { .172, .134, .110 }, card = { .250, .200, .166 }, hot = { .352, .282, .234 }, lit = { .452, .368, .302 }, btn = { .348, .282, .234 }, dark = { .118, .090, .074 },
    cream = { .968, .930, .862 }, dim = { .780, .702, .610 }, ink = { .150, .110, .086 }, ember = { .930, .520, .220 }, good = { .620, .740, .450 }, bad = { .910, .480, .340 }, warn = { 1, .72, .42 } }
UI.C = C
local floor, max, min = math.floor, math.max, math.min
local function T(k, ...) return getText("IGUI_HNM_" .. k, ...) end
local function you() return getSpecificPlayer(0) end

local keyOption = nil
HN.tryOnce("missionui.option", function()
    local page = PZAPI.ModOptions:getOptions("HumanNature")
    if page ~= nil then keyOption = page:addKeyBind("missions", "IGUI_HNM_opt", UI.KEY, "IGUI_HNM_opt_tip") end
end)
function UI.key()
    local v = keyOption ~= nil and keyOption:getValue() or nil
    return v or UI.KEY
end

local new = { k = "scavenge", focus = nil, how = "pass", x = nil, y = nil, size = 2, gone = 3, who = {}, lead = false, said = nil }
UI.new = new
local texs = {}
local function tex(n)
    if texs[n] == nil then texs[n] = getTexture(UI.PATH .. n .. ".png") or false end
    return texs[n] or nil
end
local ICON = { scout = "ahead", scavenge = "base_stores", search = "search", food = "base_food", meds = "base_meds", arms = "base_arms", tools = "base_tools", mats = "base_mats", clothes = "base_clothes", any = "base_stores" }

local Win = ISPanel:derive("HNMissionPanel")
UI.Win = Win
function Win:new()
    local o = ISPanel.new(self, 0, 0, 400, 300)
    o.background = false
    o.items, o.hits, o.top = {}, {}, 0
    o:setWantKeyEvents(true)
    return o
end

local B = {}
local function begin(win, w, f)
    B.items, B.hits, B.f, B.w, B.x, B.y, B.fixed, B.win = {}, {}, f, w, floor(f * 1.4), floor(f * 0.9), false, win
end
local function add(q) q.fixed = B.fixed B.items[#B.items + 1] = q return q end
local function width(t, font) return getTextManager():MeasureStringX(font or FONT, t) end
local function text(t, x, y, c, font) add({ t = t, x = x, y = y, h = B.f * 2, c = c or C.cream, font = font or FONT }) end
local function box(x, y, w, h, c, r, a) return add({ box = true, x = x, y = y, w = w, h = h, c = c, r = min(r or 6, floor(h / 2)), a = a or 1 }) end
local function pic(n, x, y, s, c) add({ pic = n, x = x, y = y, w = s, h = s, c = c or C.cream }) end
local function hit(id, x, y, w, h, arg) B.hits[#B.hits + 1] = { id = id, arg = arg, x = x, y = y, w = w, h = h, fixed = B.fixed } end
local function lines(t, x, w, c)
    for _, l in ipairs(HN.TalkUI.wrap(t, FONT, w)) do text(l, x, B.y, c) B.y = B.y + B.f + 2 end
end
local function button(id, t, x, y, w, arg, o)
    o = o or {}
    o.c = o.c or B.lit and C.lit or nil
    local h = o.h or floor(B.f * 1.9)
    w = w or width(t) + floor(B.f * 1.6)
    box(x, y, w, h, o.c or C.btn, 7, o.off and 0.45 or 1)
    text(t, x + floor((w - width(t, o.font)) / 2), y + floor((h - (o.font == HEAD and B.fh or B.f)) / 2), o.off and C.dim or o.tc, o.font)
    if not o.off then hit(id, x, y, w, h, arg) end
    return x + w + 6
end
local function pill(id, t, x, arg, on, icon)
    local f, h = B.f, floor(B.f * 1.8)
    local w = width(t) + floor(f * 1.7) + (icon ~= nil and f + 6 or 0)
    if x + w > B.w - B.x + 2 and x > B.x then x = B.x B.y = B.y + h + 5 end
    box(x, B.y, w, h, on and C.cream or C.btn, h)
    local tx = x + floor(f * 0.85)
    if icon ~= nil then pic(icon, tx - 3, B.y + floor((h - f - 2) / 2), f + 2, on and C.ink or C.cream) tx = tx + f + 6 end
    text(t, tx, B.y + floor((h - f) / 2), on and C.ink or C.cream)
    hit(id, x, B.y, w, h, arg)
    return x + w + 6
end
local function label(t, right) text(t, B.x, B.y, C.cream, HEAD) if right ~= nil then text(right, B.x + width(t, HEAD) + 10, B.y + B.fh - B.f - 1, C.dim) end B.y = B.y + B.fh + 5 end

local function gone(mins)
    if mins < 1440 then return T("half") end
    local d = floor(mins / 1440 + 0.5)
    return d == 1 and T("day_one") or T("day_n", tostring(d))
end
local NO = { asleep = true, hurt = true, follows = true, held = true, home = true, away = true, busy = true }
local function whyNot(no) return T("no_" .. (NO[no or ""] and no or "busy")) end
local SAY = { long = true, tired = true, hungry = true, hurt = true, scared = true, trust = true }
local HEARD = { hush = true, hurt = true, odd = true, already = true, coming = true, full = true, hungry = true, longer = true, onway = true, looking = true, haul = true, some = true, little = true }

function UI.words(ans, p, o, kind)
    local n = ans.need
    if ans.a == "need" or ans.a == "yes" and n ~= nil then
        local w = n.food ~= nil and n.weapon and "both" or n.food ~= nil and "food" or "weapon"
        return T((ans.a == "yes" and "but_" or "need_") .. w, gone(o.gone))
    end
    if ans.a == "yes" then return T("yes_" .. o.k) end
    if ans.a == "you" then return T("with_you") end
    if ans.a == "mate" then return T("with_mate", tostring(Store.get(ans.mate).first)) end
    return T("say_" .. (SAY[ans.why] and ans.why or "trust"))
end

function UI.ideas(p, key, now)
    local l, out = Marks.of(key), {}
    for i = 1, #l do
        local m = l[i]
        local b = Marks.belief(m, now)
        local k = nil
        if not m.f then
            local still = false
            for j = 1, m.rd ~= nil and #m.rd or 0 do if m.rd[j] == "still" then still = true end end
            if (m.k == "food" or still) and b >= Marks.CHECK then k = "scavenge"
            elseif m.k == "lives" and m.wn == nil then k = "scout"
            elseif m.k == "place" and m.lk == 1 or m.k ~= "bare" and Marks.stale(m, now) then k = "scout" end
        end
        if k ~= nil then out[#out + 1] = { m = m, k = k, v = b - math.sqrt(HN.dist2(m.x, m.y, p:getX(), p:getY())) / 1500 } end
    end
    table.sort(out, function(a, b) if a.v ~= b.v then return a.v > b.v end return a.m.id < b.m.id end)
    return out
end

local function pageList(p, key, now)
    local f, x, w = B.f, B.x, B.w - B.x * 2
    local out, o = Send.waiting(key), Send.mine(key)
    label(T("out_now"))
    if #out == 0 and o == nil then lines(T("nobody_out"), x, w, C.dim) end
    local noCall = #out > 0 and (HN.tryOnce("missionui.call", Send.noCall)) or nil
    local lead = {}
    for i = 1, #out do
        local a = out[i]
        local late = Send.late(a, now)
        local y0, card = B.y, box(x, B.y, w, 10, late and C.hot or C.card, 8)
        B.lit = late
        if late then add({ box = true, x = x, y = y0 + 8, w = 4, h = f * 3, c = C.ember, r = 1, a = 1 }) end
        box(x + 12, y0 + 10, f * 2, f * 2, C.dark, f * 2)
        pic(ICON[a.focus or a.k] or "base_stores", x + 12 + floor(f * 0.45), y0 + 10 + floor(f * 0.45), floor(f * 1.1), C.warn)
        local tx = x + f * 2 + 24
        local tw = w - (tx - x) - 10
        B.y = y0 + 9
        text(Send.names(a.who), tx, B.y, C.cream, HEAD)
        B.y = B.y + B.fh + 1
        lines(T(a.focus ~= nil and "out_focus" or a.how == "close" and "out_close" or "out_" .. a.k, a.focus ~= nil and T("after_" .. a.focus) or HN.Where.spot(a.x, a.y), HN.Where.spot(a.x, a.y)), tx, tw, C.dim)
        lines(late and T("late", MM.clock(a.due, now)) or T("due", MM.clock(a.due, now)), tx, tw, late and C.bad or C.dim)
        if a.calling then lines(T("calling"), tx, tw, C.warn)
        elseif a.quiet ~= nil then lines(T("quiet"), tx, tw, C.warn)
        elseif a.last ~= nil then
            if a.last.by ~= nil then lines(T("heard_by", a.last.by, MM.when(a.last.at, now)), tx, tw, C.cream)
            elseif HEARD[a.last.say or ""] then lines(T("last_" .. a.last.say, MM.clock(a.last.at, now)), tx, tw, C.cream) end
        end
        B.y = B.y + 4
        local bx = tx
        if noCall == nil and not a.calling then
            for _, c in ipairs({ "check", "home", "longer" }) do
                local t = T("call_" .. c)
                if bx + width(t) + f * 1.6 > x + w then bx = tx B.y = B.y + floor(f * 1.9) + 5 end
                bx = button("call", t, bx, B.y, nil, { a.id, c })
            end
            B.y = B.y + floor(f * 1.9) + 6
        end
        if late then
            local mine = o ~= nil and o.mid == a.id
            bx = button(mine and "quit" or "find", T(mine and "quit" or "find"), tx, B.y, nil, a.id, { c = C.ember, tc = C.ink })
            button("forget", T("forget"), bx, B.y, nil, a.id)
            B.y = B.y + floor(f * 1.9) + 6
        end
        B.lit = nil
        card.h = B.y - y0 + 4
        hit("row", x, y0, w, card.h, a.id)
        B.y = y0 + card.h + 8
        if late or UI.over == a.id then lead[#lead + 1] = a end
    end
    if #out > 0 and noCall ~= nil then lines(T("nocall_" .. (noCall == "off" and "off" or noCall == "muted" and "muted" or "none")), x, w, C.dim) end
    if o ~= nil and o.k ~= "search" then
        local y0, card = B.y, box(x, B.y, w, 10, C.card, 8)
        B.y = y0 + 9
        lines(T(o.there ~= nil and "own_now" or "own_way", HN.Where.spot(o.x, o.y)), x + 14, w - 28, C.cream)
        B.y = B.y + 4
        button("quit", T("quit"), x + 14, B.y)
        B.y = B.y + floor(f * 1.9) + 8
        card.h = B.y - y0
        B.y = B.y + 8
    end
    B.y = B.y + floor(f * 0.6)
    label(T("worth"), T("worth_sub"))
    local ideas = UI.ideas(p, key, now)
    if #ideas == 0 then lines(T("worth_none"), x, w, C.dim) end
    for i = 1, min(UI.IDEAS, #ideas) do
        local m, y0 = ideas[i].m, B.y
        local card = box(x, y0, w, 10, C.card, 8)
        local t = T("plan_it")
        local bw = width(t) + floor(f * 1.6)
        add({ mark = MM.icon(m), x = x + 10, y = y0 + 8, w = f * 2, h = f * 2, a = 1, box2 = true })
        local tx = x + f * 2 + 24
        B.y = y0 + 8
        text(MM.title(m), tx, B.y, C.cream, HEAD)
        B.y = B.y + B.fh + 1
        lines(HN.Where.spot(m.x, m.y), tx, w - (tx - x) - bw - 18, C.cream)
        lines(Marks.stale(m, now) and T("check_again", MM.when(m.at, now)) or m.lk == 1 and T("only_passed", MM.when(m.at, now)) or m.by == nil and T("you_saw", MM.when(m.at, now)) or T("told", m.by, MM.when(m.at, now)), tx, w - (tx - x) - bw - 18, C.dim)
        card.h = B.y - y0 + 6
        button("idea", t, x + w - bw - 8, y0 + floor((card.h - f * 1.9) / 2), bw, { ideas[i].k, m.x, m.y, m.k == "food" and ideas[i].k == "scavenge" and "food" or nil })
        B.y = y0 + card.h + 7
    end
    local ways = {}
    for i = 1, #out do
        local a = out[i]
        local show = Send.late(a, now) or UI.over == a.id
        ways[#ways + 1] = { path = show and a.path or nil, red = Send.late(a, now), area = { x = a.x, y = a.y, r = a.r or 40, pic = Send.late(a, now) and "a_far" or "a_out" } }
    end
    MM.ways, MM.place, MM.asking = ways, nil, false
end

function UI.plan(p)
    local o = { k = new.k, x = new.x, y = new.y, how = new.how, r = new.k == "scout" and new.how == "close" and Send.CLOSE or Send.SIZES[new.size], focus = new.k == "scavenge" and new.focus or nil, gone = Send.GONE[new.gone] }
    if new.x == nil then return o end
    local w = Route.want(p:getX(), p:getY(), new.x, new.y)
    o.way = w.done and w or nil
    if w.done then
        local slow, v = nil, nil
        for id in pairs(new.who) do
            local r = Store.get(id)
            local s = r ~= nil and Route.speed(r) or nil
            if s ~= nil and (v == nil or s < v) then slow, v = r, s end
        end
        o.sum = Route.sum(w, slow, new.k, o.gone, HN.Places.now())
    end
    return o
end
local function hours(mins)
    local h = floor(mins / 60 + 0.5)
    if h < 1 then return T("hour_less") end
    if h == 1 then return T("hour_one") end
    if h < 36 then return T("hour_n", tostring(h)) end
    return T("day_n", tostring(floor(h / 24 + 0.5)))
end

local function pagePlan(p, key, now)
    local f, x, w = B.f, B.x, B.w - B.x * 2
    local ph = floor(f * 1.8)
    local a = x
    for i = 1, #Send.KINDS do a = pill("kind", T("kind_" .. Send.KINDS[i]), a, Send.KINDS[i], new.k == Send.KINDS[i], ICON[Send.KINDS[i]]) end
    B.y = B.y + ph + floor(f * 0.8)
    if new.k == "scavenge" then
        label(T("first"))
        a = x
        for i = 1, #Send.FOCUS do local k = Send.FOCUS[i] a = pill("focus", T("focus_" .. k), a, k, new.focus == k, ICON[k]) end
        pill("focus", T("focus_any"), a, "any", new.focus == nil, ICON.any)
        B.y = B.y + ph + 4
        lines(T("first_tip"), x, w, C.dim)
        B.y = B.y + floor(f * 0.6)
    end
    if new.k == "scout" then
        label(T("how"))
        a = pill("how", T("how_pass"), x, "pass", new.how == "pass", "ahead")
        pill("how", T("how_close"), a, "close", new.how == "close", "search")
        B.y = B.y + ph + 4
        lines(T("tip_" .. new.how), x, w, C.dim)
        B.y = B.y + floor(f * 0.6)
    end
    label(T("where"))
    if new.x == nil then lines(T("where_tip"), x, w, C.warn) else lines(HN.Where.spot(new.x, new.y), x, w, C.cream) end
    B.y = B.y + 2
    if new.k == "scout" and new.how == "close" then B.y = B.y + floor(f * 0.5)
    else
        a = x
        for i = 1, 3 do a = pill("size", T("size_" .. i), a, i, new.size == i) end
        B.y = B.y + ph + floor(f * 0.7)
    end
    label(T("gone"))
    a = x
    for i = 1, #Send.GONE do a = pill("gone", gone(Send.GONE[i]), a, i, new.gone == i) end
    B.y = B.y + ph + 4
    local o = UI.plan(p)
    if new.x ~= nil then
        if o.sum == nil then lines(T("way_wait"), x, w, C.dim)
        elseif o.sum.there then lines(T("way_ok", hours(o.sum.mins), hours(o.sum.stay)), x, w, C.good)
        else lines(T("way_far"), x, w, C.bad) end
    end
    B.y = B.y + floor(f * 0.6)

    label(T("who"))
    a = pill("lead", T("lead"), x, nil, new.lead, "base_go")
    B.y = B.y + ph + 6
    local l, can = Send.people(p, new.k), {}
    for i = 1, #l do if l[i].no == nil then can[#can + 1] = l[i].r.id can[l[i].r.id] = true end end
    local ids = {}
    for id in pairs(new.who) do if can[id] then ids[#ids + 1] = id else new.who[id] = nil end end
    table.sort(ids)
    local ready = new.x ~= nil and (#ids > 0 or new.lead)
    for i = 1, #l do
        local r, no = l[i].r, l[i].no
        local on = new.who[r.id] == true
        local ans = nil
        if no == nil and new.x ~= nil and not new.lead then ans = Send.answer(r, key, o, on and ids or #ids < Send.MOST and ids or { r.id }, can) end
        if on and ans ~= nil and ans.a ~= "yes" then ready = false end
        local y0, card = B.y, box(x, B.y, w, 10, on and C.hot or C.card, 8)
        if on then add({ box = true, x = x, y = y0 + 8, w = 4, h = f * 2, c = C.ember, r = 1, a = 1 }) end
        local sw, sh = f * 2, f + 2
        box(x + 12, y0 + 12, sw, sh, on and C.good or C.dark, sh)
        box(on and x + 12 + sw - sh + 2 or x + 14, y0 + 14, sh - 4, sh - 4, no and C.btn or C.cream, sh)
        local tx = x + sw + 26
        text(HN.Talk.nameFor(r, p), tx, y0 + 8, no and C.dim or C.cream, HEAD)
        B.y = y0 + 8 + B.fh + 1
        if no ~= nil then lines(whyNot(no), tx, w - (tx - x) - 10, C.dim)
        elseif new.lead then lines(T(on and "comes" or "stays"), tx, w - (tx - x) - 10, C.dim)
        elseif ans ~= nil then lines('"' .. UI.words(ans, p, o) .. '"', tx, w - (tx - x) - 10, ans.a == "no" and C.bad or C.cream) end
        if on and ans ~= nil then
            local bx = tx
            local n = ans.need
            B.lit = true
            if n ~= nil and n.food ~= nil then bx = button("give", T("give_food"), bx, B.y + 3, nil, { r.id, "food" }) end
            if n ~= nil and n.weapon then bx = button("give", T("give_weapon"), bx, B.y + 3, nil, { r.id, "safety" }) end
            if ans.a == "you" then bx = button("lead", T("come_along"), bx, B.y + 3) end
            if ans.a == "mate" and #ids < Send.MOST then bx = button("who", T("ask_too", tostring(Store.get(ans.mate).first)), bx, B.y + 3, nil, ans.mate) end
            if bx > tx then B.y = B.y + floor(f * 1.9) + 6 end
            B.lit = nil
        end
        card.h = B.y - y0 + 6
        if no == nil then table.insert(B.hits, 1, { id = "who", arg = r.id, x = x, y = y0, w = w, h = card.h }) end
        B.y = y0 + card.h + 6
    end
    if #l == 0 then lines(T("nobody"), x, w, C.dim) end
    if new.said ~= nil then B.y = B.y + 4 lines(new.said, x, w, C.warn) end
    if not new.lead and #ids > 0 then
        local has = false
        for i = 1, #ids do if HN.Radio.set(Store.get(ids[i])) ~= nil then has = true end end
        B.y = B.y + 4
        pic("base_radio", x, B.y, f + 2, has and C.good or C.warn)
        lines(T(has and "radio_yes" or "radio_no"), x + f + 10, w - f - 10, has and C.dim or C.warn)
    end

    local way = Route.want(p:getX(), p:getY(), new.x or 0, new.y or 0)
    if new.x == nil then MM.ways = {}
    else
        local s = o.sum
        local q = { path = way.path, gx = new.x, gy = new.y, area = { x = new.x, y = new.y, r = o.r, pic = s ~= nil and not s.there and "a_far" or "a_plan" } }
        if s ~= nil and s.there then q.tag = { T("gps", hours(s.mins)), T("gps_there", MM.clock(s.eta, now)) }
        elseif s ~= nil then
            q.tx, q.ty, q.gx, q.gy = s.tx, s.ty, s.tx, s.ty
            q.turn = 0
            local px, py = way.path[1], way.path[2]
            for i = 3, s.ti * 2 - 1, 2 do q.turn = q.turn + math.sqrt(HN.dist2(px, py, way.path[i], way.path[i + 1])) px, py = way.path[i], way.path[i + 1] end
            q.turn = q.turn + math.sqrt(HN.dist2(px, py, s.tx, s.ty))
            q.tag = { T("turn_here"), T("turn_why", MM.clock(s.turn, now)) }
        end
        MM.ways = { q }
    end
    MM.place, MM.asking = UI.placed, new.x == nil
    return o, ids, ready
end

function Win:fill()
    local p = you()
    if p == nil then return end
    local tm, now, key = getTextManager(), HN.Places.now(), HN.Grudge.key(p)
    local core = getCore()
    local f = tm:getFontHeight(FONT)
    local sw, sh = core:getScreenWidth(), core:getScreenHeight()
    local w = floor(max(min(300, sw), min(f * UI.WIDE, sw * UI.MOST_W)))
    begin(self, w, f)
    B.fh = tm:getFontHeight(HEAD)
    local big = tm:getFontHeight(BIG)
    self:setWidth(w) self:setHeight(sh - 24) self:setX(sw - w - 12) self:setY(12)
    B.fixed = true
    text(T(UI.view == "plan" and "new" or "title"), B.x, B.y, C.cream, BIG)
    text("x", w - B.x - 6, B.y, C.dim, HEAD)
    hit("close", w - B.x - 20, B.y - 4, 40, big + 8)
    self.headH = B.y + big + floor(f * 0.7)
    self.footH = floor(f * 1.9) + 28
    B.fixed = false
    B.y = self.headH
    local o, ids, ready = nil, nil, nil
    if UI.view == "plan" then o, ids, ready = pagePlan(p, key, now) else pageList(p, key, now) end
    self.all = B.y
    B.fixed = true
    local fy = self:getHeight() - self.footH + 10
    local cw = floor((w - B.x * 2) * 0.26)
    button(UI.view == "plan" and "back" or "close", T(UI.view == "plan" and "back" or "close"), B.x, fy, cw)
    local t = nil
    if UI.view ~= "plan" then t = T("new")
    elseif new.lead then t = T(#ids > 0 and "go_with" or "go")
    elseif #ids == 0 then t = T("send_who")
    else
        local names = {}
        for i = 1, #ids do names[i] = tostring(Store.get(ids[i]).first) end
        t = T(o.sum ~= nil and not o.sum.there and "send_far" or "send", Send.names(names))
    end
    button(UI.view == "plan" and "send" or "new", t, B.x + cw + 8, fy, w - B.x * 2 - cw - 8, nil, { c = C.ember, tc = C.ink, font = HEAD, off = UI.view == "plan" and not ready })
    self.items, self.hits, self.f = B.items, B.hits, f
    self.last = max(0, self.all - (self:getHeight() - self.footH))
    self.top = max(0, min(self.top, self.last))
end

local CN = { "map/c_tl", "map/c_tr", "map/c_bl", "map/c_br" }
local function round(ui, x, y, w, h, r, c, a)
    if r < 2 or tex(CN[1]) == nil then ui:drawRect(x, y, w, h, a, c[1], c[2], c[3]) return end
    ui:drawRect(x + r, y, w - r * 2, h, a, c[1], c[2], c[3])
    ui:drawRect(x, y + r, r, h - r * 2, a, c[1], c[2], c[3])
    ui:drawRect(x + w - r, y + r, r, h - r * 2, a, c[1], c[2], c[3])
    ui:drawTextureScaled(tex(CN[1]), x, y, r, r, a, c[1], c[2], c[3])
    ui:drawTextureScaled(tex(CN[2]), x + w - r, y, r, r, a, c[1], c[2], c[3])
    ui:drawTextureScaled(tex(CN[3]), x, y + h - r, r, r, a, c[1], c[2], c[3])
    ui:drawTextureScaled(tex(CN[4]), x + w - r, y + h - r, r, r, a, c[1], c[2], c[3])
end
function Win:draw()
    local W, H = self:getWidth(), self:getHeight()
    round(self, 0, 0, W, H, 12, C.back, 0.97)
    local from, to = self.headH, H - self.footH
    local mx, my = self:getMouseX(), self:getMouseY()
    local at = self:under(mx, my)
    for i = 1, #self.items do
        local q = self.items[i]
        local y = q.fixed and q.y or q.y - self.top
        if q.fixed or y >= from - 2 and y + (q.box and min(q.h, self.f * 2) or q.t and self.f or q.h) <= to + 2 then
            if q.box then round(self, q.x, y, q.w, q.fixed and q.h or min(q.h, to + 2 - y), q.r, q.c, q.a)
            elseif q.t ~= nil then self:drawText(q.t, q.x, y, q.c[1], q.c[2], q.c[3], 1, q.font)
            elseif q.mark ~= nil then
                local t = tex("map/" .. q.mark)
                if t ~= nil then self:drawTextureScaled(t, q.x, y, q.w, q.h, 1, 1, 1, 1) end
            else
                local t = tex(q.pic)
                if t ~= nil then self:drawTextureScaled(t, q.x, y, q.w, q.h, 1, q.c[1], q.c[2], q.c[3]) end
            end
        end
    end
    local h = self.pad ~= nil and self.hits[self.pad] or at
    if h ~= nil and h.id ~= "row" then self:drawRectBorder(h.x, h.fixed and h.y or h.y - self.top, h.w, h.h, 0.9, C.ember[1], C.ember[2], C.ember[3]) end
    if self.last > 0 then
        local len = to - from
        self:drawRect(W - 6, from + floor(len * self.top / self.all), 3, floor(len * len / self.all), 0.7, C.dim[1], C.dim[2], C.dim[3])
    end
end

local function sum(p)
    local now, key = HN.Places.now(), HN.Grudge.key(p)
    local s = UI.view .. "|" .. Marks.rev .. "|" .. floor(now / 15) .. "|" .. getCore():getScreenWidth() .. "x" .. getCore():getScreenHeight() .. "|" .. getTextManager():getFontHeight(FONT) .. "|" .. tostring(UI.over)
    for _, a in ipairs(Send.waiting(key)) do s = s .. "|" .. a.id .. tostring(Send.late(a, now)) .. tostring(a.calling) .. tostring(a.quiet) end
    if UI.view == "plan" then
        for _, q in ipairs(Send.people(p, new.k)) do s = s .. "|" .. q.r.id .. tostring(q.no) .. HN.Carry.version(q.r) end
    else s = s .. "|" .. tostring(Send.noCall()) end
    return s
end
function Win:watch()
    local ms = getTimestampMs()
    local p = you()
    if p == nil or p:isDead() or ISWorldMap_instance == nil or not ISWorldMap_instance:isVisible() then return UI.close() end
    if UI.view == "plan" and new.x ~= nil and not Route.want(p:getX(), p:getY(), new.x, new.y).done and (self.wayAt == nil or ms >= self.wayAt or self.wayAt - ms > UI.WAY_MS) then
        self.wayAt = ms + UI.WAY_MS
        if Route.step() then self.sum = nil self.lookAt = nil end
    end
    if self.lookAt ~= nil and ms < self.lookAt and self.lookAt - ms <= UI.LOOK_MS then return end
    self.lookAt = ms + UI.LOOK_MS
    local s = sum(p)
    if s ~= self.sum then self.sum = s self:fill() end
end
function Win:prerender()
    if HN.disabled["missionui.draw"] or HN.disabled["missionui.watch"] then return UI.close() end
    HN.tryOnce("missionui.watch", Win.watch, self)
    if UI.open then HN.tryOnce("missionui.draw", Win.draw, self) end
end
function Win:render() end
local function refresh() if UI.win ~= nil then UI.win.sum, UI.win.lookAt = nil, nil end end
UI.refresh = refresh

function UI.placed(x, y)
    if UI.view ~= "plan" then return end
    new.x, new.y, new.said = x, y, nil
    refresh()
end
function UI.gift(p, id, kind)
    local rec, best, bv = Store.get(id), nil, 0
    if rec == nil then return nil end
    local st, l = RT.walkState(id), p:getInventory():getItems()
    for i = 0, l:size() - 1 do
        local it = l:get(i)
        if not p:isEquipped(it) and instanceof(it, kind == "food" and "Food" or "HandWeapon") then
            local ok, _, need = HN.Give.offer(rec, st, HN.Carry.read(it), it)
            if ok and need > bv then best, bv = it, need end
        end
    end
    return best
end
function UI.give(id, kind)
    local p = you()
    local it = UI.gift(p, id, kind)
    if it == nil then new.said = T(kind == "food" and "give_nofood" or "give_noweapon") return end
    HN.Hands.give(p, id, it, refresh, refresh)
end
local WHY = { near = true, who = true, where = true }
function UI.send()
    local p = you()
    if p == nil or new.x == nil then return end
    local ids = {}
    for id in pairs(new.who) do ids[#ids + 1] = id end
    table.sort(ids)
    local o = UI.plan(p)
    new.said = nil
    if new.lead then Send.along(p, o, ids)
    else
        local r = Send.ask(p, o, ids)
        if not r.ok then
            new.said = r.says ~= nil and T("not_all") or WHY[r.why] and T("cant_" .. r.why) or T("cant_now", whyNot(r.why))
            return
        end
    end
    new.x, new.y, new.who, new.lead = nil, nil, {}, false
    UI.view = "list"
    if UI.win ~= nil then UI.win.top = 0 end
end
function UI.does(id, arg)
    if id == "close" then return UI.close() end
    local w = UI.win
    if id == "new" then UI.view, new.said, w.top = "plan", nil, 0
    elseif id == "back" then UI.view, w.top = "list", 0
    elseif id == "idea" then
        UI.view, w.top = "plan", 0
        new.k, new.x, new.y, new.focus, new.said = arg[1], arg[2], arg[3], arg[4], nil
        if arg[1] == "scout" then new.how = "close" end
    elseif id == "kind" then new.k, new.said = arg, nil
    elseif id == "how" then new.how = arg
    elseif id == "focus" then new.focus = arg ~= "any" and arg or nil
    elseif id == "size" then new.size = arg
    elseif id == "gone" then new.gone = arg
    elseif id == "lead" then new.lead = not new.lead
    elseif id == "who" then
        new.said = nil
        if new.who[arg] then new.who[arg] = nil
        else
            local n = 0
            for _ in pairs(new.who) do n = n + 1 end
            if n >= Send.MOST and not new.lead then new.who = {} end
            new.who[arg] = true
        end
    elseif id == "give" then UI.give(arg[1], arg[2])
    elseif id == "send" then UI.send()
    elseif id == "call" then Send.call(arg[1], arg[2])
    elseif id == "find" then Send.search(you(), arg)
    elseif id == "forget" then Send.forget(arg)
    elseif id == "quit" then Send.quit(HN.Grudge.key(you()))
    end
    refresh()
end
function Win:under(x, y)
    local from, to = self.headH or 0, self:getHeight() - (self.footH or 0)
    for i = #self.hits, 1, -1 do
        local q = self.hits[i]
        local qy = q.fixed and q.y or q.y - self.top
        if x >= q.x and x < q.x + q.w and y >= qy and y < qy + q.h and (q.fixed or y >= from and y < to) and q.id ~= "row" then return q, i end
    end
    return nil
end
function Win:row(x, y)
    for i = 1, #self.hits do
        local q = self.hits[i]
        if q.id == "row" and x >= q.x and x < q.x + q.w and y + self.top >= q.y and y + self.top < q.y + q.h then return q.arg end
    end
    return nil
end
function Win:onMouseDown(x, y)
    self.pad = nil
    self.down = self:under(x, y)
    return true
end
function Win:onMouseUp(x, y)
    local q = self:under(x, y)
    local d = self.down
    self.down = nil
    if q ~= nil and d ~= nil and q == d then HN.tryOnce("missionui.does", UI.does, q.id, q.arg) end
    return true
end
function Win:onMouseUpOutside() self.down = nil end
function Win:onMouseMove()
    local r = self:row(self:getMouseX(), self:getMouseY())
    if r ~= UI.over then UI.over = r self.lookAt = nil end
    return true
end
function Win:onMouseMoveOutside() if UI.over ~= nil then UI.over = nil self.lookAt = nil end end
function Win:onMouseWheel(del)
    self.top = max(0, min(self.last or 0, self.top + (del > 0 and 1 or -1) * (self.f or 16) * 3))
    return true
end
function Win:onRightMouseUp() return true end
function Win:onRightMouseDown() return true end
function Win:isKeyConsumed(key) return key == Keyboard.KEY_ESCAPE or key == UI.key() end
function Win:onKeyRelease(key)
    if key ~= Keyboard.KEY_ESCAPE and key ~= UI.key() then return end
    if UI.view == "plan" then return UI.does("back") end
    UI.close()
end
function Win:move(by)
    local n, i = #self.hits, self.pad or (by > 0 and 0 or 1)
    for _ = 1, n do
        i = i + by
        if i < 1 then i = n elseif i > n then i = 1 end
        local q = self.hits[i]
        if q.id ~= "row" then
            self.pad = i
            if not q.fixed then self.top = max(0, min(self.last, floor(q.y - self:getHeight() / 2))) end
            return
        end
    end
end
function Win:onJoypadDirUp() self:move(-1) end
function Win:onJoypadDirDown() self:move(1) end
function Win:onJoypadDown(button)
    if button == Joypad.BButton then return self:onKeyRelease(Keyboard.KEY_ESCAPE) end
    local q = button == Joypad.AButton and self.pad ~= nil and self.hits[self.pad] or nil
    if q ~= nil then HN.tryOnce("missionui.does", UI.does, q.id, q.arg) end
end

local function pad() return JoypadState ~= nil and JoypadState.players ~= nil and JoypadState.players[1] ~= nil end
function UI.show()
    if UI.open then return end
    local p = you()
    if p == nil or p:isDead() or not RT.active then return end
    if not MM.openMap() then return end
    UI.open = true
    local _, ok = HN.try("missionui.window", function()
        if UI.win == nil then
            UI.win = Win:new()
            UI.win:initialise()
        end
        local w = UI.win
        w.sum, w.lookAt, w.down, w.pad, w.top = nil, nil, nil, nil, 0
        w:addToUIManager()
        w:setVisible(true)
        w:fill()
        w:bringToTop()
        if pad() then
            UI.back, w.pad = getJoypadFocus(0), 1
            setJoypadFocus(0, w)
        end
    end)
    if not ok then UI.close() end
end
function UI.close()
    MM.ways, MM.place, MM.asking = {}, nil, false
    if not UI.open then return end
    UI.open, UI.over = false, nil
    local w = UI.win
    if w == nil then return end
    HN.tryOnce("missionui.away", function()
        w:setVisible(false)
        w:removeFromUIManager()
        if pad() and getJoypadFocus(0) == w then
            local back = UI.back
            if back ~= nil and (back == w or back:getIsVisible() ~= true) then back = nil end
            setJoypadFocus(0, back)
        end
        UI.back = nil
    end)
end
function UI.toggle() if UI.open then UI.close() else UI.show() end end
function UI.onKeyPressed(key)
    if key ~= UI.key() or not RT.active or UI.open then return end
    if MainScreen ~= nil and MainScreen.instance ~= nil and MainScreen.instance:isReallyVisible() then return end
    HN.tryOnce("missionui.show", UI.show)
end
Events.OnKeyPressed.Add(UI.onKeyPressed)
Events.OnGameStart.Add(function()
    UI.close()
    UI.win, UI.view = nil, "list"
    new.x, new.y, new.who, new.said, new.lead = nil, nil, {}, nil, false
    Route.forget()
end)

return UI
