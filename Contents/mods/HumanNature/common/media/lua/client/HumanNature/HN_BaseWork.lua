-- HN_BaseWork.lua (v0.3.43): the Work tab of the base mode: what each of your people does first.
--
-- (Joe, 2026-12-25: "is there rimworld priorities yet or no?") A row for everybody, a column for every
-- work. Pick a number at the left and paint it into the boxes with the mouse: 1 first of all, 2 often, 3 when
-- there is time (where everybody begins), 4 last, and never. A click on a name does the whole row, one on a
-- work the whole column. The thin line at the foot of a box is how good they are at it.
-- What the numbers do: Zone.RANK, Zone.setRank (HN_Zone), Watch.turn (HN_Watch).
--
-- For add-ons: put a work into Zone.JOBS, its skill (if any) into Tab.SKILL, and the words IGUI_HNB_work_<k>
-- and IGUI_HNB_about_work_<k>.
--
-- Call rate: only while the tab is open; each frame a dozen rows of seven boxes at most.

require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_BaseMode"
require "HumanNature/HN_BaseHome"

local HN = HumanNature
local BM, Zone, Style = HN.BaseMode, HN.Zone, HN.Style
local T = BM.T

local Tab = {}
HN.BaseWork = Tab

Tab.KINDS = { "1", "2", "3", "4", "0" }
Tab.SKILL = { watch = "Aiming", build = "Woodwork", chop = "Axe", farm = "Farming", out = "PlantScavenging" }
Tab.PIC = { watch = "post", build = "build", sort = "drop", clear = "dump", chop = "wood", farm = "garden", out = "go" }
-- (how much of the light colour a box has: what comes first stands out)
Tab.SHADE = { 0.62, 0.34, 0.12, 0.05 }
Tab.brush = "1"
Tab.first, Tab.row, Tab.col = 0, 1, 1

local tab = { rows = 0, none = "none_people", kindKey = "rankBrush", fill = function() end }
tab.kinds = function() BM.rankBrush = Tab.brush return Tab.KINDS, "rank_" end
tab.pickKind = function(k) Tab.brush = k BM.rankBrush = k end
BM.addTab("work", tab)

-- Who lives there (as it was when the screen was last filled, twice a second).
local function folk()
    local out = {}
    for _, id in ipairs(BM.folk or {}) do local r = HN.Store.get(id) if r ~= nil then out[#out + 1] = r end end
    return out
end
-- Name width, box width, row height, height of the head, rows that fit.
local function grid(w, h)
    local L = BM.L
    local name = math.floor(L.f * 7.5)
    local rh = L.f + 9
    local top = L.s * 2 + 10
    return name, math.floor((w - name) / #Zone.JOBS), rh, top, math.max(1, math.floor((h - top) / rh))
end
-- The row (0: the head) and the column (0: the name) at this spot of the tab; nil: neither.
local function cell(x, y)
    local name, cw, rh, top, n = grid(BM.ownAt[3], BM.ownAt[4])
    local c = x < name and 0 or math.floor((x - name) / cw) + 1
    if x < 0 or y < 0 or c > #Zone.JOBS then return nil end
    if y < top then return 0, c end
    local r = math.floor((y - top) / rh) + 1
    if r > n or r + Tab.first > #folk() then return nil end
    return r + Tab.first, c
end
Tab.cell = cell
local function paint(r, c)
    local people, n = folk(), tonumber(Tab.brush)
    for i = 1, #people do
        for k = 1, #Zone.JOBS do
            if (r == 0 or r == i) and (c == 0 or c == k) then Zone.setRank(people[i], Zone.JOBS[k], n) end
        end
    end
end
function tab.press(x, y)
    local r, c = cell(x, y)
    if r == nil or r == 0 and c == 0 then return end
    paint(r, c)
    if r > 0 and c > 0 then Tab.drag = { r = r, c = c } end
end
function tab.release() Tab.drag = nil end
function tab.wheel(by) Tab.first = math.max(0, math.min(math.max(0, #folk() - 1), Tab.first + by)) end
function tab.padMove(dx, dy)
    Tab.col = HN.mod(Tab.col - 1 + dx, #Zone.JOBS) + 1
    Tab.row = math.max(1, math.min(math.max(1, #folk()), Tab.row + dy))
    local _, _, _, _, n = grid(BM.ownAt[3], BM.ownAt[4])
    if Tab.row <= Tab.first then Tab.first = Tab.row - 1 elseif Tab.row > Tab.first + n then Tab.first = Tab.row - n end
end
function tab.padA() paint(Tab.row, Tab.col) end

local function skill(r, k)
    local s = Tab.SKILL[k]
    return s ~= nil and Perks[s] ~= nil and HN.Skills.level(r, s) or nil
end
-- What the card says about the box pointed at: a key for it, a title, a line.
function tab.about()
    local r, c = Tab.hotR, Tab.hotC
    if r == nil or r == 0 and c == 0 then return nil end
    local rec, k = r > 0 and folk()[r] or nil, Zone.JOBS[c]
    local who = rec ~= nil and HN.Talk.nameFor(rec, BM.me()) or nil
    if k == nil then return who ~= nil and "row" .. rec.id or nil, who, T("about_workrow") end
    if rec == nil then return "col" .. k, T("work_" .. k), T("about_work_" .. k) .. " " .. T("about_workcol") end
    local n = Zone.rank(rec, k)
    local v = skill(rec, k)
    local text = T("work_" .. k) .. ": " .. T("rank_" .. n) .. ". " .. T("about_work_" .. k)
    if v ~= nil then text = text .. " " .. T("work_skill", PerkFactory.getPerkName(Perks[Tab.SKILL[k]]), math.floor(v)) end
    return "box" .. rec.id .. k .. n, who, text
end

tab.paint = function(ui, x, y, w, h, over)
    local S, L = BM.S, BM.L
    local people = folk()
    BM.none = #people == 0 and T("none_people") or nil
    Tab.hotR, Tab.hotC = nil, nil
    if #people == 0 then return end
    local name, cw, rh, top, n = grid(w, h)
    Tab.first = math.max(0, math.min(Tab.first, #people - 1))
    local hr, hc = nil, nil
    if over then hr, hc = cell(ui:getMouseX() - x, ui:getMouseY() - y) end
    local d = Tab.drag
    if d ~= nil and hr ~= nil and hr > 0 and hc > 0 and (hr ~= d.r or hc ~= d.c) then d.r, d.c = hr, hc paint(hr, hc) end
    local pad = HN.Pad ~= nil and HN.Pad.on()
    if pad then hr, hc = Tab.row, Tab.col end
    Tab.hotR, Tab.hotC = hr, hc
    for c = 1, #Zone.JOBS do
        local k, cx = Zone.JOBS[c], x + name + (c - 1) * cw
        local word = BM.cut(T("work_" .. k), BM.SMALL, cw - 4)
        if hr == 0 and hc == c then ui:drawRect(cx, y - 3, cw - 2, top, 0.12, S.line[1], S.line[2], S.line[3]) end
        local t = Tab.PIC[k] ~= nil and BM.icon(Tab.PIC[k]) or nil
        if t ~= nil then ui:drawTextureScaledAspect(t, cx + math.floor((cw - 2 - L.s) / 2), y - 1, L.s + 2, L.s + 2, hc == c and 1 or 0.7, S.text[1], S.text[2], S.text[3]) end
        Style.text(ui, S, hc == c and S.text or S.dim, word, cx + math.floor((cw - 2 - BM.width(word, BM.SMALL)) / 2), y + L.s + 3, BM.SMALL)
    end
    for i = 1, math.min(n, #people - Tab.first) do
        local r, ry = people[i + Tab.first], y + top + (i - 1) * rh
        local hot = hr == i + Tab.first
        ui:drawRect(x, ry, name - 6, rh - 3, hot and hc == 0 and 0.18 or hot and 0.10 or 0.06, S.line[1], S.line[2], S.line[3])
        Style.text(ui, S, S.text, BM.cut(HN.Talk.nameFor(r, BM.me()), BM.SMALL, name - 20), x + 7, ry + math.floor((rh - 3 - L.s) / 2), BM.SMALL)
        for c = 1, #Zone.JOBS do
            local k, cx = Zone.JOBS[c], x + name + (c - 1) * cw
            local v = Zone.rank(r, k)
            if v > 0 then
                ui:drawRect(cx, ry, cw - 2, rh - 3, Tab.SHADE[v] or 0.1, S.line[1], S.line[2], S.line[3])
                local s = tostring(v)
                local ink = v == 1 and (S.line[1] + S.line[2] + S.line[3]) > 1.5 and BM.DARK or v >= 4 and S.dim or S.text
                ui:drawText(s, cx + math.floor((cw - 2 - BM.width(s, BM.MID)) / 2), ry + math.floor((rh - 3 - L.f) / 2), ink[1], ink[2], ink[3], 1, BM.MID)
            else ui:drawRectBorder(cx, ry, cw - 2, rh - 3, 0.10, S.line[1], S.line[2], S.line[3]) end
            local g = skill(r, k)
            if g ~= nil and g > 0 then ui:drawRect(cx, ry + rh - 5, math.max(2, math.floor((cw - 2) * math.min(10, g) / 10)), 2, 0.9, 0.55, 0.74, 0.45) end
            if hot and hc == c then ui:drawRectBorder(cx - 1, ry - 1, cw, rh - 1, 1, S.line[1], S.line[2], S.line[3]) end
        end
    end
end

for i, k in ipairs(BM.order) do if k == "work" then table.remove(BM.order, i) break end end
for i, k in ipairs(BM.order) do if k == "hours" then table.insert(BM.order, i, "work") break end end

return Tab
