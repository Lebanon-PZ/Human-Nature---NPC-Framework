-- HN_ProofTab.lua (v0.3.42): the page of HN_Proof, as the last tab of the base mode. Only while the mod's Debug
-- tools setting is on. In plain English and not translated: a player never sees it.
-- Call rate: only while the tab is open; the list twice a second.

require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_BaseMode"
require "HumanNature/HN_BaseHome"
require "HumanNature/HN_Proof"

local HN = HumanNature
local BM, Proof, Style = HN.BaseMode, HN.Proof, HN.Style

local PT = { first = 0, list = {} }
HN.ProofTab = PT
Proof.expect("somebody moved in", "somebody moved out", "sent to a group", "back from a group", "alarm", "they planned something", "home again, told what happened", "fetched something from the stores", "ill or badly hurt at home")

local tab = { rows = 0, debug = true, fill = function() PT.list = Proof.list() end }
BM.tabs.proof = tab
BM.order[#BM.order + 1] = "proof"
local function rowH() return BM.L.s + 7 end
function tab.wheel(by) PT.first = math.max(0, math.min(math.max(0, #PT.list - 3), PT.first + by)) end
function tab.press(x, y)
    local e = PT.list[math.floor((y - BM.L.head) / rowH()) + 1 + PT.first]
    if e == nil or e.x == nil or y < BM.L.head then return end
    BM.me():teleportTo(e.x + 0.5, e.y + 0.5, e.z or 0)
    BM.light = { { x = e.x, y = e.y, z = e.z or 0 } }
end
tab.paint = function(ui, x, y, w, h, over)
    local S, L, rh = BM.S, BM.L, rowH()
    Style.text(ui, S, S.dim, "What happened that nobody can see by looking. Click a row to go there.", x, y, BM.SMALL)
    local hot = over and math.floor((ui:getMouseY() - y - L.head) / rh) + 1 or nil
    for i = 1, math.floor((h - L.head) / rh) do
        local e = PT.list[i + PT.first]
        if e == nil then break end
        local ey = y + L.head + (i - 1) * rh
        ui:drawRect(x, ey, w, rh - 2, hot == i and 0.16 or HN.mod(i, 2) == 0 and 0.03 or 0.07, S.line[1], S.line[2], S.line[3])
        local c = e.n == 0 and { 1, 0.55, 0.45, 1 } or S.text
        Style.text(ui, S, c, BM.cut(e.k, BM.SMALL, w * 0.3), x + 8, ey + 2, BM.SMALL)
        Style.text(ui, S, S.dim, e.n == 0 and "never yet" or math.floor(e.n) .. " x, " .. HN.BaseHome.ago(e.at), x + math.floor(w * 0.32), ey + 2, BM.SMALL)
        Style.text(ui, S, S.text, BM.cut((e.who or "") .. (e.who ~= nil and e.t ~= nil and ": " or "") .. (e.t or ""), BM.SMALL, w * 0.45), x + math.floor(w * 0.52), ey + 2, BM.SMALL)
    end
end

return PT
