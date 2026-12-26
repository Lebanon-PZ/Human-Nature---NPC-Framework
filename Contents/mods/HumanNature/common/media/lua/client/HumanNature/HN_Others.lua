-- HN_Others.lua (groups-near-plan.md): the window "People you know". One key (the options; the
-- period key at first).
--
-- The other groups of survivors you have met, and how things stand between you and them, in words
-- and never in numbers. One row for each: what you call them, and at the right a word for how they
-- took you the last time you spoke (never what they think now: you can't know that). Click a row
-- and it opens: how many of them you have met, where they live if you have seen them there, how
-- they took you and when, what is owed either way, a truce, a promise, and the last things that
-- passed between you. Everything in it is what HN_Parley has kept for you (Parley.known): nothing
-- here looks into anybody's head.
-- Above the list, when you live with others: where you stand with your own people (HN_Lead). You
-- lead and who stands in for you, by your choice or theirs; or who leads the house you live in.
-- It is not of the list: the wheel does not turn it away, and a controller goes past it.
-- When your character dies, this file tells HN_Lead, and the group passes on.
--
-- It is a side window: you can walk, fight and read it. It can be dragged, and stays where it was
-- left. Esc, its key or the close box puts it away. More rows than fit: the wheel goes through
-- them. Dressed by HN_Style like every window of ours: the third colour is on the row you are
-- about to click and nowhere else.
-- Controller: up and down go from row to row, A opens the row or shuts it, B puts the window away.
-- (There is no button of a controller that opens it yet: Others.show() is there for whatever will.)
--
-- Where it should plug in later: a tab 'Others' of the base mode, once that mode's tabs are settled.
-- Others.list, Others.name, Others.about, Others.logLine and Others.stand give that tab everything
-- shown here.
--
-- Call rate: shut: nothing, but one compare for each key press. Open: drawn each frame by the game,
-- no tables or strings made in that; twice a second (Others.LOOK_MS) it asks Parley.known and puts
-- what would change the window into one text, and only when that text is another are the lines
-- built and laid out again (fill). Twice a second because a window you read while you walk should
-- not lag behind by more than a step or two, and no oftener because nothing in it moves faster.
-- Where you stand (Others.stand) is part of that text: asked twice a second while the window is
-- open, and when it is filled; three or four table reads and one name (HN_Lead keeps who is second,
-- and HN_Group what it has worked out). Its lines are broken when the window is filled, never in the
-- drawing: that goes through one or two ready lines more.
-- Your death (Others.onDeath): once for each death of a player of this machine, by the game's own
-- event, so that the group passes on at that moment and not at some later look. Nothing by the clock.
--
-- Read from vanilla 42.23: keyBinding.lua (the period key is in nobody's list),
-- PZAPI.ModOptions:getOptions and the rest as HN_RadioUI has it.

require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_Options"
require "HumanNature/HN_Style"
require "HumanNature/HN_TalkUI"
require "ISUI/ISPanel"

local HN = HumanNature
local RT, Style, Options = HN.RT, HN.Style, HN.Options

local Others = {}
HN.Others = Others

Others.KEY = Keyboard.KEY_PERIOD or 52 -- (free in the game's own list, and in ours)
Others.WIDE = 36                 -- times the height of the text ...
Others.MOST_W, Others.MOST_H = 0.36, 0.7 -- ... and at most these shares of the screen
Others.LOOK_MS = 500
Others.HERE = 15                 -- tiles: nearer than this they live "right here"
Others.CELL = 5                  -- tiles you walk before the way to them is worked out again
Others.DAY = 1440                -- game minutes
Others.FILE = "HumanNature_others.txt"
Others.open = false

local FONT = UIFont.Small

local keyOption = nil
HN.tryOnce("othersui.option", function()
    local page = PZAPI.ModOptions:getOptions("HumanNature")
    if page ~= nil then keyOption = page:addKeyBind("others", "IGUI_HN_others_opt", Others.KEY, "IGUI_HN_others_opt_tip") end
end)
function Others.key()
    local v = keyOption ~= nil and keyOption:getValue() or nil
    return v or Others.KEY
end

local function you() return getSpecificPlayer(0) end
local function T(k, ...) return getText("IGUI_HN_others_" .. k, ...) end

---------------------------------------------------------------------------
-- The words
---------------------------------------------------------------------------

-- How they took you (Group.standing's word), what can be owed, what can pass between you.
local WORDS = { friends = true, good = true, nothing = true, wary = true, afraid = true, odds = true, enemies = true }
local KINDS = { food = true, water = true, care = true, arms = true, rounds = true, stuff = true }
local DID = { ask = true, trade = true, gift = true, pay = true, warn = true, demand = true, truce = true, raid = true }
local HOW = { ["in"] = true, out = true, told = true }
-- ... and what goes one way only (HN_Recruit): they ask you to live with them, or to be let in;
-- you ask them all to come, or to be let in. [how_what it was].
local DID_ONE = { in_invite = true, told_invite = true, in_join = true, told_join = true, out_comelive = true, out_livewith = true }
-- What came of it: [how][what it was][Parley's word for the end of it] = which text. Anything that
-- is not here reads "Nothing came of it."
local CAME = {
    ["in"] = {
        ask = { given = "you_gave", lent = "you_lent", none = "you_none", no = "you_sent" },
        trade = { trade = "you_looked", none = "you_notrade" },
        gift = { given = "you_took", declined = "you_declined" },
        pay = { given = "you_took", paid = "they_paid", part = "they_part", declined = "you_declined" },
        warn = { promised = "you_promised", cowed = "you_cowed", angered = "you_angered", warned = "you_heard" },
        demand = { gave = "you_gaveway", refused = "you_refused", cowed = "you_faced" },
        truce = { truce = "you_truce", no = "you_sent" },
        raid = { looted = "looted", beaten = "beaten", won = "won" },
        invite = { joined = "you_joined", theycome = "they_instead", stay = "they_stayed", no = "you_stayed" },
        join = { joined = "they_moved", no = "you_nojoin" },
    },
    out = {
        ask = { gave = "they_gave", lent = "they_lent", none = "they_none", no = "they_no", again = "you_again" },
        comelive = { theycome = "they_yes", no = "they_no", again = "you_again" },
        livewith = { youcome = "they_yes", no = "they_no", again = "you_again" },
        warn = { promised = "they_promised", cowed = "they_cowed", no = "they_unmoved" },
        truce = { truce = "they_truce", no = "they_no" },
        pay = { paid = "you_paid" },
        -- (sent from your base, HN_Deal)
        trade = { swap = "they_traded", leaned = "they_traded", worth = "no_deal", dear = "no_deal", held = "no_deal", none = "they_none", nobody = "nobody" },
        gift = { given = "they_took", nobody = "nobody" },
        demand = { gave = "they_gaveway", refused = "they_refused", beaten = "yours_beaten", nobody = "nobody" },
        raid = { won = "yours_won", empty = "yours_empty", beaten = "yours_beaten", refused = "they_refused", nobody = "nobody" },
    },
    -- (told: somebody of your house answered them while you were out, HN_Lead; what is not here
    -- was kept for you to answer, and reads "You were not there.")
    told = {
        ask = { given = "yours_gave", no = "yours_sent" },
        demand = { gave = "yours_paid", refused = "yours_refused" },
        gift = { taken = "yours_took" },
        pay = { taken = "yours_took", paid = "they_paid", part = "they_part" },
        raid = { beaten = "beaten" },
    },
}
-- ... and the ends that read the same whatever it was (a raid leaves no note and waits for no answer).
local CAME_ANY = {
    ["in"] = { said = "you_silent", ["no answer"] = "you_unheard", note = "note" },
    out = {},
    told = { told = "away" },
}

-- Whole days between two stamps of game minutes.
local function days(from, to) return math.max(0, math.floor((to - from) / Others.DAY)) end
-- "today", "yesterday", "3 days ago". first: at the head of a line ("Today").
function Others.when(at, now, first)
    local d = days(at or now, now)
    local k = first and "on_" or "when_"
    if d < 1 then return T(k .. "today") end
    if d < 2 then return T(k .. "yesterday") end
    return T(k .. "days", tostring(d))
end

-- What you call them: by whoever speaks for them, by somebody of them whose name you know, or,
-- when they are two and you have met both, by the two of them.
function Others.name(q, p)
    local Talk, Store = HN.Talk, HN.Store
    local ids = HN.Group.members(q.gid)
    if #ids == 2 and q.n == 2 then
        local a, b = Store.get(ids[1]), Store.get(ids[2])
        if a ~= nil and b ~= nil then
            local ka, kb = Talk.knowsName(a, p), Talk.knowsName(b, p)
            if ka and kb then return T("name_two", Talk.nameFor(a, p), Talk.nameFor(b, p)) end
            if ka then return T("name_two_one", Talk.nameFor(a, p)) end
            if kb then return T("name_two_one", Talk.nameFor(b, p)) end
            return T("name_two_none")
        end
    end
    if q.voice ~= nil and Talk.knowsName(q.voice, p) then return T("name_voice", Talk.nameFor(q.voice, p)) end
    if q.first ~= nil and Talk.knowsName(q.first, p) then return T("name_with", Talk.nameFor(q.first, p)) end
    for i = 1, #ids do
        local r = Store.get(ids[i])
        if r ~= nil and Talk.knowsName(r, p) then return T("name_with", Talk.nameFor(r, p)) end
    end
    return T("name_none")
end

-- Which way from (px, py), as the map has it: north is less y, east is more x. One of n, ne, e,
-- se, s, sw, w, nw. (0.414: the tangent of half of the eighth of a circle each of them gets.)
function Others.way(px, py, x, y)
    local dx, dy = x - px, y - py
    local ax, ay = math.abs(dx), math.abs(dy)
    local ns, ew = dy < 0 and "n" or "s", dx > 0 and "e" or "w"
    if ax < ay * 0.414 then return ns end
    if ay < ax * 0.414 then return ew end
    return ns .. ew
end
-- Where they live, from where you stand: a direction and steps, to the nearest ten.
function Others.where(q, p)
    if q.at == nil then return T("where_unknown") end
    local px, py = p:getX(), p:getY()
    local d = math.sqrt(HN.dist2(px, py, q.at.x, q.at.y))
    if d < Others.HERE then return T("where_here") end
    return T("where", T("dir_" .. Others.way(px, py, q.at.x, q.at.y)), tostring(math.floor(d / 10 + 0.5) * 10))
end

-- One thing that passed between you: when, what it was, what came of it.
function Others.logLine(e, now)
    -- (a nil is never looked up: "" is in none of the lists)
    local k, res = e.k or "", e.res or ""
    local how = HOW[e.how or ""] and e.how or "in"
    local did = (DID[k] or DID_ONE[how .. "_" .. k]) and T("did_" .. how .. "_" .. k) or T("did_other")
    local by = CAME[how][k]
    local came = by ~= nil and by[res] or nil
    if came == nil and k ~= "raid" then came = CAME_ANY[how][res] end
    return T("log", Others.when(e.at, now, true), did, T("came_" .. (came or "nothing")))
end

-- Everything known about one of them, as sentences: { { text, dim } }.
function Others.about(q, p, now)
    local out = {}
    local function say(text, dim) out[#out + 1] = { text = text, dim = dim == true } end
    if q.n == 1 then say(T("met_one")) elseif q.n > 1 then say(T("met", tostring(q.n))) end -- (0: you know them only by what was said or left)
    say(Others.where(q, p))
    if q.w ~= nil and WORDS[q.w] then say(T("took_" .. q.w, Others.when(q.wAt, now, false))) else say(T("took_none")) end
    if q.owe ~= nil then say(T("owe", T("kind_" .. (KINDS[q.owe] and q.owe or "stuff")))) end
    if q.owed ~= nil then say(T("owed", T("kind_" .. (KINDS[q.owed] and q.owed or "stuff")))) end
    if q.truce ~= nil and q.truce > now then
        local left = q.truce - now
        local n = math.floor(left / Others.DAY + 0.5)
        if left < Others.DAY then say(T("truce_soon"))
        elseif n <= 1 then say(T("truce_day"))
        else say(T("truce_days", tostring(n))) end
    end
    if q.promise ~= nil and q.promise > now then say(T("promise")) end
    if #q.log == 0 then say(T("log_none"), true)
    else
        say(T("log_head"), true)
        for i = 1, #q.log do say(Others.logLine(q.log[i], now)) end
    end
    return out
end

-- Where you stand with your own people (HN_Lead), as one sentence; nil when you live alone, or
-- nobody in particular leads. A name only when you know it, as everywhere in this window.
function Others.stand(p, now)
    local Lead, Group, Grudge, Store, Talk = HN.Lead, HN.Group, HN.Grudge, HN.Store, HN.Talk
    if Lead == nil or Group == nil or Grudge == nil or Store == nil or Talk == nil then return nil end
    local key = Grudge.key(p)
    local gid = Group.of(key)
    if gid == nil then return nil end
    local who = Lead.of(gid, now)
    if who == nil then return nil end
    if who ~= key then
        local r = Store.get(who)
        if r == nil then return nil end
        if Talk.knowsName(r, p) then return T("lead_theirs", Talk.nameFor(r, p)) end
        return T("lead_theirs_noname")
    end
    local id, how = Lead.second(gid, now)
    local r = id ~= nil and Store.get(id) or nil
    if r == nil then
        -- (your people wait for you to name somebody: HN_Ways)
        if HN.Ways ~= nil and #Group.members(gid) > 0 and HN.Ways.second(gid, key) == "chosen" then return T("lead_waiting") end
        return T("lead_alone")
    end
    local k = how == "chosen" and "lead_chosen" or "lead_voted"
    if Talk.knowsName(r, p) then return T(k, Talk.nameFor(r, p)) end
    return T(k .. "_noname")
end
-- (a fault in it costs that sentence, not the window)
local function stand(p, now) return HN.tryOnce("othersui.stand", Others.stand, p, now) end

-- The groups you know (HN_Parley), the ones you have had most to do with first.
function Others.list(p, now)
    if HN.Parley == nil or HN.Grudge == nil or HN.Group == nil then return {} end
    return HN.Parley.known(HN.Grudge.key(p), now)
end

-- Everything that would change what is shown, as one text: another one, and it is laid out again.
-- (Where you are counts only while you know where one of them lives; the hour, for "yesterday".
-- Who leads your own people and who is second: as the sentence that is shown.)
local function sum(list, p, now)
    local core = getCore()
    local s = Options.look() .. "|" .. core:getScreenWidth() .. "x" .. core:getScreenHeight() .. "|" .. getTextManager():getFontHeight(FONT) .. "|" .. math.floor(now / 60) .. "|" .. tostring(Others.key())
        .. "|" .. (stand(p, now) or "")
    local far = false
    for i = 1, #list do
        local q = list[i]
        local e = q.log[1]
        if q.at ~= nil then far = true end
        s = s .. "|" .. q.gid .. ":" .. q.n .. ":" .. Others.name(q, p) .. ":" .. tostring(q.w) .. ":" .. tostring(q.wAt) .. ":" .. tostring(q.owe) .. ":" .. tostring(q.owed) .. ":" .. tostring(q.truce) .. ":" .. tostring(q.promise)
            .. ":" .. (q.at ~= nil and q.at.x .. "," .. q.at.y or "") .. ":" .. #q.log .. (e ~= nil and tostring(e.at) .. tostring(e.k) .. tostring(e.res) or "")
    end
    if far then s = s .. "|" .. math.floor(p:getX() / Others.CELL) .. "," .. math.floor(p:getY() / Others.CELL) end
    return s
end

local function fit(text, w) -- (cut short, with dots, when it is too long)
    local tm = getTextManager()
    if tm:MeasureStringX(FONT, text) <= w then return text end
    while #text > 4 and tm:MeasureStringX(FONT, text .. "...") > w do text = string.sub(text, 1, #text - 1) end
    return text .. "..."
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------

local Win = ISPanel:derive("HNOthersWindow")
Others.Win = Win

function Win:new()
    local o = ISPanel.new(self, 0, 0, 400, 300)
    o.background = false
    o.sel, o.selGid, o.openGid, o.top, o.last = nil, nil, nil, 1, 1
    o.groups, o.items, o.empty, o.lead = {}, {}, {}, {}
    o:setWantKeyEvents(true)
    return o
end

-- Where everything goes: plain numbers in, plain numbers out. Widths first, for the lines are
-- broken to them; Others.tall then, when it is known how much there is to show.
function Others.layout(sw, sh, f, S)
    local L = {}
    L.pad = math.floor(f * 0.9)
    L.w = math.floor(math.max(340, math.min(f * Others.WIDE, sw * Others.MOST_W)))
    L.bar = S.bar ~= nil and f + 8 or 0
    L.headY = L.bar + L.pad
    L.listY = L.headY + (S.bar == nil and f + math.floor(f * 0.6) or 0) -- (no bar: the title is a line of its own)
    L.rowH = f + math.floor(f * 0.7)
    L.step = L.rowH + S.gap * 4
    L.rowX = S.inset * L.pad
    L.rowW = L.w - L.rowX * 2
    L.textX = L.rowX + f * 2 + math.floor(f / 3) -- (where Style.row puts a row's words: what is under it lines up)
    L.textW = L.rowW - (L.textX - L.rowX) - f
    L.rowTextY = math.floor((L.rowH - f) / 2)
    L.before, L.after = math.floor(f * 0.3), math.floor(f * 0.6)
    return L
end
-- content: the height of all there is to show. More than fits: the list is as high as it may be.
-- head: how many lines stand above the list (where you stand with your own people): the list
-- begins under them.
function Others.tall(L, sh, f, content, head)
    L.leadY = L.listY
    if head ~= nil and head > 0 then L.listY = L.listY + head * f + L.after end
    local foot = f + L.pad
    local most = math.floor(sh * Others.MOST_H) - L.listY - foot - math.floor(L.pad / 2)
    L.listH = math.max(L.step, math.min(content, most))
    L.footY = L.listY + L.listH + math.floor(L.pad / 2)
    L.h = L.footY + foot
    return L
end

-- Build everything that is drawn. When it opens, on a click, and when the watch saw a change.
function Win:fill(list, now, s)
    local p = you()
    if p == nil then return end
    now = now or HN.Group.now()
    list = list or Others.list(p, now)
    self.sum = s or sum(list, p, now)
    local S = Style.get(Options.look())
    self.S = S
    local tm, core = getTextManager(), getCore()
    local f = tm:getFontHeight(FONT)
    self.f = f
    local sh = core:getScreenHeight()
    local L = Others.layout(core:getScreenWidth(), sh, f, S)
    self.L = L
    self.title = T("title")
    self.titleW = tm:MeasureStringX(FONT, self.title)
    -- the rows, and under the open one what you know of them: one list of things to draw, top to bottom
    local groups, items, tall, open = {}, {}, 0, false
    self.sel = nil
    for i = 1, #list do
        local q = list[i]
        local word = q.w ~= nil and WORDS[q.w] and T("word_" .. q.w) or ""
        local g = { gid = q.gid, word = word, wordW = word ~= "" and tm:MeasureStringX(FONT, word) or 0, open = q.gid == self.openGid }
        g.name = fit(Others.name(q, p), L.textW - g.wordW - f)
        groups[i] = g
        if q.gid == self.selGid then self.sel = i end
        items[#items + 1] = { row = i, h = L.step }
        g.item = #items
        tall = tall + L.step
        if g.open then
            open = true
            items[#items + 1] = { h = L.before }
            tall = tall + L.before
            local lines = Others.about(q, p, now)
            for j = 1, #lines do
                local wrapped = HN.TalkUI.wrap(lines[j].text, FONT, L.textW)
                for k = 1, #wrapped do
                    items[#items + 1] = { text = wrapped[k], dim = lines[j].dim, h = f }
                    tall = tall + f
                end
            end
            items[#items + 1] = { h = L.after }
            tall = tall + L.after
        end
        g.to = #items
    end
    self.groups, self.items = groups, items
    if not open then self.openGid = nil end -- (they are gone, or with you now)
    if self.sel == nil then self.selGid = nil end
    self.empty = {}
    if #list == 0 then
        self.empty = HN.TalkUI.wrap(T("empty"), FONT, L.w - L.pad * 2)
        tall = #self.empty * f
    end
    -- where you stand with your own people: above the list and not of it
    local own = stand(p, now)
    self.lead = own ~= nil and HN.TalkUI.wrap(own, FONT, L.w - L.pad * 2) or {}
    Others.tall(L, sh, f, tall, #self.lead)
    -- the last place the list can be turned to: from there on everything fits
    local last, room = #items + 1, L.listH
    while last > 1 and items[last - 1].h <= room do
        last = last - 1
        room = room - items[last].h
    end
    self.last = math.max(1, math.min(last, #items))
    self.top = math.max(1, math.min(self.top, self.last))
    self.foot = fit(T("foot", getKeyName(Others.key())), L.w - L.pad * 2)
    self:setWidth(L.w)
    self:setHeight(L.h)
    self:place()
end

-- At the left, above the middle, till you drag it somewhere.
function Win:place()
    local core = getCore()
    local sw, sh = core:getScreenWidth(), core:getScreenHeight()
    local x, y = self.f * 6, math.floor(sh * 0.2)
    if Others.spot ~= nil then x, y = Others.spot.x * sw, Others.spot.y * sh end
    self:setX(math.floor(math.max(0, math.min(sw - self.L.w, x))))
    self:setY(math.floor(math.max(0, math.min(sh - self.L.h, y))))
end

function Win.draw(self)
    local S, L, f = self.S, self.L, self.f
    if L == nil then return end
    Style.frame(self, S, 0, 0, L.w, L.h)
    Style.bar(self, S, 0, 0, L.w, L.bar, self.title, self.titleW, FONT, f)
    local d = S.dim
    if L.bar == 0 then -- (a look without a bar: the title and the close box are ours to draw)
        Style.text(self, S, S.line, self.title, L.pad, L.headY, FONT)
        self:drawTextCentre("x", L.w - L.pad, L.headY - 1, d[1], d[2], d[3], 1, FONT)
    end
    local items = self.items
    for i = 1, #self.lead do Style.text(self, S, S.text, self.lead[i], L.pad, L.leadY + (i - 1) * f, FONT) end
    local y, bottom = L.listY, L.listY + L.listH
    for i = 1, #self.empty do Style.text(self, S, d, self.empty[i], L.pad, y + (i - 1) * f, FONT) end
    for i = self.top, #items do
        local it = items[i]
        if y + it.h > bottom then break end
        if it.row ~= nil then
            local g = self.groups[it.row]
            local on = it.row == self.sel
            Style.row(self, S, L.rowX, y, L.rowW, L.rowH, g.open and "-" or "+", g.name, on, FONT, f)
            if g.wordW > 0 then Style.text(self, S, on and S.textHot or d, g.word, L.rowX + L.rowW - f - g.wordW, y + L.rowTextY, FONT) end
        elseif it.text ~= nil then
            Style.text(self, S, it.dim and d or S.text, it.text, L.textX, y, FONT)
        end
        y = y + it.h
    end
    if self.last > 1 then -- (more than fits: how far down you are)
        local n = #items
        self:drawRect(L.w - 3, L.listY + math.floor(L.listH * (self.top - 1) / n), 2, math.floor(L.listH * (n - self.last + 1) / n), 0.6, d[1], d[2], d[3])
    end
    Style.text(self, S, d, self.foot, L.pad, L.footY, FONT)
end

-- Is anything different? Twice a second while it is open.
function Win:watch()
    local ms = getTimestampMs()
    if self.lookAt ~= nil and ms < self.lookAt and self.lookAt - ms <= Others.LOOK_MS then return end
    self.lookAt = ms + Others.LOOK_MS
    local p = you()
    if p == nil or p:isDead() then return Others.close() end
    local now = HN.Group.now()
    local list = Others.list(p, now)
    local s = sum(list, p, now)
    if s ~= self.sum then self:fill(list, now, s) end
end
function Win:prerender()
    if HN.disabled["othersui.draw"] or HN.disabled["othersui.watch"] then return Others.close() end
    HN.tryOnce("othersui.watch", Win.watch, self)
    if Others.open then HN.tryOnce("othersui.draw", Win.draw, self) end
end
function Win:render() end

---------------------------------------------------------------------------
-- Mouse, keys, controller
---------------------------------------------------------------------------

-- What is under the mouse: "row", i | "close" | nil (there the window is dragged).
function Win:under(x, y)
    local L = self.L
    if L == nil then return nil end
    if L.bar > 0 then
        if y <= L.bar then
            local cx, cw = Style.closeAt(self.S, 0, L.w, L.bar)
            if x >= cx and x <= cx + cw then return "close" end
            return nil
        end
    elseif y <= L.headY + self.f and x >= L.w - L.pad * 2 then return "close" end
    if x < L.rowX or x >= L.rowX + L.rowW or y < L.listY then return nil end
    local at, bottom = L.listY, L.listY + L.listH
    for i = self.top, #self.items do
        local it = self.items[i]
        if at + it.h > bottom then break end
        if y < at + it.h then
            if it.row ~= nil and y < at + L.rowH then return "row", it.row end
            return nil
        end
        at = at + it.h
    end
    return nil
end
-- Is everything down to this one in sight, as the list is turned now?
function Win:shows(to)
    if to < self.top then return false end
    local h = 0
    for i = self.top, to do h = h + self.items[i].h end
    return h <= self.L.listH
end
-- Turn the list so that this row is in sight, and as much of what is under it as fits.
function Win:reveal(i)
    local g = self.groups[i]
    if g == nil then return end
    if g.item < self.top then self.top = g.item return end
    while self.top < g.item and not self:shows(g.to) do self.top = self.top + 1 end
end
-- Open this row, or shut it when it is the open one.
function Win:pick(i)
    local g = self.groups[i]
    if g == nil then return end
    if self.openGid == g.gid then self.openGid = nil else self.openGid = g.gid end
    self.selGid = g.gid
    self:fill()
    if self.sel ~= nil then self:reveal(self.sel) end
end
function Win:does(what, i)
    if what == "row" then self:pick(i)
    elseif what == "close" then Others.close() end
end
function Win:hover()
    local what, i = self:under(self:getMouseX(), self:getMouseY())
    self.sel = what == "row" and i or nil
    self.selGid = self.sel ~= nil and self.groups[self.sel].gid or nil
end
function Win:onMouseDown(x, y)
    self.down, self.downI = self:under(x, y)
    self.moving, self.moved = self.down == nil, false
    self:bringToTop()
    return true
end
function Win:onMouseUp(x, y)
    if self.moving then return self:dropped() end
    local what, i = self:under(x, y)
    local down, di = self.down, self.downI
    self.down = nil
    if what ~= nil and what == down and i == di then self:does(what, i) end
    return true
end
function Win:onMouseUpOutside() self.down = nil if self.moving then self:dropped() end end
function Win:dropped()
    self.moving = false
    if not self.moved then return true end
    local core = getCore()
    Others.spot = { x = self.x / core:getScreenWidth(), y = self.y / core:getScreenHeight() }
    self:place()
    Others.saveSpot()
    return true
end
function Win:onMouseMove(dx, dy)
    if self.moving then
        if dx ~= 0 or dy ~= 0 then self.moved = true self:setX(self.x + dx) self:setY(self.y + dy) end
        return true
    end
    if dx ~= 0 or dy ~= 0 then self:hover() end
    return true
end
function Win:onMouseMoveOutside(dx, dy)
    if self.moving then self.moved = true self:setX(self.x + dx) self:setY(self.y + dy) return end
    self.sel, self.selGid = nil, nil
end
function Win:onMouseWheel(del)
    self.top = math.max(1, math.min(self.last, self.top + (del > 0 and 1 or -1)))
    self:hover()
    return true
end
function Win:onRightMouseUp() return true end
function Win:onRightMouseDown() return true end

function Win:isKeyConsumed(key) return key == Keyboard.KEY_ESCAPE or key == Others.key() end
function Win:onKeyRelease(key)
    if key == Keyboard.KEY_ESCAPE or key == Others.key() then return Others.close() end
end

function Win:move(by)
    local n = #self.groups
    if n == 0 then return end
    local i = (self.sel or (by > 0 and 0 or n + 1)) + by
    if i < 1 then i = n elseif i > n then i = 1 end
    self.sel, self.selGid = i, self.groups[i].gid
    self:reveal(i)
end
function Win:onJoypadDirUp() self:move(-1) end
function Win:onJoypadDirDown() self:move(1) end
function Win:onJoypadDown(button)
    if button == Joypad.AButton then if self.sel ~= nil then self:pick(self.sel) end
    elseif button == Joypad.BButton then Others.close() end
end

---------------------------------------------------------------------------
-- Opening and shutting
---------------------------------------------------------------------------

Others.spot, Others.spotRead = nil, false
function Others.loadSpot()
    if Others.spotRead then return end
    Others.spotRead = true
    HN.tryOnce("othersui.loadSpot", function()
        local store = getModStorage()
        if not store:exists(Others.FILE) then return end
        local r = store:reader(Others.FILE)
        if r == nil then return end
        local text = r:readLine()
        r:close()
        local x, y = string.match(text or "", "^others (%d+) (%d+)")
        if x ~= nil then Others.spot = { x = tonumber(x) / 10000, y = tonumber(y) / 10000 } end
    end)
end
function Others.saveSpot()
    HN.tryOnce("othersui.saveSpot", function()
        local w = getModStorage():writer(Others.FILE)
        w:write("others " .. math.floor(Others.spot.x * 10000 + 0.5) .. " " .. math.floor(Others.spot.y * 10000 + 0.5) .. "\n")
        w:close()
    end)
end

local function pad() return JoypadState ~= nil and JoypadState.players ~= nil and JoypadState.players[1] ~= nil end
function Others.show()
    if Others.open then return end
    local p = you()
    if p == nil or p:isDead() then return end
    Others.loadSpot()
    Others.open = true
    local _, ok = HN.try("othersui.window", function()
        if Others.win == nil then
            Others.win = Win:new()
            Others.win:initialise()
        end
        local w = Others.win
        w.sel, w.selGid, w.top, w.moving, w.lookAt = nil, nil, 1, false, nil
        w:addToUIManager()
        w:setVisible(true)
        w:fill()
        w:bringToTop()
        if pad() then
            Others.back = getJoypadFocus(0)
            setJoypadFocus(0, w)
        end
    end)
    if not ok then Others.close() end
end
function Others.close()
    if not Others.open then return end
    Others.open = false
    local w = Others.win
    if w == nil then return end
    HN.tryOnce("othersui.away", function()
        w:setVisible(false)
        w:removeFromUIManager()
    end)
    local back = Others.back
    Others.back = nil
    if not pad() then return end
    HN.tryOnce("othersui.focus", function()
        if getJoypadFocus(0) ~= w then return end
        -- (to what was behind it, if that is still there; else your character)
        if back ~= nil and (back == w or back:getIsVisible() ~= true) then back = nil end
        setJoypadFocus(0, back)
    end)
end
function Others.toggle() if Others.open then Others.close() else Others.show() end end

-- Once per key press: one compare unless it is our key. (While it is open the key goes to the window.)
function Others.onKeyPressed(key)
    if key ~= Others.key() or not RT.active or Others.open then return end
    if MainScreen ~= nil and MainScreen.instance ~= nil and MainScreen.instance:isReallyVisible() then return end
    HN.tryOnce("othersui.show", Others.show)
end
function Others.reset()
    Others.close()
    Others.win = nil
end
-- Your character dies: the group passes on (HN_Lead: to your second, or it is one fewer in a house
-- somebody else leads). Once for a death; the game sends it only for a player of this machine.
function Others.onDeath(player)
    if player == nil or not RT.active or HN.Lead == nil or HN.Grudge == nil then return end
    HN.tryOnce("lead.death", HN.Lead.youDied, HN.Grudge.key(player))
end
Events.OnKeyPressed.Add(Others.onKeyPressed)
Events.OnGameStart.Add(Others.reset)
Events.OnPlayerDeath.Add(Others.onDeath)

return Others
