local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Places = require "HumanNature/HN_Places"

local Proof = {}
HN.Proof = Proof
Proof.MOST = 60
Proof.wanted = {}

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
function Proof.list()
    local all, out, seen = Store.houses("proof"), {}, {}
    for k, e in pairs(all) do out[#out + 1] = { k = k, n = e.n, at = e.at, who = e.who, x = e.x, y = e.y, z = e.z, t = e.t } seen[k] = true end
    table.sort(out, function(a, b) if a.at ~= b.at then return a.at > b.at end return a.k < b.k end)
    for i = 1, #Proof.wanted do if not seen[Proof.wanted[i]] then out[#out + 1] = { k = Proof.wanted[i], n = 0 } end end
    return out
end

return Proof
