local HN = require "HumanNature/HN_Core"

local Moods = {}
HN.Moods = Moods

Moods.LINES = {
    Hungry = { 0.15, 0.25, 0.45, 0.70 },
    Thirst = { 0.12, 0.25, 0.70, 0.84 },
    Tired = { 0.6, 0.7, 0.8, 0.9 },
    Panic = { 6, 30, 65, 80 },
}

Moods.EN = {
    Hungry = { "Peckish", "Hungry", "Very Hungry", "Starving to Death" },
    Thirst = { "Slightly Thirsty", "Thirsty", "Parched", "Dying of Thirst" },
    Tired = { "Drowsy", "Tired", "Very Tired", "Ridiculously Tired" },
    Panic = { "Nervous", "Alarmed", "Frightened", "Terrified" },
}

function Moods.level(kind, v)
    local lines = Moods.LINES[kind]
    if lines == nil or v == nil then return 0 end
    local lv = 0
    for i = 1, #lines do
        if v >= lines[i] then lv = i end
    end
    return lv
end

function Moods.line(kind, lv)
    local lines = Moods.LINES[kind]
    if lines == nil then return nil end
    return lines[lv]
end

function Moods.name(kind, lv)
    if lv == nil or lv <= 0 then return "" end
    local key = "Moodles_" .. kind .. "_lvl" .. lv
    if getText ~= nil then
        local ok, s = pcall(getText, key)
        if ok and type(s) == "string" and s ~= "" and s ~= key then return s end
    end
    local en = Moods.EN[kind]
    if en ~= nil and en[lv] ~= nil then return en[lv] end
    return kind .. " " .. lv
end

Moods.listeners = {}
function Moods.listen(fn) Moods.listeners[#Moods.listeners + 1] = fn end
function Moods.tell(rec, kind, lv, old)
    for i = 1, #Moods.listeners do
        HN.tryOnce("moods.listener" .. i, Moods.listeners[i], rec, kind, lv, old)
    end
end

return Moods
