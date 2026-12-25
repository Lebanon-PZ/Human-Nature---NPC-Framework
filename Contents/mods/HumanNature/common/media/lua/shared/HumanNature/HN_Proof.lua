-- HN_Proof.lua (v0.3.42): did it ever happen? A page for Joe, never shown to a player.
--
-- (Joe, 2026-12-25: "With NPC overhaul, we also had features to prove features were working", and: "be real
-- with the 'what players see' obviously they see pathfinding working when they walk and bases built when they
-- are built".) So only for what nobody can see by looking: what happens far away, while you are out, or in
-- somebody's head. Not for walking, building, fighting.
--
-- HOW TO USE IT, from any file of ours, in one line at the place where the thing has just happened:
--
--     if HN.proof ~= nil then HN.proof("debt paid", rec, "two cans") end
--
--   first    what it is, in two or three plain words, always the same ones: it is the name of its row
--   second   who (a record), or where ({ x, y, z }), or nil
--   third    anything more, in words, or nil
--
-- It costs a table write. It never fails and never shows anything by itself. Rows that must exist, so that
-- one can see that a thing has NEVER happened, are named beforehand: HN.Proof.expect("debt paid", ...).
--
-- The page is the last tab of the base mode while the mod's Debug tools setting is on (HN_ProofTab): every row,
-- how often, when last, about whom. A click takes you there.
--
-- Saved: Store.houses("proof")[what] = { n, at (game minute), who (name), x, y, z, t }. Sixty rows at most.
-- Call rate: when something happens.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Places = require "HumanNature/HN_Places"

local Proof = {}
HN.Proof = Proof
Proof.MOST = 60
Proof.wanted = {}            -- those that should happen some day, in the order they were named

function Proof.expect(...) for _, k in ipairs({ ... }) do local has = false for i = 1, #Proof.wanted do if Proof.wanted[i] == k then has = true end end if not has then Proof.wanted[#Proof.wanted + 1] = k end end end
local function note(what, who, more)
    local all, n = Store.houses("proof"), 0
    local e = all[what]
    if e == nil then
        for _ in pairs(all) do n = n + 1 end
        if n >= Proof.MOST then return end
        e = { n = 0 }
        all[what] = e
    end
    e.n, e.at, e.t = e.n + 1, Places.now(), more ~= nil and tostring(more) or nil
    e.who, e.x, e.y, e.z = nil, nil, nil, nil
    if type(who) == "table" then
        if who.id ~= nil then e.who = Store.fullName(who) end
        if who.x ~= nil then e.x, e.y, e.z = math.floor(who.x), math.floor(who.y), math.floor(who.z or 0) end
    end
end
function HN.proof(what, who, more) HN.tryOnce("proof", note, what, who, more) end
-- For the page: { { k, n, at, who, x, y, z, t }, ... }: the latest first, then those that never happened.
function Proof.list()
    local all, out, seen = Store.houses("proof"), {}, {}
    for k, e in pairs(all) do out[#out + 1] = { k = k, n = e.n, at = e.at, who = e.who, x = e.x, y = e.y, z = e.z, t = e.t } seen[k] = true end
    table.sort(out, function(a, b) if a.at ~= b.at then return a.at > b.at end return a.k < b.k end)
    for i = 1, #Proof.wanted do if not seen[Proof.wanted[i]] then out[#out + 1] = { k = Proof.wanted[i], n = 0 } end end
    return out
end

return Proof
