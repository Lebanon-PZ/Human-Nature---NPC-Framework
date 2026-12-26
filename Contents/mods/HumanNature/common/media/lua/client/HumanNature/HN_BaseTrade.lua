-- HN_BaseTrade.lua (v0.3.40, bases-plan.md B10): the base mode's tab for other people: trade with them, and
-- all else there is between groups (HN_Deal).
--
-- (Joe, 2026-12-25: "This ui is the hub of your entire base, trading, etc".)
--
--   first     whoever is near you, to swap with there and then (the swap panel of the talk window); the
--             radio, when you have one; and the groups you know of, nearest first, each with one word for how
--             they stand with you
--   a group   what you can send people there for, and who goes. At the left what you are after. What can't be
--             done is dim and says why. The bright one sends them
--
-- What you give is what lies in the trade stall (Zones). No number of what they think of you is ever shown.
-- Call rate: filled like any tab, twice a second while it is open. Everybody's body once for each fill.

require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_BaseMode"
require "HumanNature/HN_BaseHome"
require "HumanNature/HN_Deal"

local HN = HumanNature
local BM, Base, Deal, Group, Envoy, Store, Places, RT = HN.BaseMode, HN.Base, HN.Deal, HN.Group, HN.Envoy, HN.Store, HN.Places, HN.RT
local T = BM.T

local Tr = {}
HN.BaseTrade = Tr
Tr.NEAR = 15
Tr.side, Tr.k, Tr.want, Tr.who = nil, "trade", "food", nil -- the group that is open, what for, what is wanted, who goes (nil: the readiest)
Tr.PIC = { trade = "trade", gift = "gift", ask = "talk", truce = "peace", warn = "warn", demand = "demand", raid = "raid" }

local DIR = { "e", "se", "s", "sw", "w", "nw", "n", "ne" }
-- "about 60 steps north-east" (the map's directions)
function Tr.where(h)
    if h == nil then return T("deal_nohome") end
    local p = BM.me()
    local dx, dy = h.x - p:getX(), h.y - p:getY()
    local d = math.sqrt(dx * dx + dy * dy)
    if d < 15 then return T("deal_here") end
    local a = math.floor(math.atan2(dy, dx) / (math.pi / 4) + 0.5)
    return T("deal_way", T("dir_" .. DIR[HN.mod(a, 8) + 1]), math.floor(d / 10 + 0.5) * 10)
end
local function sideCard(c, side, home)
    c.title(Group.name(side))
    c.line(Tr.where(home))
    local word = Deal.word(BM.key(), side)
    c.line(T("stand_" .. word), word == "odds" or word == "enemies")
    local w = Deal.wares(BM.key(), side)
    if w.shut then c.line(T("deal_shut"), true) end
    if w.wants ~= nil then c.need(nil, T("deal_lack"), T("want_" .. w.wants)) end
    if w.has ~= nil then
        local l = {}
        for _, k in ipairs(Deal.WANT) do if w.has[k] then l[#l + 1] = T("want_" .. k) end end
        if #l > 0 then c.need(nil, T("deal_have"), table.concat(l, ", ")) end
    end
    local gid = Deal.gid(BM.key())
    if gid ~= nil and Envoy.truce(gid, side) ~= nil then c.line(T("deal_truce")) end
    if gid ~= nil and #Envoy.pacts(side, gid, "debt") > 0 then c.line(T("deal_theyowe")) end
    if gid ~= nil and #Envoy.pacts(gid, side, "debt") > 0 then c.line(T("deal_youowe"), true) end
    for i = w.log ~= nil and #w.log or 0, math.max(1, (w.log ~= nil and #w.log or 0) - 2), -1 do
        local e = w.log[i]
        c.line(T("go_" .. e.k) .. ": " .. T("out_" .. (Deal.RES[e.res] or "nothing")) .. " (" .. HN.BaseHome.ago(e.at) .. ")")
    end
end
-- Whoever is ticked, or the readiest.
local function chosen(list)
    local out = {}
    for i = 1, #list do
        local id = list[i].r.id
        if list[i].no == nil and (Tr.who == nil and #out < Deal.MANY[Tr.k] or Tr.who ~= nil and Tr.who[id]) then out[#out + 1] = id end
    end
    return out
end
Tr.chosen = chosen

-- Swap with somebody who stands near: the talk window with its swap panel.
function Tr.swap(id)
    BM.close()
    RT.after(0.2, function()
        if HN.TalkUI == nil then return end
        local why = HN.TalkUI.talkTo(id)
        if why == nil then HN.tryOnce("basetrade.panel", HN.SidePanel.show, "trade", id) end
    end)
end

local tab = { none = "none_deal", kindKey = "want" }
tab.kinds = function() if Tr.side == nil or not Deal.WANTS[Tr.k] then return nil, nil end BM.want = Tr.want return Deal.WANT, "want_" end
tab.pickKind = function(k) Tr.want, BM.want = k, k end
tab.fill = function(add)
    local p, key = BM.me(), BM.key()
    if Tr.side ~= nil and (Group.get(Tr.side) == nil or Group.isYours(Tr.side)) then Tr.side = nil end
    if Tr.side == nil then
        local head = T("head_near")
        local ids = {}
        for id in pairs(RT.bodies) do ids[#ids + 1] = id end
        table.sort(ids)
        for _, id in ipairs(ids) do
            local r, b = Store.get(id), RT.bodies[id]
            if r ~= nil and HN.Body.isAlive(b) and math.floor(b:getZ()) == math.floor(p:getZ()) and HN.dist2(p:getX(), p:getY(), b:getX(), b:getY()) <= Tr.NEAR * Tr.NEAR and HN.dist2(p:getX(), p:getY(), b:getX(), b:getY()) > 0 then
                local st = RT.walkState(id)
                local why = (st.asleep or HN.Needs.asleep(r)) and "asleep" or HN.Goals.urgent(st) and "busy" or nil
                add({ key = "s_" .. id, pic = "people", who = id, head = head, name = HN.Talk.nameFor(r, p), note = T("deal_swap"), off = why, act = function() Tr.swap(id) end, card = function(c) c.title(HN.Talk.nameFor(r, p)) c.line(T("about_swap")) end })
                head = nil
            end
        end
        if HN.RadioUI ~= nil then
            local d = HN.RadioUI.carried(p)
            add({ key = "radio", pic = "radio", head = head, name = T("deal_radio"), off = d == nil and "noradio" or nil, act = function() BM.close() RT.after(0.2, function() HN.RadioUI.show() end) end, card = function(c) c.title(T("deal_radio")) c.line(T("about_radio")) end })
        end
        head = T("head_groups")
        for _, q in ipairs(Deal.known(key, p:getX(), p:getY())) do
            add({ key = "g_" .. q.id, pic = "folk", head = head, name = Group.name(q.id), note = T("standshort_" .. Deal.word(key, q.id)), dull = q.home == nil, light = nil,
                act = function() Tr.side, Tr.who = q.id, nil end, card = function(c) sideCard(c, q.id, q.home) end })
            head = nil
        end
        if head ~= nil then add({ key = "nogroups", pic = "folk", head = head, name = T("deal_none"), off = "nogroups", card = function(c) c.title(T("deal_none")) c.line(T("about_nogroups")) end }) end
        return
    end
    -- one group: what for, and who
    local side, home = Tr.side, Deal.home(key, Tr.side)
    local list = Deal.goers(BM.base, side, Tr.k)
    local ids = chosen(list)
    add({ key = "back", pic = "leave", head = Group.name(side), name = T("deal_back"), act = function() Tr.side, Tr.who = nil, nil end, card = function(c) sideCard(c, side, home) end })
    for _, k in ipairs(Deal.KINDS) do
        add({ key = "k_" .. k, pic = Tr.PIC[k], name = T("go_" .. k), sub = Tr.k == k and T("deal_picked") or nil, act = function() Tr.k, Tr.who = k, nil end, tint = Tr.k == k and BM.LAND or nil, card = function(c)
            c.title(T("go_" .. k))
            c.line(T("about_go_" .. k))
            if Deal.TAKES[k] and Deal.gid(key) ~= nil and Envoy.truce(Deal.gid(key), side) ~= nil then c.line(T("deal_breaks"), true) end
            if Deal.GOODS[k] then
                local l, by, order = Deal.stall(BM.base), {}, {}
                for i = 1, #l do local t = l[i].item:getFullType() if by[t] == nil then by[t], order[#order + 1] = 0, t end by[t] = by[t] + 1 end
                for i = 1, math.min(4, #order) do local e = BM.item(order[i]) c.need(e.tex, e.name, tostring(by[order[i]])) end
                if #order == 0 then c.line(T("no_stallempty"), k ~= "truce") end
                if #order > 1 then c.line(T("deal_onekind")) end
            end
        end })
    end
    local out = Deal.busy(BM.base, key)
    if out then
        add({ key = "callback", pic = "leave", head = T("head_goers"), name = T("deal_callback"), act = function() Deal.callBack(BM.id) end, card = function(c) c.title(T("deal_callback")) c.line(T("about_callback")) end })
        return
    end
    local why = Deal.no(BM.id, key, side, Tr.k, ids)
    add({ key = "send", pic = "go", head = T("head_goers"), name = T("deal_send"), off = why, on = why == nil, act = function()
        local ok, no = Deal.send(BM.id, key, side, Tr.k, ids, Tr.want)
        if ok then Tr.who = nil else HN.log("not sent: " .. tostring(no)) end
    end, card = function(c)
        c.title(T("deal_send"))
        c.line(T("about_go_" .. Tr.k))
        if Deal.WANTS[Tr.k] then c.need(nil, T("deal_after"), T("want_" .. Tr.want)) end
        for i = 1, #ids do c.need(nil, HN.Talk.nameFor(Store.get(ids[i]), p), "") end
    end })
    local on = {}
    for i = 1, #ids do on[ids[i]] = true end
    for _, q in ipairs(list) do
        local id = q.r.id
        add({ key = "w_" .. id, pic = "people", who = id, name = HN.Talk.nameFor(q.r, p), note = on[id] and T("deal_goes") or nil, off = q.no, tint = on[id] and BM.LAND or nil, act = function()
            local w = {}
            for k in pairs(on) do w[k] = true end
            if w[id] then w[id] = nil else
                w[id] = true
                local n = 0
                for _ in pairs(w) do n = n + 1 end
                if n > Deal.MANY[Tr.k] then w = { [id] = true } end
            end
            Tr.who = w
        end, card = function(c) c.title(HN.Talk.nameFor(q.r, p)) c.line(T(q.no == nil and "about_goer" or "no_" .. q.no)) end })
    end
end
BM.tabs.trade = tab
Events.OnGameStart.Add(function() Tr.side, Tr.k, Tr.want, Tr.who = nil, "trade", "food", nil end)
for i, k in ipairs(BM.order) do if k == "stores" then table.insert(BM.order, i + 1, "trade") break end end

return Tr
