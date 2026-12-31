local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Chase = require "HumanNature/HN_Chase"
local Flee = require "HumanNature/HN_Flee"
local Fight = require "HumanNature/HN_Fight"
local Grey = require "HumanNature/HN_Grey"

local SizeUp = {}
HN.SizeUp = SizeUp

SizeUp.PACES = { 0.5, 2.25, 4.9, 6.8 }
SizeUp.SPRINTER_PACE = 3.44
SizeUp.FAST = 0.25
SizeUp.RUNNER = 2
SizeUp.MARGIN = 0.25
SizeUp.MARGIN_GREY = 0.2
SizeUp.TAKES = 1.95
SizeUp.TOUGH = 0.5
SizeUp.KIND_DOUBT = 1
SizeUp.OLD_N = 10
SizeUp.NEW_N = 3
SizeUp.OLD_MONTHS = 1
SizeUp.MOVED = 2
SizeUp.NOTABLE = 0.25
SizeUp.HAIR = 0.05
SizeUp.FORGET_MS = 120000
SizeUp.SWEEP_MS = 10000
SizeUp.LORE_HEALTH = { 3.65, 1.95, 0.65, 2.15 }

SizeUp.quiet = false

local function say(text)
    if not SizeUp.quiet then HN.log(text) end
end

function SizeUp.fastOf(pace)
    local p = SizeUp.PACES
    if pace == nil or pace <= p[1] then return 0 end
    for i = 2, #p do
        if pace <= p[i] then return (i - 2) + (pace - p[i - 1]) / (p[i] - p[i - 1]) end
    end
    local n = #p
    return (n - 1) + (pace - p[n]) / (p[n] - p[n - 1])
end

function SizeUp.threat(f, t)
    local w = 1 + SizeUp.FAST * f
    if t ~= 1 then w = w * (1 + SizeUp.TOUGH * (t - 1)) end
    return w
end

function SizeUp.paceFor(level, m)
    m = m or SizeUp.MARGIN
    if level < 1 - m then return 0 end
    if level < 2 - m then return 1 end
    if level < 3 - m then return 2 end
    return 3
end

function SizeUp.margin(rec, st, now)
    return SizeUp.MARGIN + Grey.line(rec, st, "flee.fast", SizeUp.MARGIN_GREY, now)
end

function SizeUp.lore()
    local lore = (SandboxVars or {}).ZombieLore or {}
    local f = 0
    if lore.Speed == 1 then
        f = SizeUp.fastOf(SizeUp.SPRINTER_PACE)
    elseif lore.Speed == 4 then
        f = SizeUp.fastOf(SizeUp.SPRINTER_PACE) * (tonumber(lore.SprinterPercentage) or 0) / 100
    end
    return f, (SizeUp.LORE_HEALTH[lore.Toughness] or SizeUp.TAKES) / SizeUp.TAKES
end

function SizeUp.livedMonths(rec)
    local m = math.floor((rec.born or 0) / 24 / 30)
    local since = tonumber((SandboxVars or {}).TimeSinceApo)
    if since ~= nil and since > 1 then m = m + since - 1 end
    return m
end

function SizeUp.world(rec)
    local w = rec.zw
    if w ~= nil then return w end
    if SizeUp.livedMonths(rec) >= SizeUp.OLD_MONTHS then
        local f, t = SizeUp.lore()
        local n = SizeUp.OLD_N
        w = { n, f * n, n, t * n }
        if f >= SizeUp.NOTABLE or math.abs(t - 1) >= SizeUp.NOTABLE then rec.zkHot = true end
    else
        w = SizeUp.blank()
    end
    rec.zw = w
    return w
end

function SizeUp.blank()
    local n = SizeUp.NEW_N
    return { n, 0, n, n }
end

function SizeUp.expect(rec, kind)
    local w = SizeUp.world(rec)
    local wf, wt = 0, 1
    if w[1] > 0 then wf = w[2] / w[1] end
    if w[3] > 0 then wt = w[4] / w[3] end
    local k = nil
    if kind ~= nil and rec.zk ~= nil then k = rec.zk[kind] end
    if k == nil then return wf, wt end
    local d = SizeUp.KIND_DOUBT
    return (k[2] + wf * d) / (k[1] + d), (k[4] + wt * d) / (k[3] + d)
end

local function fold(rec, e, i, v, old)
    local w = SizeUp.world(rec)
    local k = nil
    if e.kind then
        local zk = rec.zk
        if zk == nil then
            zk = {}
            rec.zk = zk
        end
        k = zk[e.kind]
        if k == nil then
            k = { 0, 0, 0, 0 }
            zk[e.kind] = k
        end
    end
    if old == nil then
        w[i] = w[i] + 1
        if k ~= nil then k[i] = k[i] + 1 end
        old = 0
    end
    w[i + 1] = w[i + 1] + v - old
    if k ~= nil then k[i + 1] = k[i + 1] + v - old end
    local far = v
    if i == 3 then far = math.abs(v - 1) end
    if far >= SizeUp.NOTABLE then rec.zkHot = true end
end

local function entry(st, zom, now)
    local sz = st.sz
    if sz == nil then
        sz = {}
        st.sz = sz
        st.szAt = now + SizeUp.SWEEP_MS
    end
    local e = sz[zom]
    if e == nil then
        e = { at = now, d = 0, kind = zom:getOutfitName() or false }
        sz[zom] = e
    end
    return e
end

local function fastKnown(e)
    if e.p == nil and e.felt == nil then return nil end
    local f = SizeUp.fastOf(e.p)
    if e.felt ~= nil and e.felt > f then f = e.felt end
    return f
end

local LEVEL = { "as fast as a person walks", "as fast as a person runs", "as fast as a person sprints" }

local function learnFast(rec, e, how)
    local f = fastKnown(e)
    if f == nil or f == e.pf then return end
    local was = math.floor((e.pf or 0) + SizeUp.HAIR)
    fold(rec, e, 1, f, e.pf)
    e.pf = f
    local lv = math.floor(f + SizeUp.HAIR)
    if lv > was then
        say(Store.fullName(rec) .. " " .. how .. " that one of them is " .. (LEVEL[lv] or "faster than anyone can sprint") ..
            (e.p ~= nil and (" (" .. HN.round(e.p * 10) / 10 .. " tiles a second)") or "") ..
            (e.kind and (", dressed as " .. e.kind) or ""))
    end
end

function SizeUp.of(rec, st, zom, now)
    local e = nil
    if st.sz ~= nil then e = st.sz[zom] end
    local pace = Chase.pace(zom)
    if pace ~= nil and (e == nil or e.p == nil or pace > e.p) then
        if e == nil then e = entry(st, zom, now) end
        e.p = pace
        learnFast(rec, e, "sees")
    end
    if e == nil then
        local kind = nil
        if rec.zkHot then kind = zom:getOutfitName() end
        local f, t = SizeUp.expect(rec, kind)
        return SizeUp.threat(f, t), f, t
    end
    e.at = now
    local ef, et = SizeUp.expect(rec, e.kind or nil)
    local f = fastKnown(e) or ef
    local t = e.d / SizeUp.TAKES
    if t < et then t = et end
    return SizeUp.threat(f, t), f, t
end

function SizeUp.blow(rec, st, zom, lost, dead, now)
    if lost == nil or lost < 0 then lost = 0 end
    local e = entry(st, zom, now)
    e.at = now
    e.d = e.d + lost
    local k = e.d / SizeUp.TAKES
    if dead then
        fold(rec, e, 3, k, e.tf)
        st.sz[zom] = nil
        return k
    end
    if k > 1 then
        fold(rec, e, 3, k, e.tf)
        e.tf = k
        if k >= 1 + SizeUp.NOTABLE then st.prAgain = true end
        if k >= 1 + SizeUp.NOTABLE and (e.told == nil or math.floor(k) > e.told) then
            e.told = math.floor(k)
            say(Store.fullName(rec) .. " has given one of them " .. HN.round(k * 10) / 10 ..
                " times what puts most down, and it is still up" .. (e.kind and (" (dressed as " .. e.kind .. ")") or ""))
        end
    end
    return k
end
Fight.onBlow = SizeUp.blow

function SizeUp.slow(rec, st, zom, level, moved, now)
    if zom == nil or moved == nil or moved < SizeUp.MOVED then return false end
    local e = entry(st, zom, now)
    e.at = now
    if e.felt ~= nil and e.felt >= level then return false end
    e.felt = level
    learnFast(rec, e, "finds")
    return true
end
Flee.slowHook = SizeUp.slow

Flee.fastHook = function(rec, st, now)
    if st.zFast == nil then return nil end
    return SizeUp.paceFor(st.zFast, SizeUp.margin(rec, st, now))
end

SizeUp.FLOOR_TOUGH = 1.5
Fight.shoveFirst = function(rec, st, zom, now)
    local _, f, t = SizeUp.of(rec, st, zom, now)
    return SizeUp.paceFor(f, SizeUp.margin(rec, st, now)) >= 1 or t >= SizeUp.FLOOR_TOUGH
end

function SizeUp.known(st, zom)
    local e = nil
    if st.sz ~= nil then e = st.sz[zom] end
    if e == nil then return nil, nil, 0 end
    return e.p, e.felt, e.d
end

function SizeUp.forget(st, zom)
    if st.sz == nil then return end
    st.sz[zom] = nil
    for _ in pairs(st.sz) do return end
    st.sz, st.szAt = nil, nil
end

local gone = {}
function SizeUp.sweep(st, now)
    local sz = st.sz
    if sz == nil or now < (st.szAt or 0) then return end
    st.szAt = now + SizeUp.SWEEP_MS
    local n, left = 0, 0
    for zom, e in pairs(sz) do
        if now - e.at > SizeUp.FORGET_MS or zom:isDead() or zom:getCurrentSquare() == nil then
            n = n + 1
            gone[n] = zom
        else
            left = left + 1
        end
    end
    for i = 1, n do
        sz[gone[i]] = nil
        gone[i] = nil
    end
    if left == 0 then st.sz, st.szAt = nil, nil end
end

function SizeUp.describe(rec)
    local name = Store.fullName(rec)
    local w = SizeUp.world(rec)
    local f, t = SizeUp.expect(rec, nil)
    local lines = {}
    local months = SizeUp.livedMonths(rec)
    lines[1] = name .. " (" .. (months >= SizeUp.OLD_MONTHS and (months .. " month(s) lived before we met them: an old hand") or "new to all this") ..
        ") takes an unknown zombie for " .. HN.round(SizeUp.threat(f, t) * 100) / 100 .. " ordinary ones: fast level " ..
        HN.round(f * 100) / 100 .. " from " .. w[1] .. " meetings, takes x" .. HN.round(t * 100) / 100 .. " from " .. w[3]
    if rec.zk ~= nil then
        local names = {}
        for kind in pairs(rec.zk) do names[#names + 1] = kind end
        table.sort(names)
        for i = 1, #names do
            local k = rec.zk[names[i]]
            local kf, kt = SizeUp.expect(rec, names[i])
            if (k[1] > 0 and k[2] / k[1] >= SizeUp.NOTABLE) or (k[3] > 0 and math.abs(k[4] / k[3] - 1) >= SizeUp.NOTABLE) then
                lines[#lines + 1] = "  dressed as " .. names[i] .. ": counts " .. HN.round(SizeUp.threat(kf, kt) * 100) / 100 ..
                    " (fast level " .. HN.round(kf * 100) / 100 .. " from " .. k[1] .. ", takes x" .. HN.round(kt * 100) / 100 .. " from " .. k[3] .. ")"
            end
        end
    end
    return lines
end

return SizeUp
