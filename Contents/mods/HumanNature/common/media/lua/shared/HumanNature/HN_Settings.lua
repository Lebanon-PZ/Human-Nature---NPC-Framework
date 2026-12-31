local HN = require "HumanNature/HN_Core"

local Settings = {}
HN.Settings = Settings

Settings.LIST = {
    { k = "StartPeople", n = 7, d = 4 },
    { k = "StartCustom", min = 0, max = 450, step = 10, d = 200, only = { "StartPeople", 7 } },
    { k = "StartTown", min = 0, max = 60, step = 5, d = 15, unit = "%", apart = true },
    { k = "Newcomers", n = 4, d = 3 },
    { k = "Strangers", n = 3, d = 2 },
    { k = "Walkies", n = 5, d = 3 },
    { k = "Raids", n = 4, d = 3 },
    { k = "Captive", d = true },
    { k = "Cars", n = 3, d = 3, apart = true },
    { k = "Romance", d = true },
}
Settings.PRESETS = {
    { id = "alone", v = { StartPeople = 2, Newcomers = 2, Strangers = 2, Walkies = 3, Raids = 3, Captive = true, Romance = true } },
    { id = "quiet", v = { StartPeople = 3, Newcomers = 2, Strangers = 1, Walkies = 3, Raids = 1, Captive = false, Romance = true } },
    { id = "lived", v = { StartPeople = 4, Newcomers = 3, Strangers = 2, Walkies = 3, Raids = 3, Captive = true, Romance = true } },
    { id = "hard", v = { StartPeople = 5, Newcomers = 4, Strangers = 3, Walkies = 3, Raids = 4, Captive = true, Romance = true } },
}
Settings.LIVED = 3
Settings.OWN = #Settings.PRESETS + 1

function Settings.defaults() local v = {} for i = 1, #Settings.LIST do v[Settings.LIST[i].k] = Settings.LIST[i].d end return v end
function Settings.good(s, x)
    if s.n ~= nil then x = tonumber(x) if x == nil or x < 1 or x > s.n then return s.d end return math.floor(x) end
    if s.min ~= nil then x = tonumber(x) if x == nil then return s.d end return math.max(s.min, math.min(s.max, math.floor(x))) end
    if x == true or x == "true" then return true elseif x == false or x == "false" then return false end
    return s.d
end
function Settings.which(v)
    for i = 1, #Settings.PRESETS do
        local same = true
        for k, x in pairs(Settings.PRESETS[i].v) do if v[k] ~= x then same = false end end
        if same then return i end
    end
    return Settings.OWN
end
function Settings.take(v, i)
    local p = Settings.PRESETS[i]
    if p ~= nil then for k, x in pairs(p.v) do v[k] = x end end
    return v
end
function Settings.counts(s, v) return s.only == nil or v[s.only[1]] == s.only[2] end

local base = nil
Settings.does = {
    Strangers = function(x)
        local D = HN.Defend
        D.HOSTILE = base.hostile * (x == 1 and 0.25 or x == 3 and 2 or 1)
        D.KILLS = x == 1 and 0 or base.kills
    end,
    Raids = function(x) HN.War.YOURS = x == 1 and { never = true, over = 1, rest = 1 } or x == 2 and { over = 1.7, rest = 2 } or x == 4 and { over = 0.7, rest = 0.5 } or { over = 1, rest = 1 } end,
    Walkies = function(x) HN.Radio.SHARE = HN.Radio.SHARES[x] end,
    Captive = function(x) HN.Captive.ON = x end,
    Cars = function(x)
        if HN.Wheels ~= nil then HN.Wheels.ON = x ~= 1 end
        if HN.CarTheft ~= nil then HN.CarTheft.YOURS = x == 3 end
    end,
    Romance = function(x) HN.Heart.ON = x end,
}
Settings.now = nil
function Settings.apply()
    if base == nil then base = { hostile = HN.Defend.HOSTILE, kills = HN.Defend.KILLS } end
    local sv = SandboxVars ~= nil and SandboxVars.HumanNature or {}
    local v = {}
    for i = 1, #Settings.LIST do
        local s = Settings.LIST[i]
        v[s.k] = Settings.good(s, sv[s.k])
        if Settings.does[s.k] ~= nil then HN.tryOnce("settings." .. s.k, Settings.does[s.k], v[s.k]) end
    end
    Settings.now = v
    local p = Settings.PRESETS[Settings.which(v)]
    HN.log("this world: " .. (p ~= nil and p.id or "its own settings") .. " (people " .. tostring(v.StartPeople) .. ", newcomers " .. tostring(v.Newcomers) .. ", strangers " .. tostring(v.Strangers) .. ", raids " .. tostring(v.Raids) .. ", captive " .. tostring(v.Captive) .. ", romance " .. tostring(v.Romance) .. ")")
    return v
end
Settings.NOTE = "HumanNature_worlds.txt"
function Settings.key(path)
    local mode, name = string.match(tostring(path), "([^/\\]+)[/\\]+([^/\\]+)[/\\]*$")
    return mode ~= nil and mode .. "/" .. name or nil
end
function Settings.notes()
    local out = {}
    HN.tryOnce("settings.notes", function()
        local store = getModStorage()
        if not store:exists(Settings.NOTE) then return end
        local r = store:reader(Settings.NOTE)
        local line = r ~= nil and r:readLine() or nil
        while line ~= nil do
            local key, rest = string.match(line, "^([^|]+)|(.*)$")
            if key ~= nil then
                local v = Settings.defaults()
                for k, x in string.gmatch(rest, "(%w+)=(%w+)") do for i = 1, #Settings.LIST do if Settings.LIST[i].k == k then v[k] = Settings.good(Settings.LIST[i], x) end end end
                out[key] = v
            end
            line = r:readLine()
        end
        if r ~= nil then r:close() end
    end)
    return out
end
function Settings.leave(key, v)
    local all, ok = Settings.notes(), false
    all[key] = v
    HN.tryOnce("settings.leave", function()
        local w = getModStorage():writer(Settings.NOTE)
        for k, x in pairs(all) do
            local t = {}
            for i = 1, #Settings.LIST do local y = x[Settings.LIST[i].k] t[i] = Settings.LIST[i].k .. "=" .. (type(y) == "number" and string.format("%d", y) or tostring(y)) end
            w:write(k .. "|" .. table.concat(t, ";") .. "\n")
        end
        w:close()
        ok = true
    end)
    return ok
end
Settings.waits = nil
function Settings.arrive()
    Settings.waits = nil
    if getModStorage == nil or getCurrentSaveName == nil or isClient() then return end
    if not getModStorage():exists(Settings.NOTE) then return end
    local key = Settings.key(getCurrentSaveName())
    local v = key ~= nil and Settings.notes()[key] or nil
    if v == nil then return end
    Settings.into(getSandboxOptions(), v)
    getSandboxOptions():toLua()
    Settings.waits = key
    HN.log("the settings picked for this world on the main menu are in it now")
end
Events.OnPostSave.Add(function()
    if Settings.waits == nil then return end
    Settings.leave(Settings.waits, nil)
    Settings.waits = nil
end)

local read = HN.readSettings
HN.readSettings = function(...)
    HN.tryOnce("settings.arrive", Settings.arrive)
    read(...)
    HN.tryOnce("settings.apply", Settings.apply)
end

function Settings.into(options, v)
    for i = 1, #Settings.LIST do
        local s = Settings.LIST[i]
        local o = options:getOptionByName("HumanNature." .. s.k)
        if o ~= nil then if s.min ~= nil then o:parse(string.format("%d", v[s.k])) else o:setValue(v[s.k]) end end
    end
    local o = options:getOptionByName("HumanNature.Preset")
    if o ~= nil then o:setValue(Settings.which(v)) end
end

return Settings
