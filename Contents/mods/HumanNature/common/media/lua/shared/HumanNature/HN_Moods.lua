-- Human Nature: moodles (v0.1.68, needs-progression-plan.md stages 6 to 8). A moodle is
-- a level from 0 to 4 read off one number, with the same four lines as a player's.
-- It is never stored: whoever owns the number asks for the level when the number
-- crosses a line (HN_Needs for hunger, thirst and tiredness).
--
-- The lines, read from the 42.23 jar (MoodleStat, its static block): Hungry 0.15,
-- 0.25, 0.45, 0.7 of the hunger scale; Thirst 0.12, 0.25, 0.7, 0.84; Tired 0.6, 0.7,
-- 0.8, 0.9; Panic 6, 30, 65, 80 (of 100). An add-on can add a moodle of its own to
-- Moods.LINES and Moods.EN.
--
-- The names are the game's own words in the player's language: getText with the
-- game's keys ("Moodles_Hungry_lvl2" = "Hungry"), the English ones from
-- Translate/EN/Moodles.json kept here in case a key is missing.
--
-- Call rate: on demand only. A level is a few compares; a name one getText call.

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

-- 0 to 4: how many of the moodle's lines the number has reached.
function Moods.level(kind, v)
    local lines = Moods.LINES[kind]
    if lines == nil or v == nil then return 0 end
    local lv = 0
    for i = 1, #lines do
        if v >= lines[i] then lv = i end
    end
    return lv
end

-- The line a level starts at (nil for 0 or past the top).
function Moods.line(kind, lv)
    local lines = Moods.LINES[kind]
    if lines == nil then return nil end
    return lines[lv]
end

-- The game's words for a level, in the player's language. Level 0 has none: "".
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

-- Whoever wants to know when a survivor's moodle changes: fn(rec, kind, level, old).
-- This is the news the goal picker of survival-plan.md will think on.
Moods.listeners = {}
function Moods.listen(fn) Moods.listeners[#Moods.listeners + 1] = fn end
function Moods.tell(rec, kind, lv, old)
    for i = 1, #Moods.listeners do
        HN.tryOnce("moods.listener" .. i, Moods.listeners[i], rec, kind, lv, old)
    end
end

return Moods
