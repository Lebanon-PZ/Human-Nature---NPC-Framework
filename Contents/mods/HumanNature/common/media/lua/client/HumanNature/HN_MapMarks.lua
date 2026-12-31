require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "ISUI/ISPanel"

local HN = HumanNature
local RT, Marks, Send = HN.RT, HN.Marks, HN.Send

local MM = {}
HN.MapMarks = MM

MM.ON = true
MM.TURN = 1.03
MM.PIC = "media/ui/HumanNature/map/"
MM.INK, MM.RED, MM.DIM = { 0.09, 0.12, 0.26 }, { 0.69, 0.09, 0.07 }, { 0.36, 0.33, 0.30 }
MM.WIDE = 26
MM.STEPS = 2
MM.place = nil
MM.ways = {}
MM.GAP, MM.DOTS = 15, 160

local FONT = UIFont.Small
local HAND = UIFont.Handwritten or UIFont.Medium
local floor, max, min = math.floor, math.max, math.min
local function T(k, ...) return getText("IGUI_HNM_" .. k, ...) end
local function you() return getSpecificPlayer(0) end

local pics = {}
local function pic(n)
    local t = pics[n]
    if t == nil then t = getTexture(MM.PIC .. n .. ".png") or false pics[n] = t end
    return t or nil
end
local PASSED = { m_food = "s_food", m_bare = "s_bare", m_dead1 = "s_dead1", m_dead2 = "s_dead2", m_dead3 = "s_dead3", m_lives = "s_lives", m_seen = "s_seen", m_grave = "s_grave", m_place = "s_place" }
local ICON = { food = "m_food", bare = "m_bare", lives = "m_lives", seen = "m_seen", dead = "m_grave", went = "m_went", place = "m_place", goal = "m_goal", heard = "m_heard" }
function MM.icon(m)
    local n = m.k == "thick" and (m.n == 3 and "m_dead3" or m.n == 2 and "m_dead2" or "m_dead1") or ICON[m.k] or "m_went"
    return m.lk == 1 and PASSED[n] or n
end
local DIGIT = {}
for i = 0, 9 do DIGIT[tostring(i)] = { "d_" .. i, "r_" .. i } end

local st = { rev = -1, scale = nil, clumps = {}, was = nil, list = {}, hot = nil, pin = nil, hits = {} }
MM.st = st

local function gather(key, now)
    Marks.tidy(key, now)
    local l, out = Marks.of(key), {}
    for i = 1, #l do out[i] = l[i] end
    for _, a in ipairs(Send.waiting(key)) do out[#out + 1] = { id = "g" .. a.id, k = "goal", goal = true, x = a.x, y = a.y, a = a } end
    for _, a in ipairs(Send.waiting(key)) do if a.last ~= nil then out[#out + 1] = { id = "h" .. a.id, k = "heard", goal = true, x = a.last.x, y = a.last.y, a = a } end end
    local o = Send.mine(key)
    if o ~= nil then out[#out + 1] = { id = "own", k = "goal", goal = true, x = o.x, y = o.y, own = o } end
    return out
end
local P = { x0 = 0, y0 = 0, ox = 0, oy = 0, ax = 1, ay = 0, bx = 0, by = 1 }
MM.P = P
local FAR = 1000
local function lie(api, wx, wy)
    P.x0, P.y0 = wx, wy
    P.ox, P.oy = api:worldToUIX(wx, wy), api:worldToUIY(wx, wy)
    P.ax, P.ay = (api:worldToUIX(wx + FAR, wy) - P.ox) / FAR, (api:worldToUIY(wx + FAR, wy) - P.oy) / FAR
    P.bx, P.by = (api:worldToUIX(wx, wy + FAR) - P.ox) / FAR, (api:worldToUIY(wx, wy + FAR) - P.oy) / FAR
    return max(math.sqrt(P.ax * P.ax + P.ay * P.ay), math.sqrt(P.bx * P.bx + P.by * P.by))
end
local function ux(x, y) return P.ox + (x - P.x0) * P.ax + (y - P.y0) * P.bx end
local function uy(x, y) return P.oy + (x - P.x0) * P.ay + (y - P.y0) * P.by end
MM.ux, MM.uy = ux, uy

local function regroup(scale)
    local l = st.list
    for i = 1, #l do
        local m = l[i]
        local x, y = m.x, m.y
        st.at[i].id, st.at[i].k, st.at[i].f, st.at[i].m = m.id, m.k, m.f, m
        st.at[i].sx, st.at[i].sy = x * P.ax + y * P.bx, x * P.ay + y * P.by
    end
    st.clumps, st.was = Marks.clump(st.at, st.was)
    st.scale = scale
    for i = 1, #st.clumps do
        local c = st.clumps[i]
        local sx, sy = 0, 0
        for j = 1, c.n do sx, sy = sx + c[j].m.x, sy + c[j].m.y end
        c.x, c.y, c.text = sx / c.n, sy / c.n, tostring(c.n)
        c.old = c.n == 1 and Marks.stale(c[1].m, st.now)
        c.id = c.n == 1 and c[1].id or "c" .. c.n .. ":" .. tostring(c[1].id)
        if c.n > 1 then
            local w = {}
            for j = 1, c.n do w[j] = c[j].m end
            table.sort(w, function(a, b)
                local da, db = Marks.BAD[a.k] == true and not a.f, Marks.BAD[b.k] == true and not b.f
                if da ~= db then return da end
                if (a.at or 1e12) ~= (b.at or 1e12) then return (a.at or 1e12) > (b.at or 1e12) end
                return tostring(a.id) < tostring(b.id)
            end)
            c.sorted = w
        end
    end
    st.hot = nil
end
local function look(self, key)
    local w = self:getWidth() or 0
    local api = self.mapAPI
    local fresh = st.rev ~= Marks.rev or st.key ~= key
    if fresh then
        st.rev, st.key, st.now = Marks.rev, key, HN.Places.now()
        st.list, st.at = gather(key, st.now), {}
        st.rev = Marks.rev
        for i = 1, #st.list do st.at[i] = {} end
        if st.pin ~= nil then
            local there = false
            for i = 1, #st.list do if st.list[i].id == st.pin then there = true end end
            if not there then st.pin = nil end
        end
        st.paper = nil
    end
    local p = you()
    local scale = lie(api, floor(p:getX()), floor(p:getY()))
    if scale <= 0 then return false end
    if fresh or st.scale == nil or scale > st.scale * MM.TURN or scale < st.scale / MM.TURN then regroup(scale) end
    return w > 0
end

function MM.title(m)
    if m.k == "heard" then return T("goal_heard", Send.names(m.a.who)) end
    if m.goal then
        if m.own ~= nil then return T("goal_own") end
        return T("goal_sent", Send.names(m.a.who))
    end
    if m.k == "thick" then return T("mark_thick" .. max(1, min(3, m.n or 1))) end
    if m.k == "place" then return T(m.lk == 2 and "mark_place2" or "mark_place1") end
    if m.k == "lives" and m.wn ~= nil then return T("mark_lives_who", m.wn) end
    if m.k == "dead" and m.wn ~= nil then return T("mark_dead_who", m.wn) end
    return T("mark_" .. m.k)
end
function MM.when(at, now)
    local d = floor(max(0, now - at) / 1440)
    return d < 1 and T("today") or d < 2 and T("yesterday") or T("days", tostring(d))
end
function MM.clock(t, now)
    local h = HN.hourOfDay() + (t - now) / 60
    local day = floor(h / 24)
    h = floor(h - day * 24 + 0.5)
    if h == 24 then h, day = 0, day + 1 end
    local s = T(h < 12 and "am" or "pm", tostring(h == 0 and 12 or h > 12 and h - 12 or h))
    if day == 1 then return T("tomorrow", s) end
    return s
end
function MM.about(m, now)
    local out = {}
    local function say(t, dim) out[#out + 1] = { t, dim } end
    say(HN.Where.spot(m.x, m.y))
    if m.goal then
        if m.own ~= nil then say(T("do_" .. m.own.k)) return out end
        if m.k == "heard" then
            if m.a.last.by ~= nil then say(T("heard_by", m.a.last.by, MM.when(m.a.last.at, now))) else say(T("heard", MM.when(m.a.last.at, now))) end
            return out
        end
        say(T("do_" .. m.a.k))
        say(Send.late(m.a, now) and T("late", MM.clock(m.a.due, now)) or T("due", MM.clock(m.a.due, now)))
        return out
    end
    for i = 1, m.rd ~= nil and #m.rd or 0 do
        local t = T("read_" .. m.rd[i] .. HN.mod(m.id + i, 2) + 1)
        say((m.sure or 1) < 0.6 and T("think", t) or T("says", t))
    end
    if m.k == "place" and m.lk == 2 and m.rd == nil then say(m.by == nil and T("no_read_you") or T("no_read")) end
    if m.lk == 1 then say(m.by == nil and T("you_passed", MM.when(m.at, now)) or T("passed", m.by, MM.when(m.at, now)))
    elseif m.lk == 2 then say(m.by == nil and T("you_close", MM.when(m.at, now)) or T("close_look", m.by, MM.when(m.at, now)))
    else say(m.by == nil and T("you_saw", MM.when(m.at, now)) or T("told", m.by, MM.when(m.at, now))) end
    if m.f then say(T("crossed"), true)
    elseif Marks.stale(m, now) then say(T("old"), true)
    elseif m.nv then say(T("nervous", m.by or ""), true)
    elseif (m.sure or 1) < 0.6 then say(T("unsure"), true)
    elseif m.lk == 1 then say(T("street_only"), true) end
    return out
end

local function write(c, pinned)
    local tm = getTextManager()
    local f, h = tm:getFontHeight(FONT), tm:getFontHeight(HAND)
    local pad = floor(f * 0.9)
    local q = { f = f, h = h, pad = pad, rows = {}, id = c.id, pinned = pinned }
    local most, w, now = f * MM.WIDE, 0, HN.Places.now()
    local function row(text, dim, icon, faint)
        local tw = tm:MeasureStringX(FONT, text)
        w = max(w, tw + (icon ~= nil and f + 8 or 0))
        q.rows[#q.rows + 1] = { text = text, dim = dim, icon = icon, a = faint or 1 }
    end
    if c.n == 1 then
        local m = c[1].m
        q.title = MM.title(m)
        for _, l in ipairs(MM.about(m, now)) do
            for _, t in ipairs(HN.TalkUI.wrap(l[1], FONT, most)) do row(t, l[2]) end
        end
        if pinned and not m.goal then q.b1, q.b2, q.m = T(m.f and "uncross" or "cross"), T("rub"), m end
    else
        q.title = T("things", c.text)
        for i = 1, min(#c.sorted, Marks.LIST) do
            local m = c.sorted[i]
            local t = MM.title(m)
            if not m.goal then t = T("listed", t, MM.when(m.at, now)) end
            if m.f then t = T("listed_wrong", t) end
            row(t, m.f == true, MM.icon(m), Marks.ink(m, now))
        end
        if #c.sorted > Marks.LIST then row(T("more", tostring(#c.sorted - Marks.LIST)), true) end
    end
    w = max(w, tm:MeasureStringX(HAND, q.title))
    if q.b1 ~= nil then
        q.b1w, q.b2w = tm:MeasureStringX(FONT, q.b1) + pad, tm:MeasureStringX(FONT, q.b2) + pad
        w = max(w, q.b1w + q.b2w + pad)
    end
    q.w = w + pad * 2 + 16
    q.tall = pad * 2 + h + 6 + #q.rows * (f + 3) + (q.b1 ~= nil and f * 2 or 0) + 12
    return q
end

local function put(self, n, x, y, w, h, a)
    local t = pic(n)
    if t ~= nil then self:drawTextureScaled(t, x, y, w, h, a or 1, 1, 1, 1) end
end
local function paper(self, x, y, w, h)
    local cap = min(24, floor(h / 3))
    put(self, "p_top", x, y, w, cap)
    put(self, "p_mid", x, y + cap, w, h - cap * 2)
    put(self, "p_low", x, y + h - cap, w, cap)
end
MM.paper = paper
local function words(self, text, x, y, c, font, a) self:drawText(text, x, y, c[1], c[2], c[3], a or 1, font) end

local function hit(id, x, y, w, h)
    local n = st.hitN + 1
    local q = st.hits[n]
    if q == nil then q = {} st.hits[n] = q end
    q.id, q.x, q.y, q.w, q.h = id, x, y, w, h
    st.hitN = n
end
local function over(x, y)
    for i = 1, st.hitN or 0 do
        local q = st.hits[i]
        if x >= q.x and x < q.x + q.w and y >= q.y and y < q.y + q.h then return q.id end
    end
    return nil
end
local function under(x, y)
    local z = Marks.size(st.scale or 1)
    local best, bd = nil, (z * 0.62) * (z * 0.62)
    for i = 1, #st.clumps do
        local c = st.clumps[i]
        local dx, dy = ux(c.x, c.y) - x, uy(c.x, c.y) - y
        local d = dx * dx + dy * dy
        if d <= bd then best, bd = c, d end
    end
    return best
end
MM.under = under

local function drawWay(self, w, W, H)
    local p, n = w.path, floor(#w.path / 2)
    if n < 2 then return end
    local all = 0
    local x, y = ux(p[1], p[2]), uy(p[1], p[2])
    for i = 2, n do
        local bx, by = ux(p[i * 2 - 1], p[i * 2]), uy(p[i * 2 - 1], p[i * 2])
        all = all + math.sqrt((bx - x) * (bx - x) + (by - y) * (by - y))
        x, y = bx, by
    end
    local gap = max(MM.GAP, all / MM.DOTS)
    local tiles, left = 0, gap
    x, y = ux(p[1], p[2]), uy(p[1], p[2])
    for i = 2, n do
        local bx, by = ux(p[i * 2 - 1], p[i * 2]), uy(p[i * 2 - 1], p[i * 2])
        local d = math.sqrt((bx - x) * (bx - x) + (by - y) * (by - y))
        local t = math.sqrt(HN.dist2(p[i * 2 - 3], p[i * 2 - 2], p[i * 2 - 1], p[i * 2]))
        while left <= d and d > 0 do
            local dx, dy = x + (bx - x) * left / d, y + (by - y) * left / d
            if dx > -10 and dy > -10 and dx < W + 10 and dy < H + 10 then
                local far = w.turn ~= nil and tiles + t * left / d > w.turn
                put(self, far and "m_dotfar" or w.red and "m_dotred" or "m_dot", floor(dx) - 6, floor(dy) - 6, 12, 12, far and 0.8 or 1)
            end
            left = left + gap
        end
        left = left - d
        tiles, x, y = tiles + t, bx, by
    end
end
local function drawWays(self, W, H)
    for i = 1, #MM.ways do
        local w = MM.ways[i]
        local a = w.area
        if a ~= nil then
            local hw, hh = a.r * math.sqrt(P.ax * P.ax + P.bx * P.bx), a.r * math.sqrt(P.ay * P.ay + P.by * P.by)
            hw, hh = max(hw, 26), max(hh, 18)
            put(self, a.pic, floor(ux(a.x, a.y) - hw), floor(uy(a.x, a.y) - hh), floor(hw * 2), floor(hh * 2))
        end
        if w.path ~= nil then drawWay(self, w, W, H) end
        if w.tx ~= nil then put(self, "m_turn", floor(ux(w.tx, w.ty)) - 6, floor(uy(w.tx, w.ty)) - 34, 40, 40) end
    end
end
local function drawTags(self, W, H)
    local tm = nil
    for i = 1, #MM.ways do
        local w = MM.ways[i]
        if w.tag ~= nil then
            if w.tagW == nil then
                tm = tm or getTextManager()
                w.f, w.tagW = tm:getFontHeight(FONT), 0
                for j = 1, #w.tag do w.tagW = max(w.tagW, tm:MeasureStringX(FONT, w.tag[j])) end
                w.tagW, w.tagH = w.tagW + 44, #w.tag * (w.f + 3) + 30
            end
            local x, y = floor(ux(w.gx, w.gy) - w.tagW / 2), floor(uy(w.gx, w.gy) + 26)
            x, y = max(8, min(W - w.tagW - 8, x)), max(8, min(H - w.tagH - 8, y))
            paper(self, x, y, w.tagW, w.tagH)
            for j = 1, #w.tag do words(self, w.tag[j], x + 22, y + 14 + (j - 1) * (w.f + 3), j == 1 and w.tx ~= nil and MM.RED or MM.INK, FONT) end
        end
    end
end

MM.RIDES = true
MM.TRAIL, MM.TRAIL_GAP, MM.TRAIL_LONG = 30, 11, 900
MM.rides, MM.ridesAt = {}, nil
function MM.mine(r, key) return HN.RoadMap.mine(r, key) end
function MM.lookRides(key, now)
    if MM.ridesAt ~= nil and now - MM.ridesAt < 500 and now >= MM.ridesAt then return end
    MM.ridesAt = now
    local was = MM.rides
    MM.rides = {}
    for id, r in pairs(HN.Store.records()) do
        local tv = r.tv
        if tv ~= nil and tv.st == "go" and tv.path ~= nil and not r.dead and r.x ~= nil and (r.car ~= nil or r.ride ~= nil and r.ride.drv == true) and MM.mine(r, key) then
            local o = nil
            for i = 1, #was do if was[i].id == id then o = was[i] end end
            o = o or { id = id, x = r.x, y = r.y }
            o.r, o.tv = r, tv
            if o.name == nil then o.name = HN.Store.fullName(r) end
            MM.rides[#MM.rides + 1] = o
        end
    end
end
local function trail(self, px, py, a, W, H)
    if px > -8 and py > -8 and px < W + 8 and py < H + 8 then put(self, "m_trail", floor(px) - 5, floor(py) - 5, 10, 10, a) end
end
local function drawRide(self, o, W, H)
    local r, tv = o.r, o.tv
    local b = RT.bodies[o.id]
    local x, y = r.x, r.y
    if b ~= nil then x, y = b:getX(), b:getY() end
    if HN.dist2(x, y, o.x, o.y) > 300 * 300 then o.x, o.y = x, y else o.x, o.y = o.x + (x - o.x) * 0.12, o.y + (y - o.y) * 0.12 end
    local sx, sy = ux(o.x, o.y), uy(o.x, o.y)
    local p, i = tv.path, tv.i or 2
    local ax, ay, left, n, back = sx, sy, MM.TRAIL_GAP * 1.6, 0, 0
    local k = min(i - 1, floor(#p / 2))
    while k >= 1 and n < MM.TRAIL and back < MM.TRAIL_LONG do
        local bx, by = ux(p[k * 2 - 1], p[k * 2]), uy(p[k * 2 - 1], p[k * 2])
        local d = math.sqrt((bx - ax) * (bx - ax) + (by - ay) * (by - ay))
        while left <= d and n < MM.TRAIL do
            trail(self, ax + (bx - ax) * left / d, ay + (by - ay) * left / d, 0.62 * (1 - n / MM.TRAIL), W, H)
            left, n = left + MM.TRAIL_GAP, n + 1
        end
        left = left - d
        back = back + d / max(0.001, st.scale or 1)
        ax, ay, k = bx, by, k - 1
    end
    ax, ay, left, n = sx, sy, MM.TRAIL_GAP * 2.4, 0
    for j = i, floor(#p / 2) do
        if n >= MM.TRAIL then break end
        local bx, by = ux(p[j * 2 - 1], p[j * 2]), uy(p[j * 2 - 1], p[j * 2])
        local d = math.sqrt((bx - ax) * (bx - ax) + (by - ay) * (by - ay))
        while left <= d and n < MM.TRAIL do
            trail(self, ax + (bx - ax) * left / d, ay + (by - ay) * left / d, 0.16, W, H)
            left, n = left + MM.TRAIL_GAP * 2.4, n + 1
        end
        left = left - d
        ax, ay = bx, by
    end
    if sx < -40 or sy < -40 or sx > W + 40 or sy > H + 40 then return end
    local z = 34 + math.sin(HN.now() / 650) * 3
    put(self, "m_ride", floor(sx - z / 2), floor(sy - z / 2), floor(z), floor(z), 0.95)
    local near = (st.mx - sx) * (st.mx - sx) + (st.my - sy) * (st.my - sy) < 22 * 22
    words(self, o.name, floor(sx) + 14, floor(sy) - 9, MM.INK, FONT, near and 1 or 0.6)
    if near then words(self, T(tv.why == "home" and "ride_home" or "ride_out"), floor(sx) + 14, floor(sy) + 7, MM.DIM, FONT, 0.95) end
end
function MM.drawRides(self, key, W, H)
    MM.lookRides(key, HN.now())
    for i = 1, #MM.rides do drawRide(self, MM.rides[i], W, H) end
end

local function drawPaper(self, c, q, W, H, z)
    local x, y = ux(c.x, c.y) + z * 0.7, uy(c.x, c.y) - q.tall * 0.4
    if x + q.w > W - 8 then x = ux(c.x, c.y) - z * 0.7 - q.w end
    x, y = floor(max(8, x)), floor(max(8, min(H - q.tall - 8, y)))
    paper(self, x, y, q.w, q.tall)
    local tx, ty = x + 8 + q.pad, y + 6 + q.pad
    words(self, q.title, tx, ty, c.bad and MM.RED or MM.INK, HAND)
    put(self, "p_line", tx, ty + q.h - 1, q.w - q.pad * 2 - 16, 6, 0.7)
    ty = ty + q.h + 6
    for i = 1, #q.rows do
        local r = q.rows[i]
        local rx = tx
        if r.icon ~= nil then put(self, r.icon, tx, ty - 1, q.f + 2, q.f + 2, r.a) rx = tx + q.f + 8 end
        words(self, r.text, rx, ty, r.dim and MM.DIM or MM.INK, FONT)
        ty = ty + q.f + 3
    end
    if q.b1 ~= nil then
        ty = ty + floor(q.f * 0.5)
        local bh = floor(q.f * 1.4)
        for i = 1, 2 do
            local bx, bw = i == 1 and tx or tx + q.b1w + q.pad, i == 1 and q.b1w or q.b2w
            hit(i == 1 and "cross" or "rub", bx, ty, bw, bh)
            local on = st.mx >= bx and st.mx < bx + bw and st.my >= ty and st.my < ty + bh
            if on then self:drawRect(bx, ty, bw, bh, 0.12, MM.INK[1], MM.INK[2], MM.INK[3]) end
            self:drawRectBorder(bx, ty, bw, bh, 0.8, MM.INK[1], MM.INK[2], MM.INK[3])
            words(self, i == 1 and q.b1 or q.b2, bx + floor(q.pad / 2), ty + floor(q.f * 0.2), MM.INK, FONT)
        end
    end
    hit("paper", x, y, q.w, q.tall)
end

function MM.draw(self)
    local p = you()
    if p == nil or self.mapAPI == nil then return end
    if not look(self, HN.Grudge.key(p)) then return end
    local W, H, z = self:getWidth(), self:getHeight(), floor(Marks.size(st.scale))
    local half = floor(z / 2)
    st.mx, st.my, st.hitN = self:getMouseX(), self:getMouseY(), 0
    drawWays(self, W, H)
    if MM.RIDES then HN.tryOnce("mapmarks.rides", MM.drawRides, self, HN.Grudge.key(p), W, H) end
    local show = nil
    for i = 1, #st.clumps do
        local c = st.clumps[i]
        local x, y = floor(ux(c.x, c.y)), floor(uy(c.x, c.y))
        if x > -z and y > -z and x < W + z and y < H + z then
            if c.n == 1 then
                local m = c[1].m
                local a = Marks.ink(m, st.now)
                put(self, MM.icon(m), x - half, y - half, z, z, a)
                if m.f then put(self, "m_wrong", x - half, y - half, z, z, 0.9)
                elseif c.old then put(self, "m_old", x + floor(z * 0.22), y - floor(z * 0.72), floor(z * 0.55), floor(z * 0.55)) end
            else
                local n = #c.text
                local R = floor(max(z, 28) * (n > 1 and 1.2 or 1.08))
                local dw = floor(R * (n > 1 and 0.32 or 0.42))
                put(self, c.bad and "m_ringred" or "m_ring", x - floor(R / 2), y - floor(R / 2), R, R)
                for j = 1, n do put(self, DIGIT[string.sub(c.text, j, j)][c.bad and 2 or 1], floor(x + (j - 1 - n / 2) * dw), y - floor(dw * 0.75), dw, floor(dw * 1.5)) end
            end
            if c.n == 1 and c[1].id == st.pin then show = c end
        end
    end
    drawTags(self, W, H)
    local c = nil
    if not MM.over(self) then c = under(st.mx, st.my) end
    if show ~= nil and (c == nil or c == show) then c = show end
    if show ~= nil and st.box ~= nil and st.boxOf == st.pin and st.mx >= st.box[1] and st.mx < st.box[3] and st.my >= st.box[2] and st.my < st.box[4] then c = show end
    if c ~= nil then
        local pinned = c == show
        if st.paper == nil or st.paper.id ~= c.id or st.paper.pinned ~= pinned then st.paper = write(c, pinned) end
        put(self, "m_hover", floor(ux(c.x, c.y) - z * 0.75), floor(uy(c.x, c.y) - z * 0.75), floor(z * 1.5), floor(z * 1.5))
        drawPaper(self, c, st.paper, W, H, z)
        if pinned then
            local b, n = st.box or {}, st.hits[st.hitN]
            b[1], b[2], b[3], b[4] = n.x, n.y, n.x + n.w, n.y + n.h
            st.box, st.boxOf = b, st.pin
        end
    end
    st.hot = c
    if st.tab == nil then
        local tm = getTextManager()
        st.tab, st.tabH = T("title"), tm:getFontHeight(HAND)
        st.tabW = tm:MeasureStringX(HAND, st.tab) + 48
        st.ask = T("pick")
        st.askW = tm:MeasureStringX(FONT, st.ask) + 48
        st.askH = tm:getFontHeight(FONT)
    end
    if MM.place ~= nil and MM.asking then
        local h = st.askH + 28
        paper(self, floor((W - st.askW) / 2), 20, st.askW, h)
        words(self, st.ask, floor((W - st.askW) / 2) + 24, 34, MM.INK, FONT)
        if not MM.over(self) then put(self, "m_goal", st.mx - half, st.my - half, z, z, 0.8) end
    else
        local h = st.tabH + 24
        paper(self, 20, 20, st.tabW, h)
        words(self, st.tab, 44, 31, MM.INK, HAND)
        hit("tab", 20, 20, st.tabW, h)
    end
end

local function drawing(self) return self.symbolsUI ~= nil and self.symbolsUI.currentTool ~= nil end
function MM.at(self, x, y)
    if not RT.active or not MM.ON or drawing(self) then return nil end
    if MM.over(self) then return nil end
    return over(x, y) or under(x, y)
end
function MM.click(self, what, x, y)
    local key = HN.Grudge.key(you())
    if what == "tab" then
        if HN.MissionUI ~= nil then HN.tryOnce("mapmarks.tab", HN.MissionUI.toggle) end
    elseif what == "cross" then Marks.cross(key, st.pin)
    elseif what == "rub" then Marks.rub(key, st.pin)
    elseif what == "paper" then return
    elseif what.n == 1 then st.pin = st.pin ~= what[1].id and what[1].id or nil st.paper = nil
    else for _ = 1, MM.STEPS do self:onMouseWheel(-1) end end
end
function MM.over(self)
    local w = HN.MissionUI ~= nil and HN.MissionUI.open and HN.MissionUI.win or nil
    return w ~= nil and self:getMouseX() + self:getX() >= w:getX() and self:getMouseX() + self:getX() < w:getX() + w:getWidth()
end
function MM.openMap()
    if ISWorldMap_instance == nil or not ISWorldMap_instance:isVisible() then HN.tryOnce("mapmarks.open", ISWorldMap.ShowWorldMap, 0) end
    return ISWorldMap_instance ~= nil and ISWorldMap_instance:isVisible()
end

if ISWorldMap ~= nil and not ISWorldMap.hnMapMarks then
    ISWorldMap.hnMapMarks = true
    for _, k in ipairs({ "HideWorldMap", "close" }) do
        local own = ISWorldMap[k]
        if own ~= nil then
            ISWorldMap[k] = function(...)
                local r = own(...)
                st.pin, st.paper = nil, nil
                if HN.MissionUI ~= nil and HN.MissionUI.open then HN.tryOnce("mapmarks.stop", HN.MissionUI.close) end
                return r
            end
        end
    end
    local render, down, up = ISWorldMap.render, ISWorldMap.onMouseDown, ISWorldMap.onMouseUp
    function ISWorldMap:render()
        if render ~= nil then render(self) end
        if MM.ON and RT.active then HN.tryOnce("mapmarks.draw", MM.draw, self) end
    end
    function ISWorldMap:onMouseDown(x, y)
        st.dx, st.dy, st.held = x, y, nil
        if RT.active then st.held = HN.tryOnce("mapmarks.at", MM.at, self, x, y) end
        if st.held ~= nil then return true end
        if down ~= nil then return down(self, x, y) end
    end
    function ISWorldMap:onMouseUp(x, y)
        local held = st.held
        st.held = nil
        if held ~= nil then
            HN.tryOnce("mapmarks.click", MM.click, self, held, x, y)
            return true
        end
        local r = nil
        if up ~= nil then r = up(self, x, y) end
        if RT.active and st.dx ~= nil and math.abs(x - st.dx) + math.abs(y - st.dy) < 6 and not drawing(self) then
            if MM.place ~= nil then HN.tryOnce("mapmarks.place", MM.place, floor(self.mapAPI:uiToWorldX(x, y)), floor(self.mapAPI:uiToWorldY(x, y)))
            else st.pin, st.paper = nil, nil end
        end
        return r
    end
end
Events.OnGameStart.Add(function() st.rev, st.scale, st.clumps, st.was, st.list, st.pin, st.paper, st.hot, st.tab, st.hitN, MM.place, MM.ways = -1, nil, {}, nil, {}, nil, nil, nil, nil, 0, nil, {} end)

return MM
