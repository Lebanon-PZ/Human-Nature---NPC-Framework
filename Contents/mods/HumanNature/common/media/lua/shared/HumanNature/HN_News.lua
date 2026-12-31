local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Dice = require "HumanNature/HN_Dice"
local Places = require "HumanNature/HN_Places"
local Traits = require "HumanNature/HN_Traits"
local Bond = require "HumanNature/HN_Bond"
local Grudge = require "HumanNature/HN_Grudge"

local News = {}
HN.News = News

local DAY = 1440
News.ON = true
News.MOST = 14
News.TELL = 3
News.LEAST = 0.15
News.KEEP = 0.85
News.BEND = 0.12
News.DRIFT = 140
News.SAME = 64
News.WRONG = 3
News.kinds = {
    dead = { stale = nil, worth = 10, bend = "none" },
    thick = { stale = 3 * DAY, worth = 7, bend = "n", top = 3 },
    food = { stale = 4 * DAY, worth = 6, bend = "place" },
    bare = { stale = 20 * DAY, worth = 3, bend = "place" },
    seen = { stale = 2 * DAY, worth = 4, bend = "place" },
    lives = { stale = 15 * DAY, worth = 3, bend = "place" },
    left = { stale = 10 * DAY, worth = 5, bend = "place" },
    hurt = { stale = 3 * DAY, worth = 5, bend = "dead" },
    fight = { stale = 10 * DAY, worth = 5, bend = "none" },
}
News.learnHook = nil
News.rollHook = nil
News.count = { noted = 0, told = 0, bent = 0, wrong = 0 }

local floor, max, min, sqrt, abs = math.floor, math.max, math.min, math.sqrt, math.abs
local function now0() return Places.now() end
local function roll(rec, what)
    if News.rollHook ~= nil then return News.rollHook(rec, what) end
    return Dice.next01(rec, "news." .. what)
end

function News.of(rec) return rec.news or {} end

function News.belief(p, now)
    if p.f then return 0 end
    local kind = News.kinds[p.k]
    local stale = kind ~= nil and kind.stale or nil
    local sure = p.sure or 1
    if stale == nil then return sure end
    local age = max(0, (now or now0()) - (p.at or 0))
    return sure * 0.5 ^ (age / stale)
end
function News.worth(rec, p, now)
    local kind = News.kinds[p.k]
    local w = (kind ~= nil and kind.worth or 3) * News.belief(p, now)
    if p.who ~= nil and rec ~= nil and rec.gr ~= nil and rec.gr[p.who] ~= nil then w = w * 2 end
    return w
end

local function has(rec, o)
    local l = rec.news
    for i = 1, l ~= nil and #l or 0 do if l[i].o == o then return l[i], i end end
    return nil
end
local function same(a, b)
    if a.k ~= b.k then return false end
    if a.vic ~= nil or b.vic ~= nil then return a.vic == b.vic end
    if a.b ~= nil or b.b ~= nil then return a.b == b.b end
    if a.who ~= nil or b.who ~= nil then return a.who == b.who end
    return HN.dist2(a.x, a.y, b.x, b.y) <= News.SAME * News.SAME
end

local function learn(rec, p, now)
    rec.news = rec.news or {}
    local l = rec.news
    local q, qi = has(rec, p.o)
    if q ~= nil then
        if not q.f and (p.sure or 1) > (q.sure or 1) then
            p.f = nil
            l[qi] = p
            return p
        end
        return q
    end
    for i = #l, 1, -1 do
        if same(l[i], p) then
            if (l[i].at or 0) > (p.at or 0) and not l[i].f then return l[i] end
            table.remove(l, i)
        end
    end
    l[#l + 1] = p
    if #l > News.MOST then
        local worst, wi = nil, nil
        for i = 1, #l - 1 do
            local w = News.worth(rec, l[i], now)
            if worst == nil or w < worst then worst, wi = w, i end
        end
        table.remove(l, wi)
    end
    if p.k == "dead" and p.who ~= nil and HN.Folk ~= nil and HN.Folk.learns ~= nil then
        HN.tryOnce("news.folk", HN.Folk.learns, rec, p.who, p.wn, p.by == nil and p.near == true, nil)
    end
    if News.learnHook ~= nil then HN.tryOnce("news.learnHook", News.learnHook, rec, p) end
    return p
end

function News.note(rec, k, x, y, more)
    if not News.ON or rec == nil or x == nil then return nil end
    local now = now0()
    rec.newsN = (rec.newsN or 0) + 1
    local p = { o = tostring(rec.id) .. ":" .. rec.newsN, k = k, x = floor(x), y = floor(y), at = now, got = now, hops = 0, sure = 1 }
    for key, v in pairs(more or {}) do p[key] = v end
    News.count.noted = News.count.noted + 1
    return learn(rec, p, now)
end

function News.bend(p, teller)
    local kind = News.kinds[p.k] or {}
    local chance = News.BEND * (1 + (p.hops or 0) * 0.5) * (1.5 - Traits.personality(teller, "honesty") / 100)
    if roll(teller, "bend") >= chance then return false end
    local how = kind.bend or "place"
    if how == "n" and (p.n or 1) < (kind.top or 99) then
        p.n = (p.n or 1) + 1
    elseif how == "dead" then
        p.k, p.c = "dead", "of their wounds, they say"
    elseif how == "why" then
        if p.j == nil then return false end
        p.j = nil
    elseif how == "place" or how == "n" then
        local a, d = roll(teller, "way") * 6.2832, (0.4 + 0.6 * roll(teller, "far")) * News.DRIFT
        p.x, p.y = floor(p.x + math.cos(a) * d), floor(p.y + math.sin(a) * d)
    else
        return false
    end
    p.bent = (p.bent or 0) + 1
    News.count.bent = News.count.bent + 1
    return true
end

function News.top(rec, n, now, skip)
    now = now or now0()
    local l, out = rec.news or {}, {}
    for i = 1, #l do
        local p = l[i]
        if not p.f and News.belief(p, now) >= News.LEAST and (skip == nil or not skip(p)) then
            out[#out + 1] = { p = p, w = News.worth(rec, p, now), i = i }
        end
    end
    table.sort(out, function(a, b) if a.w ~= b.w then return a.w > b.w end return a.i < b.i end)
    local top = {}
    for i = 1, min(n or #out, #out) do top[i] = out[i].p end
    return top
end

function News.tell(from, to, n)
    if not News.ON or from == nil or to == nil or from.news == nil then return 0 end
    if Bond.trust(from, to.id) < 0 then return 0 end
    local now = now0()
    local list = News.top(from, n or News.TELL, now, function(p) return p.by == to.id or p.who == to.id or has(to, p.o) ~= nil end)
    local told = 0
    local takes = max(0.3, min(1, 0.6 + Bond.trust(to, from.id) / 50))
    for i = 1, #list do
        local p = {}
        for k, v in pairs(list[i]) do p[k] = v end
        p.by, p.got, p.hops, p.near = from.id, now, (p.hops or 0) + 1, nil
        p.sure = (p.sure or 1) * News.KEEP * takes
        News.bend(p, from)
        learn(to, p, now)
        told = told + 1
    end
    News.count.told = News.count.told + told
    return told
end
function News.swap(a, b)
    local n = News.tell(a, b) + News.tell(b, a)
    if n > 0 then HN.dlog(Store.fullName(a) .. " and " .. Store.fullName(b) .. " tell each other the news (" .. n .. " thing(s))") end
    return n
end

function News.hear(rec, p, by)
    if not News.ON or rec == nil or p == nil then return nil end
    local q = {}
    for k, v in pairs(p) do q[k] = v end
    local now = now0()
    q.by, q.got, q.hops, q.near, q.f = by or "radio", now, (p.hops or 0) + 1, nil, nil
    q.sure = (p.sure or 1) * News.KEEP
    return learn(rec, q, now)
end

function News.wrong(rec, p)
    if p == nil or p.f then return end
    p.f = true
    News.count.wrong = News.count.wrong + 1
    if p.by ~= nil and Store.get(p.by) ~= nil then
        Grudge.add(rec, p.by, News.WRONG * (p.sure or 1), nil, { k = "told", what = "news that was not so" })
    end
end

function News.alive(rec, id)
    local l = rec.news
    for i = 1, l ~= nil and #l or 0 do
        if l[i].k == "dead" and l[i].who == id and not l[i].f then
            News.wrong(rec, l[i])
            local o = Store.get(id)
            local name = o ~= nil and Store.fullName(o) or l[i].wn
            for g = #(rec.gone or {}), 1, -1 do if rec.gone[g].name == name then table.remove(rec.gone, g) end end
            HN.log(Store.fullName(rec) .. " had heard that " .. tostring(name) .. " was dead, and sees them alive")
        end
    end
end

function News.best(rec, k, now, fn)
    now = now or now0()
    local best, bw = nil, nil
    local l = rec.news
    for i = 1, l ~= nil and #l or 0 do
        local p = l[i]
        if p.k == k and not p.f and (fn == nil or fn(p) ~= false) then
            local w = News.belief(p, now)
            if w >= News.LEAST and (bw == nil or w > bw) then best, bw = p, w end
        end
    end
    return best, bw
end

local WAYS = { "east", "south-east", "south", "south-west", "west", "north-west", "north", "north-east" }
function News.way(fx, fy, x, y)
    local a = math.atan2(y - fy, x - fx)
    local i = floor(a / (math.pi / 4) + 0.5)
    return WAYS[HN.mod(i, 8) + 1]
end
function News.place(fx, fy, x, y)
    if fx == nil then return "somewhere" end
    local d = sqrt(HN.dist2(fx, fy, x, y))
    local m = HN.Paper ~= nil and HN.Paper.walkMinutes(d) or d / 3.5
    if m < 12 then return "close by" end
    local far = m < 60 and "a short walk" or m < 180 and "an hour or two's walk" or m < 480 and "half a day's walk" or "a day's walk or more"
    return far .. " " .. News.way(fx, fy, x, y) .. " of here"
end
function News.ago(mins)
    if mins < 180 then return "just now" end
    if mins < DAY then return "today" end
    if mins < 2 * DAY then return "yesterday" end
    return floor(mins / DAY) .. " days ago"
end

local function who(p) return tostring(p.wn or "somebody") end
News.words = {
    dead = function(p, place, ago) return who(p) .. " is dead" .. (p.c ~= nil and ": " .. p.c or "") .. ". It was " .. place .. ", " .. ago .. "." end,
    thick = function(p, place) return ((p.n or 1) >= 3 and "The dead have overrun the place " or (p.n or 1) == 2 and "There are a lot of the dead " or "There are some of the dead about ") .. place .. "." end,
    food = function(p, place) return "There is still plenty to find " .. place .. "." end,
    bare = function(p, place) return "The houses " .. place .. " are picked clean." end,
    seen = function(p, place, ago) return who(p) .. " was " .. place .. ", " .. ago .. "." end,
    lives = function(p, place) return who(p) .. " lives " .. place .. "." end,
    left = function(p, place, ago) return who(p) .. " left the place they had " .. place .. ", " .. ago .. (p.c ~= nil and ": " .. p.c or "") .. (p.tx ~= nil and ". They went " .. News.way(p.x, p.y, p.tx, p.ty) or "") .. "." end,
    hurt = function(p, place, ago) return who(p) .. " is hurt. That was " .. place .. ", " .. ago .. "." end,
    fight = function(p, place, ago) return who(p) .. " and " .. tostring(p.on or "somebody") .. " came to blows " .. place .. ", " .. ago .. "." end,
}

function News.read(p, x, y, now)
    now = now or now0()
    local age = max(0, now - (p.at or now))
    local place, ago = News.place(x, y, p.x, p.y), News.ago(age)
    local fn = News.words[p.k]
    local text = fn ~= nil and fn(p, place, ago) or (tostring(p.k) .. " " .. place)
    local sure = News.belief(p, now)
    if p.by ~= nil and ((p.hops or 0) >= 2 or sure < 0.4) then text = "They say: " .. text end
    return { k = p.k, text = text, where = { x = p.x, y = p.y }, place = place, age = age, ago = ago, sure = sure,
        hops = p.hops or 0, who = p.who, name = p.wn, by = p.by }
end
function News.lines(rec, x, y, n, now)
    local out = {}
    local top = News.top(rec, n or News.TELL, now)
    for i = 1, #top do out[i] = News.read(top[i], x or rec.x, y or rec.y, now).text end
    return out
end

return News
